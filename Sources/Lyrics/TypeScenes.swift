import SwiftUI
import LyricsCore

/// What every drawn style is given for one moment of the song.
struct SceneInput {
    var words: WordTrack
    var timeline: ChatTimeline
    var accent: Color
    var time: Double
    /// 0 to 1 on beats, only while words are sung.
    var beat: Double
    var punch: Double

    /// The accent washed toward white, for large text on black.
    var soft: Color { accent.opacity(0.82) }

    var effectsOn: Bool { UserDefaults.standard.object(forKey: "wordEffects") as? Bool ?? true }

    func font(_ size: Double, _ weight: Font.Weight = .semibold) -> Font { Style.font.font(size, weight) }

    /// Fades the stage out when singing has stopped for a while.
    func presence(after word: Word) -> Double { max(0, min(1, 1 - (time - word.end - 2.5) / 0.8)) }
}

/// Three words stacked as through a lens: the one being sung is boxed below, then it swells to the
/// middle and shrinks away at the top.
struct LensStackView: View {
    var input: SceneInput

    var body: some View {
        GeometryReader { space in
            let unit = min(space.size.width, space.size.height * 1.6) * 0.095
            if let now = input.words.index(at: input.time + Pop.lead) {
                let word = input.words.stars[now].word
                let age = input.time + Pop.lead - word.start
                let raw = min(1, max(0, age / (0.5 - 0.22 * input.punch)))
                let change = 1 - pow(1 - raw, 3)
                ZStack {
                    ForEach(max(0, now - 3)...now, id: \.self) { index in
                        row(index, slot: Double(now - index) - 1 + change, current: index == now, unit: unit)
                    }
                }
                .frame(width: space.size.width, height: space.size.height)
                .scaleEffect(1 + 0.04 * input.beat * input.punch)
                .rotation3DEffect(.degrees(sin(input.time * 0.8) * (3 + 5 * input.punch)),
                                  axis: (x: 0.2, y: 1, z: 0), perspective: 0.5)
                .opacity(input.presence(after: word))
            }
        }
    }

    /// Blends the value for whole slots: -1 entering, 0 boxed below, 1 middle, 2 top, 3 gone.
    private func blend(_ slot: Double, _ values: [Double]) -> Double {
        let position = min(Double(values.count - 1), max(0, slot + 1))
        let low = Int(position.rounded(.down)), high = min(values.count - 1, low + 1)
        return values[low] + (values[high] - values[low]) * (position - Double(low))
    }

    private func row(_ index: Int, slot: Double, current: Bool, unit: Double) -> some View {
        let word = input.words.stars[index].word
        let size = unit * blend(slot, [0.4, 0.95, 1.55, 0.9, 0.5])
        let y = unit * blend(slot, [2.5, 1.35, -0.05, -1.45, -2.4])
        let alpha = blend(slot, [0, 1, 1, 0.9, 0])
        // Rows bend away above and below, like the edge of a lens.
        let bend = blend(slot, [-45, -24, 0, 24, 45])
        let boxed = current ? 1.0 : max(0, 1 - slot * 2)
        let motion = input.effectsOn ? word.effect.map {
            Motion.of($0, elapsed: input.time - word.start).softened(input.punch)
        } ?? .none : .none
        let playing = input.effectsOn && word.effect.map { input.time - word.start < $0.duration } == true

        return HStack(spacing: size * 0.22) {
            Text(word.text)
                .font(input.font(size, .semibold))
                .lineLimit(1)
                .foregroundStyle(boxed > 0.5 ? Color.white : input.soft)
                .padding(.horizontal, size * 0.1)
                .background(input.accent.opacity(0.75 * boxed))
            if let symbol = WordIcon.symbol(for: word.text) {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.62, weight: .semibold))
                    .foregroundStyle(input.accent)
                    .scaleEffect(0.3 + 0.7 * Bounce.arrival(input.time - word.start + Pop.lead, punch: input.punch))
            }
        }
        .modifier(EffectLook(effect: playing ? word.effect : nil, elapsed: max(0, input.time - word.start),
                             punch: input.punch, unit: size * 0.5))
        .scaleEffect(motion.scale)
        .rotation3DEffect(.degrees(bend), axis: (x: 1, y: 0, z: 0), perspective: 0.55)
        .opacity(alpha)
        .offset(x: motion.x * size / 40, y: y + motion.y * size / 40)
    }
}

/// Words land one by one on a wall that drifts in three dimensions.
struct WordWallView: View {
    var input: SceneInput

    var body: some View {
        GeometryReader { space in
            wall(in: space.size)
        }
    }

