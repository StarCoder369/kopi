import Foundation

public struct Bubble: Equatable, Sendable, Identifiable {
    public var id: Int
    public var line: LyricLine
    public var isReply: Bool
    /// Set when the line arrives as a map card.
    public var place: Place?
}

/// Turns timed lines into a chat thread.
public struct ChatTimeline: Equatable, Sendable {
    public static let typingLead = 1.4

    public let bubbles: [Bubble]

    /// Cards chosen by theme are at least this far apart.
    public static let cardSpacing = 25.0
    public static let longestRun = 2

    public init(lines: [LyricLine]) {
        var result: [Bubble] = []
        var isReply = false
        var pendingBreak = false
        var lastCard: Double?
        var shown: Set<String> = []
        var run = 0
        for line in lines {
            // An empty line is an instrumental break: the other side speaks next.
            if line.words.isEmpty { pendingBreak = !result.isEmpty; continue }
            // The other side answers after a break, a question, or two lines in a row.
            let asked = result.last?.line.text.hasSuffix("?") == true
            if pendingBreak || asked || run == Self.longestRun {
                isReply.toggle()
                pendingBreak = false
                run = 0
            }
            run += 1
            var place: Place?
            // A newly named city always gets a card. Otherwise the line must be about
            // somewhere, show a place not used yet, and come a while after the last card.
            if let named = Places.named(in: line.text), !shown.contains(named.name) {
                place = named
            } else if line.start - (lastCard ?? -Self.cardSpacing) >= Self.cardSpacing,
                      let themed = Places.about(line.text), !shown.contains(themed.name) {
                place = themed
            }
            if let place {
                lastCard = line.start
                shown.insert(place.name)
            }
            result.append(Bubble(id: result.count, line: line, isReply: isReply, place: place))
        }
        bubbles = result
    }

    /// Counts a bubble among those on its own side, to pick where it lands.
    public func turn(of bubble: Bubble) -> Int {
        bubbles.prefix(bubble.id).reduce(0) { $0 + ($1.isReply == bubble.isReply ? 1 : 0) }
    }

    /// The effect playing on a bubble, and how long it has played.
    public func effect(for bubble: Bubble, at time: Double) -> (effect: Effect, elapsed: Double)? {
        for word in bubble.line.words.reversed() {
            guard let effect = word.effect, time >= word.start else { continue }
            let elapsed = time - word.start
            return elapsed < effect.duration ? (effect, elapsed) : nil
        }
        return nil
    }

    /// A held or trailing last word stops counting as singing after this long.
    static let tail = 1.2
    static let settle = 0.4

    /// 1 while a line is being sung, fading to 0 just after. Beat bumps follow this.
    public func singing(at time: Double) -> Double {
        guard let line = bubbles.last(where: { $0.line.start <= time })?.line, let last = line.words.last else { return 0 }
        let end = min(last.end, last.start + Self.tail)
        return max(0, min(1, 1 - (time - end) / Self.settle))
    }

    /// The thread clears this long after a line, when nothing follows soon.
    static let lingering = 5.0
    /// And takes this long to fade away.
    static let vanishing = 1.4
    /// A silence at least this long ends the conversation: earlier bubbles do not come back.
    static let longGap = 8.0

    /// When a line stops being sung, however long its last word is said to be held.
    private func end(of line: LyricLine) -> Double {
        line.words.last.map { min($0.end, $0.start + Self.tail) } ?? line.start
    }

    /// A blank stretch begins to fade this long after a line, and takes this long to go.
    static let fadeAfter = 4.0
    static let fading = 1.6

    /// How much of a style shows: 1 around singing, 0 through a long blank pause, before the first
    /// line and after the last.
    public func presence(at time: Double) -> Double {
        let count = bubbles.prefix { $0.line.start <= time }.count
        let next = count < bubbles.count ? bubbles[count].line.start : .infinity
        // Back just before the next line.
        let arriving = max(0, min(1, 1 - (next - time) / Self.settle))
        guard count > 0 else { return arriving }
        let line = bubbles[count - 1].line
        // A note really held is still singing, up to a limit.
        let end = line.words.last.map { min($0.end, $0.start + LRCParser.longestHold) } ?? line.start
        guard next - end >= Self.longGap else { return 1 }
        return max(arriving, soft(1 - (time - end - Self.fadeAfter) / Self.fading))
    }

    /// Eases into and out of a fade, so nothing starts or stops abruptly.
    private func soft(_ value: Double) -> Double {
        let t = max(0, min(1, value))
        return t * t * (3 - 2 * t)
    }

    /// How solid the bubbles are: they fade away before a long silence empties the screen.
    public func clearing(at time: Double) -> Double {
        let count = bubbles.prefix { $0.line.start <= time }.count
        guard count > 0 else { return 1 }
        let sung = end(of: bubbles[count - 1].line)
        let next = count < bubbles.count ? bubbles[count].line.start : .infinity
        return next - sung >= Self.longGap ? soft(1 - (time - sung - Self.lingering) / Self.vanishing) : 1
    }

    /// The newest bubbles already being sung, oldest first.
    public func visible(at time: Double, limit: Int = 12) -> [Bubble] {
        let count = bubbles.prefix { $0.line.start <= time }.count
        guard count > 0 else { return [] }
        let quiet = time - end(of: bubbles[count - 1].line)
        let next = count < bubbles.count ? bubbles[count].line.start : .infinity
        // Empty through a long silence, until the typing dots announce the next line.
        if quiet > Self.lingering + Self.vanishing, next - end(of: bubbles[count - 1].line) >= Self.longGap { return [] }
        var first = count - 1
        while first > 0, count - first < limit,
              bubbles[first].line.start - end(of: bubbles[first - 1].line) < Self.longGap { first -= 1 }
        return Array(bubbles[first..<count])
    }

    /// The bubble about to arrive, while typing dots should show.
    public func typing(at time: Double) -> Bubble? {
        guard let next = bubbles.first(where: { $0.line.start > time }),
              next.line.start - time <= Self.typingLead else { return nil }
        return next
    }

    /// Combined motion for a bubble from the words that have started.
    public func motion(for bubble: Bubble, at time: Double) -> Motion {
        // The most recently started effect word wins.
        for word in bubble.line.words.reversed() {
            guard let effect = word.effect, time >= word.start else { continue }
            return Motion.of(effect, elapsed: time - word.start)
        }
        return .none
    }
}
