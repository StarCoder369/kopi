import SwiftUI
import AVFoundation
import LyricsCore

/// `Kopi --film <folder>` records each style playing the practice song, for the website.
@MainActor
enum Film {
    private static let size = CGSize(width: 1280, height: 800)
    private static let rate = 24.0
    private static let seconds = 9.0

    /// `lyrics` is a timed lyric file to sing in place of the practice lines, with the parade
    /// effects over it.
    static func write(to folder: URL, lyrics: URL? = nil) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var lines = Demo.lines
        if let lyrics {
            guard let text = try? String(contentsOf: lyrics, encoding: .utf8) else {
                return print("cannot read \(lyrics.path)")
            }
            lines = LRCParser.parse(text, trackDuration: 36_000)
            guard lines.contains(where: { !$0.words.isEmpty }) else { return print("no timed lines in the file") }
            guard !text.contains("(line ") else { return print("the file still has placeholder lines to fill in") }
        }
        let words = WordTrack(lines: lines)
        let timeline = ChatTimeline(lines: lines)
        // A march: the drum drives the motion as well as the effects.
        let tempo = lyrics == nil ? 100.0 : 112.0
        let punch = lyrics == nil ? 0.75 : 0.95
        let starts = lines.filter { !$0.words.isEmpty }.map(\.start)
        // A cover drawn here, so no real artwork appears on the site.
        let art = NSImage(size: NSSize(width: 600, height: 600), flipped: true) { area in
            NSGradient(colors: [.systemPink, .systemOrange, .systemIndigo])!.draw(in: area, angle: 55)
            NSColor.white.withAlphaComponent(0.85).setFill()
            NSBezierPath(ovalIn: area.insetBy(dx: 180, dy: 180)).fill()
            return true
        }

        func backdrop(_ index: Int) -> Backdrop { Backdrop(colors: StyleInfo.all.first { $0.theme == [Theme.messages, .lens, .flight, .constellation, .wall][index] }!.colors) }
        func styled(_ theme: Theme, _ time: Double, _ accent: Color) -> ThemeScene {
            ThemeScene(theme: theme, words: words, timeline: timeline, track: Demo.track, accent: accent,
                       tempo: tempo, time: time, heard: nil, punch: punch, maps: [:])
        }
        let blue = Color(red: 0.45, green: 0.65, blue: 1)

        /// Adds the parade to a recording: the picture jumps with the drum, effects on top.
        func marching(_ frame: @escaping (Double) -> AnyView) -> (Double) -> AnyView {
            guard lyrics != nil else { return frame }
            return { time in
                let parade = Parade(time: time, tempo: tempo, lines: starts)
                return AnyView(ZStack {
                    frame(time).scaleEffect(1 + 0.022 * parade.kick)
                    parade
                })
            }
        }

        await record("messages", folder: folder, frame: marching { time in
            AnyView(ZStack {
                backdrop(0)
                ChatThreadView(track: Demo.track, features: Demo.features, phase: .ready(timeline), time: time,
                               overlay: true, showMaps: false, textSize: 40, lift: 0.18, fades: false,
                               edge: .center, punch: punch)
            })
        })
        await record("cover", folder: folder, frame: marching { time in
            AnyView(ZStack {
                CoverWallpaper(cover: art, time: time, beat: Beat.pulse(at: time, tempo: tempo))
                Color.black.opacity(0.45)
                styled(.lens, time, Color(red: 1, green: 0.55, blue: 0.45))
            })
        })
        await record("fly", folder: folder, frame: marching { time in AnyView(ZStack { Color.black; styled(.flight, time, blue) }) })
        await record("constellation", folder: folder, frame: marching { time in
            AnyView(ZStack { backdrop(3); styled(.constellation, time, Color(red: 0.65, green: 0.6, blue: 1)) })
        })
        await record("wall", folder: folder, frame: marching { time in
            AnyView(ZStack { backdrop(4); styled(.wall, time, Color(red: 1, green: 0.8, blue: 0.55)) })
        })
        print("films written to \(folder.path)")
    }

    /// Draws the view frame by frame into a small H.264 file with frequent key frames, so a page
    /// can move through it as it scrolls. Also saves one still.
    private static func record(_ name: String, folder: URL, frame: (Double) -> AnyView) async {
        let file = folder.appendingPathComponent("\(name).mp4")
        try? FileManager.default.removeItem(at: file)
        guard let writer = try? AVAssetWriter(outputURL: file, fileType: .mp4) else { return }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height),
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 1_800_000, AVVideoMaxKeyFrameIntervalKey: 6,
                                              AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel],
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width), kCVPixelBufferHeightKey as String: Int(size.height),
        ])
        writer.add(input)
        writer.shouldOptimizeForNetworkUse = true
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)

        for index in 0..<Int(seconds * rate) {
            let time = 0.9 + Double(index) / rate
            let view = frame(time).frame(width: size.width, height: size.height).clipped()
                .environment(\.colorScheme, .dark)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            guard let image = renderer.cgImage, let pool = adaptor.pixelBufferPool else { continue }
            var made: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
            guard let buffer = made else { continue }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width),
                                       height: Int(size.height), bitsPerComponent: 8,
                                       bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                       bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
                                           | CGBitmapInfo.byteOrder32Little.rawValue) {
                context.setFillColor(CGColor(gray: 0, alpha: 1))
                context.fill(CGRect(origin: .zero, size: size))
                context.draw(image, in: CGRect(origin: .zero, size: size))
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            while !input.isReadyForMoreMediaData { try? await Task.sleep(for: .milliseconds(5)) }
            adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(index), timescale: CMTimeScale(rate)))
            if index == Int(rate * 4.4),
               let still = NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.8]) {
                try? still.write(to: folder.appendingPathComponent("\(name).jpg"))
            }
        }
        input.markAsFinished()
        await writer.finishWriting()
        print("\(name): \(writer.status == .completed ? "ok" : "failed \(writer.error?.localizedDescription ?? "")")")
    }
}