    @ViewBuilder
    private func wall(in size: CGSize) -> some View {
        let unit: Double = min(size.width, size.height * 1.6) * 0.062
        if let section = input.words.section(at: input.time + Pop.lead), let latest = section.shown.last {
            let drift: Double = sin(input.time * (0.25 + 0.3 * input.punch))
            let filled: Double = min(1, Double(section.shown.count) / 12)
            let zoom: Double = 1.02 + 0.03 * input.beat * input.punch + 0.04 * filled
            let lean: Double = drift * (8 + 14 * input.punch)
            WordFlow(spacing: unit * 0.35) {
                ForEach(Array(section.all.enumerated()), id: \.offset) { index, star in
                    brick(star, index: index, current: star == latest, unit: unit)
                }
            }
            .frame(width: size.width * 0.62, alignment: .leading)
            .frame(width: size.width, height: size.height)
            .rotation3DEffect(.degrees(lean), axis: (x: 0.15, y: 1, z: 0), perspective: 0.7)
            .scaleEffect(zoom)
            .opacity(input.presence(after: latest.word))
        }
    }

    private func brick(_ star: WordTrack.Star, index: Int, current: Bool, unit: Double) -> some View {
        let big = WordTrack.noise(star.section * 7 + index) > 0.65
        let pop = Pop.at(input.time + Pop.lead - star.word.start, punch: input.punch)
        let size: Double = unit * (big ? 1.7 : 1.05)
        return Text(star.word.text)
            .font(input.font(size, .heavy))
            .foregroundStyle(current ? Color.white : input.soft)
            .padding(.vertical, unit * 0.06)
            .scaleEffect(pop.scale)
            .rotation3DEffect(.degrees(pop.drop * 110), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
            .opacity(pop.opacity)
    }
}

/// The lyric typed out as code, under a blinking red cursor.
struct TerminalView: View {
    var input: SceneInput

    var body: some View {
        GeometryReader { space in
            let unit = min(space.size.width, space.size.height * 1.6) * 0.032
            let lines = input.timeline.visible(at: input.time + Pop.lead, limit: 9)
            VStack(alignment: .leading, spacing: unit * 0.55) {
                ForEach(lines) { bubble in
                    row(bubble, current: bubble.id == lines.last?.id, unit: unit)
                }
            }
            .frame(width: space.size.width * 0.7, alignment: .leading)
            .frame(width: space.size.width, height: space.size.height)
            .animation(.easeOut(duration: 0.25), value: lines.last?.id)
        }
    }

    private func typed(_ words: [Word]) -> String {
        words.enumerated().compactMap { index, word -> String? in
            guard input.time + Pop.lead >= word.start else { return nil }
            // Letters arrive over the first part of the word.
            let span = max(0.08, min(0.4, (word.end - word.start) * 0.7))
            let count = Int((Double(word.text.count) * (input.time + Pop.lead - word.start) / span).rounded(.up))
            return (index > 0 && word.spaceBefore ? " " : "") + word.text.prefix(max(0, count))
        }.joined()
    }

    private func row(_ bubble: Bubble, current: Bool, unit: Double) -> some View {
        let mono = Font.system(size: unit * (current ? 1.5 : 1.05), weight: current ? .bold : .regular, design: .monospaced)
        let cursor = current && Int(input.time * 2.4).isMultiple(of: 2)
        let verb = ["sing", "feel", "play", "echo"][bubble.id % 4]
        let icon = bubble.line.words.last { input.time >= $0.start && WordIcon.symbol(for: $0.text) != nil }
        return HStack(spacing: unit * 0.5) {
            Text(String(format: "%3d", bubble.id + 1)).foregroundStyle(.white.opacity(0.25))
            (Text(verb).foregroundColor(Color(red: 1, green: 0.48, blue: 0.62))
             + Text("(\"").foregroundColor(.white.opacity(0.5))
             + Text(typed(bubble.line.words)).foregroundColor(current ? .white : Color(red: 0.65, green: 0.85, blue: 0.6))
             + Text(cursor ? "▌" : " ").foregroundColor(.red)
             + Text("\")").foregroundColor(.white.opacity(0.5)))
            if current, let icon, let symbol = WordIcon.symbol(for: icon.text) {
                Image(systemName: symbol).foregroundStyle(input.accent)
            }
        }
        .font(mono)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .opacity(current ? 1 : 0.6)
    }
}

/// A vine grows across the screen, and every word opens a bud on it.
struct VineView: View {
    var input: SceneInput

