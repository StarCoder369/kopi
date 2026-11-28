import Foundation

public enum Effect: String, Equatable, Sendable, CaseIterable, Codable {
    case fall, rise, shake, grow, burn, rain, glow, spin, shatter, love

    /// How long the effect plays after its word starts.
    public var duration: Double {
        switch self {
        case .fall, .rise, .shake, .grow: Motion.duration
        case .shatter: 1.6
        case .spin: 0.9
        case .burn, .rain, .glow, .love: 1.8
        }
    }

    /// Explicit word forms. Similarity search is avoided for now because
    /// opposites such as "fall" and "rise" tend to sit close together.
    private static let forms: [Effect: String] = [
        .fall: "fall falls falling fell fallen drop drops dropping dropped sink sinks sinking tumble tumbling crash crashing",
        .rise: "rise rises rising rose risen fly flies flying flew float floats floating soar soaring climb climbing higher lift lifted",
        .shake: "shake shakes shaking shook tremble trembling shiver quake rattle thunder bang boom",
        .shatter: "break breaks breaking broke broken shatter shatters shattered crack cracks cracked cracking apart pieces crumble",
        .love: "love loves loved loving heart hearts kiss kisses kissing darling",
        .grow: "grow grows growing grew big bigger huge giant louder loud scream shout explode",
        .burn: "burn burns burning burned fire flame flames blaze",
        .rain: "rain rains raining storm tears cry crying cried pour pouring",
        .glow: "glow glowing shine shines shining light lights star stars sun gold bright",
        .spin: "spin spins spinning spun twirl turning around dizzy",
    ]

    private static let lookup: [String: Effect] = forms.reduce(into: [:]) { table, entry in
        for form in entry.value.split(separator: " ") { table[String(form)] = entry.key }
    }

    public static func tag(for word: String) -> Effect? {
        var key = word.lowercased().trimmingCharacters(in: CharacterSet.letters.inverted)
        // Sung spellings such as "fallin'" mean "falling".
        if key.hasSuffix("in"), lookup[key] == nil { key += "g" }
        return lookup[key]
    }
}

/// How a bubble is displaced at a moment during an effect.
public struct Motion: Equatable, Sendable {
    public var x = 0.0
    public var y = 0.0
    public var scale = 1.0
    public static let none = Motion()

    public static let duration = 1.2

    /// Smaller movements for calmer songs.
    public func softened(_ punch: Double) -> Motion {
        let k = 0.3 + 0.7 * min(1, max(0, punch))
        var result = self
        result.x *= k
        result.y *= k
        result.scale = 1 + (scale - 1) * k
        return result
    }

    /// Only fall, rise, shake and grow move bubbles; the others are drawn by the view.
    public static func of(_ effect: Effect, elapsed: Double) -> Motion {
        guard elapsed >= 0, elapsed < duration else { return .none }
        let p = elapsed / duration
        var motion = Motion()
        switch effect {
        case .fall:
            // Drop fast, bounce twice, then climb back into place.
            if p < 0.3 {
                motion.y = 70 * pow(p / 0.3, 2)
            } else if p < 0.7 {
                let q = (p - 0.3) / 0.4
                motion.y = 70 - 28 * abs(sin(q * .pi * 2)) * (1 - q)
            } else {
                let q = (p - 0.7) / 0.3
                motion.y = 70 * (1 - q * q * (3 - 2 * q))
            }
        case .rise:
            motion.y = -50 * sin(p * .pi)
        case .shake:
            motion.x = 12 * sin(p * .pi * 14) * (1 - p)
        case .grow:
            motion.scale = 1 + 0.35 * sin(p * .pi)
        case .burn, .rain, .glow, .spin, .shatter, .love:
            break
        }
        return motion
    }
}
