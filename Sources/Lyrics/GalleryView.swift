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
        StyleInfo(theme: .kinetic, name: "Kinetic stack", family: "Moving type",
                  blurb: "One huge word at a time, flying past on the beat.",
                  colors: [Color(red: 0.07, green: 0.012, blue: 0.05), Color(red: 0.52, green: 0.1, blue: 0.34), Color(red: 1.0, green: 0.62, blue: 0.42)]),
        StyleInfo(theme: .constellation, name: "Constellation", family: "Drawn scenes",
                  blurb: "Every word becomes a star, joined as the line is sung.",
                  colors: [Color(red: 0.006, green: 0.01, blue: 0.04), Color(red: 0.13, green: 0.13, blue: 0.45), Color(red: 0.55, green: 0.5, blue: 0.95)]),
        StyleInfo(theme: .flight, name: "Fly-through", family: "In 3D",
                  blurb: "The camera flies through solid lettering while shapes tumble past.",
                  colors: [Color(red: 0.012, green: 0.01, blue: 0.045), Color(red: 0.17, green: 0.12, blue: 0.5), Color(red: 0.5, green: 0.85, blue: 1)]),
        StyleInfo(theme: .tunnel, name: "Tunnel", family: "In 3D",
                  blurb: "Race down a tunnel of turning frames as each word arrives.",
                  colors: [Color(red: 0.02, green: 0.006, blue: 0.04), Color(red: 0.3, green: 0.08, blue: 0.45), Color(red: 1.0, green: 0.55, blue: 0.85)]),
        StyleInfo(theme: .orbit, name: "Orbit", family: "In 3D",
                  blurb: "The word sits inside a turning globe while earlier words circle it.",
                  colors: [Color(red: 0.006, green: 0.028, blue: 0.04), Color(red: 0.04, green: 0.28, blue: 0.34), Color(red: 0.55, green: 0.95, blue: 0.9)]),
        StyleInfo(theme: .skyline, name: "Night drive", family: "In 3D",
                  blurb: "Words stand as signs along a road of towers that jump to the beat.",
                  colors: [Color(red: 0.04, green: 0.012, blue: 0.025), Color(red: 0.42, green: 0.1, blue: 0.2), Color(red: 1.0, green: 0.68, blue: 0.35)]),
        StyleInfo(theme: .lens, name: "Lens stack", family: "Moving type",
                  blurb: "Three words bulging through a lens, with icons beside them.",
                  colors: [Color(red: 0.02, green: 0.008, blue: 0.012), Color(red: 0.28, green: 0.07, blue: 0.14), Color(red: 0.85, green: 0.45, blue: 0.55)]),
        StyleInfo(theme: .wall, name: "Word wall", family: "Moving type",
                  blurb: "Words land one by one on a wall that drifts in 3D.",
                  colors: [Color(red: 0.012, green: 0.03, blue: 0.06), Color(red: 0.07, green: 0.25, blue: 0.4), Color(red: 0.95, green: 0.65, blue: 0.4)]),
        StyleInfo(theme: .terminal, name: "Terminal", family: "Drawn scenes",
                  blurb: "The lyric typed out as code, under a blinking cursor.",
                  colors: [Color(red: 0.02, green: 0.025, blue: 0.035), Color(red: 0.1, green: 0.12, blue: 0.18), Color(red: 0.65, green: 0.25, blue: 0.25)]),
        StyleInfo(theme: .tree, name: "Growing vine", family: "Drawn scenes",
                  blurb: "A vine grows across the screen and each word opens a bud.",
                  colors: [Color(red: 0.006, green: 0.04, blue: 0.025), Color(red: 0.05, green: 0.27, blue: 0.17), Color(red: 0.55, green: 0.88, blue: 0.55)]),
        StyleInfo(theme: .web, name: "Silk web", family: "Drawn scenes",
                  blurb: "Each line spun into a web, a strand for every word.",
                  colors: [Color(red: 0.05, green: 0.02, blue: 0.008), Color(red: 0.35, green: 0.14, blue: 0.04), Color(red: 0.95, green: 0.65, blue: 0.35)]),
        StyleInfo(theme: .notices, name: "Notifications", family: "Phone screens",
                  blurb: "Lines arrive as stacked notifications under a clock.",
                  colors: [Color(red: 0.04, green: 0.02, blue: 0.09), Color(red: 0.28, green: 0.16, blue: 0.48), Color(red: 0.95, green: 0.65, blue: 0.5)]),
        StyleInfo(theme: .payments, name: "Pay day", family: "Phone screens",
                  blurb: "Every line is a payment, one note for every word.",
                  colors: [Color(red: 0.008, green: 0.05, blue: 0.025), Color(red: 0.05, green: 0.28, blue: 0.15), Color(red: 0.75, green: 0.92, blue: 0.45)]),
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

    var body: some View {
        let flag = { (key: String) in UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        let accent = Style.matchSong ? SongStyle.accent(Demo.track) : Style.custom("accentHex") ?? SongStyle.accent(Demo.track)
        switch theme {
        case .messages:
            ChatThreadView(track: Demo.track, features: Demo.features,
                           phase: .ready(ChatTimeline(lines: Demo.lines)), time: time, overlay: true,
                           wordByWord: flag("wordByWord"), maps: maps, showMaps: flag("showMaps"),
                           textSize: 17 * scale, lift: lift, fades: false, edge: .center,
                           wordEffects: flag("wordEffects"), cameraMotion: flag("cameraMotion"), punch: 0.7, playful: playful)
                .environment(\.colorScheme, .dark)
        default:
            ThemeScene(theme: theme, words: WordTrack(lines: Demo.lines), timeline: ChatTimeline(lines: Demo.lines),
                       track: Demo.track, accent: accent, tempo: 100, time: time, punch: 0.75, maps: maps)
        }
    }
}

