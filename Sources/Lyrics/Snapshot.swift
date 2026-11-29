import SwiftUI
import LyricsCore

@MainActor
enum Snapshot {
    /// Renders the demo at moments that show typing and each moving effect.
    static func write(to folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let timeline = ChatTimeline(lines: Demo.lines)
        var maps: [String: MapScene] = [:]
        for place in timeline.bubbles.compactMap(\.place) {
            maps[place.name] = await MapScene.make(for: place)
            print("map \(place.name): \(maps[place.name] == nil ? "failed" : "drawn")")
        }
        var shots: [(String, Double)] = [("typing", 3.2)]
        for bubble in timeline.bubbles {
            for word in bubble.line.words {
                if let effect = word.effect { shots.append((effect.rawValue, word.start + 0.4)) }
            }
        }
        for (name, time) in shots {
            for scheme in [ColorScheme.dark, .light] {
                let view = ChatThreadView(track: Demo.track, features: Demo.features,
                                          phase: .ready(timeline), time: time, maps: maps)
                    .frame(width: 360, height: 680)
                    .environment(\.colorScheme, scheme)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 1
                guard let image = renderer.cgImage,
                      let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                else { continue }
                let suffix = scheme == .dark ? "dark" : "light"
                try? png.write(to: folder.appendingPathComponent("\(name)-\(suffix).png"))
            }
        }
        // Frames along the first journey, to see the camera move.
        if let bubble = timeline.bubbles.first(where: { $0.place != nil }),
           let scene = maps[bubble.place!.name] {
            let journey = timeline.journey(for: bubble)
            let strip = HStack(spacing: 8) {
                ForEach([0.08, 0.35, 0.65, 0.97], id: \.self) { part in
                    MovingMap(scene: scene, journey: journey,
                              time: journey.start + journey.duration * part, punch: 1)
                        .rotation3DEffect(.degrees(16), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
                        .scaleEffect(1.13)
                        .frame(width: 360, height: 223)
                        .clipped()
                }
            }
            let renderer = ImageRenderer(content: strip)
            if let image = renderer.cgImage,
               let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                try? png.write(to: folder.appendingPathComponent("journey.png"))
            }
        }
        // A word landing and a held word, a few frames apart.
        let strip = HStack(spacing: 8) {
            ForEach([4.62, 4.72, 4.9, 5.3, 5.9], id: \.self) { moment in
                ChatThreadView(track: Demo.track, features: Demo.features, phase: .ready(timeline),
                               time: moment, overlay: true, maps: maps, textSize: 20)
                    .frame(width: 440, height: 620)
                    .background(Color(red: 0.35, green: 0.45, blue: 0.55))
                    .environment(\.colorScheme, .dark)
            }
        }
        if let image = ImageRenderer(content: strip).cgImage,
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent("pop.png"))
        }
        // The spread layout on a wide screen, and the gallery pieces.
        let wide = ChatThreadView(track: Demo.track, features: Demo.features, phase: .ready(timeline),
                                  time: 14.8, overlay: true, maps: maps, textSize: 24, lift: 0.08, spread: true)
            .frame(width: 1470, height: 880)
            .background(Color(red: 0.35, green: 0.45, blue: 0.55))
            .environment(\.colorScheme, .dark)
        if let image = ImageRenderer(content: wide).cgImage,
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent("spread.png"))
        }
        let playfulShots = VStack(spacing: 8) {
            ForEach([0.5, 14.8], id: \.self) { moment in
                ChatThreadView(track: Demo.track, features: Demo.features, phase: .ready(timeline),
                               time: moment, overlay: true, maps: maps, textSize: 24, punch: 0.8, playful: true,
                               cover: NSImage(systemSymbolName: "music.note", accessibilityDescription: nil))
                    .frame(width: 1470, height: 880)
                    .background(Color(red: 0.35, green: 0.45, blue: 0.55))
                    .environment(\.colorScheme, .dark)
            }
        }
        if let image = ImageRenderer(content: playfulShots).cgImage,
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent("playful.png"))
        }
        let model = AppModel()
        model.setDemo(true)
        await shoot(TapView(model: model) {}, size: NSSize(width: 760, height: 520),
                    to: folder.appendingPathComponent("tap.png"))
        let samples = ["glass will break", "the fire burns", "it starts to rain", "shine so bright", "sending my love"]
        let effects = VStack(spacing: 4) {
            ForEach(samples, id: \.self) { sample in
                let lines = LRCParser.parse("[00:01.00]\(sample)", trackDuration: 8)
                let start = lines[0].words.first { $0.effect != nil }!.start
                HStack(spacing: 4) {
                    ForEach([0.05, 0.45, 0.85, 1.35], id: \.self) { after in
                        ChatThreadView(track: Demo.track, features: SongFeatures(), phase: .ready(ChatTimeline(lines: lines)),
                                       time: start + after, overlay: true, textSize: 20, lift: 0.2, edge: .center,
                                       cameraMotion: false, punch: 0.9)
                            .frame(width: 430, height: 230)
                            .background(Color(red: 0.2, green: 0.26, blue: 0.33))
                            .environment(\.colorScheme, .dark)
                    }
                }
            }
        }
        if let image = ImageRenderer(content: effects).cgImage,
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent("effects.png"))
        }
        var walkMaps = maps
        if let opening = Places.opening { walkMaps[opening.name] = await MapScene.make(for: opening) }
        let wait = LRCParser.parse("[00:01.00]wait one more hour\n[00:04.00]we fly into the night\n[00:08.00]stay with me forever",
                                   trackDuration: 14)
        let pink = Color(red: 0.86, green: 0.38, blue: 0.5)
        let newThemes: [Theme] = [.lens, .wall, .walk]
        let sheet = VStack(spacing: 6) {
            ForEach(newThemes, id: \.self) { theme in
                HStack(spacing: 6) {
                    ForEach([2.45, 5.6, 9.5], id: \.self) { moment in
                        ThemeScene(theme: theme, words: WordTrack(lines: wait), timeline: ChatTimeline(lines: wait),
                                   track: Demo.track, accent: pink, tempo: 100, time: moment, punch: 0.8, maps: walkMaps,
                                   darken: true)
                            .frame(width: 520, height: 310)
                            .background(Color(red: 0.2, green: 0.26, blue: 0.33))
                            .environment(\.colorScheme, .dark)
                    }
                }
            }
        }
        if let image = ImageRenderer(content: sheet).cgImage,
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent("newthemes.png"))
        }
        if let opening = Places.opening {
            // One try is enough here; the stand-in map is drawn if it fails.
            Task { await WalkMaps.shared.load(opening) }
            try? await Task.sleep(for: .seconds(8))
        }
        print("walk maps ready: \(WalkMaps.shared.maps.keys.sorted())")
        let rebuilt = VStack(spacing: 6) {
            ForEach([Theme.river], id: \.self) { theme in
                HStack(spacing: 6) {
                    ForEach([1.5, 4.6, 7.3], id: \.self) { moment in
                        ThemeScene(theme: theme, words: WordTrack(lines: Demo.lines), timeline: ChatTimeline(lines: Demo.lines),
                                   track: Demo.track, accent: Color(red: 0.35, green: 0.6, blue: 1), tempo: 100,
                                   time: moment, punch: 0.75, maps: [:], darken: true)
                            .frame(width: 735, height: 478).background(Color.black).clipped()
                            .environment(\.colorScheme, .dark)
                    }
                }
            }
        }
        if let image = ImageRenderer(content: rebuilt).cgImage,
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent("rebuilt.png"))
        }
        let calm = HStack(spacing: 6) {
            ForEach([Theme.flight, .walk], id: \.self) { theme in
                ThemeScene(theme: theme, words: WordTrack(lines: Demo.lines), timeline: ChatTimeline(lines: Demo.lines),
                           track: Demo.track, accent: Color(red: 0.35, green: 0.6, blue: 1), tempo: 100,
                           time: 4.6, punch: 0.75, maps: [:], darken: true, forceStill: true)
                    .frame(width: 520, height: 320).background(Color.black)
            }
        }
        if let image = ImageRenderer(content: calm).cgImage,
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent("still.png"))
        }
        let flights = VStack(spacing: 6) {
            ForEach([[1.4, 2.18, 2.3, 2.5], [3.0, 5.2, 5.32, 6.2]], id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(row, id: \.self) { moment in
                        ThemeScene(theme: .flight, words: WordTrack(lines: wait), timeline: ChatTimeline(lines: wait),
                                   track: Demo.track, accent: Color(red: 0.45, green: 0.55, blue: 1), tempo: 100,
                                   time: moment, punch: 0.85, maps: [:], darken: true)
                            .frame(width: 520, height: 320)
                            .background(Color.black)
                            .environment(\.colorScheme, .dark)
                    }
                }
            }
        }
        if let image = ImageRenderer(content: flights).cgImage,
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent("flight.png"))
        }
        let depth = VStack(spacing: 6) {
            ForEach([Theme.orbit], id: \.self) { theme in
                HStack(spacing: 6) {
                    ForEach([2.2, 5.45, 6.6, 9.6], id: \.self) { moment in
                        ThemeScene(theme: theme, words: WordTrack(lines: wait), timeline: ChatTimeline(lines: wait),
                                   track: Demo.track, accent: Color(red: 0.95, green: 0.45, blue: 0.75), tempo: 100,
                                   time: moment, punch: 0.85, maps: [:], darken: true)
                            .frame(width: 520, height: 320)
                            .background(Color.black)
                            .environment(\.colorScheme, .dark)
                    }
                }
            }
        }
        if let image = ImageRenderer(content: depth).cgImage,
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent("depth.png"))
        }
        // A quick line, so the river can be checked when words come fast.
        let quick = LRCParser.parse("[00:01.00]we run and run and never stop to count the steps we take\n[00:04.00]stay a while",
                                    trackDuration: 10)
        let river = VStack(spacing: 6) {
            ForEach([[1.3, 2.0, 2.6], [3.4, 4.15, 5.6]], id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(row, id: \.self) { moment in
                        ThemeScene(theme: .river, words: WordTrack(lines: quick), timeline: ChatTimeline(lines: quick),
                                   track: Demo.track, accent: .blue, tempo: 100, time: moment, punch: 0.8, maps: [:])
                            .frame(width: 735, height: 478).background(Color.black).clipped()
                    }
                }
            }
        }
        if let image = ImageRenderer(content: river).cgImage,
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent("river.png"))
        }
        let motion = VStack(spacing: 6) {
            ForEach([Theme.cut, .rings], id: \.self) { theme in
                ForEach([[1.5, 2.3, 3.4], [4.25, 5.9, 9.6]], id: \.self) { row in
                    HStack(spacing: 6) {
                        ForEach(row, id: \.self) { moment in
                            ThemeScene(theme: theme, words: WordTrack(lines: wait), timeline: ChatTimeline(lines: wait),
                                       track: Demo.track, accent: Color(red: 0.95, green: 0.35, blue: 0.3), tempo: 100,
                                       time: moment, punch: 0.8, maps: [:])
                                .frame(width: 640, height: 400)
                                .background(Color.black).clipped()
                                .environment(\.colorScheme, .dark)
                        }
                    }
                }
                HStack(spacing: 6) {
                    ForEach([3.4, 5.9], id: \.self) { moment in
                        ThemeScene(theme: theme, words: WordTrack(lines: wait), timeline: ChatTimeline(lines: wait),
                                   track: Demo.track, accent: Color(red: 0.3, green: 0.65, blue: 1), tempo: 100,
                                   time: moment, punch: 0.8, maps: [:], darken: true, onDesktop: true)
                            .frame(width: 963, height: 600)
                            .background(Color(red: 0.35, green: 0.45, blue: 0.55)).clipped()
                    }
                }
            }
        }
        if let image = ImageRenderer(content: motion).cgImage,
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent("motion.png"))
        }
        let menuModel = AppModel()
        menuModel.setDemo(true)
        await shoot(MenuPanel(model: menuModel, delegate: AppDelegate()), size: NSSize(width: 320, height: 440),
                    to: folder.appendingPathComponent("menu.png"))
        // The lock screen over a stand-in clock and password field; choose the style with `-theme`.
        await shoot(ZStack {
                        Color(red: 0.3, green: 0.4, blue: 0.5)
                        VStack {
                            Text("9:41").font(.system(size: 110, weight: .semibold)).padding(.top, 80)
                            Spacer()
                            Circle().fill(.white).frame(width: 56, height: 56)
                            Capsule().fill(.white.opacity(0.8)).frame(width: 200, height: 32).padding(.bottom, 60)
                        }
                        LockStage(model: menuModel, forceCover: true)
                    },
                    size: NSSize(width: 1470, height: 956), to: folder.appendingPathComponent("lock.png"))
        for theme in ["Cut sheet", "Ring around"] {
            UserDefaults.standard.setVolatileDomain(
                UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
                    .merging(["theme": theme]) { $1 }, forName: UserDefaults.argumentDomain)
            let model = AppModel()
            model.setDemo(true)
            await shoot(LockStage(model: model, forceCover: true), size: NSSize(width: 1470, height: 956),
                        to: folder.appendingPathComponent("lock-\(theme).png"))
        }
        await shoot(WindowStage(model: menuModel, showsControls: true), size: NSSize(width: 460, height: 680),
                    to: folder.appendingPathComponent("window.png"))
        for step in [0, 2] {
            await shoot(Welcome(model: menuModel, maps: maps, start: step) {}.preferredColorScheme(.dark),
                        size: NSSize(width: 1080, height: 720), to: folder.appendingPathComponent("welcome-\(step).png"))
        }
        await gallery(to: folder.appendingPathComponent("gallery.png"))
        for page in [Page.look, .settings, .song] {
            await gallery(to: folder.appendingPathComponent("page-\(page.rawValue).png"), page: page)
        }
        // The overlay, over a stand-in desktop.
        let overlay = ChatThreadView(track: Demo.track, features: Demo.features, phase: .ready(timeline),
                                     time: 14.8, overlay: true, maps: maps, lift: 0.22)
            .frame(width: 760, height: 900)
            .background(Color(red: 0.35, green: 0.45, blue: 0.55))
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: overlay)
        if let image = renderer.cgImage,
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent("overlay.png"))
        }
        print("snapshots written to \(folder.path)")
    }

    /// The real window drawn off screen. Frosted materials look flatter here than on screen.
    private static func gallery(to url: URL, page: Page = .styles) async {
        let model = AppModel()
        let view = GalleryView(model: model, surfaces: Surfaces(model: model), page: page)
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(x: -5000, y: -5000, width: 1080, height: 820),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        // Without this, closing releases the window a second time and crashes.
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        // Long enough for maps to load and a few practice lines to arrive.
        try? await Task.sleep(for: .seconds(page == .styles ? 5 : 9))
        host.layoutSubtreeIfNeeded()
        if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
        }
        window.close()
    }

    private static func shoot(_ view: some View, size: NSSize, to url: URL) async {
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -5000, y: -5000), size: size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        try? await Task.sleep(for: .seconds(2))
        host.layoutSubtreeIfNeeded()
        if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
        }
        window.close()
    }
}
