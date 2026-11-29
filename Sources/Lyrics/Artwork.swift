import SwiftUI
import LyricsCore

/// A song's album cover and the color taken from it.
struct Artwork {
    var image: NSImage
    var accent: Color?

    static func load(_ address: String) async -> Artwork? {
        // Only fetch covers over HTTPS from Spotify's picture servers.
        guard let url = URL(string: address), url.scheme == "https",
              url.host?.hasSuffix(".scdn.co") == true,
              let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        return make(data)
    }

    /// A cover from picture data, with its color judged.
    static func make(_ data: Data) -> Artwork? {
        guard let image = NSImage(data: data),
              let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        // A tiny copy is enough to judge color.
        let side = 24
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side,
                                          bitsPerComponent: 8, bytesPerRow: side * 4,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(source, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return Artwork(image: image) }
        var pixels: [(Double, Double, Double)] = []
        for at in stride(from: 0, to: bytes.count, by: 4) {
            let red: Double = Double(bytes[at]) / 255
            let green: Double = Double(bytes[at + 1]) / 255
            let blue: Double = Double(bytes[at + 2]) / 255
            pixels.append((red, green, blue))
        }
        let accent = Palette.accent(of: pixels).map {
            Color(hue: $0.hue, saturation: $0.saturation, brightness: $0.brightness)
        }
        return Artwork(image: image, accent: accent)
    }
}