/// The main window: browse and preview styles, and reach every setting.
struct GalleryView: View {
    @ObservedObject var model: AppModel
    let surfaces: Surfaces

    @AppStorage("theme") private var selected = ""
    @AppStorage("pinned") private var pinned = ""
    @AppStorage("hidden") private var hidden = false
    // Watched so previews redraw when the look changes.
    @AppStorage("font") private var font = ""
    @AppStorage("matchSong") private var matchSong = true
    @AppStorage("accentHex") private var accentHex = ""
    @AppStorage("sentHex") private var sentHex = ""
    @AppStorage("receivedHex") private var receivedHex = ""

    @State private var index = 0
    @Environment(\.controlActiveState) private var activity
    @State private var page: Page
    @State private var maps: [String: MapScene] = [:]
    @State private var opened = Date()

    init(model: AppModel, surfaces: Surfaces, page: Page = .styles) {
        self.model = model
        self.surfaces = surfaces
        _page = State(initialValue: page)
    }

    private var info: StyleInfo { StyleInfo.all[index] }

    var body: some View {
        ZStack {
            if page == .styles {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        hero
                        grid
                    }
                }
                .transition(.opacity)
            } else {
                DetailPage(page: page, model: model, surfaces: surfaces, maps: maps)
                    .transition(.opacity.combined(with: .offset(y: 14)))
            }
        }
        .background(Color.black)
        .overlay(alignment: .top) { bar }
        .ignoresSafeArea()
        .frame(minWidth: 940, minHeight: 640)
        .preferredColorScheme(.dark)
        .onAppear { index = StyleInfo.all.firstIndex { $0.id == selected } ?? 0 }
        .task {
            for place in ChatTimeline(lines: Demo.lines).bubbles.compactMap(\.place) + [Places.opening].compactMap({ $0 })
            where maps[place.name] == nil {
                maps[place.name] = await MapScene.make(for: place)
            }
        }
    }

    // MARK: - Top bar

    private var bar: some View {
        HStack {
            Toggle("Lyrics", isOn: Binding(get: { !hidden }, set: { hidden = !$0; surfaces.refresh() }))
                .toggleStyle(.switch)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .glass(Capsule())
            Spacer()
            HStack(spacing: 2) {
                ForEach(Page.allCases, id: \.self) { item in
                    Button(item.rawValue) { withAnimation(.easeInOut(duration: 0.3)) { page = item } }
                        .buttonStyle(.plain)
                        .font(.system(size: 13, weight: .medium))
                        .fixedSize()
                        .padding(.horizontal, 11).padding(.vertical, 8)
                        .background(Capsule().fill(Color.white.opacity(page == item ? 0.2 : 0)))
                        .contentShape(Capsule())
                        // Escape returns to the styles.
                        .keyboardShortcut(item == .styles ? .cancelAction : nil)
                }
            }
            .padding(4)
            .glass(Capsule())
            Spacer()
            PlayerDots(model: model)
        }
        .padding(.leading, 86).padding(.trailing, 16).padding(.top, 12)
    }

    // MARK: - Featured style

    private var hero: some View {
        ZStack(alignment: .bottomLeading) {
            // Held still: redrawing the blurred lights continuously costs far more than it shows.
            Backdrop(colors: info.colors, fadesOut: true)
            .id(info.id)
            .transition(.opacity)
            // The preview rests while another app is in front.
            TimelineView(.animation(minimumInterval: 1 / 20, paused: activity == .inactive)) { context in
                let time = context.date.timeIntervalSince(opened).truncatingRemainder(dividingBy: Demo.duration)
                // Automatic shows each style in turn.
                let theme = info.theme ?? Theme.allCases[Int(context.date.timeIntervalSince(opened) / 6) % Theme.allCases.count]
                StylePreview(theme: theme, time: time, maps: maps)
                    .id("\(font)\(matchSong)\(accentHex)\(sentHex)\(receivedHex)")
                    // The performance floats above the scene.
                    .shadow(color: .black.opacity(0.45), radius: 24, y: 18)
            }
            .frame(height: 330)
            .clipped()
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, 70).padding(.horizontal, 90)

            VStack(alignment: .leading, spacing: 6) {
                Text(info.family).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                Text(info.name).font(.system(size: 46, weight: .bold, design: .serif))
                    .shadow(color: .black.opacity(0.5), radius: 10, y: 4)
                Text(info.blurb).font(.system(size: 14)).foregroundStyle(.white.opacity(0.72))
                HStack(spacing: 10) {
                    Button(selected == info.id ? "Selected" : "Select") {
                        selected = info.id
                        model.chooseTheme()
                    }
                    .buttonStyle(PillStyle(done: selected == info.id))
                    if info.theme != nil {
                        Button { togglePin(info.id) } label: {
                            Image(systemName: isPinned(info.id) ? "pin.fill" : "pin")
                                .frame(width: 36, height: 36)
                                .background(Circle().fill(Color.white))
                                .foregroundStyle(.black)
                        }
                        .buttonStyle(LiftStyle(amount: 1.08))
                        .help("Keep this style in the menu bar menu")
                    }
                }
                .padding(.top, 8)
                HStack(spacing: 10) {
                    ForEach(StyleInfo.all.indices, id: \.self) { i in
                        Circle().fill(Color.white.opacity(i == index ? 1 : 0.35))
                            .frame(width: 7, height: 7)
                            .onTapGesture { show(i) }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 14)
            }
            .padding(.horizontal, 48).padding(.bottom, 18)
        }
        .frame(height: 580)
        .overlay(alignment: .leading) { arrow("chevron.compact.left", -1) }
        .overlay(alignment: .trailing) { arrow("chevron.compact.right", 1) }
    }

    private func arrow(_ symbol: String, _ step: Int) -> some View {
        Button { show((index + step + StyleInfo.all.count) % StyleInfo.all.count) } label: {
            Image(systemName: symbol).font(.system(size: 48, weight: .light)).padding(20).contentShape(Rectangle())
        }
        .buttonStyle(LiftStyle(amount: 1.15))
        .keyboardShortcut(step < 0 ? .leftArrow : .rightArrow, modifiers: [])
    }

    private func show(_ i: Int) {
        withAnimation(.easeInOut(duration: 0.45)) { index = i }
        opened = Date()
    }

    // MARK: - All styles

    private var grid: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("All styles").font(.system(size: 22, weight: .bold))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 18)], spacing: 18) {
                ForEach(Array(StyleInfo.all.enumerated()), id: \.element.id) { i, style in
                    Button { show(i) } label: { tile(style) }.buttonStyle(LiftStyle())
                }
            }
        }
        .padding(.horizontal, 48).padding(.vertical, 24)
    }

    private func tile(_ style: StyleInfo) -> some View {
        ZStack(alignment: .bottomLeading) {
            Backdrop(colors: style.colors)
            if let theme = style.theme {
                // A still moment of the practice song.
                StylePreview(theme: theme, time: 6.2, maps: maps, scale: 0.5)
                    .padding(.bottom, 30)
                    .clipped()
                    .allowsHitTesting(false)
            } else {
                Image(systemName: "wand.and.stars").font(.system(size: 40))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            // A scrim keeps the name readable over the picture.
            LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
            Text(style.name).font(.system(size: 13, weight: .semibold)).padding(12)
        }
        .frame(height: 150)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(LinearGradient(
                colors: selected == style.id ? [.white, .white.opacity(0.75)] : [.white.opacity(0.28), .white.opacity(0.04)],
                startPoint: .top, endPoint: .bottom), lineWidth: selected == style.id ? 2.5 : 1))
        .overlay(alignment: .topLeading) {
            if isPinned(style.id) { Image(systemName: "pin.fill").padding(10) }
        }
    }

    private func isPinned(_ id: String) -> Bool { pinned.split(separator: "|").contains(Substring(id)) }

    private func togglePin(_ id: String) {
        var list = pinned.split(separator: "|").map(String.init)
        if let i = list.firstIndex(of: id) { list.remove(at: i) } else { list.append(id) }
        pinned = list.joined(separator: "|")
    }
}

/// The main button: a solid white pill.
struct PillStyle: ButtonStyle {
    var done: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.black)
            .padding(.horizontal, 26).padding(.vertical, 10)
            .background(Capsule().fill(Color.white.opacity(done ? 0.72 : 1)))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .shadow(color: .black.opacity(0.4), radius: 12, y: 6)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
