import SwiftUI
import LyricsCore

/// What each style is, for the gallery.
struct StyleInfo: Identifiable {
    var theme: Theme?
    var id: String { theme?.rawValue ?? "" }
    var name: String
    var family: String
    var blurb: String
    var colors: [Color]

    static let all: [StyleInfo] = [
        StyleInfo(theme: .messages, name: "Messages", family: "Phone screens",
                  blurb: "The song as a conversation, with map cards for lines about places.",
                  colors: [Color(red: 0.012, green: 0.035, blue: 0.09), Color(red: 0.09, green: 0.28, blue: 0.62), Color(red: 0.55, green: 0.76, blue: 1.0)]),
        StyleInfo(theme: .constellation, name: "Constellation", family: "Drawn scenes",
                  blurb: "Every word becomes a star, joined as the line is sung.",
                  colors: [Color(red: 0.006, green: 0.01, blue: 0.04), Color(red: 0.13, green: 0.13, blue: 0.45), Color(red: 0.55, green: 0.5, blue: 0.95)]),
        StyleInfo(theme: .flight, name: "Fly-through", family: "In 3D",
                  blurb: "The camera flies through solid lettering while shapes tumble past.",
                  colors: [Color(red: 0.012, green: 0.01, blue: 0.045), Color(red: 0.17, green: 0.12, blue: 0.5), Color(red: 0.5, green: 0.85, blue: 1)]),
        StyleInfo(theme: .orbit, name: "Orbit", family: "In 3D",
                  blurb: "The word sits inside a turning globe while earlier words circle it.",
                  colors: [Color(red: 0.006, green: 0.028, blue: 0.04), Color(red: 0.04, green: 0.28, blue: 0.34), Color(red: 0.55, green: 0.95, blue: 0.9)]),
        StyleInfo(theme: .skyline, name: "Night drive", family: "In 3D",
                  blurb: "A night road with each word painted on the lane as you reach it.",
                  colors: [Color(red: 0.04, green: 0.012, blue: 0.025), Color(red: 0.42, green: 0.1, blue: 0.2), Color(red: 1.0, green: 0.68, blue: 0.35)]),
        StyleInfo(theme: .lens, name: "Lens stack", family: "Moving type",
                  blurb: "Three words bulging through a lens, with icons beside them.",
                  colors: [Color(red: 0.02, green: 0.008, blue: 0.012), Color(red: 0.28, green: 0.07, blue: 0.14), Color(red: 0.85, green: 0.45, blue: 0.55)]),
        StyleInfo(theme: .wall, name: "Word wall", family: "Moving type",
                  blurb: "Words land one by one on a wall that drifts in 3D.",
                  colors: [Color(red: 0.012, green: 0.03, blue: 0.06), Color(red: 0.07, green: 0.25, blue: 0.4), Color(red: 0.95, green: 0.65, blue: 0.4)]),
        StyleInfo(theme: .walk, name: "Map walk", family: "Phone screens",
                  blurb: "A walk across a map, with a stop for every line.",
                  colors: [Color(red: 0.02, green: 0.035, blue: 0.065), Color(red: 0.14, green: 0.24, blue: 0.35), Color(red: 0.9, green: 0.75, blue: 0.5)]),
        StyleInfo(theme: nil, name: "Automatic", family: "Picks for you",
                  blurb: "Chooses a style from each song's words, energy and pace.",
                  colors: [Color(red: 0.008, green: 0.055, blue: 0.05), Color(red: 0.05, green: 0.4, blue: 0.3), Color(red: 0.75, green: 0.92, blue: 0.5)]),
    ]
}

