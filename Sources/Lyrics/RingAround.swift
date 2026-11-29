import SwiftUI
import LyricsCore

/// Flat rings of lettering around the word being sung. The inner ring turns to bring each word to
/// the top as it comes; with every new phrase the rings step outward and a new one opens inside.
struct RingAroundView: View {
    var input: SceneInput
    var onDesktop = false

    var body: some View {
        GeometryReader { space in
            stage(space.size)
        }
    }

    @ViewBuilder
    private func stage(_ size: CGSize) -> some View {
        let clock = input.time + Pop.lead
        if let now = input.words.index(at: clock) {
            let word = input.words.stars[now].word
            let age = max(0, clock - word.start)
            let inner = min(size.width, size.height) * (onDesktop ? 0.24 : 0.28)
            ZStack {
                Canvas { context, size in rings(now, clock: clock, inner: inner, size: size, in: &context) }
                center(word, age: age, inner: inner)
                    .position(x: size.width / 2, y: size.height / 2)
            }
        }
    }

    private func center(_ word: Word, age: Double, inner: Double) -> some View {
        let arrive = Self.ease(age / 0.24)
        let playing = input.effectsOn && word.effect.map { age < $0.duration } == true
        return Text(word.text)
            .font(input.font(inner * 0.62, .black))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.2)
            .frame(width: inner * 1.55)
            .modifier(EffectLook(effect: playing ? word.effect : nil, elapsed: age, punch: input.punch,
                                 unit: inner * 0.2))
            .scaleEffect(0.86 + 0.14 * arrive + 0.03 * input.beat * input.punch)
            .opacity(min(1, age / 0.1))
    }

    // MARK: - Rings

    private static let gap = "  \u{2022}  "

    private static func ease(_ t: Double) -> Double {
        let p = min(1, max(0, t))
        return 1 - pow(1 - p, 4)
    }

    private func rings(_ now: Int, clock: Double, inner: Double, size: CGSize, in context: inout GraphicsContext) {
        let stops = Flight.stops(input.words.words.map(\.start))
        let current = stops.words[now].stop
        // How far the step outward for this phrase has got.
        let step = Self.ease((clock - stops.times[current]) / 0.6)
        let reach = hypot(size.width, size.height) / 2
        context.translateBy(x: size.width / 2, y: size.height / 2)
        let beat = 1 + 0.012 * input.beat * input.punch
        context.scaleBy(x: beat, y: beat)

        let deepest = onDesktop ? 2 : 6
        // Outermost first, so inner rings lie on top.
        for back in stride(from: min(deepest, current), through: 0, by: -1) {
            let stop = current - back
            // Where this ring sits, counted outward from the middle.
            let level = Double(back) - 1 + step
            var radius = inner * 1.16
            var width = inner * 0.38
            // Each ring out is wider than the one inside it.
            var whole = level
            while whole > 0 {
                let part = min(1, whole)
                radius += width * (1 + 0.14 * part) * part
                width *= 1 + 0.12 * part
                whole -= 1
            }
            if level < 0 { radius *= 1 + 0.3 * level; width *= 1 + 0.5 * level }
            guard radius - width < reach, width > 4 else { continue }
            let fade = onDesktop ? min(1, max(0, 2.2 - level)) : 1
            let shade = max(0.18, 1 - 0.2 * max(0, level))
            ring(stop, stops: stops, now: now, clock: clock, radius: radius, width: width,
                 strength: fade * min(1, level + 1.2), shade: shade, in: context)
        }
    }

    private func ring(_ stop: Int, stops: (words: [(stop: Int, line: Int)], times: [Double]), now: Int, clock: Double,
                      radius: Double, width: Double, strength: Double, shade: Double, in outer: GraphicsContext) {
        var context = outer
        context.opacity *= max(0, strength)
        guard let first = stops.words.firstIndex(where: { $0.stop == stop }) else { return }
        var members: [Int] = []
        var index = first
        while index < stops.words.count, stops.words[index].stop == stop {
            members.append(index)
            index += 1
        }
        let circle = Path(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2))
        // Bands alternate between dark and tinted, each with a fine edge.
        context.stroke(circle, with: .color(stop.isMultiple(of: 2) ? Color.black.opacity(0.62)
                                                : input.accent.opacity(0.1 + 0.2 * shade)),
                       lineWidth: width * 0.94)

        // Lay the phrase out once, then repeat it as often as fits, evenly spaced.
        let size = width * 0.56
        var glyphs: [String: (GraphicsContext.ResolvedText, Double)] = [:]
        func glyph(_ character: String) -> (GraphicsContext.ResolvedText, Double) {
            if let known = glyphs[character] { return known }
            let resolved = context.resolve(Text(character).font(input.font(size, .heavy)).foregroundColor(.white))
            let made = (resolved, Double(resolved.measure(in: CGSize(width: 1000, height: 1000)).width))
            glyphs[character] = made
            return made
        }
        /// Characters with where they start along the phrase, and which word they belong to.
        var run: [(text: String, at: Double, word: Int?)] = []
        var spans: [Int: (from: Double, to: Double)] = [:]
        var length = 0.0
        for member in members {
            let begin = length
            for character in input.words.stars[member].word.text.uppercased() {
                let made = glyph(String(character))
                run.append((String(character), length + made.1 / 2, member))
                length += made.1
            }
            spans[member] = (begin, length)
            for character in member == members.last ? Self.gap : " " {
                let made = glyph(String(character))
                run.append((String(character), length + made.1 / 2, nil))
                length += made.1
            }
        }
        guard length > 0 else { return }
        let around = 2 * Double.pi * radius
        let copies = max(1, Int(around / length))
        // A phrase longer than its ring is squeezed to fit once.
        let spread = around / (Double(copies) * length)

        // The angle that brings a word to the top.
        func top(_ member: Int) -> Double {
            guard let span = spans[member] else { return 0 }
            return -(span.from + span.to) / 2 / (length * Double(copies)) * 2 * .pi
        }
        let direction = stop.isMultiple(of: 2) ? 1.0 : -1.0
        let turn: Double
        if stop == stops.words[now].stop {
            let word = input.words.stars[now].word
            let p = Self.ease((clock - word.start) / 0.5)
            // Before the first word of a ring, it spins in from a quarter turn away.
            let from = now > first ? top(now - 1) : top(now) + direction * 1.4
            turn = from + (top(now) - from) * p
        } else {
            // Rings left behind drift on, opposite ways by turns.
            let last = members.last ?? first
            let since = max(0, clock - input.words.stars[last].word.start)
            turn = top(last) + direction * since * (0.07 + 0.08 * input.punch)
        }

        // The block of color under the word being sung.
        if members.contains(now), let span = spans[now] {
            let scale = spread / radius
            let pad = size * 0.28 / radius
            var arc = Path()
            arc.addArc(center: .zero, radius: radius,
                       startAngle: .radians(-.pi / 2 + turn + span.from * scale - pad),
                       endAngle: .radians(-.pi / 2 + turn + span.to * scale + pad), clockwise: false)
            context.stroke(arc, with: .color(input.accent), lineWidth: width * 0.94)
        }

        for copy in 0..<copies {
            for item in run {
                let angle = turn + (Double(copy) * length + item.at) * spread / radius
                var letter = context
                letter.rotate(by: .radians(angle))
                letter.translateBy(x: 0, y: -radius)
                var alpha = shade
                if let member = item.word, stop == stops.words[now].stop {
                    // Words still to come stay faint.
                    alpha = member == now && copy == 0 ? 1 : member <= now ? 0.85 : 0.28
                } else if item.word == nil {
                    alpha = shade * 0.5
                }
                letter.opacity *= alpha
                letter.draw(glyph(item.text).0, at: .zero, anchor: .center)
            }
        }
    }
}
