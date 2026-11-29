import SwiftUI
import MapKit
import LyricsCore

/// A detailed map of one neighborhood and a walk of real streets northward across it.
struct WalkMap: @unchecked Sendable {
    /// In map points; the picture is square.
    static let side: CGFloat = 1600

    var image: CGImage
    /// The walk from south to north in the picture's coordinates, origin top left.
    var route: [CGPoint]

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
        // Up the grid, with a couple of small jogs.
        let cells: [(CGFloat, CGFloat)] = [(12, 18), (12, 15), (13, 15), (13, 11), (12, 11), (12, 8), (13, 8), (13, 6)]
        return WalkMap(image: image, route: cells.map { CGPoint(x: $0.0 * side / 24, y: $0.1 * side / 24) })
    }()

    @MainActor
    static func make(around place: Place) async -> WalkMap? {
        func spot(_ north: Double, _ east: Double) -> CLLocationCoordinate2D {
            CLLocationCoordinate2D(latitude: place.latitude + north, longitude: place.longitude + east)
        }
        let from = spot(-0.003, -0.0005), to = spot(0.003, 0.0005)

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

        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: from))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: to))
        request.transportType = .walking
        // Real streets when directions are available, otherwise a straight line.
        var path = [from, to]
        if let line = try? await MKDirections(request: request).calculate().routes.first?.polyline {
            path = [CLLocationCoordinate2D](repeating: from, count: line.pointCount)
            line.getCoordinates(&path, range: NSRange(location: 0, length: line.pointCount))
        }
        let points = path.map { coordinate -> CGPoint in
            let point = snapshot.point(for: coordinate)
            return CGPoint(x: point.x, y: side - point.y)
        }
        var whole = CGRect(origin: .zero, size: options.size)
        guard let image = snapshot.image.cgImage(forProposedRect: &whole, context: nil, hints: nil) else { return nil }
        return WalkMap(image: WalkMaps.ready(image), route: direct(points))
    }

    /// Cuts out side trips: wherever the way comes back to a spot it has been, the detour goes.
    static func direct(_ points: [CGPoint]) -> [CGPoint] {
        var result: [CGPoint] = []
        var index = 0
        while index < points.count {
            let here = points[index]
            result.append(here)
            let back = points.indices.last { $0 > index && hypot(points[$0].x - here.x, points[$0].y - here.y) < 12 }
            index = (back ?? index) + 1
        }
        return result.count > 1 ? result : points
    }
}

@MainActor
final class WalkMaps: ObservableObject {
    static let shared = WalkMaps()
    @Published private(set) var maps: [String: WalkMap] = [:]
    private var asked: Set<String> = []

    private struct Saved: Codable, Sendable {
        var name: String
        var route: [CGPoint]
    }

