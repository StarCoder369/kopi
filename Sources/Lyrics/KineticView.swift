import SwiftUI
import LyricsCore

/// One huge word at the centre; the last one flies up, the next waits below.
struct KineticView: View {
    var words: WordTrack
    var accent: Color
    var tempo: Double?
    var time: Double
    var heard: Double? = nil
    var punch = 1.0

    private var effectsOn: Bool { UserDefaults.standard.object(forKey: "wordEffects") as? Bool ?? true }

    /// The size setting, as a gentle multiplier.
    private var textScale: Double {
        let size = UserDefaults.standard.object(forKey: "textSize") as? Double ?? BubbleSize.medium.rawValue
        return 0.55 + 0.45 * size / BubbleSize.medium.rawValue
    }

    var body: some View {
        GeometryReader { space in
            let base = min(space.size.width, space.size.height * 1.6) * 0.13 * textScale
            let now = words.index(at: time + Pop.lead)
            ZStack {
                if let now {
                    let word = words.stars[now].word
                    // 0 to 1 over the change from the previous word.
                    let change = min(1, max(0, (time + Pop.lead - word.start) / (0.7 - 0.4 * punch)))
                    let beat = (heard ?? Beat.pulse(at: time, tempo: tempo)) * punch
                    let motion = (UserDefaults.standard.object(forKey: "wordEffects") as? Bool ?? true ? word.effect : nil).map { Motion.of($0, elapsed: time - word.start).softened(punch) } ?? .none

                    if now > 0 {
                        let last = words.stars[now - 1].word.text
                        let rise = 1 - pow(1 - change, 3)
                        // Ghosts trail the departing word as motion blur.
                        ForEach(0..<3, id: \.self) { ghost in
                            let lag = max(0, rise - Double(ghost) * 0.12)
                            text(last, size: base, color: accent)
                                .scaleEffect(1 - 0.55 * lag)
                                .offset(y: -base * 0.95 * lag)
                                .blur(radius: (1 - change) * base * 0.08 * punch)
                                .opacity((ghost == 0 ? 0.65 : 0.25 * (1 - change) * punch))
                        }
                    }

                    let pop = Pop.at(time + Pop.lead - word.start, punch: punch)
                    HStack(spacing: base * 0.18) {
                        text(word.text, size: base * 1.25, color: .white)
                        if let symbol = WordIcon.symbol(for: word.text) {
                            Image(systemName: symbol)
                                .font(.system(size: base * 0.7, weight: .bold))
                                .foregroundStyle(accent)
                                .rotationEffect(.degrees((1 - change) * -40))
                                .scaleEffect(0.3 + 0.7 * Bounce.arrival(time - word.start))
                        }
                    }
                    .modifier(EffectLook(effect: effectsOn && word.effect.map { time - word.start < $0.duration } == true
                                             ? word.effect : nil,
                                         elapsed: max(0, time - word.start), punch: punch, unit: base * 0.5))
                    .scaleEffect(pop.scale * (1 + 0.07 * beat) * motion.scale)
                    .offset(x: motion.x * base / 40, y: pop.drop * base + motion.y * base / 40)
                    .blur(radius: pop.blur * base * 0.5)
                    .rotation3DEffect(.degrees((1 - change) * (now.isMultiple(of: 2) ? 28 : -28) * punch),
                                      axis: (x: 0.4, y: 1, z: 0), perspective: 0.7)

                    // A moving word gets the room the waiting one would take.
                    if now + 1 < words.stars.count, motion == .none,
                       words.stars[now + 1].word.start - time < 2 {
                        text(words.stars[now + 1].word.text, size: base * 0.5, color: accent)
                            .opacity(0.4 * change)
                            .offset(y: base * (1.15 - 0.15 * change))
                    }
                }
            }
            // Silence long after a word fades the stack out.
            .opacity(now.map { max(0, min(1, 1 - (time - words.stars[$0].word.end - 1.5) / 0.6)) } ?? 0)
            .frame(width: space.size.width, height: space.size.height)
            // The whole stack leans slowly, like a handheld camera.
            .rotation3DEffect(.degrees(sin(time * (0.3 + 0.4 * punch)) * (1.5 + 5.5 * punch)), axis: (x: 0.2, y: 1, z: 0), perspective: 0.5)
        }
    }

    private func text(_ value: String, size: Double, color: Color) -> some View {
        Text(value)
            .font((Style.font == .system ? .rounded : Style.font).font(size, .heavy))
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.3)
            .padding(.horizontal, size * 0.2)
            .shadow(color: .black.opacity(0.7), radius: size * 0.12)
            .shadow(color: color.opacity(0.45), radius: size * 0.2)
    }
}
