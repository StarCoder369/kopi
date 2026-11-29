import Foundation

/// The trip a map card makes: the location dot hops along the route in time with the music.
public struct Journey: Equatable, Sendable {
    public var start: Double
    public var duration: Double
    /// When each hop begins. The last hop reaches the destination.
    public var steps: [Double]

    public init(start: Double, duration: Double, steps: [Double]) {
        self.start = start
        self.duration = duration
        self.steps = steps
    }

    /// 0 at the card's line, 1 on arrival. Rests between hops; `hop` is how long each takes.
    public func progress(at time: Double, hop: Double = 0.16) -> Double {
        guard !steps.isEmpty else { return 0 }
        let moved = steps.reduce(0.0) { total, step in
            let p = min(1, max(0, (time - step) / hop))
            return total + 1 - pow(1 - p, 3)
        }
        return moved / Double(steps.count)
    }

    /// 1 as a hop starts, fading.
    public func kick(at time: Double) -> Double {
        guard let last = steps.last(where: { $0 <= time }) else { return 0 }
        return exp(-6 * (time - last))
    }
}

public extension ChatTimeline {
    /// Hops on the beat when the tempo is known, otherwise on each sung word.
    func journey(for bubble: Bubble, tempo: Double? = nil) -> Journey {
        let start = bubble.line.start
        let next = bubbles.dropFirst(bubble.id + 1).first?.line.start ?? start + 5
        let duration = min(8, max(3, next - start + 0.8))
        let end = start + duration

        var steps: [Double] = []
        if let tempo, tempo.isMusicalTempo {
            var beat = 60 / tempo
            // Very fast tempos hop every other beat.
            if beat < 0.38 { beat *= 2 }
            // Beats counted from the start of the song, matching the other pulses.
            var time = (start / beat).rounded(.up) * beat
            while time < end { steps.append(time); time += beat }
        } else {
            for word in bubbles.dropFirst(bubble.id).prefix(3).flatMap(\.line.words)
            where word.start < end && word.start - (steps.last ?? -1) >= 0.3 {
                steps.append(word.start)
            }
        }
        // At least a few hops, evenly spread, for sparse lines.
        if steps.count < 3 { steps = (0..<4).map { start + duration * Double($0) / 4 } }
        return Journey(start: start, duration: duration, steps: steps)
    }
}

/// How a word looks `age` seconds after it is sung: it jumps up, overshoots and settles.
public struct Pop: Equatable, Sendable {
    public var scale = 1.0
    /// In text sizes, downward.
    public var drop = 0.0
    /// In text sizes.
    public var blur = 0.0
    public var opacity = 1.0

    public init(scale: Double = 1, drop: Double = 0, blur: Double = 0, opacity: Double = 1) {
        self.scale = scale
        self.drop = drop
        self.blur = blur
        self.opacity = opacity
    }

    /// Words begin slightly early so they are readable on the beat.
    public static let lead = 0.08
    public static let duration = 0.36

    /// Blends from a soft fade (punch 0) to the full jump (punch 1).
    public static func at(_ age: Double, punch: Double) -> Pop {
        let soft = min(1, max(0, age / 0.5))
        let eased = soft * soft * (3 - 2 * soft)
        let calm = Pop(scale: 1, drop: 0.16 * (1 - eased), blur: 0.08 * (1 - eased), opacity: eased)
        let hard = at(age)
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * min(1, max(0, punch)) }
        return Pop(scale: mix(calm.scale, hard.scale), drop: mix(calm.drop, hard.drop),
                   blur: mix(calm.blur, hard.blur), opacity: mix(calm.opacity, hard.opacity))
    }

    public static func at(_ age: Double) -> Pop {
        if age < 0 { return Pop(scale: 0.6, drop: 0.5, blur: 0.25, opacity: 0) }
        if age >= duration { return Pop() }
        let rise = min(1, age / 0.13)
        let eased = 1 - pow(1 - rise, 3)
        let settle = max(0, (age - 0.13) / (duration - 0.13))
        let scale = age < 0.13 ? 0.6 + 0.62 * eased : 1.22 - 0.22 * settle * settle * (3 - 2 * settle)
        return Pop(scale: scale, drop: 0.5 * (1 - eased), blur: 0.25 * (1 - eased),
                   opacity: min(1, age / 0.07))
    }
}

public enum Bounce {
    /// A glide with no overshoot at punch 0, the spring at punch 1.
    public static func arrival(_ age: Double, punch: Double) -> Double {
        let p = min(1, max(0, age / 0.7))
        let glide = 1 - pow(1 - p, 3)
        return glide + (arrival(age) - glide) * min(1, max(0, punch))
    }

    /// A spring from 0 to 1 that overshoots a little, `age` seconds after something appears.
    public static func arrival(_ age: Double) -> Double {
        guard age > 0 else { return 0 }
        guard age < 1 else { return 1 }
        return 1 - exp(-9 * age) * cos(13 * age)
    }
}

/// The point a fraction of the way along a path, and the path walked so far.
public enum Route {
    public static func walked(_ points: [CGPoint], fraction: Double) -> [CGPoint] {
        guard points.count > 1 else { return points }
        let lengths = zip(points, points.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }
        var left = lengths.reduce(0, +) * min(1, max(0, fraction))
        var result = [points[0]]
        for (index, length) in lengths.enumerated() {
            let a = points[index], b = points[index + 1]
            if left >= length {
                result.append(b)
                left -= length
            } else {
                let t = length > 0 ? left / length : 0
                result.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
                break
            }
        }
        return result
    }
}