    private static let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("local.lyrics.overlay/walks-north", isDirectory: true)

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
            return (saved.name, WalkMap(image: ready(image), route: saved.route))
        }
    }

    private func keep(_ map: WalkMap, name: String) {
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        let base = Self.folder.appendingPathComponent(name.filter { $0.isLetter || $0.isNumber })
        guard let picture = NSBitmapImageRep(cgImage: map.image).representation(using: .png, properties: [:]),
              let data = try? JSONEncoder().encode(Saved(name: name, route: map.route)),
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

/// The song as a walk: a location dot heads north up real streets toward a pin, the map held
/// north up so the direction never changes. The dot takes one step for every word and leaves the
/// word standing where it landed. On arriving, the next walk begins.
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

    /// Words it takes to walk from one end to the other.
    private static let stepsPerTrip = 40

    private struct View3D {
        var transform: CGAffineTransform
        var progress: Double
        var now: Int
        var presence: Double
    }

    private func along(_ map: WalkMap, _ lengths: [CGFloat], _ total: CGFloat, _ fraction: Double) -> CGPoint {
        var left = min(1, max(0, fraction)) * total
        for (index, length) in lengths.enumerated() {
            if left <= length, length > 0 {
                let a = map.route[index], b = map.route[index + 1], t = left / length
                return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
            }
            left -= length
        }
        return map.route.last ?? .zero
    }

    private func measured(_ map: WalkMap) -> (lengths: [CGFloat], total: CGFloat) {
        let lengths = zip(map.route, map.route.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }
        return (lengths, max(1, lengths.reduce(0, +)))
    }

    private func camera(in size: CGSize, map: WalkMap) -> View3D? {
        let words = input.words.words
        guard let now = input.words.index(at: input.time + Pop.lead) else { return nil }
        let route = measured(map)
        let first = now / Self.stepsPerTrip * Self.stepsPerTrip
        /// How far along this walk the dot is at `time`: each word starts a quick hop onward.
        func progress(_ time: Double) -> Double {
            guard let index = input.words.index(at: time + Pop.lead), index >= first else { return 0 }
            let hop = Ease.inOut((time + Pop.lead - words[index].start) / (0.5 - 0.2 * input.punch))
            return (Double(index - first) + hop) / Double(Self.stepsPerTrip)
        }
        // The camera trails the dot, averaged so that it starts and stops gently.
        var focus = CGPoint.zero
        let weights = (0..<24).map { pow(sin(.pi * (Double($0) + 0.5) / 24), 2) }
        let all = weights.reduce(0, +)
        for sample in 0..<24 {
            let weight = CGFloat(weights[sample] / all)
            let p = along(map, route.lengths, route.total, progress(input.time - Double(sample) * 0.07))
            focus.x += p.x * weight
            focus.y += p.y * weight
        }
        let zoom = max(size.width, size.height) / 620 * (1 + 0.025 * Ease.inOut(input.beat) * input.punch)
        var camera = CGAffineTransform(translationX: size.width / 2, y: size.height * 0.6)
        camera = camera.scaledBy(x: zoom, y: zoom * 0.74)
        camera = camera.translatedBy(x: -focus.x, y: -focus.y)
        // Each new walk fades in, so the move back to the start is never seen as a leap.
        let arriving = Ease.out((input.time + Pop.lead - words[first].start) / 0.6)
        return View3D(transform: camera, progress: progress(input.time), now: now,
                      presence: input.presence(after: words[now]) * arriving)
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize, view: View3D, map: WalkMap, name: String) {
        let words = input.words.words
        let now = view.now, camera = view.transform, progress = view.progress
        let first = now / Self.stepsPerTrip * Self.stepsPerTrip
        let route = measured(map)
        func along(_ fraction: Double) -> CGPoint { self.along(map, route.lengths, route.total, fraction) }
        let here = along(progress)
        let blue = Color(red: 0.2, green: 0.56, blue: 1)
        var ground = context
        ground.concatenate(camera)
        var path = Path()
        path.addLines(map.route)
        let style = StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round)
        ground.stroke(path, with: .color(blue.opacity(0.3)), style: style)
        // The way already walked.
        var trail = Path()
        trail.addLines((0...80).map { along(progress * Double($0) / 80) })
        ground.stroke(trail, with: .color(blue), style: style)

        // Haze toward the top, where the map runs into the distance.
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            Gradient(stops: [.init(color: .black.opacity(0.85), location: 0), .init(color: .clear, location: 0.36),
                             .init(color: .clear, location: 0.82), .init(color: .black.opacity(0.55), location: 1)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))

        // The pin the walk is heading for.
        if let last = map.route.last {
            let pin = last.applying(camera)
            let r = min(size.width, size.height * 1.6) / 100 * 1.4
            var stem = Path()
            stem.move(to: pin)
            stem.addLine(to: CGPoint(x: pin.x, y: pin.y - r * 2.4))
            context.stroke(stem, with: .color(.white), lineWidth: r * 0.25)
            let head = CGRect(x: pin.x - r, y: pin.y - r * 3.4, width: r * 2, height: r * 2)
            context.fill(Path(ellipseIn: head), with: .color(.red))
            context.fill(Path(ellipseIn: head.insetBy(dx: r * 0.65, dy: r * 0.65)), with: .color(.white))
        }

        let unit = min(size.width, size.height * 1.6) / 100
        // Words stay planted where the dot stood, the newest largest.
        // How long ago the newest word landed, eased: older words move down a rank along with it.
        let since = Ease.inOut((input.time + Pop.lead - words[now].start) / 0.35)
        for index in max(first, now - 5)...now {
            let age = input.time + Pop.lead - words[index].start
            let current = index == now
            let spot = along(Double(index - first + 1) / Double(Self.stepsPerTrip)).applying(camera)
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
