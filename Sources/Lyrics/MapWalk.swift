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
    /// False for the stand-in grid, which is drawn flat.
    var tilted = true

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
        return WalkMap(image: image, route: cells.map { CGPoint(x: $0.0 * side / 24, y: $0.1 * side / 24) },
                       tilted: false)
    }()

    @MainActor
    static func make(around place: Place) async -> WalkMap? {
        func spot(_ north: Double, _ east: Double) -> CLLocationCoordinate2D {
            CLLocationCoordinate2D(latitude: place.latitude + north, longitude: place.longitude + east)
        }
        let from = spot(-0.003, -0.0005), to = spot(0.003, 0.0005)

        let options = MKMapSnapshotter.Options()
        // Looking north and down at a slant, so buildings stand up.
        options.camera = MKMapCamera(lookingAtCenter: spot(0, 0), fromDistance: 2100, pitch: 45, heading: 0)
        options.size = CGSize(width: side, height: side)
        options.appearance = NSAppearance(named: .darkAqua)
        let style = MKStandardMapConfiguration(elevationStyle: .realistic, emphasisStyle: .default)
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
    /// Names in memory, oldest first.
    private var recent: [String] = []

    private struct Saved: Codable, Sendable {
        var name: String
        var route: [CGPoint]
    }

    private nonisolated static let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("local.lyrics.overlay/walks-tilted", isDirectory: true)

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

    private nonisolated static func fileName(_ name: String) -> String { name.filter { $0.isLetter || $0.isNumber } }

    /// A map saved earlier, for this place or, with no name, for any place. Reading and unpacking
    /// the picture happens off the main thread.
    private nonisolated static func saved(_ name: String?) -> (String, WalkMap)? {
        let files = name.map { [folder.appendingPathComponent(fileName($0) + ".json")] }
            ?? ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
                .filter { $0.pathExtension == "json" }.sorted { $0.path < $1.path }
        for file in files {
            let picture = file.deletingPathExtension().appendingPathExtension("png")
            guard let data = try? Data(contentsOf: file),
                  let saved = try? JSONDecoder().decode(Saved.self, from: data),
                  let source = CGImageSourceCreateWithURL(picture as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(
                    source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { continue }
            return (saved.name, WalkMap(image: ready(image), route: saved.route))
        }
        return nil
    }

    private func readSaved(_ name: String?) async -> (String, WalkMap)? {
        await Task.detached(priority: .userInitiated) { Self.saved(name) }.value
    }

    /// Each picture is about ten megabytes, so only the newest two stay in memory.
    private func hold(_ map: WalkMap, name: String) {
        recent.removeAll { $0 == name }
        recent.append(name)
        var next = maps
        next[name] = map
        while recent.count > 2 { next[recent.removeFirst()] = nil }
        maps = next
    }

    private func keep(_ map: WalkMap, name: String) {
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        let base = Self.folder.appendingPathComponent(Self.fileName(name))
        guard let picture = NSBitmapImageRep(cgImage: map.image).representation(using: .png, properties: [:]),
              let data = try? JSONEncoder().encode(Saved(name: name, route: map.route)),
              (try? picture.write(to: base.appendingPathExtension("png"))) != nil else { return }
        try? data.write(to: base.appendingPathExtension("json"))
    }

    func load(_ place: Place) async {
        guard maps[place.name] == nil, !asked.contains(place.name) else { return }
        asked.insert(place.name)
        // Asked again later if this stops early.
        defer { asked.remove(place.name) }
        if let (name, map) = await readSaved(place.name) { return hold(map, name: name) }
        // Walk a saved map while this one is fetched.
        if maps.isEmpty, let (name, map) = await readSaved(nil) { hold(map, name: name) }
        // Failures are usually passing, so it keeps trying, further apart each time, until the
        // style is no longer showing.
        var wait = 0.0
        while !Task.isCancelled {
            do { try await Task.sleep(for: .seconds(wait)) } catch { return }
            if let map = await WalkMap.make(around: place) {
                hold(map, name: place.name)
                keep(map, name: place.name)
                return
            }
            wait = min(120, max(4, wait * 2))
        }
    }
}

private struct UnderLockClock: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True where the lock screen draws its clock above a style and its hint below.
    var underLockClock: Bool {
        get { self[UnderLockClock.self] }
        set { self[UnderLockClock.self] = newValue }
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

/// The song as a walk: a location dot strolls north up real streets toward a pin, the map held
/// north up so the direction never changes. Each line moves the walk on by one unhurried stride,
/// its words filling a card that waits where the stride will end. On arriving, the next walk begins.
struct MapWalkView: View {
    var input: SceneInput
    @ObservedObject private var store = WalkMaps.shared
    @Environment(\.underLockClock) private var underClock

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
            .task(id: place.name) { await store.load(place) }
        }
    }

    /// Lines it takes to walk from one end to the other.
    private static let stridesPerTrip = 12
    /// The longest a stride lasts, however long the line is held.
    private static let stride = 2.4

    private struct View3D {
        var transform: CGAffineTransform
        var progress: Double
        var line: Int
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

    /// The sung lines, as the walk counts them.
    private var lines: [[Word]] { input.timeline.bubbles.map(\.line.words) }

    private func line(at time: Double, in lines: [[Word]]) -> Int? {
        lines.lastIndex { $0.first.map { $0.start <= time + Pop.lead } == true }
    }

    private func camera(in size: CGSize, map: WalkMap) -> View3D? {
        let lines = lines
        guard let now = line(at: input.time, in: lines) else { return nil }
        let route = measured(map)
        let first = now / Self.stridesPerTrip * Self.stridesPerTrip
        /// How far along this walk the dot is at `time`: each line starts one gentle stride.
        func progress(_ time: Double) -> Double {
            guard let index = line(at: time, in: lines), index >= first else { return 0 }
            let begun = lines[index][0].start
            let until = index + 1 < lines.count ? lines[index + 1][0].start : begun + Self.stride
            let length = max(0.9, min(Self.stride, until - begun))
            // A line that comes early takes over from wherever the last stride had got to.
            // Worked out from the start of the walk, so quick lines never make the dot leap.
            var from = 0.0
            for earlier in first..<index {
                let started = lines[earlier][0].start, next = lines[earlier + 1][0].start
                let was = max(0.9, min(Self.stride, next - started))
                from += (Double(earlier - first + 1) - from) * Ease.inOut((next - started) / was)
            }
            let to = Double(index - first + 1)
            return (from + (to - from) * Ease.inOut((time + Pop.lead - begun) / length)) / Double(Self.stridesPerTrip)
        }
        // The camera trails the dot, averaged over a long window so that it never jerks.
        var focus = CGPoint.zero
        let weights = (0..<24).map { pow(sin(.pi * (Double($0) + 0.5) / 24), 2) }
        let all = weights.reduce(0, +)
        for sample in 0..<24 {
            let weight = CGFloat(weights[sample] / all)
            let p = along(map, route.lengths, route.total, progress(input.time - Double(sample) * 0.11))
            focus.x += p.x * weight
            focus.y += p.y * weight
        }
        let zoom = max(size.width, size.height) / 500
        // The picture is already tilted; the stand-in grid is flat and gets squeezed instead.
        let squeeze = map.tilted ? 1 : 0.74
        var camera = CGAffineTransform(translationX: size.width / 2, y: size.height * 0.66)
        camera = camera.scaledBy(x: zoom, y: zoom * squeeze)
        camera = camera.translatedBy(x: -focus.x, y: -focus.y)
        // Each new walk fades in, so the move back to the start is never seen as a leap.
        let arriving = Ease.out((input.time + Pop.lead - lines[first][0].start) / 0.9)
        return View3D(transform: camera, progress: progress(input.time), line: now, presence: arriving)
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize, view: View3D, map: WalkMap, name: String) {
        let lines = lines
        let now = view.line, camera = view.transform, progress = view.progress
        let first = now / Self.stridesPerTrip * Self.stridesPerTrip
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
        // Through the route's own corners, so what has been walked stays put and only the tip grows.
        trail.addLines(Route.walked(map.route, fraction: progress))
        ground.stroke(trail, with: .color(MapMark.edge), style: StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round))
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
        // The card of the line just left fades as the new one opens.
        let since = input.time + Pop.lead - lines[now][0].start
        if now > first, since < 0.5 {
            card(&context, size, words: lines[now - 1], strength: 1 - Ease.out(since / 0.4),
                 spot: along(Double(now - first) / Double(Self.stridesPerTrip)).applying(camera), unit: unit)
        }
        card(&context, size, words: lines[now], strength: Ease.out((since - 0.1) / 0.35),
             spot: along(Double(now - first + 1) / Double(Self.stridesPerTrip)).applying(camera), unit: unit)

        // The location dot, with one soft ring as each line begins.
        let dot = here.applying(camera)
        let ring = Ease.out(since / 1.2)
        MapMark.halo(&context, at: dot, radius: unit * 6.5)
        func circle(_ r: Double) -> Path {
            Path(ellipseIn: CGRect(x: dot.x - r, y: dot.y - r * 0.82, width: r * 2, height: r * 1.64))
        }
        context.fill(circle(unit * (1.6 + 2.6 * ring)), with: .color(blue.opacity(0.3 * (1 - ring))))
        var shadow = context
        shadow.addFilter(.shadow(color: .black.opacity(0.5), radius: unit * 0.8))
        shadow.fill(circle(unit * 1.5), with: .color(.white))
        context.fill(circle(unit * 1.05), with: .color(blue))

        let label = context.resolve(Text(name).font(.system(size: unit * 1.5, weight: .semibold))
            .foregroundColor(.white.opacity(0.8)))
        context.draw(label, // On the lock screen the hint has the bottom edge.
                     at: CGPoint(x: size.width / 2,
                                 y: underClock ? size.height * 0.9 : size.height - unit * 4))
    }

    /// A line's card, planted above `spot`. It is laid out for the whole line from the start, so
    /// nothing moves as its words are sung: each simply lights up.
    private func card(_ context: inout GraphicsContext, _ size: CGSize, words: [Word], strength: Double,
                      spot: CGPoint, unit: Double) {
        guard strength > 0 else { return }
        let font = Style.font.font(unit * 3.8, .bold)
        let gap = unit * 1.1, room = min(size.width * 0.62, unit * 52)
        let measured: [(word: Word, size: CGSize)] = words.map { word in
            (word, context.resolve(Text(word.text).font(font))
                .measure(in: CGSize(width: size.width * 3, height: size.height)))
        }
        var rows: [[(word: Word, size: CGSize)]] = [[]]
        var used = 0.0
        for item in measured {
            if used + item.size.width > room, !(rows.last?.isEmpty ?? true) {
                rows.append([])
                used = 0
            }
            rows[rows.count - 1].append(item)
            used += item.size.width + gap
        }
        let widths: [Double] = rows.map { row in
            row.reduce(0) { $0 + $1.size.width } + gap * Double(max(0, row.count - 1))
        }
        let tall = (measured.first?.size.height ?? 0)
        let wide = (widths.max() ?? 0) + unit * 4, high = tall * Double(rows.count) + unit * 2.4
        // Held inside the screen, whatever the map is doing.
        let middle = min(size.width - wide / 2 - unit * 2, max(wide / 2 + unit * 2, spot.x))
        // Wide screens zoom further in, which would carry the card up into the lock screen's clock.
        let top = max(underClock ? size.height * 0.24 : unit * 3, spot.y - unit * 6 - high)
        let box = CGRect(x: middle - wide / 2, y: top, width: wide, height: high)
        var layer = context
        layer.opacity = context.opacity * strength
        var stem = Path()
        stem.move(to: spot)
        stem.addLine(to: CGPoint(x: min(box.maxX - unit * 2, max(box.minX + unit * 2, spot.x)), y: box.maxY))
        layer.stroke(stem, with: .color(.white.opacity(0.7)), lineWidth: max(1, unit * 0.18))
        layer.fill(Path(ellipseIn: CGRect(x: spot.x - unit * 0.45, y: spot.y - unit * 0.37,
                                          width: unit * 0.9, height: unit * 0.74)), with: .color(.white))
        var back = layer
        back.addFilter(.shadow(color: .black.opacity(0.45), radius: unit * 1.2, y: unit * 0.5))
        back.fill(Path(roundedRect: box, cornerRadius: unit * 2, style: .continuous),
                  with: .color(Color(red: 0.1, green: 0.11, blue: 0.14).opacity(0.94)))
        for (number, row) in rows.enumerated() {
            var x = middle - widths[number] / 2
            for item in row {
                // Words still to come wait faintly in their places.
                let lit = Ease.out((input.time + Pop.lead - item.word.start) / 0.22)
                layer.draw(Text(item.word.text).font(font).foregroundColor(.white.opacity(0.26 + 0.74 * lit)),
                           at: CGPoint(x: x + item.size.width / 2,
                                       y: top + unit * 1.2 + tall * (Double(number) + 0.5)))
                x += item.size.width + gap
            }
        }
    }
}
