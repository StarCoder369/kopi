import SwiftUI
import MapKit
import LyricsCore

/// A map picture with room to move around in, and the route across it.
struct MapScene {
    static let size = CGSize(width: 900, height: 660)

    var image: NSImage
    /// Route in the picture's coordinates, origin top left.
    var route: [CGPoint]

    @MainActor
    static func make(for place: Place) async -> MapScene? {
        let start = CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude)
        let end = CLLocationCoordinate2D(latitude: place.latitude + 0.0035, longitude: place.longitude + 0.007)

        let options = MKMapSnapshotter.Options()
        options.camera = MKMapCamera(
            lookingAtCenter: CLLocationCoordinate2D(latitude: (start.latitude + end.latitude) / 2,
                                                    longitude: (start.longitude + end.longitude) / 2),
            fromDistance: 2000, pitch: 45, heading: 0)
        options.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .realistic, emphasisStyle: .default)
        options.size = size
        options.appearance = NSAppearance(named: .darkAqua)
        guard let snapshot = try? await MKMapSnapshotter(options: options).start() else { return nil }

        // Real streets when directions are available, otherwise a straight hop.
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: start))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: end))
        request.transportType = .walking
        var coordinates = [start, end]
        if let line = try? await MKDirections(request: request).calculate().routes.first?.polyline {
            coordinates = [CLLocationCoordinate2D](repeating: start, count: line.pointCount)
            line.getCoordinates(&coordinates, range: NSRange(location: 0, length: line.pointCount))
        }
        // Snapshot points already count from the top left on macOS 14 and later when flipped here.
        let route = coordinates.map { coordinate -> CGPoint in
            let point = snapshot.point(for: coordinate)
            return CGPoint(x: point.x, y: size.height - point.y)
        }
        return MapScene(image: snapshot.image, route: route)
    }
}

/// Marks shared by the map cards and the walk.
enum MapMark {
    static let blue = Color(red: 0.16, green: 0.55, blue: 1)
    /// The darker rim of the route.
    static let edge = Color(red: 0.03, green: 0.27, blue: 0.62)

    /// A soft blue glow with a faint ring, lying flat on the ground round the location dot.
    static func halo(_ context: inout GraphicsContext, at point: CGPoint, radius: Double) {
        var flat = context
        flat.translateBy(x: point.x, y: point.y)
        flat.scaleBy(x: 1, y: 0.72)
        func circle(_ r: Double) -> Path { Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2)) }
        flat.fill(circle(radius), with: .radialGradient(
            Gradient(stops: [.init(color: blue.opacity(0.5), location: 0.18), .init(color: blue.opacity(0.22), location: 0.72),
                             .init(color: blue.opacity(0), location: 1)]),
            center: .zero, startRadius: 0, endRadius: radius))
        flat.stroke(circle(radius * 0.62), with: .color(blue.opacity(0.45)), lineWidth: max(1, radius * 0.025))
    }
}

/// One frame of a journey: the route ahead, and the location dot hopping along it to the pin.
struct MovingMap: View, Equatable {
    var scene: MapScene
    var journey: Journey
    var time: Double
    /// 0 calm to 1 intense: calm songs glide further between rests.
    var punch: Double

    static func == (a: MovingMap, b: MovingMap) -> Bool {
        a.time == b.time && a.punch == b.punch && a.journey == b.journey && a.scene.image === b.scene.image
    }

    var body: some View {
        Canvas { context, size in
            let progress = journey.progress(at: time, hop: 0.45 - 0.31 * punch)
            let kick = journey.kick(at: time)
            let walked = Route.walked(scene.route, fraction: progress)
            guard let head = walked.last, let first = scene.route.first, let last = scene.route.last else { return }

            // A slow push in that leans toward the traveller.
            let zoom = size.width / MapScene.size.width * (1.7 + 0.35 * progress)
            let middle = CGPoint(x: (first.x + last.x) / 2, y: (first.y + last.y) / 2)
            var focus = CGPoint(x: middle.x + (head.x - middle.x) * 0.45,
                                y: middle.y + (head.y - middle.y) * 0.45)
            // Never show past the edge of the picture.
            let halfW = size.width / 2 / zoom, halfH = size.height / 2 / zoom
            focus.x = min(max(focus.x, halfW), MapScene.size.width - halfW)
            focus.y = min(max(focus.y, halfH), MapScene.size.height - halfH)

            func screen(_ p: CGPoint) -> CGPoint {
                CGPoint(x: size.width / 2 + (p.x - focus.x) * zoom, y: size.height / 2 + (p.y - focus.y) * zoom)
            }
            func circle(_ center: CGPoint, _ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
            }

            let origin = screen(.zero)
            context.draw(Image(nsImage: scene.image),
                         in: CGRect(x: origin.x, y: origin.y, width: MapScene.size.width * zoom,
                                    height: MapScene.size.height * zoom))

            let blue = Color(red: 0.16, green: 0.55, blue: 1)
            let width = size.width / 42
            // The whole route shows faintly; the part travelled is bright.
            var route = Path()
            route.addLines(scene.route.map(screen))
            context.stroke(route, with: .color(blue.opacity(0.55)),
                           style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            var line = Path()
            line.addLines(walked.map(screen))
            var glow = context
            glow.addFilter(.blur(radius: width))
            glow.stroke(line, with: .color(blue),
                        style: StrokeStyle(lineWidth: width * 1.6, lineCap: .round, lineJoin: .round))
            context.stroke(line, with: .color(MapMark.edge),
                           style: StrokeStyle(lineWidth: width * 1.45, lineCap: .round, lineJoin: .round))
            context.stroke(line, with: .color(blue),
                           style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))

            // Destination pin.
            let r = size.width / 24
            let base = screen(last)
            let top = CGPoint(x: base.x, y: base.y - r * 1.9)
            var stem = Path()
            stem.move(to: base)
            stem.addLine(to: top)
            context.stroke(stem, with: .color(.white), lineWidth: r * 0.22)
            context.fill(circle(top, r), with: .color(.red))
            context.fill(circle(top, r * 0.32), with: .color(.white))

            // The location dot: blue with a white rim, swelling and ringing with each hop.
            let here = screen(head)
            let swell = 1 + 0.28 * kick * punch
            MapMark.halo(&context, at: here, radius: r * 3.6)
            context.fill(circle(here, r * (1.4 + 1.9 * (1 - kick))), with: .color(blue.opacity(0.4 * kick)))
            var shadow = context
            shadow.addFilter(.shadow(color: .black.opacity(0.45), radius: r * 0.5))
            shadow.fill(circle(here, r * 1.15 * swell), with: .color(.white))
            context.fill(circle(here, r * 0.78 * swell), with: .color(blue))
        }
    }
}
