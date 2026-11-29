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
