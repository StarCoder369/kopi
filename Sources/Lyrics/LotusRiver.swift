import SwiftUI
import LyricsCore

/// A river painted in soft washes and gold line. Each word floats down on its own lotus leaf as it
/// is sung, and a small pale frog hops along to the newest one.
struct LotusRiverView: View {
    var input: SceneInput

    var body: some View {
        Canvas { context, size in
            draw(&context, size)
        }
    }

    private static func tone(_ r: Double, _ g: Double, _ b: Double) -> Color {
        Color(red: r / 255, green: g / 255, blue: b / 255)
    }

    private static let paper = tone(236, 235, 217)
    private static let paperShade = tone(214, 220, 199)
    private static let shallows = tone(176, 205, 192)
    private static let water = tone(119, 164, 153)
    private static let deep = tone(63, 110, 103)
    private static let ink = tone(38, 68, 62)
    private static let gold = tone(190, 158, 88)
    private static let cream = tone(244, 237, 214)
    private static let blossom = tone(222, 160, 82)

    /// Where the river runs: the middle of the stream at `x`, as a height.
    private struct Stream {
        var width, height: Double
        func middle(_ x: Double) -> Double {
            height * (0.56 + 0.085 * sin(x / width * 4.6 + 0.7) + 0.03 * sin(x / width * 10.5))
        }
        func half(_ x: Double) -> Double { height * (0.27 + 0.045 * sin(x / width * 3.1 + 2.2)) }
        func slope(_ x: Double) -> Double { atan2(middle(x + 8) - middle(x - 8), 16) }
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize) {
        let words = input.words.words
        guard let now = input.words.index(at: input.time + Pop.lead) else { return }
        context.opacity = input.presence(after: words[now])
        let w = size.width, h = size.height
        let stream = Stream(width: w, height: h)
        let unit = min(w, h * 1.6) / 100

        banks(&context, stream)
        flow(&context, stream, unit: unit)
        drifters(&context, stream, unit: unit)
        pads(&context, stream, unit: unit, words: words, now: now)
        canopy(&context, size, unit: unit)
        seal(&context, size, unit: unit)
    }

    // MARK: - The land and water

    private func banks(_ context: inout GraphicsContext, _ stream: Stream) {
        let w = stream.width, h = stream.height
        context.fill(Path(CGRect(x: 0, y: 0, width: w, height: h)),
                     with: .linearGradient(Gradient(colors: [Self.paper, Self.paperShade]),
                                           startPoint: .zero, endPoint: CGPoint(x: w * 0.4, y: h)))
        // Flecks in the paper.
        var flecks = Path()
        for i in 0..<420 {
            let r = 0.6 + 1.4 * WordTrack.noise(i * 3)
            flecks.addEllipse(in: CGRect(x: w * WordTrack.noise(i * 5 + 1), y: h * WordTrack.noise(i * 7 + 2),
                                         width: r * (1 + 2 * WordTrack.noise(i)), height: r))
        }
        context.fill(flecks, with: .color(Self.gold.opacity(0.22)))

        // The river in three washes, pale at the edges and deep along the middle.
        for (spread, color, ragged) in [(1.12, Self.shallows.opacity(0.75), 0.034), (0.96, Self.water, 0.022),
                                        (0.55, Self.deep.opacity(0.42), 0.05)] {
            var top: [CGPoint] = [], bottom: [CGPoint] = []
            for step in 0...90 {
                let x = w * (Double(step) / 90 * 1.1 - 0.05)
                let wobble = h * ragged * 0.7 * sin(Double(step) * 0.55 + spread * 9) * sin(Double(step) * 0.21 + spread)
                top.append(CGPoint(x: x, y: stream.middle(x) - stream.half(x) * spread + wobble))
                bottom.append(CGPoint(x: x, y: stream.middle(x) + stream.half(x) * spread - wobble * 0.7))
            }
            var shape = Path()
            shape.addLines(top + bottom.reversed())
            shape.closeSubpath()
            context.fill(shape, with: .color(color))
            if spread > 1 {
                for edge in [top, bottom] {
                    var line = Path()
                    line.addLines(edge)
                    context.stroke(line, with: .color(Self.gold.opacity(0.85)), lineWidth: 1.4)
                }
            }
        }
    }

