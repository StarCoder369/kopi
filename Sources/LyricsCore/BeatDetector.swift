import Foundation

/// Finds sudden jumps in loudness within one frequency band.
struct OnsetBand {
    private let lowCut: Float
    private let highCut: Float
    private var low1: Float = 0, low2: Float = 0, slow: Float = 0
    private var energy: Float = 0
    private var previous: Float = -20
    private var history: [Float] = []
    private var sinceOnset = 1_000

    /// Passes frequencies between `from` and `to` hertz.
    init(from: Double, to: Double, sampleRate: Double) {
        lowCut = Float(1 - exp(-2 * .pi * to / sampleRate))
        highCut = from > 0 ? Float(1 - exp(-2 * .pi * from / sampleRate)) : 0
    }

    mutating func add(_ sample: Float) {
        low1 += lowCut * (sample - low1)
        low2 += lowCut * (low1 - low2)
        slow += highCut * (low2 - slow)
        let band = low2 - slow
        energy += band * band
    }

    /// Call once per frame of `frameLength` samples. True when this frame starts a hit.
    mutating func endFrame(frameLength: Int, refractoryFrames: Int) -> Bool {
        let mean = energy / Float(frameLength)
        energy = 0
        let level = log(mean + 1e-9)
        let rise = max(0, level - previous)
        previous = level
        sinceOnset += 1

        var hit = false
        if history.count >= 20 {
            let average = history.reduce(0, +) / Float(history.count)
            let spread = (history.reduce(0) { $0 + ($1 - average) * ($1 - average) } / Float(history.count)).squareRoot()
            // Louder than usual, a real jump, and not near silence.
            hit = rise > average + 1.6 * spread && rise > 0.35 && mean > 1e-6 && sinceOnset >= refractoryFrames
        }
        history.append(rise)
        if history.count > 150 { history.removeFirst() }
        if hit { sinceOnset = 0 }
        return hit
    }
}

/// Listens for drum hits (low band) and, for measurement, onsets in the voice range.
public struct BeatDetector {
    public static let frameSeconds = 0.01

    private var bass: OnsetBand
    private var voice: OnsetBand
    private let frameLength: Int
    private var filled = 0

    public init(sampleRate: Double) {
        bass = OnsetBand(from: 0, to: 140, sampleRate: sampleRate)
        voice = OnsetBand(from: 300, to: 3000, sampleRate: sampleRate)
        frameLength = max(1, Int(sampleRate * Self.frameSeconds))
    }

    /// Returns how many seconds before the end of `samples` the latest beat and voice onset fell.
    public mutating func process(_ samples: UnsafeBufferPointer<Float>, stride: Int = 1)
        -> (beat: Double?, voice: Double?) {
        var beat: Int?, sung: Int?
        let count = samples.count / max(1, stride)
        for index in 0..<count {
            let sample = samples[index * max(1, stride)]
            bass.add(sample)
            voice.add(sample)
            filled += 1
            if filled == frameLength {
                filled = 0
                if bass.endFrame(frameLength: frameLength, refractoryFrames: 28) { beat = index }
                if voice.endFrame(frameLength: frameLength, refractoryFrames: 15) { sung = index }
            }
        }
        let rate = Double(frameLength) / Self.frameSeconds
        return (beat.map { Double(count - $0) / rate }, sung.map { Double(count - $0) / rate })
    }
}
