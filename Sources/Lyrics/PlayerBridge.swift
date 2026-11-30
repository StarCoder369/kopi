import AppKit
import LyricsCore

enum Player: String, CaseIterable, Sendable {
    case spotify = "Spotify"
    case music = "Music"

    var bundleID: String {
        self == .spotify ? "com.spotify.client" : "com.apple.Music"
    }
}

struct Playback: Sendable {
    var track: Track
    var position: Double
    /// The moment `position` was true.
    var measuredAt: Date
    var roundTrip: Double
    var isPlaying: Bool
}

enum PlayerState: Sendable {
    case playing(Playback)
    case idle
    case denied(Player)
    /// The followed player is too busy to answer. What is on screen still stands.
    case unanswered
}

enum PlayerCommand: String, Sendable {
    case playPause = "PlPs", next = "Next", previous = "Prev"
}

private struct EventError: Error { var code: Int }
/// The Apple event error for a reply that never came.
private let errAETimeout = -1712

/// Asks Spotify and Music what they are playing, using Apple events.
/// An actor, so the waiting happens off the main thread and animation never stalls.
actor PlayerBridge {
    private var cache: [Player: Track] = [:]
    /// The player last read from, and how long it may stay silent before it counts as gone.
    private var followed: Player?
    private var patience = Patience(seconds: 10)

    /// Prefers whichever player is playing, and Spotify if both are.
    func read() -> PlayerState {
        var paused: Playback?
        var denied: Player?
        var stalled = false
        for player in Player.allCases {
            // Sending an event to a closed app could launch it.
            guard !NSRunningApplication.runningApplications(withBundleIdentifier: player.bundleID).isEmpty
            else { continue }
            do {
                let playback = try playback(of: player)
                if playback.isPlaying { return answer(player, playback) }
                paused = paused ?? playback
            } catch let error as EventError where error.code == errAETimeout {
                if player == followed { stalled = true }
            } catch let error as EventError where error.code == -1743 {
                // Automation access has not been allowed.
                denied = player
            } catch {
                continue
            }
        }
        // A short stall is waited out rather than clearing the lyrics or switching players.
        if stalled, patience.keepWaiting(at: Date()) { return .unanswered }
        if let paused, let player = Player.allCases.first(where: { paused.track.id.hasPrefix($0.rawValue) }) {
            return answer(player, paused)
        }
        if let denied { return .denied(denied) }
        return .idle
    }

    private func answer(_ player: Player, _ playback: Playback) -> PlayerState {
        followed = player
        patience.answered()
        return .playing(playback)
    }

    /// Play, pause or skip. Only ever called from a button press.
    func send(_ command: PlayerCommand, to player: Player) {
        let suite = player == .spotify ? "spfy" : "hook"
        let event = NSAppleEventDescriptor(
            eventClass: code(suite), eventID: code(command.rawValue),
            targetDescriptor: NSAppleEventDescriptor(bundleIdentifier: player.bundleID),
            returnID: -1, transactionID: 0)
        _ = try? event.sendEvent(options: [.waitForReply], timeout: 2)
    }

    /// Moves the player back to the start of its song. Only ever called from a button press.
    func rewind(_ player: Player) {
        let event = NSAppleEventDescriptor(
            eventClass: code("core"), eventID: code("setd"),
            targetDescriptor: NSAppleEventDescriptor(bundleIdentifier: player.bundleID),
            returnID: -1, transactionID: 0)
        event.setParam(specifier("pPos"), forKeyword: code("----"))
        event.setParam(NSAppleEventDescriptor(double: 0), forKeyword: code("data"))
        _ = try? event.sendEvent(options: [.waitForReply], timeout: 2)
    }

    /// The current song's cover from Music, which hands over the picture itself.
    func musicCover() -> Data? {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(NSAppleEventDescriptor(typeCode: code("cArt")), forKeyword: code("want"))
        record.setDescriptor(NSAppleEventDescriptor(enumCode: code("indx")), forKeyword: code("form"))
        record.setDescriptor(NSAppleEventDescriptor(int32: 1), forKeyword: code("seld"))
        record.setDescriptor(specifier("pTrk"), forKeyword: code("from"))
        guard let first = record.coerce(toDescriptorType: code("obj ")),
              let picture = try? get("pRaw", of: first, from: .music) else { return nil }
        return picture.data
    }

    /// The song after the current one, so its lyrics can be fetched early. Only Music tells: the
    /// next track of the playing playlist, when shuffle is off. Spotify shares no queue this way.
    func upcoming(_ player: Player) -> Track? {
        guard player == .music,
              (try? get("pShE", from: player))?.booleanValue == false,
              let index = (try? get("pidx", of: specifier("pTrk"), from: player))?.int32Value else { return nil }
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(NSAppleEventDescriptor(typeCode: code("cTrk")), forKeyword: code("want"))
        record.setDescriptor(NSAppleEventDescriptor(enumCode: code("indx")), forKeyword: code("form"))
        record.setDescriptor(NSAppleEventDescriptor(int32: index + 1), forKeyword: code("seld"))
        record.setDescriptor(specifier("pPla"), forKeyword: code("from"))
        guard let next = record.coerce(toDescriptorType: code("obj ")) else { return nil }
        func text(_ property: String) -> String? {
            (try? get(property, of: next, from: player))?.stringValue
        }
        guard let id = text("pDID"), let title = text("pnam"), !title.isEmpty,
              let duration = (try? get("pDur", of: next, from: player))?.doubleValue, duration > 0, duration.isFinite else { return nil }
        return Track(id: "\(player.rawValue):\(id)", title: title, artist: text("pArt") ?? "",
                     album: text("pAlb") ?? "", duration: duration, spotifyID: nil, bpmTag: nil)
    }

    private func playback(of player: Player) throws -> Playback {
        let state = try get("pPlS", from: player).enumCodeValue
        // 'kPSS' is stopped.
        guard state != code("kPSS") else { throw EventError(code: 0) }

        // Time the position request alone: the value was true about halfway through it.
        let before = Date()
        let position = try get("pPos", from: player)
        let roundTrip = Date().timeIntervalSince(before)
        guard position.descriptorType != code("type") else { throw EventError(code: 0) } // missing value

        let current = specifier("pTrk")
        let idCode = player == .spotify ? "ID  " : "pDID"
        guard let id = try get(idCode, of: current, from: player).stringValue else { throw EventError(code: 0) }
        let trackID = "\(player.rawValue):\(id)"

        // Names and length are only asked for when the track changes.
        let track: Track
        if let cached = cache[player], cached.id == trackID {
            track = cached
        } else {
            func text(_ property: String) throws -> String {
                try get(property, of: current, from: player).stringValue ?? ""
            }
            let duration = try get("pDur", of: current, from: player).doubleValue
            let title = try text("pnam")
            guard !title.isEmpty, duration > 0, duration.isFinite else { throw EventError(code: 0) }
            let bpm = player == .music ? (try? get("pBPM", of: current, from: player).doubleValue) ?? 0 : 0
            var found = Track(
                id: trackID, title: title, artist: try text("pArt"), album: try text("pAlb"),
                // Spotify reports milliseconds, Music reports seconds.
                duration: player == .spotify ? duration / 1000 : duration,
                spotifyID: player == .spotify && id.hasPrefix("spotify:track:")
                    ? String(id.dropFirst("spotify:track:".count)) : nil,
                bpmTag: bpm > 0 ? bpm : nil)
            // Only Spotify offers a cover address; Music covers are not read yet.
            if player == .spotify { found.artworkURL = try? get("aUrl", of: current, from: player).stringValue }
            track = found
            cache[player] = track
        }
        return Playback(track: track, position: position.doubleValue,
                        measuredAt: before.addingTimeInterval(roundTrip / 2),
                        roundTrip: roundTrip, isPlaying: state == code("kPSP"))
    }

    private func code(_ text: String) -> FourCharCode {
        text.utf8.reduce(0) { ($0 << 8) | FourCharCode($1) }
    }

    /// "property <name> of <container>", where no container means the application.
    private func specifier(_ property: String,
                           of container: NSAppleEventDescriptor = .null()) -> NSAppleEventDescriptor {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(NSAppleEventDescriptor(typeCode: code("prop")), forKeyword: code("want"))
        record.setDescriptor(NSAppleEventDescriptor(enumCode: code("prop")), forKeyword: code("form"))
        record.setDescriptor(NSAppleEventDescriptor(typeCode: code(property)), forKeyword: code("seld"))
        record.setDescriptor(container, forKeyword: code("from"))
        return record.coerce(toDescriptorType: code("obj "))!
    }

    private func get(_ property: String, of container: NSAppleEventDescriptor = .null(),
                     from player: Player) throws -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(
            eventClass: code("core"), eventID: code("getd"),
            targetDescriptor: NSAppleEventDescriptor(bundleIdentifier: player.bundleID),
            returnID: -1, transactionID: 0)
        event.setParam(specifier(property, of: container), forKeyword: code("----"))
        do {
            let reply = try event.sendEvent(options: [.waitForReply], timeout: 2)
            if let error = reply.paramDescriptor(forKeyword: code("errn"))?.int32Value, error != 0 {
                throw EventError(code: Int(error))
            }
            guard let value = reply.paramDescriptor(forKeyword: code("----")) else { throw EventError(code: 0) }
            return value
        } catch let error as EventError {
            // Already carries the player's own error number.
            throw error
        } catch {
            throw EventError(code: (error as NSError).code)
        }
    }
}
