import SwiftUI
import LyricsCore

/// Draws the effects that are more than movement: breaking apart, flames, rain, light, spin and hearts.
struct EffectLook: ViewModifier {
    var effect: Effect?
    var elapsed: Double
    var punch: Double
    var unit: Double

    private var p: Double { effect.map { min(1, max(0, elapsed / $0.duration)) } ?? 0 }
    /// Calm songs get a gentler version.
    private var strength: Double { 0.35 + 0.65 * punch }

    func body(content: Content) -> some View {
        switch effect {
        case .shatter:
            shattered(content)
        case .spin:
            content.rotationEffect(.degrees(360 * (p * p * (3 - 2 * p))))
        case .glow:
            content
                .shadow(color: .white.opacity(0.9 * sin(p * .pi)), radius: unit * 0.9 * strength)
                .shadow(color: .yellow.opacity(0.7 * sin(p * .pi)), radius: unit * 1.8 * strength)
                .brightness(0.18 * sin(p * .pi))
        case .burn:
            content
                .brightness(0.1 * sin(p * .pi))
                .shadow(color: .orange.opacity(sin(p * .pi)), radius: unit * strength)
                .overlay(particles(.flame))
        case .rain:
            content.overlay(particles(.drop))
        case .love:
            content.overlay(particles(.heart))
        default:
            content
        }
    }

    // MARK: - Breaking

    /// Cracks, flies apart under gravity, then snaps back together.
    private func shattered<C: View>(_ content: C) -> some View {
        // 0 whole, 1 fully apart.
        let apart = p < 0.08 ? 0 : p < 0.55 ? 1 - pow(1 - (p - 0.08) / 0.47, 3)
            : p < 0.72 ? 1 : pow(1 - (p - 0.72) / 0.28, 3)
        let jolt = p < 0.08 ? sin(p * 400) * unit * 0.25 : 0
        return content
            .opacity(0)
            .overlay {
                ZStack {
                    ForEach(0..<Shard.count, id: \.self) { i in
                        let n = WordTrack.noise(i * 17 + 5)
                        let side = (Double(i % 4) + 0.5) / 4 - 0.5
                        let top = i < 4
                        content
                            .mask(Shard(index: i))
                            .rotationEffect(.degrees((n - 0.5) * 70 * apart * strength),
                                            anchor: UnitPoint(x: side + 0.5, y: top ? 0.25 : 0.75))
                            .offset(x: side * unit * 7 * apart * strength + jolt,
                                    y: ((top ? -1.6 : 1.2) + (n - 0.5) * 2) * unit * apart * strength
                                        + apart * apart * unit * 1.6 * strength)
                    }
                }
            }
    }

    // MARK: - Particles

    private enum Kind { case flame, drop, heart }

    private func particles(_ kind: Kind) -> some View {
        Canvas { context, size in
            let margin = unit * 4
            let box = CGRect(x: margin, y: margin, width: size.width - margin * 2, height: size.height - margin * 2)
            let count = Int(10 + 18 * punch)
            for i in 0..<count {
                let a = WordTrack.noise(i * 13 + 1), b = WordTrack.noise(i * 29 + 2)
                // Each particle starts a little later than the last.
                let life = (elapsed - a * 0.7) / 1.0
                guard life > 0, life < 1 else { continue }
                var layer = context
                layer.opacity = sin(life * .pi)
                let x = box.minX + box.width * b + sin(life * 7 + a * 6) * unit * 0.35
                switch kind {
                case .flame:
                    let y = box.minY + unit * 0.4 - life * unit * 3.2
                    let r = unit * (0.34 - 0.25 * life) * (0.6 + a)
                    layer.addFilter(.blur(radius: unit * 0.08))
                    layer.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r * 1.5, width: r * 2, height: r * 3)),
                               with: .color(life < 0.45 ? .yellow : .orange))
                case .drop:
                    let y = box.maxY - unit * 0.3 + life * life * unit * 3.6
                    layer.fill(Path(roundedRect: CGRect(x: x, y: y, width: unit * 0.1, height: unit * 0.55),
                                    cornerRadius: unit * 0.05), with: .color(Color(red: 0.6, green: 0.83, blue: 1)))
                case .heart:
                    let y = box.midY - life * unit * 3.4
                    var heart = context.resolve(Image(systemName: "heart.fill"))
                    heart.shading = .color(Color(red: 1, green: 0.25, blue: 0.45))
                    let s = unit * (0.45 + a * 0.6) * (0.5 + 0.5 * min(1, life * 4))
                    layer.draw(heart, in: CGRect(x: x - s / 2, y: y - s / 2, width: s, height: s * 0.9))
                }
            }
        }
        .padding(-unit * 4)
        .allowsHitTesting(false)
    }
}

/// One jagged piece of a bubble: four along the top, four along the bottom, meeting on a zigzag.
private struct Shard: Shape {
    static let count = 8
    var index: Int

    func path(in rect: CGRect) -> Path {
        // Shared corner points, so the pieces fit together exactly.
        func point(_ column: Int, _ row: Int) -> CGPoint {
            var x = Double(column) / 4, y = Double(row) / 2
            if column > 0, column < 4 { x += (WordTrack.noise(column * 11 + row * 3) - 0.5) * 0.16 }
            if row == 1 { y += (WordTrack.noise(column * 23 + 9) - 0.5) * 0.55 }
            // Outer edges reach past the bubble to include its tail.
            if column == 0 { x = -0.1 }
            if column == 4 { x = 1.1 }
            if row == 0 { y = -0.2 }
            if row == 2 { y = 1.2 }
            return CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        let column = index % 4, row = index / 4
        var path = Path()
        path.addLines([point(column, row), point(column + 1, row), point(column + 1, row + 1), point(column, row + 1)])
        path.closeSubpath()
        return path
    }
}
