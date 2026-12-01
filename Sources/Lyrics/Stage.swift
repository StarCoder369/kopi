import SwiftUI
import LyricsCore

enum SongStyle {
    /// A steady vivid colour per song.
    /// Set from the playing song's album cover. Used on the main thread only.
    nonisolated(unsafe) static var albumAccent: Color?

    static func accent(_ track: Track?) -> Color {
        if !Style.matchSong, let own = Style.custom("accentHex") { return own }
        if let albumAccent, track?.id != Demo.track.id { return albumAccent }
        let seed = (track.map { $0.artist + $0.title } ?? "").unicodeScalars
            .reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFFFF }
        return Color(hue: Double(seed % 360) / 360, saturation: 0.7, brightness: 1)
    }
}

/// Draws whichever theme is showing and redraws it as the song moves.
struct LiveStage: View {
    @ObservedObject var model: AppModel
    var overlay: Bool
    /// Drawn above the lock screen: no dark backdrop, and desktop reasons to hide do not apply.
    var onLockScreen = false
    /// Set when drawn inside the lyrics window, which sizes the text and is never hidden.
    var windowTextSize: Double?
    /// Set by the lock screen while its lyrics are out of the way.
    var resting = false
    @AppStorage("wordByWord") private var wordByWord = true
    @AppStorage("showMaps") private var showMaps = true
    @AppStorage("textSize") private var textSize = BubbleSize.medium.rawValue
    @AppStorage("layout") private var side = OverlaySide.playful.rawValue
    @AppStorage("wordEffects") private var wordEffects = true
    @AppStorage("cameraMotion") private var cameraMotion = true
    @AppStorage("hideWhenQuiet") private var hideWhenQuiet = true
    @AppStorage("darkStage") private var darkStage = true
    @Environment(\.accessibilityReduceMotion) private var still
    @AppStorage("coverWallpaper") private var coverWallpaper = false
    // Watched so the pace changes at once.
    @AppStorage("savePower") private var savePower = false
    // Watched so a change in the look redraws even while paused.
    @AppStorage("font") private var font = ""
    @AppStorage("matchSong") private var matchSong = true
    @AppStorage("accentHex") private var accentHex = ""
    @AppStorage("sentHex") private var sentHex = ""
    @AppStorage("receivedHex") private var receivedHex = ""

    /// Nothing to show on screen: no frames are drawn.
    private var unseen: Bool {
        if model.isAsleep { return true }
        // The lyrics window can be seen whenever the displays are awake.
        guard overlay, windowTextSize == nil else { return false }
        return onLockScreen ? resting : model.isTapping || model.coversLyrics || model.isLocked
    }

