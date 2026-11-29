import SwiftUI
import LyricsCore

/// Shared drawing for the 3D styles. Everything goes into one Canvas, which is much cheaper
/// than stacking a view for every layer of every word.
extension GraphicsContext {
    /// A word with solid sides, centred at `at`, `size` points tall. It is always laid out at one
    /// size and scaled, so letter shapes are reused instead of rebuilt as the word grows.
    func solidWord(_ text: String, size: Double, face: Color, side: Color, at point: CGPoint,
                   depth: CGSize, layers: Int = 4, angle: Double = 0, squash: Double = 1, opacity: Double = 1) {
        guard opacity > 0.02 else { return }
        var layer = self
        layer.opacity = opacity
        layer.translateBy(x: point.x, y: point.y)
        layer.rotate(by: .radians(angle))
        // Narrowing the width reads as a turn about the upright axis.
        let base = 96.0, scale = max(0.01, size / base)
        layer.scaleBy(x: squash * scale, y: scale)
        let depth = CGSize(width: depth.width / scale, height: depth.height / scale)
        let font = Style.font.font(base, .heavy)
        let walls = layer.resolve(Text(text).font(font).foregroundColor(side))
        var shade = layer
        shade.opacity = opacity * 0.55
        for step in stride(from: layers, through: 1, by: -1) {
            shade.draw(walls, at: CGPoint(x: depth.width * Double(step) * 1.6, y: depth.height * Double(step) * 1.6))
        }
        layer.draw(layer.resolve(Text(text).font(font).foregroundColor(face)), at: .zero)
    }
}

/// The word being sung sits inside a turning globe while earlier words circle it.
struct OrbitView: View {
    var input: SceneInput

    var body: some View {
        Canvas { context, size in
            draw(&context, size)
        }
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize) {
            guard let now = input.words.index(at: input.time + Pop.lead) else { return }
            let word = input.words.stars[now].word
            context.opacity = input.presence(after: word)
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(size.height * 0.36, size.width * 0.28) * (1 + 0.05 * input.beat * input.punch)
            let spin = input.time * (0.25 + 0.7 * input.punch)
            let tilt = 0.38 + 0.12 * sin(input.time * 0.4)

            /// Places a point of the unit globe on screen, with 0 far and 1 near.
            func screen(_ x: Double, _ y: Double, _ z: Double, _ r: Double) -> (CGPoint, Double) {
                let rx = x * cos(spin) - z * sin(spin), rz = x * sin(spin) + z * cos(spin)
                let ry = y * cos(tilt) - rz * sin(tilt), depth = y * sin(tilt) + rz * cos(tilt)
                let perspective = 3.2 / (3.2 - depth)
                return (CGPoint(x: center.x + rx * r * perspective, y: center.y + ry * r * perspective), (depth + 1) / 2)
            }

            // Dots spread evenly over a sphere.
            var far = Path(), near = Path()
            for i in 0..<170 {
                let y = 1 - Double(i) / 169 * 2
                let ring = (1 - y * y).squareRoot(), a = Double(i) * 2.39996
                let (p, depth) = screen(cos(a) * ring, y, sin(a) * ring, radius)
                let d = 1 + 2.4 * depth
                let dot = CGRect(x: p.x - d, y: p.y - d, width: d * 2, height: d * 2)
                if depth < 0.5 { far.addEllipse(in: dot) } else { near.addEllipse(in: dot) }
            }
            context.fill(far, with: .color(input.accent.opacity(0.35)))

            let unit = min(size.width, size.height * 1.6) * 0.1
            // Earlier words ride a ring; those behind are drawn before the current word.
            let earlier = (max(0, now - 6)..<now).map { index -> (String, CGPoint, Double) in
                let a = Double(index) * 1.05
                let (p, depth) = screen(cos(a) * 1.5, sin(Double(index) * 0.8) * 0.22, sin(a) * 1.5, radius)
                return (input.words.stars[index].word.text, p, depth)
            }.sorted { $0.2 < $1.2 }
            func draw(_ item: (String, CGPoint, Double)) {
                context.solidWord(item.0, size: unit * (0.22 + 0.34 * item.2), face: input.accent,
                                  side: .black, at: item.1, depth: CGSize(width: 1.5, height: 2), layers: 2,
                                  opacity: 0.25 + 0.7 * item.2)
            }
            earlier.filter { $0.2 < 0.5 }.forEach(draw)

            let age = input.time + Pop.lead - word.start
            let pop = Pop.at(age, punch: input.punch)
            let turn = max(0, 1 - age / 0.45)
            context.solidWord(word.text, size: unit * 1.35 * pop.scale, face: .white,
                              side: input.accent, at: CGPoint(x: center.x, y: center.y + pop.drop * unit),
                              depth: CGSize(width: unit * 0.014 * sin(input.time), height: unit * 0.022),
                              squash: 1 - 0.75 * turn * input.punch, opacity: pop.opacity)
            context.fill(near, with: .color(input.accent.opacity(0.5)))
            earlier.filter { $0.2 >= 0.5 }.forEach(draw)
    }
}