    var body: some View {
        Canvas { context, size in
            guard let section = input.words.section(at: input.time + Pop.lead), let latest = section.shown.last else { return }
            let unit = min(size.width, size.height * 1.6) / 1000
            let count = section.all.count
            context.opacity = input.presence(after: latest.word)
            func stem(_ x: Double) -> CGPoint {
                let px = size.width * (0.08 + 0.84 * x)
                return CGPoint(x: px, y: size.height * 0.55 + sin(x * 9 + Double(latest.section)) * size.height * 0.08)
            }
            func spot(_ i: Int) -> Double { (Double(i) + 0.5) / Double(count) }
            // The vine reaches the newest word.
            let index = section.shown.count - 1
            let growth = min(1, max(0, (input.time + Pop.lead - latest.word.start) / 0.3))
            let reach = (index == 0 ? 0 : spot(index - 1)) + (spot(index) - (index == 0 ? 0 : spot(index - 1))) * growth
            var vine = Path()
            vine.move(to: stem(0))
            for step in 1...80 { vine.addLine(to: stem(reach * Double(step) / 80)) }
            context.stroke(vine, with: .color(input.accent), style: StrokeStyle(lineWidth: 7 * unit, lineCap: .round))

            for (i, star) in section.shown.enumerated() {
                let age = input.time + Pop.lead - star.word.start
                let bloom = Bounce.arrival(age - 0.12, punch: input.punch)
                let base = stem(spot(i))
                let up = i.isMultiple(of: 2)
                let height = (100 + 70 * WordTrack.noise(i * 5 + star.section)) * unit * (up ? -1 : 1)
                let tip = CGPoint(x: base.x + 26 * unit * bloom, y: base.y + height * bloom)
                var branch = Path()
                branch.move(to: base)
                branch.addQuadCurve(to: tip, control: CGPoint(x: base.x, y: base.y + height * 0.7 * bloom))
                context.stroke(branch, with: .color(input.accent.opacity(0.7)), lineWidth: 3.5 * unit)
                let isLatest = i == index
                let r = (isLatest ? 15 + 6 * input.beat : 9) * unit * bloom
                var glow = context
                glow.addFilter(.blur(radius: 10 * unit))
                glow.fill(Path(ellipseIn: CGRect(x: tip.x - r * 2, y: tip.y - r * 2, width: r * 4, height: r * 4)),
                          with: .color(input.accent.opacity(isLatest ? 0.8 : 0.25)))
                context.fill(Path(ellipseIn: CGRect(x: tip.x - r, y: tip.y - r, width: r * 2, height: r * 2)), with: .color(.white))
                let pop = Pop.at(age, punch: input.punch)
                context.draw(Text(star.word.text)
                    .font(input.font((isLatest ? 56 : 27) * unit * pop.scale, .bold))
                    .foregroundColor(.white.opacity(pop.opacity * (isLatest ? 1 : 0.75))),
                             at: CGPoint(x: tip.x, y: tip.y + (up ? -1 : 1) * (isLatest ? 54 : 32) * unit))
            }
        }
    }
}

/// Each line is spun into a web, a strand for every word.
struct SilkWebView: View {
    var input: SceneInput

    var body: some View {
        Canvas { context, size in
            guard let bubble = input.timeline.visible(at: input.time + Pop.lead, limit: 1).last,
                  let last = bubble.line.words.last else { return }
            let unit = min(size.width, size.height * 1.6) / 1000
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let words = bubble.line.words
            let spokes = max(5, words.count)
            let radius = min(size.width * 0.34, size.height * 0.36)
            context.opacity = input.presence(after: last)
            let turn = Double(bubble.id) * 0.7 + input.time * 0.04
            func angle(_ i: Int) -> Double { turn + Double(i) / Double(spokes) * 2 * .pi }
            func point(_ i: Int, _ r: Double) -> CGPoint {
                CGPoint(x: center.x + cos(angle(i)) * r * 1.35, y: center.y + sin(angle(i)) * r)
            }
            let shown = words.filter { input.time + Pop.lead >= $0.start }.count
            for i in 0..<spokes {
                var spoke = Path()
                spoke.move(to: center)
                spoke.addLine(to: point(i, radius))
                context.stroke(spoke, with: .color(.white.opacity(i < shown ? 0.65 : 0.12)), lineWidth: 1.5 * unit)
            }
            // Rings sag between spokes and grow outward with the line.
            for ring in 1...6 {
                let reach = Double(shown) / Double(words.count) * 6.5
                guard Double(ring) <= reach else { break }
                let r = radius * Double(ring) / 6.4 * (1 + 0.03 * input.beat * input.punch)
                var path = Path()
                path.move(to: point(0, r))
                for i in 1...spokes {
                    let mid = (angle(i - 1) + angle(i)) / 2
                    let sag = CGPoint(x: center.x + cos(mid) * r * 0.86 * 1.35, y: center.y + sin(mid) * r * 0.86)
                    path.addQuadCurve(to: point(i % spokes, r), control: sag)
                }
                context.stroke(path, with: .color(input.accent.opacity(0.75)), lineWidth: 1.8 * unit)
            }
            for (i, word) in words.prefix(shown).enumerated() {
                let pop = Pop.at(input.time + Pop.lead - word.start, punch: input.punch)
                let current = i == shown - 1
                var label = context
                label.addFilter(.shadow(color: .black, radius: 8 * unit))
                label.draw(Text(word.text).font(input.font((current ? 66 : 34) * unit * pop.scale, .bold))
                    .foregroundColor(.white.opacity(pop.opacity)), at: point(i, radius * (current ? 1.02 : 1.16)))
            }
        }
    }
}
