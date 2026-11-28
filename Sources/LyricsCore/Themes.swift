import Foundation

public enum Theme: String, CaseIterable, Sendable {
    case messages = "Messages"
    case kinetic = "Kinetic stack"
    case constellation = "Constellation"
    case lens = "Lens stack"
    case wall = "Word wall"
    case terminal = "Terminal"
    case tree = "Growing vine"
    case web = "Silk web"
    case notices = "Notifications"
    case payments = "Pay day"
    case walk = "Map walk"
    case flight = "Fly-through"
    case tunnel = "Tunnel"
    case orbit = "Orbit"
    case skyline = "Night drive"

    /// Styles drawn as one picture each frame.
    public var drawsOnGPU: Bool {
        switch self {
        case .tunnel, .orbit, .skyline, .tree, .web, .constellation: true
        default: false
        }
    }

    /// Styles that draw on their own dark stage.
    public var wantsDarkStage: Bool {
        switch self {
        case .lens, .wall, .terminal, .tree, .web, .flight, .tunnel, .orbit, .skyline: true
        case .messages, .kinetic, .constellation, .notices, .payments, .walk: false
        }
    }

    private static let skyWords: Set<String> = [
        "star", "stars", "sky", "moon", "night", "space", "galaxy", "satellite", "universe", "heaven", "dream", "dreams",
    ]

    /// Sky songs become constellations, fast or loud songs kinetic type, the rest messages.
    public static func automatic(features: SongFeatures, lines: [LyricLine]) -> Theme {
        let words = lines.flatMap(\.words)
        let sky = words.filter { skyWords.contains($0.text.lowercased().trimmingCharacters(in: .punctuationCharacters)) }
        if sky.count >= 4 && Double(sky.count) / Double(max(1, words.count)) > 0.015 { return .constellation }
        // Loud songs alternate between the two big type styles, steadily per song.
        if Intensity.of(features: features, lines: lines) > 0.75 { return lines.count.isMultiple(of: 2) ? .kinetic : .lens }
        return .messages
    }
}

public enum Beat {
    /// 1 on each beat, fading to 0. Rate only: where beats fall is unknown.
    public static func pulse(at time: Double, tempo: Double?) -> Double {
        guard let tempo, tempo > 0, time >= 0 else { return 0 }
        return pow(1 - (time * tempo / 60).truncatingRemainder(dividingBy: 1), 3)
    }
}

/// Every word of a song in order, for themes that show words rather than lines.
public struct WordTrack: Equatable, Sendable {
    public struct Star: Equatable, Sendable {
        public var word: Word
        public var section: Int
        /// Position in a unit square.
        public var x: Double
        public var y: Double
    }

    public static let starsPerSection = 12

    public let stars: [Star]

    public var words: [Word] { stars.map(\.word) }

    public init(lines: [LyricLine]) {
        var result: [Star] = []
        var section = 0, count = 0, broke = false
        var order = Array(0..<Self.starsPerSection)
        for line in lines {
            if line.words.isEmpty { broke = count > 0; continue }
            // A new sky after a break, or when the next line would not fit.
            if broke || (count > 0 && count + line.words.count > Self.starsPerSection) {
                section += 1
                count = 0
                broke = false
            }
            for word in line.words {
                if count == Self.starsPerSection { section += 1; count = 0 }
                if count == 0 { order = Self.shuffled(seed: section) }
                // A jittered 4 by 3 grid keeps words apart.
                let cell = order[count]
                let jitterX = Self.noise(section * 31 + cell) - 0.5
                let jitterY = Self.noise(section * 57 + cell + 7) - 0.5
                result.append(Star(word: word, section: section,
                                   x: (Double(cell % 4) + 0.5 + jitterX * 0.45) / 4,
                                   y: (Double(cell / 4) + 0.5 + jitterY * 0.45) / 3))
                count += 1
            }
        }
        stars = result
    }

    /// The words of one section, up to the latest started word at `time`.
    public func section(at time: Double) -> (shown: [Star], all: [Star])? {
        guard let now = index(at: time) else { return nil }
        let number = stars[now].section
        return (stars[...now].filter { $0.section == number }, stars.filter { $0.section == number })
    }

    /// Index of the latest word started at `time`.
    public func index(at time: Double) -> Int? {
        var low = 0, high = stars.count
        while low < high {
            let mid = (low + high) / 2
            if stars[mid].word.start <= time { low = mid + 1 } else { high = mid }
        }
        return low > 0 ? low - 1 : nil
    }

    /// A repeatable pseudo-random number from 0 to 1.
    public static func noise(_ n: Int) -> Double {
        let x = sin(Double(n) * 12.9898 + 4.1414) * 43758.5453
        return x - floor(x)
    }

    private static func shuffled(seed: Int) -> [Int] {
        (0..<starsPerSection).sorted { noise(seed * 101 + $0) < noise(seed * 101 + $1) }
    }
}

/// A symbol to show beside a concrete word.
public enum WordIcon {
    private static let table: [String: String] = {
        let groups = [
            "car.fill": "car drive driving ride", "heart.fill": "love heart hearts", "flame.fill": "fire burn flame",
            "cloud.rain.fill": "rain storm tears cry", "star.fill": "star stars", "moon.fill": "moon night tonight",
            "sun.max.fill": "sun summer", "house.fill": "home house", "phone.fill": "phone call calling calls",
            "eye.fill": "eyes eye see look", "airplane": "fly plane flying", "clock.fill": "time minute forever clock", "hourglass": "wait waiting slow",
            "figure.walk": "walk walking gone leaving", "hand.raised.fill": "stop hold", "mouth.fill": "say said talk tell",
            "snowflake": "cold ice winter", "leaf.fill": "leaves leaf tree spring", "crown.fill": "king queen crown",
            "sparkles": "magic shine bright", "key.fill": "key open", "lock.fill": "lock locked close",
            "wind": "wind air breathe", "mountain.2.fill": "mountain high climb", "bell.fill": "ring bells",
            "music.note": "song sing music", "bolt.fill": "light lightning electric", "drop.fill": "water ocean sea",
            "bed.double.fill": "sleep bed dream", "dollarsign.circle.fill": "money cash",
        ]
        var result: [String: String] = [:]
        for (symbol, words) in groups {
            for word in words.split(separator: " ") { result[String(word)] = symbol }
        }
        return result
    }()

    public static func symbol(for word: String) -> String? {
        table[word.lowercased().trimmingCharacters(in: CharacterSet.letters.inverted)]
    }
}