/// A style playing the practice song.
struct StylePreview: View {
    var theme: Theme
    var time: Double
    var maps: [String: MapScene]
    var scale = 1.0
    /// Show messages scattered, as the full-screen layout does.
    var playful = false
    /// Space under a column of messages, as a fraction of the height.
    var lift = 0.02
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let flag = { (key: String) in UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        let accent = Style.matchSong ? SongStyle.accent(Demo.track) : Style.custom("accentHex") ?? SongStyle.accent(Demo.track)
        switch theme {
        case .messages:
            ChatThreadView(track: Demo.track, features: Demo.features,
                           phase: .ready(ChatTimeline(lines: Demo.lines)), time: time, overlay: true,
                           wordByWord: flag("wordByWord"), maps: maps, showMaps: flag("showMaps") && !still,
                           textSize: 17 * scale, lift: lift, fades: false, edge: .center,
                           wordEffects: flag("wordEffects") && !still, cameraMotion: flag("cameraMotion") && !still,
                           punch: still ? 0 : 0.7, playful: playful)
                .environment(\.colorScheme, .dark)
        default:
            ThemeScene(theme: theme, words: WordTrack(lines: Demo.lines), timeline: ChatTimeline(lines: Demo.lines),
                       track: Demo.track, accent: accent, tempo: 100, time: time, punch: 0.75, maps: maps)
        }
    }
}

/// The main window. Styles are listed down the side; the rest of the window is a screen showing
/// the chosen one as it will look, with the song that is playing along the bottom. Look, Settings
/// and This song open beside that screen, so every change is seen as it is made.
struct GalleryView: View {
    @ObservedObject var model: AppModel
    let surfaces: Surfaces

    @AppStorage("theme") private var selected = ""
    @AppStorage("pinned") private var pinned = ""
    @AppStorage("hidden") private var hidden = false
    @AppStorage("layout") private var layout = OverlaySide.playful.rawValue
    @AppStorage("textSize") private var textSize = BubbleSize.medium.rawValue
    // Watched so the screen redraws when the look changes.
    @AppStorage("font") private var font = ""
    @AppStorage("matchSong") private var matchSong = true
    @AppStorage("accentHex") private var accentHex = ""
    @AppStorage("sentHex") private var sentHex = ""
    @AppStorage("receivedHex") private var receivedHex = ""
    @AppStorage("wordByWord") private var wordByWord = true
    @AppStorage("wordEffects") private var wordEffects = true
    @AppStorage("showMaps") private var showMaps = true
    @AppStorage("cameraMotion") private var cameraMotion = true

    @State private var page: Page
    @State private var maps: [String: MapScene] = [:]
    @State private var opened = Date()
    /// Stands in when pages are drawn without the running app, as in snapshots.
    @State private var previewKeys: HotKeys? = AppDelegate.current == nil ? HotKeys() : nil
    @Environment(\.accessibilityReduceMotion) private var still

    init(model: AppModel, surfaces: Surfaces, page: Page = .styles) {
        self.model = model
        self.surfaces = surfaces
        _page = State(initialValue: page)
    }

