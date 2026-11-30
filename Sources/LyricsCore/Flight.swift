import Foundation

/// A small 3D world for words. Phrases hang along a path that winds in every direction, and the
/// camera glides from one to the next, easing in and out, then pushes in while it is sung.
public enum Flight {
    public struct Point: Equatable, Sendable {
        public var x, y, z: Double
        public init(_ x: Double, _ y: Double, _ z: Double) { (self.x, self.y, self.z) = (x, y, z) }

        public static func mix(_ a: Point, _ b: Point, _ t: Double) -> Point {
            Point(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t)
        }
    }

    /// Where a word hangs and the direction it is best read from.
    public struct Station: Equatable, Sendable {
        public var point: Point
        public var yaw: Double
        public var pitch: Double
    }

    /// The camera circles `target`: turned by yaw and pitch, tilted by roll, `range` away.
    public struct Camera: Equatable, Sendable {
        public var target: Point
        public var yaw, pitch, roll, range: Double

        public var position: Point {
            Point(target.x - sin(yaw) * cos(pitch) * range, target.y - sin(pitch) * range,
                  target.z - cos(yaw) * cos(pitch) * range)
        }
    }

    public static let distance = 8.0

    /// How the camera gets from one phrase to the next.
    public enum Move: Sendable { case right, left, drop, deeper }

    /// A round of moves: across, down, into the distance, down, back across, onward.
    private static let round: [Move] = [.right, .drop, .deeper, .drop, .left, .deeper]

    /// The move that arrives at a phrase.
    public static func move(into index: Int) -> Move { round[max(0, index - 1) % round.count] }

    private static func stride(_ move: Move) -> Point {
        switch move {
        case .right: Point(14, 0, 1.5)
        case .left: Point(-14, 0, 1.5)
        case .drop: Point(0, 13, 0)
        case .deeper: Point(1.5, 0, 13)
        }
    }

    public static func station(_ index: Int) -> Station {
        let count = max(0, index)
        let whole = Double(count / round.count)
        var x = 0.0, y = 0.0, z = 0.0
        for (position, move) in round.enumerated() {
            let times = whole + (position < count % round.count ? 1 : 0)
            let step = stride(move)
            x += step.x * times
            y += step.y * times
            z += step.z * times
        }
        // Mostly square on, so moves read as flat motion; a slight turn after going deeper.
        let turned = count > 0 && move(into: count) == .deeper
        let n = Double(count)
        return Station(point: Point(x, y, z), yaw: (turned ? 0.24 : 0.07) * sin(n * 1.7),
                       pitch: 0.06 * sin(n * 0.91 + 2))
    }

    /// The camera reaches a phrase this long after it begins.
    public static let lag = 0.18
    /// It always has at least this long between two arrivals, so it never teleports.
    static let shortest = 0.34

    /// A phrase stays together at least this long, so the camera moves in unhurried strides.
    public static let hold = 1.2
    /// A pause this long between words starts a new phrase.
    static let breath = 0.7
    /// A phrase this long moves on as soon as it has been held long enough.
    static let most = 4

    /// The words in one phrase, in order.
    public static func members(of stop: Int, in words: [(stop: Int, line: Int)]) -> [Int] {
        words.indices.filter { words[$0].stop == stop }
    }

    /// Which phrase and which line of it each word takes, and when each phrase begins.
    public static func stops(_ starts: [Double]) -> (words: [(stop: Int, line: Int)], times: [Double]) {
        var words: [(stop: Int, line: Int)] = [], times: [Double] = []
        var line = 0, previous = 0.0
        for start in starts {
            if let first = times.last, start - first < hold || (line + 1 < most && start - previous < breath) {
                line += 1
            } else {
                times.append(start)
                line = 0
            }
            words.append((times.count - 1, line))
            previous = start
        }
        return (words, times)
    }

    /// The camera sets off this long before a phrase is sung.
    public static let lead = 0.3

    /// How long a move takes: unhurried on calm songs, quicker on intense ones.
    public static func travel(energy: Double) -> Double { 1.35 - 0.35 * energy }

