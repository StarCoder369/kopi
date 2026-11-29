import SwiftUI
import MapKit
import LyricsCore

/// A detailed map of one neighborhood and a loop of real streets through it.
struct WalkMap: @unchecked Sendable {
    /// In map points; the picture is square.
    static let side: CGFloat = 1600

    var image: CGImage
    /// A closed loop in the picture's coordinates, origin top left.
    var loop: [CGPoint]

    /// Stands in while the real map is unavailable: a plain street grid, so the walk still plays.
    @MainActor
    static let sketch: WalkMap = {
        let drawing = NSImage(size: NSSize(width: side, height: side), flipped: true) { area in
            NSColor(white: 0.11, alpha: 1).setFill()
            area.fill()
            for i in 0...24 {
                let at = CGFloat(i) * side / 24
                let wide: CGFloat = i % 4 == 0 ? 15 : 7
                NSColor(white: i % 4 == 0 ? 0.27 : 0.2, alpha: 1).setFill()
                NSRect(x: at - wide / 2, y: 0, width: wide, height: side).fill()
                NSRect(x: 0, y: at - wide / 2, width: side, height: wide).fill()
            }
            return true
        }
        // Painted once into a bitmap, so it is not drawn again every frame.
        var whole = CGRect(origin: .zero, size: drawing.size)
        let image = drawing.cgImage(forProposedRect: &whole, context: nil, hints: nil)!
        // A loop along the grid lines, with a few turns each way.
        let cells: [(CGFloat, CGFloat)] = [(8, 16), (8, 12), (10, 12), (10, 8), (14, 8), (14, 11), (16, 11),
                                           (16, 16), (12, 16), (12, 14), (10, 14), (10, 16), (8, 16)]
        return WalkMap(image: image, loop: cells.map { CGPoint(x: $0.0 * side / 24, y: $0.1 * side / 24) })
    }()

    @MainActor
    static func make(around place: Place) async -> WalkMap? {
        func spot(_ north: Double, _ east: Double) -> CLLocationCoordinate2D {
            CLLocationCoordinate2D(latitude: place.latitude + north, longitude: place.longitude + east)
        }
        let corners = [spot(-0.0016, -0.0022), spot(0.0016, -0.0020), spot(0.0018, 0.0022), spot(-0.0014, 0.0024)]

        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(center: spot(0, 0), latitudinalMeters: 1300, longitudinalMeters: 1300)
        options.size = CGSize(width: side, height: side)
        options.appearance = NSAppearance(named: .darkAqua)
        let style = MKStandardMapConfiguration(emphasisStyle: .muted)
        style.pointOfInterestFilter = .excludingAll
        options.preferredConfiguration = style
        let snapshot: MKMapSnapshotter.Snapshot
        do {
            snapshot = try await MKMapSnapshotter(options: options).start()
        } catch {
            SyncLog.write("map walk: no map, \(error.localizedDescription)")
            print("map walk: no map, \(error)")
            return nil
        }

        var path: [CLLocationCoordinate2D] = []
        for (from, to) in zip(corners, corners.dropFirst() + corners.prefix(1)) {
            let request = MKDirections.Request()
            request.source = MKMapItem(placemark: MKPlacemark(coordinate: from))
            request.destination = MKMapItem(placemark: MKPlacemark(coordinate: to))
            request.transportType = .walking
            // Real streets when directions are available, otherwise a straight leg.
            var leg = [from, to]
            if let line = try? await MKDirections(request: request).calculate().routes.first?.polyline {
                leg = [CLLocationCoordinate2D](repeating: from, count: line.pointCount)
                line.getCoordinates(&leg, range: NSRange(location: 0, length: line.pointCount))
            }
            path += leg
        }
        let loop = path.map { coordinate -> CGPoint in
            let point = snapshot.point(for: coordinate)
            return CGPoint(x: point.x, y: side - point.y)
        }
        var whole = CGRect(origin: .zero, size: options.size)
        guard let image = snapshot.image.cgImage(forProposedRect: &whole, context: nil, hints: nil) else { return nil }
        return WalkMap(image: WalkMaps.ready(image), loop: loop + loop.prefix(1))
    }
}

