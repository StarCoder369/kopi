import SwiftUI
import LyricsCore

enum Page: String, CaseIterable {
    case styles = "Styles", look = "Look", settings = "Settings", song = "This song"

    var title: String {
        switch self {
        case .styles: "Styles"
        case .look: "Look"
        case .settings: "Settings"
        case .song: "This song"
        }
    }

    var blurb: String {
        switch self {
        case .styles: ""
        case .look: "Size, layout, effects, colors and typeface."
        case .settings: "Screens, lock screen, beats and keyboard shortcuts."
        case .song: "Settings and status for what is playing."
        }
    }

    var colors: [Color] {
        func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }
        return switch self {
        case .styles: [c(0.012, 0.035, 0.09), c(0.09, 0.28, 0.62), c(0.55, 0.76, 1)]
        case .look: [c(0.06, 0.012, 0.07), c(0.42, 0.1, 0.5), c(1, 0.55, 0.75)]
        case .settings: [c(0.008, 0.05, 0.065), c(0.05, 0.34, 0.45), c(0.55, 0.9, 0.95)]
        case .song: [c(0.008, 0.055, 0.04), c(0.05, 0.38, 0.24), c(0.65, 0.95, 0.6)]
        }
    }
}

extension Notification.Name {
    /// Asks the open window to show a page; the object is the `Page`.
    static let showKopiPage = Notification.Name("kopi.showPage")
}

/// The panel beside the screen holding one page of controls.
struct Inspector: View {
    var page: Page
    @ObservedObject var model: AppModel
    let surfaces: Surfaces
    var keys: HotKeys?
    var close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(page.title).font(.system(size: 17, weight: .bold))
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
                        .frame(width: 28, height: 28).background(Circle().fill(Color.white.opacity(0.1)))
                }
                .buttonStyle(PressStyle())
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Close \(page.title)")
            }
            .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 10)
            ScrollView {
                // Held to the panel's width, so nothing can push the others off its edge.
                controls.frame(width: 312).padding(.horizontal, 14).padding(.bottom, 16)
            }
            .scrollIndicators(.never)
        }
        .frame(width: 340)
        // Dark behind the glass, so the controls read over any style.
        .background(Color.black.opacity(0.45))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .glass(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .id(page)
    }

    @ViewBuilder
    private var controls: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch page {
            case .styles: EmptyView()
            case .look:
                section("Size") { SizePanel() }
                section("Layout and light") { LayoutPanel(surfaces: surfaces) }
                section("Effects") { EffectsPanel() }
                section("Colors") { ColorPanel() }
                section("Typeface") { FontPanel() }
            case .settings:
                section("On your screen") { ScreenPanel(surfaces: surfaces) }
                section("Beats") { BeatsPanel(model: model) }
                if let updater = AppDelegate.current?.updater { section("Updates") { UpdatePanel(updater: updater) } }
                if let keys = AppDelegate.current?.hotKeys ?? keys {
                    section("Keyboard shortcuts") { ShortcutsPanel(keys: keys) }
                }
            case .song:
                section("") { SongPanel(model: model) }
            }
        }
    }

    private func section<Content: View>(_ name: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if !name.isEmpty { Text(name).font(.system(size: 13, weight: .bold)) }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        // A quiet fill, not glass: these sit on the panel rather than float above it.
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.055)))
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
