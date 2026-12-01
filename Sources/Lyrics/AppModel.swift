import AppKit
import LyricsCore

@MainActor
final class AppModel: ObservableObject {
    enum Phase: Equatable {
        case idle
        case denied(String)
        case loading
        case ready(ChatTimeline)
        case message(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var track: Track?
    @Published private(set) var features = SongFeatures()
    @Published private(set) var isPlaying = false
    @Published private(set) var offset = 0.0
    @Published private(set) var isDemo = false
    @Published private(set) var source: LyricSource?
    @Published private(set) var theme = Theme.messages
    @Published private(set) var artwork: Artwork?
    @Published private(set) var hearing = "Waiting for music"
    /// 0 calm to 1 intense, judged from the song unless set for it by hand.
    @Published private(set) var punch = 0.35
    /// The hand-set level for this song; negative means automatic.
    @Published private(set) var punchChoice = -1.0
    private(set) var words = WordTrack(lines: [])
    private var lines: [LyricLine] = []
    /// True while the tapping window is open.
    @Published var isTapping = false
    /// True while the Kopi window is in front.
    @Published var isBrowsing = false
    /// True when that window is in front on the display that shows the lyrics, so they step aside.
    @Published var coversLyrics = false
    /// True when the Kopi window cannot be seen, so its previews can rest.
    @Published var windowUnseen = false
    /// True while the screen is locked: nothing on the desktop can be seen.
    @Published var isLocked = false
    /// True while the displays are asleep, when nothing at all can be seen.
    @Published private(set) var isAsleep = false
    /// Map pictures by place name, filled in as they are drawn.
    @Published private(set) var maps: [String: MapScene] = [:]

    private let bridge = PlayerBridge()
    let listener = AudioListener()
    private var player: String?
    private var checkedLine = -1
    private var awake: NSObjectProtocol?
    private var statsDate = Date()
    private let lyricsStore = LyricsStore()
    private let featureStore = FeatureStore()
    private var clock = PlaybackClock()
    private var demoStart = Date()
    private var observers: [NSObjectProtocol] = []
    private var timer: Timer?
    private var isPolling = false
    private var pollAgain = false
    private var polled = Date.distantPast
    private var logged = (key: "", at: Date.distantPast)
    private var lookups: [Task<Void, Never>] = []

    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        // Lets macOS wake for this together with other work.
        timer.tolerance = 0.1
        let workspace = NSWorkspace.shared.notificationCenter
        for (name, asleep) in [(NSWorkspace.screensDidSleepNotification, true),
                               (NSWorkspace.screensDidWakeNotification, false)] {
            observers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.isAsleep = asleep }
            })
        }
        // Common mode keeps polling while the menu is open.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        // Both players announce play, pause and track changes: react at once.
        for name in ["com.spotify.client.PlaybackStateChanged", "com.apple.Music.playerInfo"] {
            observers.append(DistributedNotificationCenter.default().addObserver(
                forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.poll() }
                })
        }
        poll()
    }

    /// Where the song is at `date`, including the timing correction.
    func position(at date: Date) -> Double {
        if isDemo {
            return max(0, date.timeIntervalSince(demoStart)).truncatingRemainder(dividingBy: Demo.duration)
        }
        return clock.position(at: date) + offset
    }

    /// Positive values show the lyrics earlier. Saved per song.
    func setOffset(_ value: Double) {
        guard let track, !isDemo else { return }
        offset = value
        UserDefaults.standard.set(value, forKey: "offset.\(track.id)")
    }

    func setDemo(_ on: Bool) {
        clear(to: .idle)
        isDemo = on
        listener.follow(nil)
        checkedLine = -1
        guard on else { return poll() }
        track = Demo.track
        features = Demo.features
        offset = 0
        demoStart = Date()
        isPlaying = true
        show(Demo.lines)
    }

    func setPunch(_ value: Double) {
        guard let track else { return }
        UserDefaults.standard.set(value, forKey: "punch.\(track.id)")
        chooseIntensity()
    }

    private func chooseIntensity() {
        punchChoice = track.flatMap { UserDefaults.standard.object(forKey: "punch.\($0.id)") as? Double } ?? -1
        let next = punchChoice >= 0 ? punchChoice : Intensity.of(features: features, lines: lines)
        if punch != next {
            punch = next
            SyncLog.write(String(format: "%@ intensity=%.2f %@", track?.id ?? "", next, Intensity.name(next)))
        }
    }

    /// Applies the chosen theme, or picks one for this song.
    func chooseTheme() {
        chooseIntensity()
        let chosen = Theme(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "")
        let next = chosen ?? Theme.automatic(features: features, lines: lines)
        if theme != next { theme = next }
        if case .ready(let timeline) = phase { draw(timeline) }
    }

    private func show(_ found: [LyricLine]) {
        let newLines = LineTidy.prepare(found)
        lines = newLines
        words = WordTrack(lines: newLines)
        chooseTheme()
        let timeline = ChatTimeline(lines: newLines)
        phase = .ready(timeline)
        draw(timeline)
    }

    /// The map pictures being drawn, and their places.
    private var drawing: Task<Void, Never>?
    private var drawingNames: [String] = []

    /// Prepares map pictures ahead of the lines that need them.
    private func draw(_ timeline: ChatTimeline) {
        // Only Messages shows these cards.
        guard theme == .messages, UserDefaults.standard.object(forKey: "showMaps") as? Bool ?? true else { return }
        let places = timeline.bubbles.compactMap(\.place)
        // Pictures from earlier songs are let go; each is a few megabytes.
        let names = Set(places.map(\.name))
        if maps.keys.contains(where: { !names.contains($0) }) { maps = maps.filter { names.contains($0.key) } }
        let wanted = places.filter { maps[$0.name] == nil }
        guard !wanted.isEmpty, wanted.map(\.name) != drawingNames else { return }
        drawing?.cancel()
        drawingNames = wanted.map(\.name)
        drawing = Task {
            // In song order, so each is ready before its line arrives.
            for place in wanted where !Task.isCancelled && maps[place.name] == nil {
                if let scene = await MapScene.make(for: place), !Task.isCancelled { maps[place.name] = scene }
            }
            // A picture that failed may be asked for again.
            if !Task.isCancelled { drawingNames = [] }
        }
    }

    /// Every half second while music plays; every two seconds otherwise, since both players
    /// announce play and track changes themselves.
    private func tick() {
        if isPlaying || Date().timeIntervalSince(polled) >= 1.9 { poll() }
    }

    private func poll() {
        guard !isDemo else { return }
        // One question at a time; remember that another was wanted.
        guard !isPolling else { pollAgain = true; return }
        isPolling = true
        polled = Date()
        Task {
            let state = await bridge.read()
            isPolling = false
            if !isDemo { apply(state) }
            listen()
            if pollAgain { pollAgain = false; poll() }
        }
    }

    private func apply(_ state: PlayerState) {
        switch state {
        case .unanswered:
            break
        case .idle:
            clear(to: .idle)
        case .denied(let player):
            clear(to: .denied(player.rawValue))
        case .playing(let playback):
            player = playback.track.id.hasPrefix("Spotify:") ? "com.spotify.client" : "com.apple.Music"
            let changed = track?.id != playback.track.id
            let drift = clock.report(position: playback.position, at: playback.measuredAt,
                                     playing: playback.isPlaying, reset: changed)
            if changed { load(playback.track) }
            if isPlaying != playback.isPlaying { isPlaying = playback.isPlaying }
            // Written on a change or a jump, and otherwise every ten seconds, to spare the disk.
            let key = "\(playback.track.id) \(playback.isPlaying)"
            if key != logged.key || abs(drift) > 0.1 || Date().timeIntervalSince(logged.at) >= 10 {
                logged = (key, Date())
                SyncLog.write(String(format: "%@ pos=%.2f drift=%+.3f roundTrip=%.3f offset=%+.1f %@",
                                     playback.track.id, playback.position, changed ? 0 : drift,
                                     playback.roundTrip, offset, playback.isPlaying ? "playing" : "paused"))
            }
        }
    }

    /// Starts, stops and reports on listening. Runs with every player reading.
    func listen() {
        keepScreenAwake(UserDefaults.standard.bool(forKey: "keepAwake") && isPlaying)
        let wanted = UserDefaults.standard.object(forKey: "listen") as? Bool ?? true
        listener.follow(wanted && isPlaying && !isDemo ? player : nil)
        let status = !wanted ? "Off" : !isPlaying || isDemo ? "Waiting for music"
            : listener.pulse(at: Date()) != nil ? "Hearing beats" : "No beat heard, using tempo"
        if hearing != status { hearing = status }
        guard wanted, isPlaying, !isDemo else { return }
        measureLine()
        if Date().timeIntervalSince(statsDate) >= 10 {
            statsDate = Date()
            let stats = listener.takeStats()
            SyncLog.write(String(format: "audio: beats=%d peak=%.3f", stats.beats, stats.peak))
        }
    }

    private func keepScreenAwake(_ on: Bool) {
        if on, awake == nil {
            awake = ProcessInfo.processInfo.beginActivity(options: .idleDisplaySleepDisabled,
                                                          reason: "Showing lyrics while music plays")
        } else if !on, let held = awake {
            ProcessInfo.processInfo.endActivity(held)
            awake = nil
        }
    }

    /// The lines in the player's own time, with the timing correction built in, ready for tapping.
    var lyricLines: [LyricLine] { isDemo ? lines : lines.map { $0.moved(by: -offset) } }

    /// Where the player is now, without the timing nudge.
    var songPosition: Double { position(at: Date()) - (isDemo ? 0 : offset) }

    private var followedPlayer: Player? {
        track.map { $0.id.hasPrefix(Player.spotify.rawValue) ? .spotify : .music }
    }

    func control(_ command: PlayerCommand) {
        guard let player = followedPlayer, !isDemo else { return }
        Task {
            await bridge.send(command, to: player)
            poll()
        }
    }

    func restartSong() {
        guard let player = followedPlayer, !isDemo else { return }
        Task {
            await bridge.rewind(player)
            poll()
        }
    }

    /// Keeps tapped timing for this song and shows it at once.
    func saveTiming(_ timed: [LyricLine]) {
        guard let track, !isDemo else { return }
        do {
            try TimingStore().save(timed, for: track)
        } catch {
            SyncLog.write("timing: could not save \(error.localizedDescription)")
            return
        }
        // The taps already include any correction.
        setOffset(0)
        source = .tapped
        checkedLine = -1
        show(timed)
    }

    /// Loads this song's lyrics again after the word timing setting changes.
    func reload() {
        if let track, !isDemo { load(track) }
    }

    func removeTiming() {
        guard let track else { return }
        TimingStore().remove(for: track)
        load(track)
    }

    /// Forgets the saved answer for this song and asks the sources again.
    func lookAgain() {
        guard let track, !isDemo else { return }
        LyricsStore().forget(track)
        load(track)
    }

    /// Measurement only: how far the nearest heard onset is from where a lyric line should start.
    private func measureLine() {
        guard case .ready(let timeline) = phase else { return }
        let now = position(at: Date())
        // Look back once the window around the line's start has fully passed.
        guard let bubble = timeline.visible(at: now - 0.7, limit: 1).first, bubble.id != checkedLine,
              now - bubble.line.start < 1.5 else { return }
        checkedLine = bubble.id
        let expected = Date().addingTimeInterval(bubble.line.start - now)
        if let delay = listener.voiceDelay(near: expected) {
            SyncLog.write(String(format: "%@ line=%d onsetDelay=%+.2f", track?.id ?? "", bubble.id, delay))
        }
    }

    private func clear(to newPhase: Phase) {
        lookups.forEach { $0.cancel() }
        lookups = []
        drawing?.cancel()
        drawingNames = []
        if track != nil { track = nil }
        if source != nil { source = nil }
        lines = []
        words = WordTrack(lines: [])
        artwork = nil
        SongStyle.albumAccent = nil
        if isPlaying { isPlaying = false }
        if phase != newPhase { phase = newPhase }
    }

    private func load(_ newTrack: Track) {
        clear(to: .loading)
        track = newTrack
        checkedLine = -1
        features = SongFeatures()
        offset = UserDefaults.standard.double(forKey: "offset.\(newTrack.id)")

        lookups = [
            Task { [bridge] in
                var found: Artwork?
                if let address = newTrack.artworkURL {
                    found = await Artwork.load(address)
                } else if newTrack.id.hasPrefix(Player.music.rawValue + ":"), let data = await bridge.musicCover() {
                    found = Artwork.make(data)
                }
                guard let found, !Task.isCancelled else { return }
                SongStyle.albumAccent = found.accent
                artwork = found
            },
            Task { [lyricsStore] in
                while !Task.isCancelled {
                    do {
                        let result = try await lyricsStore.lyrics(
                            for: newTrack, useTapped: UserDefaults.standard.bool(forKey: "wordTiming"),
                            early: { [weak self] lines, from in
                                // Cancelled once the song changes or the final answer is in.
                                guard let self, !Task.isCancelled else { return }
                                source = from
                                show(lines)
                                SyncLog.write("\(newTrack.id) lyrics=\(from.rawValue) lines=\(lines.count) early")
                            })
                        guard !Task.isCancelled else { return }
                        switch result {
                        case .synced(let lines, let from):
                            source = from
                            show(lines)
                            SyncLog.write("\(newTrack.id) lyrics=\(from.rawValue) lines=\(lines.count)")
                        case .untimed: phase = .message("This song's lyrics are not timed")
                        case .instrumental: phase = .message("Instrumental")
                        case .notFound: phase = .message("No lyrics found")
                        }
                        return
                    } catch {
                        guard !Task.isCancelled else { return }
                        phase = .message("Can't reach the lyrics service, retrying")
                        try? await Task.sleep(for: .seconds(10))
                    }
                }
            },
            Task { [bridge, lyricsStore, featureStore] in
                // Give the current song's own lookups a head start.
                try? await Task.sleep(for: .seconds(4))
                guard !Task.isCancelled, newTrack.id.hasPrefix(Player.music.rawValue + ":"),
                      let next = await bridge.upcoming(.music) else { return }
                // The answers land in the cache, ready when that song starts.
                _ = try? await lyricsStore.lyrics(for: next)
                _ = await featureStore.features(for: next)
                SyncLog.write("\(next.id) fetched early")
            },
            Task { [featureStore] in
                let found = await featureStore.features(for: newTrack)
                if !Task.isCancelled {
                    features = found
                    chooseTheme()
                }
            },
        ]
    }
}
