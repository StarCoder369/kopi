import Foundation

/// How hard the visuals should move for a song: 0 is calm and smooth, 1 is full punch.
public enum Intensity {
    private static func ramp(_ value: Double, _ low: Double, _ high: Double) -> Double {
        min(1, max(0, (value - low) / (high - low)))
    }

    /// Sung words per second. Long instrumental gaps are not counted.
    public static func pace(of lines: [LyricLine]) -> Double? {
        var words = 0, seconds = 0.0
        for (line, next) in zip(lines, lines.dropFirst()) where !line.words.isEmpty {
            words += line.words.count
            seconds += min(6, max(0, next.start - line.start))
        }
        return seconds > 5 ? Double(words) / seconds : nil
    }

    /// Uses whatever is known: measured energy, tempo, and how fast the words come.
    public static func of(features: SongFeatures, lines: [LyricLine]) -> Double {
        let pace = pace(of: lines).map { ramp($0, 1.5, 3.5) }
        var tempo = features.tempo
        // Slow songs are often reported at double speed.
        if let t = tempo, t > 140, (features.energy ?? pace ?? 0.5) < 0.5 { tempo = t / 2 }
        let speed = tempo.map { ramp($0, 80, 140) }

        // Weighted blend of the parts that exist.
        let parts: [(Double?, Double)] = [(features.energy.map { ramp($0, 0.35, 0.85) }, 0.6),
                                          (speed, 0.2), (pace, 0.2)]
        let known = parts.compactMap { part in part.0.map { ($0, part.1) } }
        let total = known.reduce(0) { $0 + $1.1 }
        // With nothing to go on, lean calm.
        return total > 0 ? known.reduce(0) { $0 + $1.0 * $1.1 } / total : 0.35
    }

    public static func name(_ value: Double) -> String {
        value < 0.34 ? "calm" : value < 0.67 ? "medium" : "intense"
    }
}
