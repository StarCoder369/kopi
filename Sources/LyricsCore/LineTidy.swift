import Foundation

/// Cleans up lyrics from any source before they are shown.
public enum LineTidy {
    /// A bracketed note typed among the lyrics, such as a section name. Nobody sings it.
    private static let note = "^[(\\[（【{]\\s*((instrumental|guitar|piano|sax(ophone)?|drum|synth)\\s+)?"
        + "(transition|intro|outro|verse|chorus|pre[- ]?chorus|post[- ]?chorus|bridge|hook|refrain|interlude|instrumental|solo)"
        + "(\\s+(break|solo))?(\\s+to\\s[^()\\[\\]]*|\\s*([0-9]+|[ivx]+))?(\\s*[:：x×-][^()\\[\\]]*)?\\s*[)\\]）】}]$"

    public static func isNote(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespaces)
            .range(of: note, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Movements given in turn to lines with no effect word of their own.
    static let fillers: [Effect] = [.glow, .grow, .rise, .shake]

    /// Turns notes into the breaks they mark, and makes sure something happens on every line:
    /// a line without an effect word gives one to its longest word.
    public static func prepare(_ lines: [LyricLine]) -> [LyricLine] {
        var given = 0
        return lines.map { line in
            if isNote(line.text) { return LyricLine(start: line.start, text: "", words: []) }
            guard !line.words.isEmpty, !line.words.contains(where: { $0.effect != nil }) else { return line }
            var longest = line.words.count - 1
            for (index, word) in line.words.enumerated()
            where word.end - word.start > line.words[longest].end - line.words[longest].start {
                longest = index
            }
            var result = line
            result.words[longest].effect = fillers[given % fillers.count]
            given += 1
            return result
        }
    }
}
