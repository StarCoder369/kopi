import SwiftUI

/// A lit scene rather than a flat gradient: a dark base, soft light sources at different
/// distances, film grain and a vignette.
struct Backdrop: View {
    /// Deep base, middle light, bright key light.
    var colors: [Color]
    /// Seconds, for a slow drift of the lights. Zero holds still.
    var time = 0.0
    var fadesOut = false

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(colors[0]))

            func light(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ color: Color,
                       _ opacity: Double, angle: Double = 0, blur: Double) {
                var layer = context
                layer.addFilter(.blur(radius: blur * w))
                layer.opacity = opacity
                layer.blendMode = .plusLighter
                layer.translateBy(x: x * w, y: y * h)
                layer.rotate(by: .degrees(angle))
                layer.fill(Path(ellipseIn: CGRect(x: -rx * w, y: -ry * h, width: rx * 2 * w, height: ry * 2 * h)),
                           with: .color(color))
            }
            let sway = sin(time * 0.23), drift = cos(time * 0.17)
            // Far: a wide, faint wash.
            light(0.18 + 0.03 * sway, 0.05, 0.42, 0.34, colors[1], 0.45, blur: 0.09)
            // Middle: a slanted beam crossing the scene.
            light(0.72 + 0.02 * drift, 0.36 + 0.02 * sway, 0.52, 0.14, colors[1], 0.85, angle: -14, blur: 0.06)
            // Near: the key light, small and bright.
            light(0.88 - 0.03 * sway, 0.30 + 0.03 * drift, 0.22, 0.10, colors[2], 0.9, angle: -18, blur: 0.045)
            light(0.96, 0.26, 0.08, 0.04, .white, 0.35, angle: -18, blur: 0.025)
            // Shadow falling across the lower left gives the light something to sit behind.
            var shade = context
            shade.addFilter(.blur(radius: 0.08 * w))
            shade.fill(Path(ellipseIn: CGRect(x: -0.3 * w, y: 0.55 * h, width: 1.2 * w, height: 0.7 * h)),
                       with: .color(.black.opacity(0.75)))
            // Vignette.
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
                Gradient(colors: [.clear, .black.opacity(0.55)]), center: CGPoint(x: w / 2, y: h * 0.4),
                startRadius: min(w, h) * 0.35, endRadius: max(w, h) * 0.75))
        }
        .overlay(Grain().opacity(0.22))
        .overlay {
            if fadesOut {
                LinearGradient(stops: [.init(color: .clear, location: 0.55), .init(color: .black, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .drawingGroup()
    }
}

/// Fine noise that keeps smooth color from looking flat or banded.
struct Grain: View {
    private static let image: CGImage? = {
        let side = 256
        var state: UInt64 = 0x2545F4914F6CDD1D
        let pixels = (0..<side * side).map { _ -> UInt8 in
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return UInt8(truncatingIfNeeded: 64 + (state % 128))
        }
        guard let data = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: side,
                       space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [], provider: data, decode: nil,
                       shouldInterpolate: false, intent: .defaultIntent)
    }()

    var body: some View {
        if let image = Self.image {
            Image(decorative: image, scale: 2).resizable(resizingMode: .tile)
                .blendMode(.overlay).allowsHitTesting(false)
        }
    }
}

extension View {
    /// Frosted glass with a lit top edge and a soft shadow underneath.
    func glass<S: InsettableShape>(_ shape: S) -> some View {
        background(.ultraThinMaterial, in: shape)
            .overlay(shape.strokeBorder(LinearGradient(
                colors: [.white.opacity(0.34), .white.opacity(0.06), .white.opacity(0.14)],
                startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
    }
}

/// Answers a press at once by dipping.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 1), value: configuration.isPressed)
    }
}

/// Lifts slightly under the pointer and presses in when clicked.
struct LiftStyle: ButtonStyle {
    var amount = 1.03

    private struct Lift: View {
        let configuration: Configuration
        let amount: Double
        @State private var over = false
        @Environment(\.accessibilityReduceMotion) private var still

        var body: some View {
            configuration.label
                .scaleEffect(still ? 1 : configuration.isPressed ? 0.97 : over ? amount : 1)
                .brightness(over ? 0.05 : 0)
                .shadow(color: .black.opacity(over ? 0.5 : 0.25), radius: over ? 18 : 8, y: over ? 12 : 4)
                .animation(.spring(response: 0.32, dampingFraction: 0.72), value: over)
                .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
                .onHover { over = $0 }
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        Lift(configuration: configuration, amount: amount)
    }
}