    private var info: StyleInfo { StyleInfo.all.first { $0.id == selected } ?? StyleInfo.all[0] }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    screen
                    if page != .styles {
                        Inspector(page: page, model: model, surfaces: surfaces, keys: previewKeys) { open(.styles) }
                            .transition(still ? .opacity : .move(edge: .trailing).combined(with: .opacity))
                    }
                }
                nowPlaying
            }
        }
        .background { room }
        .ignoresSafeArea()
        .frame(minWidth: 940, minHeight: 640)
        .preferredColorScheme(.dark)
        .onReceive(NotificationCenter.default.publisher(for: .showKopiPage)) { note in
            if let wanted = note.object as? Page { open(wanted) }
        }
        .task {
            for place in ChatTimeline(lines: Demo.lines).bubbles.compactMap(\.place) + [Places.opening].compactMap({ $0 })
            where maps[place.name] == nil {
                maps[place.name] = await MapScene.make(for: place)
            }
        }
    }

    private func open(_ wanted: Page) {
        withAnimation(still ? .easeOut(duration: 0.15) : .spring(response: 0.3, dampingFraction: 1)) { page = wanted }
    }

    /// The window takes a little of the chosen style's color, low and to one side.
    private var room: some View {
        ZStack {
            Color(red: 0.055, green: 0.057, blue: 0.065)
            RadialGradient(colors: [info.colors[1].opacity(0.55), .clear],
                           center: UnitPoint(x: 0.62, y: 1.05), startRadius: 0, endRadius: 760)
            Grain().opacity(0.1)
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Styles").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                .padding(.horizontal, 10).padding(.bottom, 6)
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(StyleInfo.all) { style in styleRow(style) }
                }
            }
            .scrollIndicators(.never)
            Divider().overlay(Color.white.opacity(0.08)).padding(.vertical, 8)
            pageRow(.look, "textformat.size")
            pageRow(.settings, "gearshape")
            pageRow(.song, "music.note")
        }
        .padding(.horizontal, 10).padding(.bottom, 12)
        // Clear of the window buttons.
        .padding(.top, 56)
        .frame(width: 212)
        .background(.ultraThinMaterial)
        .overlay(alignment: .trailing) { Rectangle().fill(Color.white.opacity(0.07)).frame(width: 1) }
        // Up and down move through the styles at once, with no animation.
        .background {
            Group {
                Button("Previous style") { step(-1) }.keyboardShortcut(.upArrow, modifiers: [])
                Button("Next style") { step(1) }.keyboardShortcut(.downArrow, modifiers: [])
            }
            .opacity(0).accessibilityHidden(true)
        }
    }

    private func styleRow(_ style: StyleInfo) -> some View {
        let on = selected == style.id
        return Button { choose(style) } label: {
            row(style.name, MenuPanel.symbol(style.theme), on: on) {
                if isPinned(style.id) {
                    Image(systemName: "pin.fill").font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
                }
            }
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
        .contextMenu {
            if style.theme != nil {
                Button(isPinned(style.id) ? "Unpin from menu bar" : "Pin in menu bar") { togglePin(style.id) }
            }
        }
    }

    private func pageRow(_ item: Page, _ symbol: String) -> some View {
        let on = page == item
        return Button { open(on ? .styles : item) } label: {
            row(item.rawValue, symbol, on: on) { EmptyView() }
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func row<Trailing: View>(_ name: String, _ symbol: String, on: Bool,
                                     @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 13)).frame(width: 20)
                .foregroundStyle(on ? Color.white : Color.white.opacity(0.65))
            Text(name).font(.system(size: 13, weight: on ? .semibold : .regular))
            Spacer(minLength: 0)
            trailing()
        }
        .padding(.horizontal, 10).frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.white.opacity(on ? 0.16 : 0)))
        .contentShape(Rectangle())
    }

    // MARK: - The screen

    private var screen: some View {
        VStack(spacing: 16) {
            GeometryReader { space in
                // Shaped like the display the lyrics will appear on.
                let ratio = NSScreen.main.map { $0.frame.width / max(1, $0.frame.height) } ?? 1.54
                let width = min(space.size.width, space.size.height * ratio)
                let size = CGSize(width: width, height: width / ratio)
                let frame = RoundedRectangle(cornerRadius: 16, style: .continuous)
                TimelineView(.animation(minimumInterval: 1.0 / 20, paused: model.windowUnseen)) { context in
                    let elapsed = context.date.timeIntervalSince(opened)
                    // Automatic shows each style in turn.
                    let theme = info.theme ?? Theme.allCases[Int(elapsed / 6) % Theme.allCases.count]
                    let playful = layout == OverlaySide.playful.rawValue
                    StylePreview(theme: theme, time: elapsed.truncatingRemainder(dividingBy: Demo.duration),
                                 maps: maps,
                                 scale: textSize / BubbleSize.medium.rawValue * (playful ? 0.62 : 1),
                                 playful: playful, lift: 0.28)
                        .id("\(font)\(matchSong)\(accentHex)\(sentHex)\(receivedHex)\(wordByWord)\(wordEffects)\(showMaps)\(cameraMotion)\(layout)")
                        .frame(width: size.width, height: size.height)
                }
                .background(Color.black)
                .clipShape(frame)
                .overlay(frame.strokeBorder(LinearGradient(colors: [.white.opacity(0.3), .white.opacity(0.06)],
                                                           startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .shadow(color: .black.opacity(0.55), radius: 30, y: 18)
                .frame(width: space.size.width, height: space.size.height)
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(info.name).font(.system(size: 20, weight: .bold))
                Text(info.blurb).font(.system(size: 13)).foregroundStyle(.white.opacity(0.7)).lineLimit(2)
                Spacer(minLength: 8)
                if info.theme != nil {
                    Button { togglePin(info.id) } label: {
                        Image(systemName: isPinned(info.id) ? "pin.fill" : "pin")
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Color.white.opacity(isPinned(info.id) ? 0.22 : 0.1)))
                    }
                    .buttonStyle(PressStyle())
                    .help("Keep this style first in the menu bar")
                    .accessibilityLabel(isPinned(info.id) ? "Unpin this style" : "Pin this style")
                }
            }
        }
        .padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 14)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Now playing

    private var nowPlaying: some View {
        HStack(spacing: 14) {
            Group {
                if let cover = model.artwork?.image {
                    Image(nsImage: cover).resizable()
                } else {
                    Color.white.opacity(0.08).overlay(Image(systemName: "music.note"))
                }
            }
            .frame(width: 40, height: 40)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(model.track?.title ?? "Nothing playing").font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text(model.track?.artist ?? "Play a song in Spotify or Music")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
            }
            .frame(maxWidth: 220, alignment: .leading)
            HStack(spacing: 2) {
                control("backward.fill", "Previous song", .previous)
                control(model.isPlaying ? "pause.fill" : "play.fill", model.isPlaying ? "Pause" : "Play", .playPause)
                control("forward.fill", "Next song", .next)
            }
            .disabled(model.track == nil || model.isDemo)
            .opacity(model.track == nil || model.isDemo ? 0.35 : 1)
            Spacer(minLength: 0)
            PlayerDots(model: model)
            activeButton
        }
        .padding(.horizontal, 18).frame(height: 64)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1) }
    }

    private func control(_ symbol: String, _ name: String, _ command: PlayerCommand) -> some View {
        Button { model.control(command) } label: {
            Image(systemName: symbol).font(.system(size: 14)).frame(width: 32, height: 30).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(name)
        .help(name)
    }

    /// Turns the lyrics on and off.
    private var activeButton: some View {
        Button { hidden.toggle(); surfaces.refresh() } label: {
            HStack(spacing: 6) {
                Image(systemName: "power").font(.system(size: 12, weight: .bold))
                    .foregroundStyle(hidden ? Color.white.opacity(0.6) : Color.green)
                Text(hidden ? "Lyrics off" : "Lyrics on").font(.system(size: 13, weight: .semibold))
            }
            .frame(width: 112, height: 32)
            .background(Capsule().fill(hidden ? Color.white.opacity(0.1) : Color.green.opacity(0.18)))
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .help(hidden ? "Click to show the lyrics" : "Click to hide the lyrics")
    }

    // MARK: - Choosing

    private func choose(_ style: StyleInfo) {
        selected = style.id
        opened = Date()
        model.chooseTheme()
    }

    private func step(_ by: Int) {
        let index = StyleInfo.all.firstIndex { $0.id == selected } ?? 0
        choose(StyleInfo.all[(index + by + StyleInfo.all.count) % StyleInfo.all.count])
    }

    private func isPinned(_ id: String) -> Bool { pinned.split(separator: "|").contains(Substring(id)) }

    private func togglePin(_ id: String) {
        var list = pinned.split(separator: "|").map(String.init)
        if let i = list.firstIndex(of: id) { list.remove(at: i) } else { list.append(id) }
        pinned = list.joined(separator: "|")
    }
}
