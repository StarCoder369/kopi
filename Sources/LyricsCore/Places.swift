import Foundation

public struct Place: Equatable, Sendable {
    public var name: String
    public var latitude: Double
    public var longitude: Double

    public init(_ name: String, _ latitude: Double, _ longitude: Double) {
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
    }
}

/// Places a map card can show. A built-in list, so nothing is sent anywhere to look a name up.
public enum Places {
    /// Cities a lyric might name. Names that are also common words are left out.
    static let cities: [Place] = [
        Place("New York", 40.7580, -73.9855), Place("Los Angeles", 34.0522, -118.2437),
        Place("Hollywood", 34.1016, -118.3269), Place("Brooklyn", 40.6782, -73.9442),
        Place("Manhattan", 40.7831, -73.9712), Place("Miami", 25.7617, -80.1918),
        Place("Atlanta", 33.7490, -84.3880), Place("Chicago", 41.8781, -87.6298),
        Place("Houston", 29.7604, -95.3698), Place("Vegas", 36.1147, -115.1728),
        Place("Detroit", 42.3314, -83.0458), Place("Boston", 42.3601, -71.0589),
        Place("Seattle", 47.6062, -122.3321), Place("Memphis", 35.1495, -90.0490),
        Place("Nashville", 36.1627, -86.7816), Place("Toronto", 43.6532, -79.3832),
        Place("London", 51.5074, -0.1278), Place("Paris", 48.8566, 2.3522),
        Place("Tokyo", 35.6762, 139.6503), Place("Seoul", 37.5665, 126.9780),
        Place("Berlin", 52.5200, 13.4050), Place("Rome", 41.9028, 12.4964),
        Place("Madrid", 40.4168, -3.7038), Place("Barcelona", 41.3874, 2.1686),
        Place("Amsterdam", 52.3676, 4.9041), Place("Dubai", 25.2048, 55.2708),
        Place("Mumbai", 19.0760, 72.8777), Place("Shanghai", 31.2304, 121.4737),
        Place("Hong Kong", 22.3193, 114.1694), Place("Sydney", 33.8688 * -1, 151.2093),
        Place("Havana", 23.1136, -82.3666), Place("California", 34.0195, -118.4912),
    ]

    /// Scenery for lines about going somewhere or being somewhere, chosen by what the line is about.
    private static let themes: [(words: Set<String>, place: Place)] = [
        (["beach", "ocean", "sea", "waves", "shore", "sand", "island", "summer"],
         Place("South Beach, Miami", 25.7826, -80.1341)),
        (["drive", "driving", "drove", "road", "highway", "ride", "car", "miles", "bridge", "river"],
         Place("Lombard Street, San Francisco", 37.8021, -122.4187)),
        (["city", "downtown", "street", "streets", "town", "traffic", "taxi", "skyline"],
         Place("Times Square, New York", 40.7580, -73.9855)),
        (["walk", "walking", "crowd", "station", "train", "meet"],
         Place("Shibuya Crossing, Tokyo", 35.6595, 139.7005)),
        (["sky", "stars", "moon", "hills", "satellite", "space", "orbit"],
         Place("Griffith Observatory, Los Angeles", 34.1184, -118.3004)),
        (["home", "house", "room", "door", "window", "porch"],
         Place("Painted Ladies, San Francisco", 37.7763, -122.4329)),
        (["fly", "flying", "plane", "airport", "leave", "leaving", "away", "far"],
         Place("Heathrow Airport, London", 51.4700, -0.4543)),
    ]

    /// Where a map walk goes when a song names nowhere.
    public static let opening: Place? = Place("Lombard Street, San Francisco", 37.8021, -122.4187)

    private static let filler: Set<String> = [
        "oh", "ooh", "oooh", "ah", "aah", "yeah", "yea", "yah", "la", "na", "da", "doo", "mm", "mmm",
        "hmm", "uh", "huh", "hey", "ha", "whoa", "woah", "eh", "ay", "ya",
    ]

    private static func words(in text: String) -> [String] {
        text.lowercased().split { !$0.isLetter }.map(String.init)
    }

    /// The place a line is about, or nil when it says too little to hang a map on.
    public static func about(_ text: String) -> Place? {
        let all = words(in: text)
        // "Ooh, yeah" and other short or mostly wordless lines never get a card.
        guard all.filter({ !filler.contains($0) }).count >= 3 else { return nil }
        return themes.first { theme in all.contains(where: theme.words.contains) }?.place
    }

    /// The first listed city named as whole words in the text.
    public static func named(in text: String) -> Place? {
        let words = " " + text.lowercased().split { !$0.isLetter }.joined(separator: " ") + " "
        return cities.first { words.contains(" \($0.name.lowercased()) ") }
    }
}