@MainActor
final class WalkMaps: ObservableObject {
    static let shared = WalkMaps()
    @Published private(set) var maps: [String: WalkMap] = [:]
    private var asked: Set<String> = []

    private struct Saved: Codable, Sendable {
        var name: String
        var loop: [CGPoint]
    }

    private static let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("local.lyrics.overlay/walks", isDirectory: true)

    /// Maps fetched before are read back at launch, since the map service often refuses new
    /// requests. Reading and unpacking the pictures happens off the main thread.
    private init() {
        let folder = Self.folder
        Task {
            let found = await Task.detached(priority: .userInitiated) { Self.saved(in: folder) }.value
            for (name, map) in found where maps[name] == nil { maps[name] = map }
        }
    }

    /// The picture redrawn in the screen's own pixel format, so showing it converts nothing.
    nonisolated static func ready(_ image: CGImage) -> CGImage {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
                                          | CGBitmapInfo.byteOrder32Little.rawValue) else { return image }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage() ?? image
    }

    private nonisolated static func saved(in folder: URL) -> [(String, WalkMap)] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { file in
            let picture = file.deletingPathExtension().appendingPathExtension("png")
            guard let data = try? Data(contentsOf: file),
                  let saved = try? JSONDecoder().decode(Saved.self, from: data),
                  let source = CGImageSourceCreateWithURL(picture as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(
                    source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { return nil }
            return (saved.name, WalkMap(image: ready(image), loop: saved.loop))
        }
    }

    private func keep(_ map: WalkMap, name: String) {
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        let base = Self.folder.appendingPathComponent(name.filter { $0.isLetter || $0.isNumber })
        guard let picture = NSBitmapImageRep(cgImage: map.image).representation(using: .png, properties: [:]),
              let data = try? JSONEncoder().encode(Saved(name: name, loop: map.loop)),
              (try? picture.write(to: base.appendingPathExtension("png"))) != nil else { return }
        try? data.write(to: base.appendingPathExtension("json"))
    }

    func load(_ place: Place) async {
        guard maps[place.name] == nil, !asked.contains(place.name) else { return }
        asked.insert(place.name)
        // Failures are usually passing, so it keeps trying, further apart each time.
        var wait = 0.0
        while maps[place.name] == nil {
            try? await Task.sleep(for: .seconds(wait))
            if let map = await WalkMap.make(around: place) {
                maps[place.name] = map
                keep(map, name: place.name)
            }
            wait = min(120, max(4, wait * 2))
        }
    }
}

/// Curves from 0 to 1; input outside that range is held at the ends.
private enum Ease {
    /// Slow to start and slow to stop.
    static func inOut(_ value: Double) -> Double {
        let p = min(1, max(0, value))
        return p * p * p * (p * (p * 6 - 15) + 10)
    }

    /// Quick away, soft landing.
    static func out(_ value: Double) -> Double {
        1 - pow(1 - min(1, max(0, value)), 3)
    }
}

/// The song as a walk: the camera follows a location dot round real streets, turning as it turns.
/// The dot takes one step for every word and leaves the word standing where it landed.
struct MapWalkView: View {
    var input: SceneInput
    @ObservedObject private var store = WalkMaps.shared

    private var place: Place? {
        input.timeline.bubbles.lazy.compactMap(\.place).first ?? Places.opening
    }

    var body: some View {
        if let place {
            // Until this song's map arrives, walk one already saved rather than show none.
            let spare = store.maps.keys.sorted().first
            let shownName = store.maps[place.name] != nil ? place.name : spare
            let loaded = shownName.flatMap { store.maps[$0] }
            let map = loaded ?? WalkMap.sketch
            GeometryReader { space in
                if let view = camera(in: space.size, map: map) {
                    ZStack(alignment: .topLeading) {
                        Color(red: 0.09, green: 0.1, blue: 0.12)
                        // A picture of its own, so moving the camera costs the processor nothing.
                        Image(decorative: map.image, scale: 1)
                            .resizable()
                            .frame(width: WalkMap.side, height: WalkMap.side)
                            .transformEffect(view.transform)
                        Canvas { context, size in
                            draw(&context, size, view: view, map: map,
                                 name: shownName ?? "Loading the map")
                        }
                        .frame(width: space.size.width, height: space.size.height)
                    }
                    .frame(width: space.size.width, height: space.size.height, alignment: .topLeading)
                    .clipped()
                    .opacity(view.presence)
                }
            }
            .onAppear { Task { await store.load(place) } }
        }
    }

