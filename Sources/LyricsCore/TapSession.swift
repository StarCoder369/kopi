import Foundation

/// The user taps as each word (or each line) is sung, and those moments replace the guessed times.
public struct TapSession: Sendable {
    public enum Unit: String, Sendable, CaseIterable {
        case words = "Every word"
        case lines = "Each line"
    }

    /// A tap lands a little after the sound it answers.
    public static let reaction = 0.08
    /// A word never stays lit longer than this after it starts.
    static let longestWord = 4.0

    public struct Target: Equatable, Sendable {
        public var line: Int
        public var word: Int

        public init(line: Int, word: Int) {
            self.line = line
            self.word = word
        }
    }

    public let original: [LyricLine]
    public let unit: Unit
    public let targets: [Target]
    /// Tapped moments, for targets from `first` onward.
    public private(set) var times: [Double] = []
    public let first: Int

    /// Starts at the first thing still to be sung at `position`.
    public init(lines: [LyricLine], unit: Unit, from position: Double) {
        original = lines
        self.unit = unit
        let all = lines.indices.flatMap { l -> [Target] in
            let count = lines[l].words.count
            return count == 0 ? [] : (unit == .lines ? [Target(line: l, word: 0)]
                                     : (0..<count).map { Target(line: l, word: $0) })
        }
        targets = all
        first = all.firstIndex { lines[$0.line].words[$0.word].start >= position - 0.3 } ?? all.count
    }

    /// What the next tap will time, or nil when everything is done.
    public var next: Target? {
        let index = first + times.count
        return index < targets.count ? targets[index] : nil
    }

    public var done: Int { times.count }
    public var remaining: Int { targets.count - first - times.count }

    public mutating func tap(at position: Double) {
        guard next != nil else { return }
        // Taps always move forward.
        times.append(max(position - Self.reaction, (times.last ?? -1) + 0.05))
    }

    public mutating func undo() {
        if !times.isEmpty { times.removeLast() }
    }

    /// The lines with tapped times. Anything not tapped keeps its length, moved by the latest correction.
    public func result() -> [LyricLine] {
        var tapped: [Int: [Int: Double]] = [:]
        for (offset, time) in times.enumerated() {
            let target = targets[first + offset]
            tapped[target.line, default: [:]][target.word] = time
        }

        var lines = original
        var shift = 0.0
        let startLine = first < targets.count ? targets[first].line : lines.count
        for l in lines.indices where l >= startLine && !times.isEmpty {
            for w in lines[l].words.indices {
                let word = original[l].words[w]
                let start = tapped[l]?[w] ?? word.start + shift
                if tapped[l]?[w] != nil { shift = start - word.start }
                lines[l].words[w].start = start
                lines[l].words[w].end = start + (word.end - word.start)
            }
            lines[l].start = lines[l].words.first?.start ?? original[l].start + shift
        }
        guard !times.isEmpty else { return lines }

        // Keep time moving forward, and let each word last until the next begins.
        var latest = 0.0
        for l in lines.indices {
            for w in lines[l].words.indices {
                lines[l].words[w].start = max(lines[l].words[w].start, latest)
                latest = lines[l].words[w].start + 0.01
            }
            if let word = lines[l].words.first { lines[l].start = word.start }
            else { lines[l].start = max(lines[l].start, latest) }
        }
        let starts = lines.flatMap { $0.words.map(\.start) }
        var index = 0
        for l in lines.indices {
            for w in lines[l].words.indices {
                let start = lines[l].words[w].start
                let following = index + 1 < starts.count ? starts[index + 1] : start + Self.longestWord
                if tapped[l] != nil, unit == .words {
                    lines[l].words[w].end = min(following, start + Self.longestWord)
                } else {
                    lines[l].words[w].end = max(start, min(lines[l].words[w].end, following))
                }
                index += 1
            }
            // With only the line tapped, spread its words again up to the next line.
            if unit == .lines, tapped[l] != nil {
                // By position, not by equality: a repeated line can look exactly like an earlier one.
                let after = lines.indices.first { $0 > l && !lines[$0].words.isEmpty }
                    .map { tapped[$0]?[0] ?? lines[$0].start } ?? lines[l].start + 6
                lines[l].words = LRCParser.words(in: lines[l].text, from: lines[l].start, to: after)
            }
        }
        return lines
    }
}

/// Timing the user tapped in, kept for good (not a cache).
public struct TimingStore: Sendable {
    private let directory: URL

    public init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Kopi/timing", isDirectory: true)
    }

    private func file(_ track: Track) -> URL {
        directory.appendingPathComponent(DiskCache.file("tapped", track).lastPathComponent)
    }

    public func lines(for track: Track) -> [LyricLine]? {
        (try? Data(contentsOf: file(track))).flatMap { try? JSONDecoder().decode([LyricLine].self, from: $0) }
    }

    public func save(_ lines: [LyricLine], for track: Track) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(lines).write(to: file(track), options: .atomic)
    }

    public func remove(for track: Track) {
        try? FileManager.default.removeItem(at: file(track))
    }
}
