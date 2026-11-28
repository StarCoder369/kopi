import Foundation

/// A small 3D world for words. Words hang along a path that winds in every direction, and the
/// camera swings from one to the next: turning, climbing, diving, rolling and circling.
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

    public static func station(_ index: Int) -> Station {
        let n = Double(index)
        // Broad, gentle sweeps sideways and up and down while moving onward. Neighbors stay close
        // enough that a quick hop between them still reads as a camera move.
        let point = Point(9 * sin(n * 0.57) + 1.5 * sin(n * 1.9), 5 * sin(n * 0.46 + 1) + 1 * cos(n * 1.6),
                          n * 5.5 + 3 * sin(n * 0.47))
        return Station(point: point, yaw: 0.62 * sin(n * 1.17) + 0.15 * sin(n * 2.9),
                       pitch: 0.3 * sin(n * 0.91 + 2))
    }

    /// The camera reaches a word this long after it is sung.
    public static let lag = 0.22
    /// It always has at least this long between two arrivals, so it never teleports.
    static let shortest = 0.34

    /// Words sung closer together than this share a stop, stacked one under the other, so the
    /// camera moves once for a quick phrase instead of lurching after every syllable.
    public static let crowd = 0.45
    /// Height between stacked words.
    public static let line = 2.4

    /// Which stop and which line of it each word takes, and when each stop is first sung.
    public static func stops(_ starts: [Double]) -> (words: [(stop: Int, line: Int)], times: [Double]) {
        var words: [(stop: Int, line: Int)] = [], times: [Double] = []
        var line = 0
        for start in starts {
            if let first = times.last, start - first < crowd {
                line += 1
            } else {
                times.append(start)
                line = 0
            }
            words.append((times.count - 1, line))
        }
        return (words, times)
    }

    /// When the camera gets to each stop.
    public static func arrivals(_ starts: [Double]) -> [Double] {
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
        // Long moves whip: slow away, very quick through the middle, soft landing. Short hops use a
        // gentler curve, since the same whip squeezed into a moment looks like a cut.
        let whip = p < 0.5 ? 4 * pow(p, 3) : 1 - pow(-2 * p + 2, 3) / 2
        let glide = p * p * (3 - 2 * p)
        let sharp = min(1, max(0, (length - 0.4) / 0.5))
        let eased = glide + (whip - glide) * sharp
        let to = pose(index, time: time, energy: energy)
        var from = pose(max(0, index - 1), time: time, energy: energy)
        if index == 0 { from.range += 9 }
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * eased }

        // Mid-flight the camera pulls out, banks into the turn and swings wide. A short hop swings less.
        let arc = sin(p * .pi) * min(1, length / max(0.001, travel))
        let side = to.target.x - from.target.x
        return Camera(target: .mix(from.target, to.target, eased),
                      yaw: mix(from.yaw, to.yaw) + arc * 0.4 * energy * sin(Double(index) * 2.4),
                      pitch: mix(from.pitch, to.pitch) - arc * 0.2 * energy * cos(Double(index) * 1.7),
                      roll: mix(from.roll, to.roll) - arc * max(-1, min(1, side / 10)) * (0.12 + 0.3 * energy),
                      range: mix(from.range, to.range) + arc * (1.5 + 4.5 * energy))
    }

    /// Facing a word, while circling, craning, rolling and breathing in and out around it.
    static func pose(_ index: Int, time: Double, energy: Double) -> Camera {
        let station = station(index)
        let amount = 0.3 + 0.7 * energy
        return Camera(target: station.point,
                      yaw: station.yaw + 0.42 * amount * sin(time * 0.62),
                      pitch: station.pitch + 0.26 * amount * sin(time * 0.47 + 1.3),
                      roll: 0.16 * amount * sin(time * 0.39 + 0.4),
                      range: distance + 1.6 * amount * sin(time * 0.53 + 2))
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
