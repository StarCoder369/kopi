import SwiftUI
import LyricsCore

/// A marching band's worth of effects, laid over a style when recording the website's song: the bass
/// drum on the beat, the snare between, confetti as each line begins and brass light overhead.
struct Parade: View {
    var time: Double
    var tempo: Double
    /// When each sung line starts.
    var lines: [Double]

    static let gold = Color(red: 1, green: 0.78, blue: 0.28)
    private static let colors = [gold, Color(red: 0.62, green: 0.35, blue: 1), Color(red: 0.2, green: 0.8, blue: 0.5),
                                 Color(red: 1, green: 0.95, blue: 0.82)]

    private var beats: Double { max(0, time) * tempo / 60 }
    /// 1 as the bass drum lands, on every beat.
    var kick: Double { exp(-7 * (beats - beats.rounded(.down))) }
    /// 1 as the snare lands, half way between.
    private var snare: Double {
        let off = beats + 0.5
        return exp(-11 * (off - off.rounded(.down)))
    }

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            var light = context
            light.blendMode = .plusLighter

            // Brass light swinging from the top corners, flaring on the drum.
            for side in [0.0, 1.0] {
                let swing = sin(time * 0.9 + side * .pi) * 0.18
                var beam = Path()
                beam.move(to: CGPoint(x: w * side, y: -h * 0.05))
                beam.addLine(to: CGPoint(x: w * (0.42 + swing + side * 0.16), y: h * 1.05))
                beam.addLine(to: CGPoint(x: w * (0.66 + swing - side * 0.32), y: h * 1.05))
                beam.closeSubpath()
                var soft = light
                soft.addFilter(.blur(radius: w * 0.03))
                soft.fill(beam, with: .color(Self.gold.opacity(0.05 + 0.07 * kick)))
            }

            // The bass drum: rings rolling out from the bottom of the screen.
            for back in 0..<3 {
                let age = beats - beats.rounded(.down) + Double(back)
                let radius = w * (0.08 + 0.22 * age)
                let ring = Path(ellipseIn: CGRect(x: w / 2 - radius, y: h * 1.04 - radius * 0.5,
                                                  width: radius * 2, height: radius))
                light.stroke(ring, with: .color(Self.gold.opacity(max(0, 0.5 - age * 0.18))),
                             lineWidth: max(1, w * 0.006 * (1 - age / 3)))
            }
            light.fill(Path(CGRect(x: 0, y: h * 0.6, width: w, height: h * 0.4)), with: .linearGradient(
                Gradient(colors: [.clear, Self.gold.opacity(0.22 * kick)]),
                startPoint: CGPoint(x: 0, y: h * 0.6), endPoint: CGPoint(x: 0, y: h)))

            // The snare: bars snapping up along both sides.
            for i in 0..<14 {
                let tall = h * (0.04 + 0.16 * WordTrack.noise(i * 7 + Int(beats))) * snare
                let y = h - tall - h * 0.02
                for x in [w * 0.012 + Double(i) * w * 0.012, w - w * 0.02 - Double(i) * w * 0.012] {
                    light.fill(Path(roundedRect: CGRect(x: x, y: y, width: w * 0.006, height: tall),
                                    cornerRadius: w * 0.003),
                               with: .color(Self.gold.opacity(0.7 * snare * (1 - Double(i) / 16))))
                }
            }

            // Confetti thrown up as each line begins, falling under its own weight.
            for (number, start) in lines.enumerated() where time >= start && time - start < 2.6 {
                let age = time - start
                for i in 0..<110 {
                    let seed = number * 131 + i
                    let from = i.isMultiple(of: 2) ? 0.04 : 0.96
                    let across = (from < 0.5 ? 1 : -1) * (0.08 + 0.4 * WordTrack.noise(seed))
                    let up = 0.55 + 0.75 * WordTrack.noise(seed + 1)
                    let x = w * (from + across * age * (1 - age * 0.16))
                    let y = h * (1.02 - up * age + 0.42 * age * age)
                    var piece = context
                    piece.opacity = min(1, max(0, 2.6 - age))
                    piece.translateBy(x: x, y: y)
                    piece.rotate(by: .radians(age * (3 + 7 * WordTrack.noise(seed + 2))))
                    let long = w * 0.014
                    piece.fill(Path(CGRect(x: -long / 2, y: -long / 5,
                                           width: long * abs(cos(age * 6 + Double(i))), height: long / 2.4)),
                               with: .color(Self.colors[i % Self.colors.count]))
                }
            }
        }
        .allowsHitTesting(false)
    }
}
