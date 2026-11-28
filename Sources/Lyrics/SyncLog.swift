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
        // About three hours of playback.
        guard lines < 20_000 else { return }
        lines += 1
        let stamp = Date().formatted(.iso8601.time(includingFractionalSeconds: true))
        try? handle?.write(contentsOf: Data("\(stamp) \(text)\n".utf8))
    }
}