    var body: some View {
        let stage = TimelineView(.animation(minimumInterval: 1 / Pace.lyrics, paused: !model.isPlaying || unseen)) { context in
            theme(at: model.position(at: context.date), heard: model.listener.pulse(at: context.date))
                .id("\(font)\(matchSong)\(accentHex)\(sentHex)\(receivedHex)")
        }
        if overlay {
            // Nothing sits on the desktop while no music plays.
            // Also out of the way while the user is tapping, or using the Kopi window on this display.
            let quiet = windowTextSize != nil ? false : onLockScreen ? !model.isPlaying
                : model.isTapping || model.coversLyrics || (hideWhenQuiet && !model.isPlaying)
            stage
                .opacity(quiet ? 0 : 1)
                // Lingers on the way out when the music pauses; clears fast for the kopi window.
                .animation(.easeOut(duration: quiet && !model.coversLyrics && !model.isTapping ? 0.9 : 0.35),
                           value: quiet)
        } else if model.theme == .messages {
            stage
                .aspectRatio(9 / 17, contentMode: .fit)
                .padding(.top, 34)
                .padding([.horizontal, .bottom], 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .underPageBackgroundColor))
                .ignoresSafeArea()
        } else {
            stage.background(Color.black).ignoresSafeArea()
        }
    }

    @ViewBuilder
    private func theme(at time: Double, heard: Double?) -> some View {
        if case .ready(let timeline) = model.phase, model.theme != .messages {
            ThemeScene(theme: model.theme, words: model.words, timeline: timeline,
                       accent: SongStyle.accent(model.track), tempo: model.features.tempo, time: time,
                       heard: heard, punch: model.punch,
                       // A dark backdrop on the lock screen would hide the password field.
                       // The cover wallpaper is already dimmed, and a dark layer would hide it.
                       darken: overlay && darkStage && !onLockScreen && windowTextSize == nil
                           && !(coverWallpaper && model.artwork != nil),
                       onDesktop: overlay && windowTextSize == nil)
        } else if model.theme != .messages {
            // Other styles say what they are waiting for in a small plain label, not a message.
            StatusPill(phase: model.phase)
        } else {
            ChatThreadView(track: model.track, features: model.features, phase: model.phase,
                           time: time, overlay: overlay,
                           wordByWord: wordByWord, maps: model.maps, showMaps: showMaps && !still,
                           textSize: windowTextSize ?? textSize,
                           // A centered thread sits higher, toward the middle of the screen.
                           lift: windowTextSize != nil ? 0.14 : side == OverlaySide.center.rawValue ? 0.22 : 0.08,
                           spread: windowTextSize == nil && side == OverlaySide.spread.rawValue,
                           edge: windowTextSize != nil ? .center : side == OverlaySide.left.rawValue ? .leading
                               : side == OverlaySide.center.rawValue ? .center : .trailing,
                           heard: heard, wordEffects: wordEffects && !still, cameraMotion: cameraMotion && !still,
                           punch: still ? 0 : model.punch,
                           heardTempo: model.listener.tempo(),
                           playful: windowTextSize == nil && overlay && side == OverlaySide.playful.rawValue,
                           cover: model.artwork?.image)
        }
    }
}

/// What a style is waiting for, low in the middle of the screen.
struct StatusPill: View {
    var phase: AppModel.Phase

    private var text: String? {
        switch phase {
        case .loading: "Looking for lyrics"
        case .message(let text): text
        case .denied(let player): "Allow kopi to read \(player): System Settings > Privacy & Security > Automation"
        case .idle, .ready: nil
        }
    }

    var body: some View {
        VStack {
            Spacer()
            if let text {
                HStack(spacing: 8) {
                    if phase == .loading { Image(systemName: "waveform") }
                    Text(text).multilineTextAlignment(.center)
                }
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 16).padding(.vertical, 9)
                .background(Capsule().fill(Color.black.opacity(0.55)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                .padding(.bottom, 120)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct LiveEdgeLight: View {
    @ObservedObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20,
                                paused: !model.isPlaying || model.coversLyrics || model.isTapping
                                    || model.isLocked || model.isAsleep)) { context in
            let time = model.position(at: context.date)
            let line = model.words.index(at: time).map { model.words.stars[$0].word.start }
            // With less motion the light holds one steady glow.
            EdgeLight(accent: SongStyle.accent(model.track), tempo: still ? nil : model.features.tempo,
                      lineStart: still ? nil : line, time: still ? 0 : time,
                      heard: still ? nil : model.listener.pulse(at: context.date), punch: still ? 0 : model.punch)
                .opacity(quietFade(at: time))
        }
        // Nothing glows while music is paused or absent.
        .opacity(model.isPlaying && !model.coversLyrics && !model.isTapping ? 1 : 0)
        .animation(.easeInOut(duration: 0.6), value: model.isPlaying)
        .ignoresSafeArea()
    }

    /// With Messages, the light leaves with the bubbles through a long blank pause.
    private func quietFade(at time: Double) -> Double {
        if model.theme == .messages, case .ready(let timeline) = model.phase { return timeline.presence(at: time) }
        return 1
    }
}
