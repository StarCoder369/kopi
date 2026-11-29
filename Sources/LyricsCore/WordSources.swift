import Foundation

/// Sources that time each word. Every failure just means "not here".
struct WordSources: Sendable {
    private struct Cached: Codable {
        var source: LyricSource
        var text: String
    }

    struct Answer {
        var timed: (lines: [LyricLine], source: LyricSource)?
        /// NetEase's line-timed text, for when nothing better exists.
        var netEaseLines: String?
    }

    /// The community database by Spotify ID, then NetEase.
    func answer(for track: Track) async -> Answer {
        let file = DiskCache.file("words", track)
        if let cached: Cached = DiskCache.read(file) {
            let lines = parse(cached.text, cached.source)
            if !lines.isEmpty { return Answer(timed: (lines, cached.source)) }
        }
        var found: Cached?
        if let id = track.spotifyID, let text = await database("spotify-lyrics", id) {
            found = Cached(source: .database, text: text)
        }
        var lineText: String?
        if found == nil { (found, lineText) = await netEase(track) }
        guard let found else { return Answer(netEaseLines: lineText) }
        let lines = parse(found.text, found.source)
        guard !lines.isEmpty else { return Answer(netEaseLines: lineText) }
        DiskCache.write(found, to: file)
        return Answer(timed: (lines, found.source))
    }

    private func parse(_ text: String, _ source: LyricSource) -> [LyricLine] {
        source == .netEase ? YRCParser.parse(text) : TTMLParser.parse(Data(text.utf8))
    }

    private func database(_ folder: String, _ id: String) async -> String? {
        let url = "https://raw.githubusercontent.com/amll-dev/amll-ttml-db/refs/heads/main/\(folder)/\(id).ttml"
        guard let data = try? await HTTP.data(url, timeout: 6) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Unofficial, anonymous endpoints. If NetEase refuses, nothing else is tried to get around it.
    private func netEase(_ track: Track) async -> (Cached?, String?) {
        struct Search: Decodable {
            struct Result: Decodable { var songs: [NetEaseSong]? }
            var result: Result?
        }
        struct Lyric: Decodable {
            struct Body: Decodable { var lyric: String? }
            var yrc: Body?
            var lrc: Body?
        }
        let referer = ["Referer": "https://music.163.com/"]
        let search: Search? = try? await HTTP.get(
            "https://music.163.com/api/search/get",
            ["s": "\(track.title) \(track.artist)", "type": "1", "limit": "10"],
            headers: referer, timeout: 6)
        let matches = (search?.result?.songs ?? []).filter { $0.matches(track) }
            .sorted { abs($0.seconds - track.duration) < abs($1.seconds - track.duration) }

        var lineText: String?
        for song in matches.prefix(3) {
            // The community database also files lyrics under NetEase IDs.
            if let text = await database("ncm-lyrics", String(song.id)) {
                return (Cached(source: .database, text: text), nil)
            }
            let lyric: Lyric? = try? await HTTP.get(
                "https://music.163.com/api/song/lyric/v1",
                ["id": String(song.id), "lv": "0", "yv": "0"], headers: referer, timeout: 6)
            if let text = lyric?.yrc?.lyric, !text.isEmpty { return (Cached(source: .netEase, text: text), nil) }
            if lineText == nil, let text = lyric?.lrc?.lyric, !text.isEmpty { lineText = text }
        }
        return (nil, lineText)
    }
}

public struct NetEaseSong: Decodable, Sendable {
    public struct Artist: Decodable, Sendable {
        public var name: String
        public init(name: String) { self.name = name }
    }
    public var id: Int
    public var name: String
    public var artists: [Artist]
    /// Milliseconds.
    public var duration: Double
    var seconds: Double { duration / 1000 }

    public init(id: Int, name: String, artists: [Artist], duration: Double) {
        self.id = id
        self.name = name
        self.artists = artists
        self.duration = duration
    }

    /// Same title, a shared artist and nearly the same length, so wrong lyrics are unlikely.
    public func matches(_ track: Track) -> Bool {
        let wanted = Self.simplify(track.artist)
        return abs(seconds - track.duration) <= 3
            && Self.simplify(name) == Self.simplify(track.title)
            && artists.contains { artist in
                let other = Self.simplify(artist.name)
                return !wanted.isEmpty && !other.isEmpty && (wanted.contains(other) || other.contains(wanted))
            }
    }

    /// Drops bracketed notes, "- Remastered" style suffixes, accents and punctuation.
    static func simplify(_ text: String) -> String {
        // No real title is this long, and the bracket pattern slows down badly on huge input.
        let base = String(text.prefix(300))
            .replacingOccurrences(of: "[\\(\\[（【].*?[\\)\\]）】]", with: "", options: .regularExpression)
            .replacingOccurrences(of: " - .*$", with: "", options: .regularExpression)
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        return String(base.filter { $0.isLetter || $0.isNumber })
    }
}
