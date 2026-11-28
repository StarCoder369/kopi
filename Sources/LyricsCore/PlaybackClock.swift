import Foundation

/// Estimates the song position between player reports without jumping on every small difference.
public struct PlaybackClock: Sendable {
    /// Differences larger than this are a seek or a stall, and are applied at once.
    public static let snapThreshold = 0.3

    private var anchor = 0.0
    private var anchorDate = Date.distantPast
    public private(set) var isPlaying = false

    public init() {}

    public func position(at date: Date) -> Double {
        anchor + (isPlaying ? date.timeIntervalSince(anchorDate) : 0)
    }

    /// Takes a report from the player. Returns how far the estimate was behind it.
    @discardableResult
    public mutating func report(position: Double, at date: Date, playing: Bool, reset: Bool = false) -> Double {
        let drift = position - self.position(at: date)
        if reset || playing != isPlaying || !playing || abs(drift) > Self.snapThreshold {
            anchor = position
        } else {
            // Small differences are mostly measurement noise: move part of the way.
            anchor = self.position(at: date) + drift * 0.35
        }
        anchorDate = date
        isPlaying = playing
        return drift
    }
}
