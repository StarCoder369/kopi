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

/// The camera races down a tunnel of turning frames, and each word arrives from the far end.
struct TunnelView: View {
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
            let center = CGPoint(x: size.width / 2 + sin(input.time * 0.6) * size.width * 0.02,
                                 y: size.height / 2 + cos(input.time * 0.8) * size.height * 0.025)
            let reach = Double(max(size.width, size.height))

            // Frames come toward the viewer; faster on lively songs.
            let travel = input.time * (0.55 + 1.5 * input.punch)
            let sides = 6
            for ring in stride(from: 15, through: 0, by: -1) {
                let z = Double(ring) + 1 - (travel - travel.rounded(.down))
                let radius = reach * 0.62 / z * (1 + 0.05 * input.beat * input.punch)
                let id = ring + Int(travel.rounded(.down))
                let turn = Double(id) * 0.19 + input.time * 0.18
                var path = Path()
                for corner in 0...sides {
                    let a = Double(corner) / Double(sides) * 2 * .pi + turn
                    let p = CGPoint(x: center.x + cos(a) * radius, y: center.y + sin(a) * radius)
                    if corner == 0 { path.move(to: p) } else { path.addLine(to: p) }
                }
                let near = max(0, min(1, 1.15 - z / 15))
                context.stroke(path, with: .color((id.isMultiple(of: 4) ? Color.white : input.accent).opacity(near)),
                               lineWidth: min(14, 5 / z + 0.8))
            }

            // The last words rush past the viewer; the current one settles in the middle.
            let unit = min(size.width, size.height * 1.6) * 0.14
            for index in max(0, now - 2)...now {
                let star = input.words.stars[index].word
                let age = input.time + Pop.lead - star.start
                let current = index == now
                let arrive = min(1, max(0, age / (0.55 - 0.3 * input.punch)))
                let eased = 1 - pow(1 - arrive, 3)
                let gone = current ? 0.0 : min(1, max(0, (input.time + Pop.lead - input.words.stars[index + 1].word.start) / 0.5))
                let scale = (0.08 + 0.92 * eased + 2.6 * gone * gone) * (1 + 0.07 * input.beat * input.punch)
                let spin = (1 - eased) * (index.isMultiple(of: 2) ? 0.9 : -0.9) * input.punch
                let drift = Double(index.isMultiple(of: 2) ? -1 : 1) * gone * size.width * 0.35
                context.solidWord(star.text, size: unit * scale, face: .white, side: input.accent,
                                  at: CGPoint(x: center.x + drift, y: center.y + gone * size.height * 0.12),
                                  depth: CGSize(width: unit * scale * 0.012, height: unit * scale * 0.018),
                                  angle: spin, opacity: current ? min(1, arrive * 3) : max(0, 0.4 - gone * 0.8))
            }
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

/// Words stand as signs along a road of light, rising as the camera drives past.
struct SkylineView: View {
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
            let age = input.time + Pop.lead - word.start
            let travel = min(1, max(0, age / (0.7 - 0.35 * input.punch)))
            // The camera's place along the road, counted in words.
            let camera = Double(now) - 1 + (1 - pow(1 - travel, 3))
            let horizon = size.height * (0.4 + 0.015 * sin(input.time * 0.9))
            let sway = sin(input.time * 0.35) * size.width * 0.05

            func ground(_ across: Double, _ ahead: Double) -> CGPoint? {
                guard ahead > 0.35 else { return nil }
                let k = 1 / ahead
                return CGPoint(x: size.width / 2 + sway * (1 - k) + across * size.width * 0.34 * k,
                               y: horizon + size.height * 0.42 * k)
            }
            // Towers on both sides, their heights bouncing with the beat.
            let first = Int((camera * 2).rounded(.down))
            for slot in stride(from: first + 24, through: first, by: -1) {
                let ahead = Double(slot) / 2 - camera + 1
                for side in [-1.0, 1.0] {
                    let n = WordTrack.noise(slot * 5 + (side > 0 ? 3 : 1))
                    guard let base = ground(side * (1.5 + n), ahead) else { continue }
                    let k = 1 / ahead
                    let height = size.height * (0.1 + 0.38 * n) * k * (1 + 0.22 * input.beat * input.punch * n)
                    let width = size.width * 0.05 * k
                    let block = CGRect(x: base.x - width / 2, y: base.y - height, width: width, height: height)
                    let near = max(0, min(1, 1.1 - ahead / 12))
                    context.fill(Path(block), with: .color(input.accent.opacity(0.18 * near)))
                    context.stroke(Path(block), with: .color(input.accent.opacity(0.8 * near)), lineWidth: 1.5)
                }
                if let left = ground(-1.1, ahead), let right = ground(1.1, ahead) {
                    var stripe = Path()
                    stripe.move(to: left)
                    stripe.addLine(to: right)
                    context.stroke(stripe, with: .color(.white.opacity(max(0, 0.3 - ahead / 40))), lineWidth: 1)
                }
            }
            // The signs: the current word stands nearest, older ones slide past.
            let unit = min(size.width, size.height * 1.6) * 0.13
            for index in max(0, now - 1)...now {
                let ahead = Double(index) - camera + 1
                guard ahead > 0.4, let base = ground(index.isMultiple(of: 2) ? -0.12 : 0.12, ahead) else { continue }
                let k = min(2.4, 1 / ahead)
                let current = index == now
                let rise = current ? Bounce.arrival(age, punch: input.punch) : 1
                context.solidWord(input.words.stars[index].word.text, size: unit * k * max(0.05, rise),
                                  face: .white, side: input.accent,
                                  at: CGPoint(x: base.x, y: base.y - unit * k * (0.35 + 0.75 * rise)),
                                  depth: CGSize(width: unit * k * 0.012, height: unit * k * 0.016),
                                  opacity: current ? min(1, travel * 2.5) : max(0, 1 - (k - 1) * 1.4) * 0.6)
            }
    }
}
