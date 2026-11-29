import SwiftUI
import LyricsCore

/// The first-run tour: five short steps over the window, each with the real thing playing behind it.
struct Welcome: View {
    @ObservedObject var model: AppModel
    var maps: [String: MapScene]
    var done: () -> Void

    @State private var step: Int
    @State private var opened = Date()
    @Environment(\.accessibilityReduceMotion) private var still

    init(model: AppModel, maps: [String: MapScene], start: Int = 0, done: @escaping () -> Void) {
        self.model = model
        self.maps = maps
        self.done = done
        _step = State(initialValue: start)
    }

    private struct Step {
        var theme: Theme
        var title: String
        var text: String
    }

    private static let steps = [
        Step(theme: .flight, title: "Welcome to kopi",
             text: "Lyrics that move across your Mac's screen, in time with your music."),
        Step(theme: .messages, title: "Play a song",
             text: "Start something in Spotify or Apple Music. When macOS asks, allow kopi to read the player. Allowing it to hear the player lets the motion follow the beat."),
        Step(theme: .constellation, title: "Switch windows to see it",
             text: "Your lyrics live on the desktop. While this window is in front they step aside, so you can change things. Click another app or press ⌘Tab and they appear."),
        Step(theme: .wall, title: "Control it from the menu bar",
             text: "The kopi icon at the top of your screen turns lyrics on and off, changes style and plays or pauses, without opening this window."),
        Step(theme: .lens, title: "Make it yours",
             text: "Pick a style from the dock. Look changes size, colors and type. Settings covers the lock screen, shortcuts and updates."),
    ]

    var body: some View {
        // Held to the window's size, whatever the style behind would like.
        GeometryReader { space in
            page.frame(width: space.size.width, height: space.size.height).clipped()
        }
        .foregroundStyle(.white)
    }

    private var page: some View {
        let current = Self.steps[step]
        return ZStack {
            Color.black
            // The step's style, performing the practice song.
            TimelineView(.animation(minimumInterval: 1.0 / 24, paused: model.windowUnseen)) { context in
                StylePreview(theme: current.theme,
                             time: 1 + context.date.timeIntervalSince(opened)
                                 .truncatingRemainder(dividingBy: Demo.duration - 1),
                             maps: maps, scale: 0.9, lift: 0.1)
            }
            .id(step)
            .transition(.opacity)
            // In the upper half, above the words that explain it.
            .padding(.bottom, 250)
            .accessibilityHidden(true)
            LinearGradient(stops: [.init(color: .clear, location: 0.4),
                                   .init(color: .black.opacity(0.75), location: 0.62),
                                   .init(color: .black, location: 0.8)], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 18) {
                Spacer(minLength: 0)
                if step == 2 { SwitchPicture() }
                VStack(spacing: 10) {
                    Text(current.title).font(.system(size: 40, weight: .bold)).multilineTextAlignment(.center)
                    Text(current.text).font(.system(size: 15)).foregroundStyle(.white.opacity(0.78))
                        .multilineTextAlignment(.center).lineSpacing(3)
                        .frame(maxWidth: 520).fixedSize(horizontal: false, vertical: true)
                }
                .id(step)
                .transition(still ? .opacity : .opacity.combined(with: .offset(y: 12)))
                if step == 1 {
                    HStack(spacing: 10) {
                        PlayerDots(model: model)
                        Text(playerState).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
                    }
                }
                HStack(spacing: 7) {
                    ForEach(Self.steps.indices, id: \.self) { index in
                        Capsule().fill(Color.white.opacity(index == step ? 1 : 0.3))
                            .frame(width: index == step ? 22 : 7, height: 7)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Step \(step + 1) of \(Self.steps.count)")
                HStack(spacing: 10) {
                    if step > 0 { Button("Back") { go(step - 1) }.buttonStyle(KopiButton()) }
                    Button(step == Self.steps.count - 1 ? "Start using kopi" : "Continue") {
                        if step == Self.steps.count - 1 { done() } else { go(step + 1) }
                    }
                    .buttonStyle(KopiButton(strong: true))
                    .keyboardShortcut(.defaultAction)
                }
                Button("Skip the tour", action: done)
                    .buttonStyle(PressStyle())
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                    .keyboardShortcut(.cancelAction)
                    .opacity(step == Self.steps.count - 1 ? 0 : 1)
            }
            .padding(.horizontal, 40).padding(.bottom, 28)
        }
    }

    private var playerState: String {
        switch model.phase {
        case .denied(let player): "\(player) needs permission: click its icon"
        case .ready where !model.isDemo: "Playing: lyrics found"
        default: model.track == nil ? "Waiting for a song" : "Song found"
        }
    }

    private func go(_ next: Int) {
        withAnimation(still ? .easeOut(duration: 0.15) : .spring(response: 0.4, dampingFraction: 1)) { step = next }
    }
}

/// Two windows trading places: this one slides away and the lyrics show on the desktop behind it.
private struct SwitchPicture: View {
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { context in
            // Rests on each side, easing across between them.
            let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 4) / 4
            let raw = still ? 1 : min(1, max(0, t < 0.5 ? (t - 0.3) / 0.15 : 1 - (t - 0.82) / 0.15))
            let away = raw * raw * (3 - 2 * raw)
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(red: 0.1, green: 0.14, blue: 0.28))
                VStack(alignment: .trailing, spacing: 6) {
                    bubble("your lyrics", .blue)
                    bubble("appear here", .blue)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 16)
                .opacity(away)
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(white: 0.2))
                    .overlay(alignment: .topLeading) {
                        HStack(spacing: 4) {
                            ForEach([Color.red, .yellow, .green], id: \.self) { Circle().fill($0).frame(width: 6, height: 6) }
                        }
                        .padding(8)
                    }
                    .overlay(Text("this window").font(.system(size: 11, weight: .semibold)))
                    .shadow(color: .black.opacity(0.5), radius: 10, y: 6)
                    .frame(width: 190, height: 82)
                    .offset(x: -away * 100, y: away * 26)
                    .scaleEffect(1 - 0.4 * away)
                    .opacity(1 - 0.55 * away)
            }
            .frame(width: 330, height: 120)
        }
        .accessibilityHidden(true)
    }

    private func bubble(_ text: String, _ color: Color) -> some View {
        Text(text).font(.system(size: 12, weight: .semibold)).padding(.horizontal, 11).padding(.vertical, 5)
            .background(Capsule().fill(color))
    }
}
