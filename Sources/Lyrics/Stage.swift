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
    @AppStorage("wordByWord") private var wordByWord = true
    @AppStorage("showMaps") private var showMaps = true
    @AppStorage("textSize") private var textSize = BubbleSize.medium.rawValue
    @AppStorage("layout") private var side = OverlaySide.playful.rawValue
    @AppStorage("wordEffects") private var wordEffects = true
    @AppStorage("cameraMotion") private var cameraMotion = true
    @AppStorage("hideWhenQuiet") private var hideWhenQuiet = true
    @AppStorage("darkStage") private var darkStage = true
    // Watched so a change in the look redraws even while paused.
    @AppStorage("font") private var font = ""
    @AppStorage("matchSong") private var matchSong = true
    @AppStorage("accentHex") private var accentHex = ""
    @AppStorage("sentHex") private var sentHex = ""
    @AppStorage("receivedHex") private var receivedHex = ""

    var body: some View {
        let stage = TimelineView(.animation(minimumInterval: 1 / 30, paused: !model.isPlaying)) { context in
            theme(at: model.position(at: context.date), heard: model.listener.pulse(at: context.date))
                .id("\(font)\(matchSong)\(accentHex)\(sentHex)\(receivedHex)")
        }
        if overlay {
            // Nothing sits on the desktop while no music plays.
            // Also out of the way while the user is tapping or using the Kopi window.
            let quiet = model.isTapping || model.isBrowsing || (hideWhenQuiet && !model.isPlaying)
            stage
                .opacity(quiet ? 0 : 1)
                .animation(.easeInOut(duration: 0.4), value: quiet)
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
            ThemeScene(theme: model.theme, words: model.words, timeline: timeline, track: model.track,
                       accent: SongStyle.accent(model.track), tempo: model.features.tempo, time: time,
                       heard: heard, punch: model.punch, maps: model.maps, darken: overlay && darkStage)
        } else {
            // Messages, and the status notices for every theme.
            ChatThreadView(track: model.track, features: model.features, phase: model.phase,
                           time: time, overlay: overlay,
                           wordByWord: wordByWord, maps: model.maps, showMaps: showMaps,
                           textSize: textSize,
                           // A centered thread sits higher, toward the middle of the screen.
                           lift: side == OverlaySide.center.rawValue ? 0.22 : 0.08,
                           spread: side == OverlaySide.spread.rawValue,
                           edge: side == OverlaySide.left.rawValue ? .leading
                               : side == OverlaySide.center.rawValue ? .center : .trailing,
                           heard: heard, wordEffects: wordEffects, cameraMotion: cameraMotion, punch: model.punch,
                           heardTempo: model.listener.tempo(),
                           playful: overlay && side == OverlaySide.playful.rawValue,
                           cover: model.artwork?.image)
        }
    }
}

struct LiveEdgeLight: View {
    @ObservedObject var model: AppModel

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: !model.isPlaying)) { context in
            let time = model.position(at: context.date)
            let line = model.words.index(at: time).map { model.words.stars[$0].word.start }
            EdgeLight(accent: SongStyle.accent(model.track), tempo: model.features.tempo,
                      lineStart: line, time: time,
                      heard: model.listener.pulse(at: context.date), punch: model.punch)
        }
        // Nothing glows while music is paused or absent.
        .opacity(model.isPlaying && !model.isBrowsing && !model.isTapping ? 1 : 0)
        .animation(.easeInOut(duration: 0.6), value: model.isPlaying)
        .ignoresSafeArea()
    }
}
