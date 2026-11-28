import Foundation

/// The standout color of a picture, for tinting a song's visuals.
public enum Palette {
    public struct HSB: Equatable, Sendable {
        public var hue: Double
        public var saturation: Double
        public var brightness: Double
    }

    /// Takes red, green, blue triples from 0 to 1. Nil for black, white or gray pictures.
    public static func accent(of pixels: [(Double, Double, Double)]) -> HSB? {
        var weight = [Double](repeating: 0, count: 24)
        var hueSum = weight, satSum = weight
        for (r, g, b) in pixels {
            let high = max(r, g, b), low = min(r, g, b), range = high - low
            guard high > 0.15, range / high > 0.22 else { continue }
            var hue = high == r ? (g - b) / range : high == g ? 2 + (b - r) / range : 4 + (r - g) / range
            hue = (hue / 6 + 1).truncatingRemainder(dividingBy: 1)
            let strength = range / high * high
            let bucket = min(23, Int(hue * 24))
            weight[bucket] += strength
            hueSum[bucket] += hue * strength
            satSum[bucket] += range / high * strength
        }
        guard let best = weight.indices.max(by: { weight[$0] < weight[$1] }),
              weight[best] > Double(pixels.count) * 0.008 else { return nil }
        // Brightened so it glows on a dark screen.
        return HSB(hue: hueSum[best] / weight[best],
                   saturation: min(0.85, max(0.5, satSum[best] / weight[best])), brightness: 1)
    }
}
