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
              let (data, _) = try? await URLSession.shared.data(from: url),
              let image = NSImage(data: data),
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
        let pixels = stride(from: 0, to: bytes.count, by: 4).map {
            (Double(bytes[$0]) / 255, Double(bytes[$0 + 1]) / 255, Double(bytes[$0 + 2]) / 255)
        }
        let accent = Palette.accent(of: pixels).map {
            Color(hue: $0.hue, saturation: $0.saturation, brightness: $0.brightness)
        }
        return Artwork(image: image, accent: accent)
    }
}
