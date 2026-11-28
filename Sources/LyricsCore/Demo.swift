import Foundation

/// Made-up lines for trying the theme without a player.
public enum Demo {
    public static let duration = 26.0
    public static let track = Track(id: "demo", title: "Practice Song", artist: "Demo Band",
                                    album: "", duration: duration)
    public static let features = SongFeatures(tempo: 100)
    public static var lines: [LyricLine] {
        LRCParser.parse("""
        [00:01.00]we drive the practice road
        [00:04.00]watch the leaves keep falling
        [00:07.00]paper kites will rise again
        [00:10.00]
        [00:12.00]feel the windows shake tonight
        [00:15.50]little seeds grow slowly
        [00:19.00]
        [00:21.00]then the glass will break
        """, trackDuration: duration)
    }
}