    /// Fine lines of current, sliding downstream.
    private func flow(_ context: inout GraphicsContext, _ stream: Stream, unit: Double) {
        let w = stream.width
        for i in 0..<34 {
            let lane = WordTrack.noise(i * 11 + 3) * 1.8 - 0.9
            let length = w * (0.08 + 0.2 * WordTrack.noise(i * 13))
            let speed = unit * (1.6 + 2.4 * WordTrack.noise(i * 17)) * (0.7 + input.punch)
            let span = w * 1.4
            var start = w * 1.2 - (input.time * speed + WordTrack.noise(i * 19) * span)
                .truncatingRemainder(dividingBy: span)
            if start < -w * 0.2 { start += span }
            var line = Path()
            for step in 0...18 {
                let x = start + length * Double(step) / 18
                let y = stream.middle(x) + stream.half(x) * lane + unit * 0.7 * sin(x / unit * 0.22 + Double(i))
                step == 0 ? line.move(to: CGPoint(x: x, y: y)) : line.addLine(to: CGPoint(x: x, y: y))
            }
            let golden = i.isMultiple(of: 3)
            context.stroke(line, with: .color((golden ? Self.gold : Self.paper).opacity(golden ? 0.6 : 0.4)),
                           style: StrokeStyle(lineWidth: golden ? 1.1 : 1.6, lineCap: .round))
        }
    }

    /// Small leaves and blossoms carried along.
    private func drifters(_ context: inout GraphicsContext, _ stream: Stream, unit: Double) {
        let w = stream.width, span = w * 1.5
        for i in 0..<9 {
            let speed = unit * (2.2 + 2 * WordTrack.noise(i * 23 + 5))
            var x = w * 1.25 - (input.time * speed + WordTrack.noise(i * 29) * span).truncatingRemainder(dividingBy: span)
            if x < -w * 0.25 { x += span }
            let lane = (i.isMultiple(of: 2) ? -1.0 : 1) * (0.55 + 0.35 * WordTrack.noise(i * 31))
            let at = CGPoint(x: x, y: stream.middle(x) + stream.half(x) * lane)
            let turn = input.time * 0.12 * (WordTrack.noise(i) - 0.5) * 3 + Double(i)
            if i % 3 == 0 {
                flower(&context, at: at, radius: unit * 1.5, turn: turn)
            } else {
                leaf(&context, at: at, rx: unit * (2 + 2.4 * WordTrack.noise(i * 37)), squash: 0.62, turn: turn,
                     fill: Self.deep.opacity(0.55), veins: 9, seed: i)
            }
        }
    }

    // MARK: - Words