    /// Steps taken to go once around the loop.
    private static let stepsPerLoop = 44.0

    private struct View3D {
        var transform: CGAffineTransform
        var progress: Double
        var now: Int
        var presence: Double
    }

    private func along(_ map: WalkMap, _ lengths: [CGFloat], _ total: CGFloat, _ fraction: Double) -> CGPoint {
        var left = (fraction - fraction.rounded(.down)) * total
        for (index, length) in lengths.enumerated() {
            if left <= length, length > 0 {
                let a = map.loop[index], b = map.loop[index + 1], t = left / length
                return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
            }
            left -= length
        }
        return map.loop[0]
    }

    private func measured(_ map: WalkMap) -> (lengths: [CGFloat], total: CGFloat) {
        let lengths = zip(map.loop, map.loop.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }
        return (lengths, max(1, lengths.reduce(0, +)))
    }

    private func camera(in size: CGSize, map: WalkMap) -> View3D? {
        let words = input.words.words
        guard let now = input.words.index(at: input.time + Pop.lead) else { return nil }
        let route = measured(map)
        /// Steps taken by `time`: each word starts a quick hop to the next spot.
        func steps(_ time: Double) -> Double {
            guard let index = input.words.index(at: time + Pop.lead) else { return 0 }
            return Double(index) + Ease.inOut((time + Pop.lead - words[index].start) / (0.5 - 0.2 * input.punch))
        }
        // The camera trails the dot and looks down the street, averaged so corners turn gently.
        var focus = CGPoint.zero, ahead = CGPoint.zero
        let weights = (0..<24).map { pow(sin(.pi * (Double($0) + 0.5) / 24), 2) }
        let all = weights.reduce(0, +)
        for sample in 0..<24 {
            let weight = CGFloat(weights[sample] / all)
            let back = steps(input.time - Double(sample) * 0.07) / Self.stepsPerLoop
            let p = along(map, route.lengths, route.total, back)
            let q = along(map, route.lengths, route.total, back + 0.07)
            focus.x += p.x * weight
            focus.y += p.y * weight
            ahead.x += (q.x - p.x) * weight
            ahead.y += (q.y - p.y) * weight
        }
        let heading = atan2(ahead.x, -ahead.y)
        let zoom = max(size.width, size.height) / 620 * (1 + 0.025 * Ease.inOut(input.beat) * input.punch)
        var camera = CGAffineTransform(translationX: size.width / 2, y: size.height * 0.6)
        camera = camera.scaledBy(x: 1, y: 0.74)
        camera = camera.rotated(by: -heading)
        camera = camera.scaledBy(x: zoom, y: zoom)
        camera = camera.translatedBy(x: -focus.x, y: -focus.y)
        return View3D(transform: camera, progress: steps(input.time) / Self.stepsPerLoop, now: now,
                      presence: input.presence(after: words[now]))
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize, view: View3D, map: WalkMap, name: String) {
        let words = input.words.words
        let now = view.now, camera = view.transform, progress = view.progress
        let route = measured(map)
        func along(_ fraction: Double) -> CGPoint { self.along(map, route.lengths, route.total, fraction) }
        let here = along(progress)
        let blue = Color(red: 0.2, green: 0.56, blue: 1)
        var ground = context
        ground.concatenate(camera)
        var path = Path()
        path.addLines(map.loop)
        let style = StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round)
        ground.stroke(path, with: .color(blue.opacity(0.28)), style: style)
        // The stretch just walked.
        var trail = Path()
        trail.addLines((0...60).map { along(progress - 0.16 * (1 - Double($0) / 60)) })
        ground.stroke(trail, with: .color(blue), style: style)

        // Haze toward the top, where the map runs into the distance.
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            Gradient(stops: [.init(color: .black.opacity(0.85), location: 0), .init(color: .clear, location: 0.36),
                             .init(color: .clear, location: 0.82), .init(color: .black.opacity(0.55), location: 1)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))