    /// A long, soft start and a long, soft landing: no speed, pull or jolt at either end.
    public static func ease(_ t: Double) -> Double {
        let p = min(1, max(0, t))
        return p * p * p * p * (35 + p * (-84 + p * (70 - 20 * p)))
    }

    /// When the camera gets to each stop, `lag` after its phrase begins.
    public static func arrivals(_ starts: [Double], lag: Double = Flight.lag) -> [Double] {
        var last = -Double.infinity
        return starts.map { start in
            last = max(start + lag, last + shortest)
            return last
        }
    }

    /// The camera at `time`. It is one continuous path: it waits near a word, sets off just in time
    /// for the next, and keeps drifting throughout, however quickly or slowly the words come.
    public static func camera(at time: Double, arrivals: [Double], travel: Double, energy: Double) -> Camera {
        guard !arrivals.isEmpty else { return pose(0, time: time, energy: energy) }
        // The latest move that has begun.
        func departure(_ index: Int) -> Double {
            max(index > 0 ? arrivals[index - 1] : -.infinity, arrivals[index] - travel)
        }
        var low = 0, high = arrivals.count
        while low < high {
            let mid = (low + high) / 2
            if departure(mid) <= time { low = mid + 1 } else { high = mid }
        }
        let index = max(0, low - 1)
        let begin = departure(index), length = max(0.001, arrivals[index] - begin)
        let p = min(1, max(0, (time - begin) / length))
        let eased = ease(p)
        // While resting on a phrase the camera keeps pushing in, until it leaves again.
        func push(_ i: Int) -> Double { min(1.1, max(0, time - arrivals[i]) * 0.4) * (0.4 + 0.6 * energy) }
        var to = pose(index, time: time, energy: energy)
        to.range -= push(index)
        var from = pose(max(0, index - 1), time: time, energy: energy)
        if index == 0 { from.range += 9 } else { from.range -= push(index - 1) }
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * eased }

        // Mid-flight the camera pulls out, and swings so that near and far things slide apart.
        let arc = pow(sin(eased * .pi), 2)
        let side = max(-1, min(1, (to.target.x - from.target.x) / 12))
        let down = max(-1, min(1, (to.target.y - from.target.y) / 12))
        return Camera(target: .mix(from.target, to.target, eased),
                      yaw: mix(from.yaw, to.yaw) + arc * side * (0.18 + 0.14 * energy),
                      pitch: mix(from.pitch, to.pitch) + arc * down * (0.12 + 0.1 * energy),
                      roll: mix(from.roll, to.roll) - arc * side * (0.03 + 0.07 * energy),
                      range: mix(from.range, to.range) + arc * (2.5 + 2 * energy))
    }

    /// Facing a phrase, while circling, craning and breathing slowly around it.
    static func pose(_ index: Int, time: Double, energy: Double) -> Camera {
        let station = station(index)
        let amount = 0.3 + 0.7 * energy
        return Camera(target: station.point,
                      yaw: station.yaw + 0.26 * amount * sin(time * 0.5),
                      pitch: station.pitch + 0.14 * amount * sin(time * 0.37 + 1.3),
                      roll: 0.07 * amount * sin(time * 0.31 + 0.4),
                      range: distance + 0.8 * amount * sin(time * 0.43 + 2))
    }

    /// Screen position (in units of half the view height, from the centre) and size factor.
    /// Nil for anything behind the camera.
    public static func project(_ point: Point, _ camera: Camera) -> (x: Double, y: Double, scale: Double, depth: Double)? {
        let eye = camera.position
        let dx = point.x - eye.x, dy = point.y - eye.y, dz = point.z - eye.z
        let x = dx * cos(camera.yaw) - dz * sin(camera.yaw)
        let ahead = dx * sin(camera.yaw) + dz * cos(camera.yaw)
        let y = dy * cos(camera.pitch) - ahead * sin(camera.pitch)
        let z = dy * sin(camera.pitch) + ahead * cos(camera.pitch)
        guard z > 0.6 else { return nil }
        let scale = distance / z
        let flat = (x: x * scale / 5, y: y * scale / 5)
        return (flat.x * cos(camera.roll) - flat.y * sin(camera.roll),
                flat.x * sin(camera.roll) + flat.y * cos(camera.roll), scale, z)
    }
}
