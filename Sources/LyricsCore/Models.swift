import Foundation

public struct Track: Equatable, Sendable {
    public var id: String
    public var title: String
    public var artist: String
    public var album: String
    public var duration: Double
    /// Spotify's own track ID, when the song came from Spotify.
    public var spotifyID: String?
    /// BPM tag stored in the Music library, when it has one.
    public var bpmTag: Double?
    /// Address of the album cover, when the player gives one.
    public var artworkURL: String?

    public init(id: String, title: String, artist: String, album: String, duration: Double,
                spotifyID: String? = nil, bpmTag: Double? = nil) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.spotifyID = spotifyID
        self.bpmTag = bpmTag
    }
}

public struct Word: Equatable, Sendable, Codable {
    public var text: String
    public var start: Double
    public var end: Double
    public var effect: Effect?
    /// False where a script is written without spaces between timed pieces.
    public var spaceBefore: Bool

    public init(text: String, start: Double, end: Double, effect: Effect? = nil,
                spaceBefore: Bool = true) {
        self.spaceBefore = spaceBefore
        self.text = text
        self.start = start
        self.end = end
        self.effect = effect
    }
}

public struct LyricLine: Equatable, Sendable, Codable {
    public var start: Double
    public var text: String
    public var words: [Word]
}

public enum LyricSource: String, Equatable, Sendable, Codable {
    case database = "AMLL database"
    case netEase = "NetEase"
    case lrclib = "LRCLIB"
    case netEaseLines = "NetEase lines"
    case tapped = "Your taps"

    public var timesWords: Bool { self != .lrclib && self != .netEaseLines }
}

/// What is known about how a song sounds. Every field is optional.
public struct SongFeatures: Equatable, Sendable, Codable {
    public var tempo: Double?
    public var energy: Double?
    public var positivity: Double?

    public init(tempo: Double? = nil, energy: Double? = nil, positivity: Double? = nil) {
        self.tempo = tempo
        self.energy = energy
        self.positivity = positivity
    }
}