        let unit = min(size.width, size.height * 1.6) / 100
        // Words stay planted where the dot stood, the newest largest.
        // How long ago the newest word landed, eased: older words move down a rank along with it.
        let since = Ease.inOut((input.time + Pop.lead - words[now].start) / 0.35)
        for index in max(0, now - 5)...now {
            let age = input.time + Pop.lead - words[index].start
            let current = index == now
            let spot = along(Double(index + 1) / Self.stepsPerLoop).applying(camera)
            // 0 for the newest word, 1 once it has been put away by the next one.
            let settled = current ? 0 : Ease.inOut((input.time + Pop.lead - words[index + 1].start) / 0.26)
            /// Moves from the newest word's look to an older one's.
            func settle(_ newest: Double, _ older: Double) -> Double { newest + (older - newest) * settled }
            let depth = max(1, Double(now - index - 1) + since)
            let rise = Ease.out(age / 0.34)
            // Laid out once at the large size and scaled, so growing and shrinking stay smooth.
            let large = unit * 5.2
            let fontSize = settle(large, unit * max(1.5, 2.4 - 0.2 * depth))
            let scale = fontSize / large * (0.85 + 0.15 * rise)
            let text = context.resolve(Text(words[index].text)
                .font(Style.font.font(large, .bold))
                .foregroundColor(settled < 0.5 ? .black : .white))
            let full = text.measure(in: CGSize(width: size.width * 3, height: size.height))
            let lift = unit * settle(8.5, 3.4) * rise
            // Older words step aside, left and right in turn, so they do not pile up on the route.
            let aside = unit * 4.5 * (index.isMultiple(of: 2) ? -1 : 1)
                * (current ? 0 : Ease.out((input.time + Pop.lead - words[index + 1].start) / 0.18))
            let middle = CGPoint(x: spot.x + aside, y: spot.y - lift)
            let wide = full.width * scale + fontSize * 0.9, tall = full.height * scale + fontSize * 0.32
            let box = CGRect(x: middle.x - wide / 2, y: middle.y - tall / 2, width: wide, height: tall)
            var layer = context
            layer.opacity = context.opacity * Ease.out(age / 0.2) * settle(1, max(0, 0.9 - 0.17 * depth))
            var stem = Path()
            stem.move(to: spot)
            stem.addLine(to: CGPoint(x: middle.x, y: box.maxY))
            layer.stroke(stem, with: .color(.white.opacity(0.8)), lineWidth: max(1, unit * 0.18))
            var card = layer
            card.addFilter(.shadow(color: .black.opacity(0.45), radius: unit * 0.9, y: unit * 0.4))
            // White while newest, easing to a dark card.
            card.fill(Path(roundedRect: box, cornerRadius: box.height * 0.3, style: .continuous),
                      with: .color(Color(red: settle(1, 0.13), green: settle(1, 0.14), blue: settle(1, 0.17))))
            var lettering = layer
            lettering.translateBy(x: middle.x, y: middle.y)
            lettering.scaleBy(x: scale, y: scale)
            lettering.draw(text, at: .zero)
        }

        // The location dot, ringing as it lands.
        let dot = here.applying(camera)
        let age = input.time + Pop.lead - words[now].start
        let ring = Ease.out(age / 0.6)
        func circle(_ r: Double) -> Path {
            Path(ellipseIn: CGRect(x: dot.x - r, y: dot.y - r * 0.82, width: r * 2, height: r * 1.64))
        }
        context.fill(circle(unit * (1.6 + 3.4 * ring)), with: .color(blue.opacity(0.35 * (1 - ring))))
        var shadow = context
        shadow.addFilter(.shadow(color: .black.opacity(0.5), radius: unit * 0.8))
        shadow.fill(circle(unit * 1.5), with: .color(.white))
        context.fill(circle(unit * 1.05), with: .color(blue))

        let label = context.resolve(Text(name).font(.system(size: unit * 1.5, weight: .semibold))
            .foregroundColor(.white.opacity(0.8)))
        context.draw(label, at: CGPoint(x: size.width / 2, y: size.height - unit * 4))
    }
}