    private func pads(_ context: inout GraphicsContext, _ stream: Stream, unit: Double, words: [Word], now: Int) {
        let font = Style.font == .system ? LyricFont.serif : Style.font
        let size = unit * 4.3
        let first = max(0, now - 7)
        let texts = (first...now).map { index in
            context.resolve(Text(words[index].text).font(font.font(size, .semibold)).foregroundColor(Self.cream))
        }
        let widths = texts.map { max(unit * 12, $0.measure(in: CGSize(width: 4_000, height: 400)).width + unit * 5) }
        /// How far a word's pad has floated on: it makes room each time a later word arrives.
        func drifted(_ offset: Int) -> Double {
            var total = 0.0
            for next in (offset + 1)..<texts.count {
                let p = min(1, max(0, (input.time + Pop.lead - words[first + next].start) / 0.7))
                total += (widths[next - 1] + widths[next]) * 0.47 * p * p * (3 - 2 * p)
            }
            return total
        }

        var spots: [CGPoint] = []
        for offset in texts.indices {
            let index = first + offset
            let age = input.time + Pop.lead - words[index].start
            let arrive = 1 - pow(1 - min(1, max(0, age / 0.8)), 3)
            let rank = now - index
            // The newest rests right of centre, so earlier words read from the left.
            let x = stream.width * 0.64 - drifted(offset) + (1 - arrive) * stream.width * 0.1
                - min(unit * 6, max(0, age) * unit * 0.5)
            let bob = sin(input.time * 1.1 + Double(index) * 1.7) * unit * 0.8
            let y = stream.middle(x) + bob + (rank.isMultiple(of: 2) ? -1 : 1) * unit * 3.2
            let at = CGPoint(x: x, y: y)
            spots.append(at)
            let current = rank == 0
            let fade = min(1, max(0, age / 0.35)) * max(0, 1 - Double(max(0, rank - 4)) * 0.3)
            var layer = context
            layer.opacity = context.opacity * fade
            let wide = widths[offset] / 2 * (current ? 1.08 + 0.04 * input.beat * input.punch : 0.94)
            // Rings spreading where the newest leaf touched the water.
            if age < 1.6 {
                for ring in 0..<3 {
                    let spread = age - Double(ring) * 0.22
                    guard spread > 0 else { continue }
                    let r = wide * (1 + spread * 0.75)
                    layer.stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r * 0.4, width: r * 2, height: r * 0.8)),
                                 with: .color(Self.paper.opacity(max(0, 0.7 - spread * 0.5))), lineWidth: 1.5)
                }
            }
            var shadow = layer
            shadow.addFilter(.shadow(color: Self.ink.opacity(0.45), radius: unit * 1.4, y: unit))
            leaf(&shadow, at: at, rx: wide, squash: min(0.62, size * 1.15 / wide),
                 turn: stream.slope(x) * 0.6 + sin(input.time * 0.4 + Double(index)) * 0.05,
                 fill: current ? Self.deep : Self.deep.opacity(0.82), veins: 15, seed: index)
            var lettering = layer
            lettering.addFilter(.shadow(color: Self.ink.opacity(0.9), radius: 4, y: 1))
            lettering.opacity = layer.opacity * (current ? 1 : 0.85)
            lettering.translateBy(x: x, y: y)
            let pop = current ? 1 + 0.12 * (1 - arrive) : 0.9
            lettering.scaleBy(x: pop, y: pop)
            lettering.draw(texts[offset], at: .zero)
        }

        // The frog hops from the last leaf to the newest.
        if let to = spots.last {
            let from = spots.count > 1 ? spots[spots.count - 2] : to
            let p = min(1, max(0, (input.time + Pop.lead - words[now].start) / 0.45))
            let eased = p * p * (3 - 2 * p)
            let perch = { (point: CGPoint) in CGPoint(x: point.x + unit * 2, y: point.y - unit * 5.4) }
            let a = perch(from), b = perch(to)
            let hop = sin(eased * .pi) * unit * 7
            frog(&context, at: CGPoint(x: a.x + (b.x - a.x) * eased, y: a.y + (b.y - a.y) * eased - hop),
                 size: unit * 2.5, stretch: sin(eased * .pi))
        }
    }

    // MARK: - Painted things

    /// A lotus leaf: a round blade with a wavy gilded edge and veins fanning from an off-centre hub.
    private func leaf(_ context: inout GraphicsContext, at center: CGPoint, rx: Double, squash: Double, turn: Double,
                      fill: Color, veins: Int, seed: Int) {
        var layer = context
        layer.translateBy(x: center.x, y: center.y)
        layer.rotate(by: .radians(turn))
        layer.scaleBy(x: 1, y: squash)
        func rim(_ angle: Double) -> CGPoint {
            let wave = 1 + 0.045 * sin(angle * 7 + Double(seed)) + 0.025 * sin(angle * 13 + Double(seed * 3))
            return CGPoint(x: cos(angle) * rx * wave, y: sin(angle) * rx * wave)
        }
        var blade = Path()
        blade.addLines((0..<72).map { rim(Double($0) / 72 * 2 * .pi) })
        blade.closeSubpath()
        layer.fill(blade, with: .color(fill))
        let hub = CGPoint(x: rx * 0.28 * cos(Double(seed)), y: rx * 0.2 * sin(Double(seed * 2)))
        // A softer wash toward one side.
        var wash = layer
        wash.clip(to: blade)
        wash.fill(Path(ellipseIn: CGRect(x: -rx * 1.2, y: -rx * 1.25, width: rx * 1.7, height: rx * 1.5)),
                  with: .color(Self.shallows.opacity(0.2)))
        var lines = Path()
        for vein in 0..<veins {
            let angle = Double(vein) / Double(veins) * 2 * .pi + Double(seed) * 0.4
            let end = rim(angle)
            let bend = CGPoint(x: (hub.x + end.x) / 2 - (end.y - hub.y) * 0.08,
                               y: (hub.y + end.y) / 2 + (end.x - hub.x) * 0.08)
            lines.move(to: hub)
            lines.addQuadCurve(to: end, control: bend)
            let fork = CGPoint(x: bend.x * 0.45 + end.x * 0.55, y: bend.y * 0.45 + end.y * 0.55)
            lines.move(to: fork)
            lines.addLine(to: rim(angle + 0.16))
        }
        wash.stroke(lines, with: .color(Self.gold.opacity(0.75)), lineWidth: max(0.7, rx * 0.006))
        layer.fill(Path(ellipseIn: CGRect(x: hub.x - rx * 0.035, y: hub.y - rx * 0.035,
                                          width: rx * 0.07, height: rx * 0.07)), with: .color(Self.gold))
        layer.stroke(blade, with: .color(Self.gold), lineWidth: max(1, rx * 0.01))
    }

    private func flower(_ context: inout GraphicsContext, at center: CGPoint, radius: Double, turn: Double) {
        var layer = context
        layer.translateBy(x: center.x, y: center.y)
        layer.scaleBy(x: 1, y: 0.7)
        layer.rotate(by: .radians(turn))
        for i in 0..<7 {
            var petal = layer
            petal.rotate(by: .radians(Double(i) / 7 * 2 * .pi))
            var shape = Path()
            shape.move(to: .zero)
            shape.addQuadCurve(to: CGPoint(x: radius * 1.5, y: 0), control: CGPoint(x: radius * 0.7, y: -radius * 0.75))
            shape.addQuadCurve(to: .zero, control: CGPoint(x: radius * 0.7, y: radius * 0.75))
            petal.fill(shape, with: .color(i.isMultiple(of: 2) ? Self.cream : Self.blossom.opacity(0.85)))
            petal.stroke(shape, with: .color(Self.gold), lineWidth: 0.8)
        }
        layer.fill(Path(ellipseIn: CGRect(x: -radius * 0.3, y: -radius * 0.3, width: radius * 0.6, height: radius * 0.6)),
                   with: .color(Self.blossom))
    }

    /// Great leaves leaning in from the corners, swaying slightly.
    private func canopy(_ context: inout GraphicsContext, _ size: CGSize, unit: Double) {
        let w = size.width, h = size.height
        let sway = sin(input.time * 0.35) * 0.035
        leaf(&context, at: CGPoint(x: w * 1.0, y: h * 0.0), rx: unit * 22, squash: 0.82, turn: 0.3 + sway,
             fill: Self.water.opacity(0.93), veins: 26, seed: 5)
        leaf(&context, at: CGPoint(x: w * 0.9, y: -h * 0.06), rx: unit * 13, squash: 0.75, turn: -0.5 - sway,
             fill: Self.deep.opacity(0.9), veins: 20, seed: 11)
        leaf(&context, at: CGPoint(x: w * 0.02, y: h * 1.04), rx: unit * 23, squash: 0.74, turn: -0.2 - sway,
             fill: Self.shallows.opacity(0.7), veins: 28, seed: 2)
        leaf(&context, at: CGPoint(x: -w * 0.02, y: h * 0.99), rx: unit * 12, squash: 0.7, turn: 0.5 + sway,
             fill: Self.deep.opacity(0.9), veins: 18, seed: 8)
        flower(&context, at: CGPoint(x: w * 0.84, y: h * 0.15), radius: unit * 2.6, turn: sway * 4)
    }

    /// A small pale frog seen from the side, facing downstream's source.
    private func frog(_ context: inout GraphicsContext, at: CGPoint, size s: Double, stretch: Double) {
        var layer = context
        layer.translateBy(x: at.x, y: at.y)
        layer.rotate(by: .radians(-0.3 * stretch))
        func part(_ path: Path) {
            layer.fill(path, with: .color(Self.cream))
            layer.stroke(path, with: .color(Self.ink.opacity(0.75)), lineWidth: max(1, s * 0.07))
        }
        // Hind leg, folded when resting and kicked out in a hop.
        var leg = Path()
        leg.move(to: CGPoint(x: -s * 0.5, y: s * 0.1))
        leg.addQuadCurve(to: CGPoint(x: -s * (1.15 + 0.7 * stretch), y: s * (0.5 + 0.35 * stretch)),
                         control: CGPoint(x: -s * 1.5, y: -s * 0.35))
        leg.addQuadCurve(to: CGPoint(x: -s * 0.15, y: s * 0.62), control: CGPoint(x: -s * 0.8, y: s * 0.85))
        leg.closeSubpath()
        part(leg)
        var body = Path()
        body.move(to: CGPoint(x: -s * 1.05, y: s * 0.35))
        body.addCurve(to: CGPoint(x: s * 0.55, y: -s * 0.68), control1: CGPoint(x: -s * 0.95, y: -s * 0.3),
                      control2: CGPoint(x: -s * 0.15, y: -s * 0.55))
        body.addCurve(to: CGPoint(x: s * 1.35, y: -s * 0.18), control1: CGPoint(x: s * 0.95, y: -s * 0.85),
                      control2: CGPoint(x: s * 1.25, y: -s * 0.55))
        body.addCurve(to: CGPoint(x: -s * 1.05, y: s * 0.35), control1: CGPoint(x: s * 1.0, y: s * 0.55),
                      control2: CGPoint(x: -s * 0.35, y: s * 0.75))
        body.closeSubpath()
        part(body)
        var arm = Path()
        arm.move(to: CGPoint(x: s * 0.45, y: s * 0.22))
        arm.addQuadCurve(to: CGPoint(x: s * 1.2, y: s * 0.7), control: CGPoint(x: s * 0.65, y: s * 0.65))
        arm.addLine(to: CGPoint(x: s * 0.75, y: s * 0.72))
        arm.addQuadCurve(to: CGPoint(x: s * 0.15, y: s * 0.35), control: CGPoint(x: s * 0.35, y: s * 0.65))
        arm.closeSubpath()
        part(arm)
        let eye = CGRect(x: s * 0.52, y: -s * 0.75, width: s * 0.44, height: s * 0.44)
        part(Path(ellipseIn: eye))
        layer.fill(Path(ellipseIn: eye.insetBy(dx: s * 0.1, dy: s * 0.1)), with: .color(Self.ink))
        layer.fill(Path(ellipseIn: CGRect(x: s * 0.72, y: -s * 0.64, width: s * 0.09, height: s * 0.09)),
                   with: .color(.white))
    }

    /// kopi's own seal, where a painting would carry one.
    private func seal(_ context: inout GraphicsContext, _ size: CGSize, unit: Double) {
        let box = CGRect(x: unit * 4, y: unit * 5, width: unit * 6.4, height: unit * 6.4)
        let shape = Path(roundedRect: box, cornerRadius: unit * 0.9)
        context.stroke(shape, with: .color(Self.gold), lineWidth: unit * 0.35)
        context.draw(Text("ko\npi").font(.system(size: unit * 2.2, weight: .bold, design: .serif))
            .foregroundColor(Self.gold), at: CGPoint(x: box.midX, y: box.midY))
    }
}
