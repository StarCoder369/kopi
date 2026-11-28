import Foundation

/// Parses line-timed LRC text and estimates a time span for every word.
public enum LRCParser {
    public static func parse(_ lrc: String, trackDuration: Double) -> [LyricLine] {
        var offset = 0.0
        var entries: [(time: Double, text: String)] = []

        for raw in lrc.split(whereSeparator: \.isNewline) {
            var rest = Substring(raw.trimmingCharacters(in: .whitespaces))
            var times: [Double] = []
            while rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<close]
                if let time = seconds(from: tag) {
                    times.append(time)
                } else if tag.lowercased().hasPrefix("offset:"),
                          let ms = Double(tag.dropFirst(7).trimmingCharacters(in: .whitespaces)) {
                    offset = ms / 1000
                }
                rest = rest[rest.index(after: close)...]
            }
            // Drop inline word tags such as <00:12.30>.
            let text = rest
                .replacingOccurrences(of: "<[0-9:.]+>", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
            for time in times { entries.append((time, text)) }
        }

        // A positive LRC offset means the lyrics should appear sooner.
        let sorted = entries
            .map { (time: max(0, $0.time - offset), text: $0.text) }
            .sorted { $0.time < $1.time }

        return sorted.enumerated().map { index, entry in
            let next = index + 1 < sorted.count
                ? sorted[index + 1].time
                : max(trackDuration, entry.time + 4)
            return LyricLine(start: entry.time, text: entry.text,
                             words: words(in: entry.text, from: entry.time, to: next))
        }
    }

    static func seconds(from tag: Substring) -> Double? {
        let parts = tag.split(separator: ":")
        guard parts.count == 2, let minutes = Int(parts[0]), let secs = Double(parts[1]) else { return nil }
        return Double(minutes) * 60 + secs
    }

    /// Splits the sung part of a line across its words in proportion to syllables.
    static func words(in text: String, from start: Double, to end: Double) -> [Word] {
        let tokens = text.split(separator: " ").map(String.init)
        guard !tokens.isEmpty else { return [] }
        let weights = tokens.map { Double(syllables(in: $0)) }
        let available = max(0, end - start)
        // Ordinary singing pace for every word.
        var lengths = weights.map { $0 * secondsPerSyllable }
        let spoken = lengths.reduce(0, +)
        if spoken >= available {
            lengths = lengths.map { $0 * available / spoken }
        } else {
            // Singers tend to hold the last word of a line: it takes the spare time,
            // up to a limit so an instrumental gap is not treated as one long note.
            lengths[lengths.count - 1] += min(available * 0.95 - spoken, longestHold).clamped
        }

        var cursor = start
        return zip(tokens, lengths).map { token, length in
            defer { cursor += length }
            return Word(text: token, start: cursor, end: cursor + length,
                        effect: Effect.tag(for: token))
        }
    }

    static let secondsPerSyllable = 0.3
    static let longestHold = 4.0

    static func syllables(in word: String) -> Int {
        var count = 0
        var inVowel = false
        var wide = 0
        let vowels = "aeiouyàáâäèéêëìíîïòóôöùúûü".unicodeScalars
        for scalar in word.lowercased().unicodeScalars {
            // CJK and Hangul characters are about one syllable each.
            if scalar.value >= 0x3040 { wide += 1; continue }
            let vowel = vowels.contains(scalar)
            if vowel && !inVowel { count += 1 }
            inVowel = vowel
        }
        return max(1, count + wide)
    }
}

public extension Array where Element == LyricLine {
    /// Index of the line being sung at `time`, or nil before the first line.
    func activeIndex(at time: Double) -> Int? {
        var low = 0, high = count
        while low < high {
            let mid = (low + high) / 2
            if self[mid].start <= time { low = mid + 1 } else { high = mid }
        }
        return low > 0 ? low - 1 : nil
    }
}

private extension Double {
    /// Never negative.
    var clamped: Double { Swift.max(0, self) }
}
