import Foundation

/// Timing measurements for chasing sync problems. No titles or lyrics.
/// Restarted at each launch: ~/Library/Logs/Kopi-sync.log
enum SyncLog {
    private static let handle: FileHandle? = {
        let url = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Logs/Kopi-sync.log")
        FileManager.default.createFile(atPath: url.path, contents: nil)
        return try? FileHandle(forWritingTo: url)
    }()
    private static var lines = 0

    @MainActor
    static func write(_ text: String) {
        // Starts over after about three hours of playback, so the newest events are always kept.
        if lines >= 20_000 {
            try? handle?.truncate(atOffset: 0)
            lines = 0
        }
        lines += 1
        let stamp = Date().formatted(.iso8601.time(includingFractionalSeconds: true))
        try? handle?.write(contentsOf: Data("\(stamp) \(text)\n".utf8))
    }
}
