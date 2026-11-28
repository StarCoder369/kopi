import SwiftUI
import LyricsCore

enum Page: String, CaseIterable {
    case styles = "Styles", size = "Size", font = "Font", screen = "Screen"
    case colors = "Colors", effects = "Effects", song = "This song"

    var title: String {
        switch self {
        case .styles: "Styles"
        case .size: "Lyric size"
        case .font: "Typeface"
        case .screen: "On your screen"
        case .colors: "Colors"
        case .effects: "Effects"
        case .song: "This song"
        }
    }

    var blurb: String {
        switch self {
        case .styles: ""
        case .size: "How large the words are drawn."
        case .font: "One typeface for every style."
        case .screen: "Where the lyrics sit and when they show."
        case .colors: "Bubbles, type, stars and light."
        case .effects: "How lively the words are."
        case .song: "Settings and status for what is playing."
        }
    }

    var colors: [Color] {
        func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }
        return switch self {
        case .styles, .size: [c(0.012, 0.035, 0.09), c(0.09, 0.28, 0.62), c(0.55, 0.76, 1)]
        case .font: [c(0.05, 0.035, 0.02), c(0.45, 0.27, 0.1), c(1, 0.82, 0.55)]
        case .screen: [c(0.008, 0.05, 0.065), c(0.05, 0.34, 0.45), c(0.55, 0.9, 0.95)]
        case .colors: [c(0.06, 0.012, 0.07), c(0.42, 0.1, 0.5), c(1, 0.55, 0.75)]
        case .effects: [c(0.07, 0.02, 0.012), c(0.58, 0.17, 0.08), c(1, 0.72, 0.38)]
        case .song: [c(0.008, 0.055, 0.04), c(0.05, 0.38, 0.24), c(0.65, 0.95, 0.6)]
        }
    }
}

/// A setting's own page: a large live preview beside its controls.
struct DetailPage: View {
    var page: Page
    @ObservedObject var model: AppModel
    let surfaces: Surfaces
    var maps: [String: MapScene]

    @Environment(\.controlActiveState) private var activity
    @State private var opened = Date()

    // Watched so the preview redraws as soon as anything changes.
    @AppStorage("theme") private var theme = ""
    @AppStorage("layout") private var layout = OverlaySide.playful.rawValue
    @AppStorage("textSize") private var textSize = BubbleSize.medium.rawValue
    @AppStorage("font") private var font = ""
    @AppStorage("matchSong") private var matchSong = true
    @AppStorage("accentHex") private var accentHex = ""
    @AppStorage("sentHex") private var sentHex = ""
    @AppStorage("receivedHex") private var receivedHex = ""
    @AppStorage("wordByWord") private var wordByWord = true
    @AppStorage("wordEffects") private var wordEffects = true
    @AppStorage("showMaps") private var showMaps = true
    @AppStorage("cameraMotion") private var cameraMotion = true

    var body: some View {
        ZStack {
            Backdrop(colors: page.colors, fadesOut: true)
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(page.title).font(.system(size: 38, weight: .bold, design: .serif))
                        .shadow(color: .black.opacity(0.5), radius: 10, y: 4)
                    Text(page.blurb).font(.system(size: 14)).foregroundStyle(.white.opacity(0.72))
                }
                HStack(alignment: .top, spacing: 22) {
                    preview
                    ScrollView {
                        controls
                            .padding(18)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .glass(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .padding(.bottom, 12)
                    }
                    .scrollIndicators(.never)
                    .frame(width: 400)
                }
            }
            .padding(.horizontal, 40).padding(.top, 76).padding(.bottom, 20)
        }
        .id(page)
    }

    private var preview: some View {
        let shown = Theme(rawValue: theme) ?? .messages
        let playful = layout == OverlaySide.playful.rawValue
        // The size is passed down explicitly so the theme knows how much room it has.
        return GeometryReader { space in
            TimelineView(.animation(minimumInterval: 1.0 / 20, paused: activity == .inactive)) { context in
                StylePreview(theme: shown,
                             // Resting on a busy moment while another app is in front.
                             time: activity == .inactive ? 14.8
                                 : context.date.timeIntervalSince(opened).truncatingRemainder(dividingBy: Demo.duration),
                             maps: maps, scale: textSize / BubbleSize.medium.rawValue * (playful ? 0.62 : 1),
                             playful: playful, lift: 0.3)
                    .id("\(font)\(matchSong)\(accentHex)\(sentHex)\(receivedHex)\(wordByWord)\(wordEffects)\(showMaps)\(cameraMotion)\(layout)")
                    .shadow(color: .black.opacity(0.45), radius: 20, y: 14)
                    .frame(width: space.size.width, height: space.size.height)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.35))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(LinearGradient(colors: [.white.opacity(0.25), .white.opacity(0.05)],
                                         startPoint: .top, endPoint: .bottom), lineWidth: 1))
        .shadow(color: .black.opacity(0.4), radius: 24, y: 14)
    }

    @ViewBuilder
    private var controls: some View {
        switch page {
        case .styles: EmptyView()
        case .size: SizePanel()
        case .font: FontPanel()
        case .screen: ScreenPanel(surfaces: surfaces)
        case .colors: ColorPanel()
        case .effects: EffectsPanel(model: model, surfaces: surfaces)
        case .song: SongPanel(model: model)
        }
    }
}

/// A small picture of where messages land with each layout.
struct LayoutPicture: View {
    var layout: OverlaySide

    var body: some View {
        Canvas { context, size in
            let boxes: [(Double, Double, Bool)] = switch layout {
            case .playful: [(0.72, 0.75, true), (0.27, 0.58, false), (0.68, 0.4, true), (0.3, 0.22, false)]
            case .spread: [(0.8, 0.8, true), (0.2, 0.62, false), (0.8, 0.44, true), (0.2, 0.26, false)]
            case .left: [(0.24, 0.8, true), (0.16, 0.62, false), (0.24, 0.44, true)]
            case .center: [(0.57, 0.72, true), (0.43, 0.54, false), (0.57, 0.36, true)]
            case .right: [(0.84, 0.8, true), (0.76, 0.62, false), (0.84, 0.44, true)]
            }
            for (x, y, sent) in boxes {
                let w = size.width * 0.24, h = size.height * 0.12
                let rect = CGRect(x: x * size.width - w / 2, y: y * size.height - h / 2, width: w, height: h)
                context.fill(Path(roundedRect: rect, cornerRadius: h / 2),
                             with: .color(sent ? Color(red: 0.1, green: 0.52, blue: 1) : Color(white: 0.55)))
            }
        }
        .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
    }
}
