import SwiftUI
import AppKit

/// Kopi's own controls: white means on, everything else is a quiet fill.

/// A switch whose track turns white and whose thumb slides across.
struct KopiSwitch: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var still

    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(still ? nil : .spring(response: 0.25, dampingFraction: 0.9)) { configuration.isOn.toggle() }
        } label: {
            HStack(spacing: 12) {
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                    .multilineTextAlignment(.leading)
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule().fill(Color.white.opacity(configuration.isOn ? 0.94 : 0.14))
                    Circle().fill(configuration.isOn ? Color.black : Color.white.opacity(0.85))
                        .frame(width: 16, height: 16).padding(3)
                        .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                }
                .frame(width: 38, height: 22)
            }
            .frame(minHeight: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

/// A filled pill button.
struct KopiButton: ButtonStyle {
    var strong = false

    func makeBody(configuration: Configuration) -> some View {
        Pill(configuration: configuration, strong: strong)
    }

    private struct Pill: View {
        let configuration: Configuration
        let strong: Bool
        @State private var over = false
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(strong ? Color.black : Color.white)
                .padding(.horizontal, 14).frame(minHeight: 28)
                .background(Capsule().fill(Color.white.opacity(strong ? 0.94 : over ? 0.2 : 0.12)))
                .opacity(enabled ? 1 : 0.4)
                .scaleEffect(configuration.isPressed ? 0.96 : 1)
                .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
                .onHover { over = $0 }
        }
    }
}

/// A row of choices with a white thumb that slides to the chosen one.
struct KopiSegments<Value: Hashable>: View {
    var options: [(name: String, value: Value)]
    @Binding var choice: Value
    @Namespace private var thumb
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let on = choice == option.value
                Button {
                    withAnimation(still ? nil : .spring(response: 0.3, dampingFraction: 1)) { choice = option.value }
                } label: {
                    Text(option.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                        .foregroundStyle(on ? Color.black : Color.white.opacity(0.8))
                        .frame(maxWidth: .infinity).frame(height: 28)
                        .background {
                            if on {
                                Capsule().fill(Color.white.opacity(0.94))
                                    .matchedGeometryEffect(id: "thumb", in: thumb)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(PressStyle())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(Color.black.opacity(0.35)))
    }
}

/// A pill that opens its own short list of choices.
struct KopiMenu: View {
    var title: String
    var options: [(name: String, value: String)]
    @Binding var choice: String
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            HStack(spacing: 7) {
                Text(options.first { $0.value == choice }?.name ?? choice).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).opacity(0.7)
            }
        }
        .buttonStyle(KopiButton())
        .accessibilityLabel(title)
        .popover(isPresented: $open, arrowEdge: .bottom) {
            VStack(spacing: 2) {
                ForEach(options, id: \.value) { option in
                    Button {
                        choice = option.value
                        open = false
                    } label: {
                        HStack(spacing: 16) {
                            Text(option.name)
                            Spacer(minLength: 0)
                            if choice == option.value { Image(systemName: "checkmark") }
                        }
                        .font(.system(size: 13, weight: .medium))
                        .padding(.horizontal, 10).frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.white.opacity(choice == option.value ? 0.14 : 0)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
                }
            }
            .padding(6)
            .frame(minWidth: 220)
        }
    }
}

/// A thick track filled up to the value; drag or click anywhere on it.
struct KopiSlider: View {
    var title: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step = 1.0

    var body: some View {
        GeometryReader { space in
            let width = space.size.width
            let at = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                Capsule().fill(Color.white.opacity(0.94)).frame(width: 24 + (width - 24) * at)
                Circle().fill(Color.black).frame(width: 14, height: 14).offset(x: 5 + (width - 24) * at)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let fraction = min(1, max(0, (drag.location.x - 12) / (width - 24)))
                let raw = range.lowerBound + fraction * (range.upperBound - range.lowerBound)
                value = (raw / step).rounded() * step
            })
        }
        .frame(height: 24)
        .accessibilityRepresentation { Slider(value: $value, in: range, step: step) { Text(title) } }
    }
}

/// Ready-made colors as dots, with the system's picker at the end for any other.
struct KopiSwatches: View {
    var title: String
    @Binding var hex: String

    private static let ready = ["7AA2FF", "1482FF", "30C48D", "FFB340", "FF5C7A", "B57BFF", "F2F2F4", "262629"]

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
            // Wraps onto a second row rather than widening the panel.
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 30, maximum: 30), spacing: 6)], alignment: .leading,
                      spacing: 6) {
                ForEach(Self.ready, id: \.self) { color in
                    let on = hex.uppercased() == color
                    Button { hex = color } label: {
                        Circle().fill(Color(hex: color) ?? .gray).frame(width: 22, height: 22)
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
                            .padding(3)
                            .overlay(Circle().strokeBorder(Color.white.opacity(on ? 0.95 : 0), lineWidth: 2))
                            .contentShape(Circle())
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel("\(title) color \(color)")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
                ColorPicker(title, selection: Binding(get: { Color(hex: hex) ?? .white }, set: { hex = $0.hex }),
                            supportsOpacity: false)
                    .labelsHidden()
                    .help("Any other color")
            }
        }
    }
}

/// The round album cover beside a song's name.
struct CoverThumb: View {
    var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable()
            } else {
                Color.white.opacity(0.09).overlay(Image(systemName: "music.note").font(.system(size: 12)))
            }
        }
        .frame(width: 34, height: 34)
        .clipShape(Circle())
    }
}

/// Previous, play or pause, and next.
struct PlayerControls: View {
    @ObservedObject var model: AppModel
    var spacing: CGFloat = 0
    /// Whether the space bar plays and pauses.
    var spaceBar = false

    var body: some View {
        HStack(spacing: spacing) {
            control("backward.fill", "Previous song", .previous)
            control(model.isPlaying ? "pause.fill" : "play.fill", model.isPlaying ? "Pause" : "Play", .playPause)
                .keyboardShortcut(spaceBar ? KeyboardShortcut(.space, modifiers: []) : nil)
            control("forward.fill", "Next song", .next)
        }
        .disabled(model.track == nil || model.isDemo)
        .opacity(model.track == nil || model.isDemo ? 0.35 : 1)
    }

    private func control(_ symbol: String, _ name: String, _ command: PlayerCommand) -> some View {
        Button { model.control(command) } label: {
            Image(systemName: symbol).font(.system(size: 13)).frame(width: 30, height: 30).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(name)
        .help(name)
    }
}
