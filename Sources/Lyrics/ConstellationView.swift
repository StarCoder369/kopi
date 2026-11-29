import SwiftUI
import LyricsCore

/// Each sung word becomes a star; lines join them until the sky clears.
struct ConstellationView: View {
    var words: WordTrack
    var accent: Color
    var tempo: Double?
    var time: Double
    var heard: Double? = nil
    var punch = 1.0

    var body: some View {
        Canvas { context, size in
            guard let now = words.index(at: time + Pop.lead) else { return }
            let current = words.stars[now]
            let sky = words.stars[...now].filter { $0.section == current.section }
            let age = time + Pop.lead - current.word.start
            let beat = (heard ?? Beat.pulse(at: time, tempo: tempo)) * punch
            let fade = max(0, min(1, 1 - (time - current.word.end - 3) / 1.2))
            let unit = min(size.width, size.height * 1.6) / 1000

            // A dark patch so thin lines read over any desktop.
            context.opacity = fade
            // An oval that has faded out before it reaches any edge.
            var patch = context
            patch.translateBy(x: size.width / 2, y: size.height / 2)
            patch.scaleBy(x: size.width / 2, y: size.height / 2)
            patch.fill(Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)), with: .radialGradient(
                Gradient(colors: [Color(red: 0.02, green: 0.03, blue: 0.12).opacity(0.82),
                                  Color(red: 0.02, green: 0.03, blue: 0.12).opacity(0.55), .clear]),
                center: .zero, startRadius: 0, endRadius: 1))

            // Faint twinkling background.
            for i in 0..<70 {
                let p = CGPoint(x: size.width * (0.1 + 0.8 * WordTrack.noise(i)),
                                y: size.height * (0.1 + 0.8 * WordTrack.noise(i + 500)))
                let twinkle = 0.15 + 0.35 * abs(sin(time * (0.6 + WordTrack.noise(i + 9)) + Double(i)))
                context.fill(Path(ellipseIn: CGRect(x: p.x, y: p.y, width: 2.5 * unit, height: 2.5 * unit)),
                             with: .color(.white.opacity(twinkle)))
            }

            // The sky drifts closer as it fills.
            let began = sky.first!.word.start
            let zoom = 1 + min(0.12, (time - began) * 0.012)
            func point(_ star: WordTrack.Star) -> CGPoint {
                let x = (star.x - 0.5) * size.width * 0.66 * zoom + size.width / 2
                let y = (star.y - 0.5) * size.height * 0.56 * zoom + size.height / 2
                return CGPoint(x: x + sin(time * 0.4) * 8 * unit, y: y + cos(time * 0.33) * 6 * unit)
            }

            // Lines grow toward each new star.
            for (a, b) in zip(sky, sky.dropFirst()) {
                let grown = min(1, max(0, (time + Pop.lead - b.word.start) / 0.25))
                let from = point(a), to = point(b)
                var line = Path()
                line.move(to: from)
                line.addLine(to: CGPoint(x: from.x + (to.x - from.x) * grown, y: from.y + (to.y - from.y) * grown))
                context.stroke(line, with: .color(accent.opacity(0.65)), lineWidth: 1.6 * unit)
            }

            for star in sky {
                let p = point(star)
                let isCurrent = star == current
                let r = (isCurrent ? 15 + 5 * beat : 7) * unit * (isCurrent ? 0.4 + 0.6 * Bounce.arrival(age, punch: punch) : 1)
                context.fill(sparkle(at: p, radius: r * 1.6), with: .color(.white))
                if isCurrent {
                    var glow = context
                    glow.addFilter(.blur(radius: 14 * unit))
                    glow.fill(Path(ellipseIn: CGRect(x: p.x - r * 2.4, y: p.y - r * 2.4, width: r * 4.8, height: r * 4.8)),
                              with: .color(accent.opacity(0.7)))
                    let ring = (22 + 26 * min(1, age / 0.5)) * unit
                    context.stroke(Path(ellipseIn: CGRect(x: p.x - ring, y: p.y - ring, width: ring * 2, height: ring * 2)),
                                   with: .color(accent.opacity(1 - 0.55 * min(1, age / 0.5))), lineWidth: 2.5 * unit)
                    let pop = Pop.at(age, punch: punch)
                    let word = context.resolve(Text(star.word.text)
                        .font((Style.font == .system ? .rounded : Style.font).font(76 * unit * pop.scale, .bold))
                        .foregroundColor(.white))
                    var label = context
                    label.opacity = fade * pop.opacity
                    label.addFilter(.shadow(color: .black, radius: 6 * unit))
                    label.draw(word, at: CGPoint(x: p.x, y: p.y + (66 + pop.drop * 40) * unit))
                } else {
                    context.draw(Text(star.word.text)
                        .font((Style.font == .system ? .rounded : Style.font).font(24 * unit, .medium))
                        .foregroundColor(.white.opacity(0.75)),
                                 at: CGPoint(x: p.x, y: p.y + 28 * unit))
                }
            }
        }
    }

    private func sparkle(at c: CGPoint, radius r: Double) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: c.x, y: c.y - r))
        // Sides curve in toward the middle, giving four points.
        for end in [CGPoint(x: c.x + r, y: c.y), CGPoint(x: c.x, y: c.y + r),
                    CGPoint(x: c.x - r, y: c.y), CGPoint(x: c.x, y: c.y - r)] {
            path.addQuadCurve(to: end, control: c)
        }
        return path
    }
}
