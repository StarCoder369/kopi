import SwiftUI
import AppKit
import CoreText
import LyricsCore

/// A night road. Each word is painted on the lane in true perspective; the car pulls up to it as it
/// is sung and rolls over it when the next one comes.
struct NightDriveView: View {
    var input: SceneInput

    var body: some View {
        Canvas { context, size in
            draw(&context, size)
        }
    }

    /// Distance ahead at which the word being sung rests.
    private static let reading = 1.35

    private struct Road {
        var width, height, horizon, bend: Double

        /// A point `across` lane widths from the middle and `ahead` away, on the ground or `up` above it.
        func point(_ across: Double, _ ahead: Double, up: Double = 0) -> CGPoint {
            let near = 1 / ahead
            let far = max(0, 1 - near)
            return CGPoint(x: width / 2 + across * width * 0.34 * near + bend * far * far * width * 0.22,
                           y: horizon + (1 - up) * (height - horizon) * 0.78 * near)
        }
    }

    /// Where each word is painted, as distance along the road, and how long its letters are.
    private struct Layout {
        var places: [Double]
        var depths: [Double]

        init(_ words: [Word]) {
            var at = 0.0
            var places: [Double] = [], depths: [Double] = []
            for (index, word) in words.enumerated() {
                let depth = RoadLetters.depth(word.text)
                if index > 0 { at += depths[index - 1] + 0.75 }
                places.append(at)
                depths.append(depth)
            }
            (self.places, self.depths) = (places, depths)
        }

        /// How far the car has come: still while a word is sung, then a smooth pull up to the next
        /// that begins just before it.
        func travelled(at time: Double, words: [Word], index: Int) -> Double {
            var total = 0.0
            for next in 1..<min(words.count, index + 3) {
                let p = min(1, max(0, (time - words[next].start + 0.22) / 0.46))
                total += (places[next] - places[next - 1]) * p * p * (3 - 2 * p)
            }
            return total
        }
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize) {
        let words = input.words.words
        guard let now = input.words.index(at: input.time + Pop.lead) else { return }
        context.opacity = input.presence(after: words[now])

        let layout = Layout(words)
        let travelled = layout.travelled(at: input.time + Pop.lead, words: words, index: now)
        let road = Road(width: size.width, height: size.height, horizon: size.height * 0.4,
                        bend: 0.55 * sin(travelled * 0.11) + 0.3 * sin(travelled * 0.047 + 2))

        distance(&context, road, travelled: travelled)
        surface(&context, road, travelled: travelled)
        roadside(&context, road, travelled: travelled)
        paint(&context, road, layout: layout, travelled: travelled, now: now)
    }

    // MARK: - Far away

    private func distance(_ context: inout GraphicsContext, _ road: Road, travelled: Double) {
        let w = road.width, h = road.height, horizon = road.horizon
        context.fill(Path(CGRect(x: 0, y: 0, width: w, height: horizon)), with: .linearGradient(
            Gradient(stops: [.init(color: Color(red: 0.008, green: 0.012, blue: 0.022), location: 0),
                             .init(color: Color(red: 0.035, green: 0.055, blue: 0.09), location: 0.7),
                             .init(color: Color(red: 0.16, green: 0.12, blue: 0.1), location: 1)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: horizon)))

        let slide = -road.bend * w * 0.06
        var ridge = Path()
        ridge.move(to: CGPoint(x: -w * 0.2, y: horizon))
        for step in 0...24 {
            let x = -w * 0.2 + w * 1.4 * Double(step) / 24
            let tall = h * (0.012 + 0.05 * WordTrack.noise(step * 5 + 3))
            ridge.addQuadCurve(to: CGPoint(x: x + slide, y: horizon - tall),
                               control: CGPoint(x: x - w * 0.03 + slide, y: horizon - tall * 1.15))
        }
        ridge.addLine(to: CGPoint(x: w * 1.2, y: horizon))
        ridge.closeSubpath()
        context.fill(ridge, with: .color(Color(red: 0.012, green: 0.016, blue: 0.024)))

        // A town a long way off: small warm lights, a few of them flickering.
        for i in 0..<90 {
            let spread = WordTrack.noise(i * 3) - 0.5
            let x = w * (0.68 + spread * spread * spread * 2.6) + slide
            let y = horizon - h * 0.016 * pow(WordTrack.noise(i * 7 + 1), 2) - 1
            let r = 0.7 + 1.5 * WordTrack.noise(i * 11 + 2)
            let glow = 0.35 + 0.5 * WordTrack.noise(i + Int(input.time * 3) * (i % 9 == 0 ? 1 : 0))
            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)),
                         with: .color(Color(red: 1, green: 0.74, blue: 0.42).opacity(glow)))
        }
    }

    // MARK: - The road

    private static let depths: [Double] = (0...30).map { 0.45 + pow(Double($0) / 30, 2.2) * 40 }

    private func strip(_ road: Road, from left: Double, to right: Double) -> Path {
        var path = Path()
        path.addLines(Self.depths.map { road.point(left, $0) } + Self.depths.reversed().map { road.point(right, $0) })
        path.closeSubpath()
        return path
    }

    private func surface(_ context: inout GraphicsContext, _ road: Road, travelled: Double) {
        let w = road.width, h = road.height
        context.fill(Path(CGRect(x: 0, y: road.horizon, width: w, height: h - road.horizon)),
                     with: .color(Color(red: 0.012, green: 0.015, blue: 0.018)))
        context.fill(strip(road, from: -1.25, to: 1.25), with: .color(Color(red: 0.055, green: 0.058, blue: 0.065)))

        // Grain in the asphalt, carried along with the car.
        var gravel = Path()
        let first = Int((travelled * 40).rounded(.down))
        for i in first..<(first + 420) {
            let ahead = Double(i) / 40 - travelled + 0.5
            guard ahead > 0.5 else { continue }
            let p = road.point(WordTrack.noise(i) * 2.4 - 1.2, ahead)
            let r = min(2.6, 2.2 / ahead)
            gravel.addRect(CGRect(x: p.x, y: p.y, width: r, height: r * 0.6))
        }
        context.fill(gravel, with: .color(.white.opacity(0.1)))

        // Headlights: a warm pool that thins out with distance.
        var light = context
        light.clip(to: strip(road, from: -1.6, to: 1.6))
        light.blendMode = .plusLighter
        light.translateBy(x: w / 2, y: h * 0.86)
        light.scaleBy(x: w * 0.5, y: h * 0.36)
        light.fill(Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)), with: .radialGradient(
            Gradient(colors: [Color(red: 1, green: 0.92, blue: 0.76).opacity(0.17 + 0.04 * input.beat * input.punch),
                              .clear]), center: .zero, startRadius: 0, endRadius: 1))

        context.fill(strip(road, from: -1.13, to: -1.1), with: .color(.white.opacity(0.55)))
        context.fill(strip(road, from: 1.1, to: 1.13), with: .color(.white.opacity(0.55)))
        // The broken centre line off to the left of the lane.
        var dashes = Path()
        let length = 0.9, repeatEvery = 2.2
        let offset = travelled.truncatingRemainder(dividingBy: repeatEvery)
        for i in 0..<14 {
            let near = Double(i) * repeatEvery - offset + 0.5, far = near + length
            guard far > 0.5 else { continue }
            let a = max(0.5, near)
            dashes.addLines([road.point(-1.0, a), road.point(-0.965, a), road.point(-0.965, far), road.point(-1.0, far)])
            dashes.closeSubpath()
        }
        context.fill(dashes, with: .color(Color(red: 0.96, green: 0.75, blue: 0.25).opacity(0.75)))
    }

    private func roadside(_ context: inout GraphicsContext, _ road: Road, travelled: Double) {
        // A guard rail on the outside, with a reflector on every post.
        let spacing = 1.7
        let offset = travelled.truncatingRemainder(dividingBy: spacing)
        for side in [-1.0, 1.0] {
            var rail = Path()
            rail.addLines(Self.depths.map { road.point(side * 1.55, $0, up: 0.2) })
            context.stroke(rail, with: .color(.white.opacity(0.14)), lineWidth: 2.5)
            for i in stride(from: 18, through: 0, by: -1) {
                let ahead = Double(i) * spacing - offset + 0.8
                guard ahead > 0.6 else { continue }
                let foot = road.point(side * 1.55, ahead), top = road.point(side * 1.55, ahead, up: 0.24)
                var post = Path()
                post.move(to: foot)
                post.addLine(to: top)
                context.stroke(post, with: .color(.white.opacity(min(0.35, 0.9 / ahead))), lineWidth: min(7, 6 / ahead))
                let r = min(5, 5.5 / ahead + 0.8)
                let color = side < 0 ? Color(red: 1, green: 0.62, blue: 0.2) : Color(red: 0.9, green: 0.95, blue: 1)
                context.fill(Path(ellipseIn: CGRect(x: top.x - r, y: top.y - r, width: r * 2, height: r * 2)),
                             with: .color(color.opacity(min(1, 2.5 / ahead + 0.2))))
            }
        }
        // Somebody else, far ahead.
        let ahead = 11 + 2.5 * sin(input.time * 0.17)
        var glow = context
        glow.addFilter(.shadow(color: .red, radius: 6))
        for across in [0.0, 0.34] {
            let p = road.point(across, ahead, up: 0.28)
            glow.fill(Path(ellipseIn: CGRect(x: p.x - 2.2, y: p.y - 1.6, width: 4.4, height: 3.2)),
                      with: .color(Color(red: 1, green: 0.24, blue: 0.18)))
        }
    }

    // MARK: - Words

    private func paint(_ context: inout GraphicsContext, _ road: Road, layout: Layout, travelled: Double, now: Int) {
        let words = input.words.words
        // Farthest first. Two ahead can be made out; those behind slide under the car.
        for index in stride(from: min(words.count - 1, now + 2), through: max(0, now - 1), by: -1) {
            let near = Self.reading + layout.places[index] - travelled
            let depth = layout.depths[index]
            guard near + depth > 0.62 else { continue }
            let outline = RoadLetters.shape(words[index].text)
            guard outline.width > 0 else { continue }
            let half = min(0.92, outline.width * RoadLetters.widthPerDepth * depth / 2)
            var path = Path()
            for ring in outline.rings {
                let points = ring.map { p in
                    road.point(Double(p.x) / outline.width * 2 * half,
                               max(0.5, near + Double(p.y) * depth))
                }
                path.addLines(points)
                path.closeSubpath()
            }
            let current = index == now
            // The one coming up brightens as the headlights reach it.
            let reached = max(0.16, min(0.5, 1.35 - near * 0.45))
            let passing = min(1, max(0, (near - 0.45) / 0.45))
            let alpha: Double = current ? 1 : index > now ? reached : 0.7 * passing
            let marked = words[index].effect != nil
            let color = marked ? Color(red: 1, green: 0.8, blue: 0.28) : Color(red: 0.95, green: 0.95, blue: 0.92)
            var layer = context
            if current {
                layer.addFilter(.shadow(color: color.opacity(0.35 + 0.35 * input.beat * input.punch), radius: 14))
            }
            layer.fill(path, with: .color(color.opacity(alpha)), style: FillStyle(eoFill: false))
        }
    }
}

/// Letter outlines for road paint: tall condensed capitals, as flat rings of points.
private enum RoadLetters {
    struct Shape {
        /// Width in cap heights.
        var width: Double
        /// Closed rings; x centered on zero, y from the baseline (0) to the cap height (1).
        var rings: [[CGPoint]]
    }

    /// Lane width taken by one cap height of lettering, per unit of depth.
    static let widthPerDepth = 0.62

    nonisolated(unsafe) private static var cache: [String: Shape] = [:]

    /// How far along the road a word's letters stretch: long words are squeezed shorter.
    static func depth(_ text: String) -> Double {
        let width = shape(text).width
        return width > 0 ? min(1.15, max(0.55, 1.84 / (width * widthPerDepth))) : 0.6
    }

    static func shape(_ text: String) -> Shape {
        if let known = cache[text] { return known }
        let font = NSFont.systemFont(ofSize: 100, weight: .heavy, width: .condensed)
        let line = CTLineCreateWithAttributedString(NSAttributedString(
            string: text.uppercased(), attributes: [.font: font, .kern: 3]))
        let outline = CGMutablePath()
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            let attributes = CTRunGetAttributes(run) as NSDictionary
            guard let runFont = attributes[kCTFontAttributeName as String] else { continue }
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &positions)
            for (glyph, at) in zip(glyphs, positions) {
                if let path = CTFontCreatePathForGlyph(runFont as! CTFont, glyph, nil) {
                    outline.addPath(path, transform: CGAffineTransform(translationX: at.x, y: at.y))
                }
            }
        }
        let box = outline.boundingBoxOfPath
        let cap = Double(font.capHeight)
        var rings: [[CGPoint]] = []
        var ring: [CGPoint] = []
        func place(_ p: CGPoint) -> CGPoint {
            CGPoint(x: (p.x - box.midX) / cap, y: p.y / cap)
        }
        // Curves become short straight pieces, and long strokes are cut up too, so they bend
        // correctly in perspective.
        outline.flattened(threshold: 0.5).applyWithBlock { pointer in
            let element = pointer.pointee
            switch element.type {
            case .moveToPoint:
                ring = [element.points[0]]
            case .addLineToPoint:
                guard let from = ring.last else { break }
                let to = element.points[0]
                let pieces = max(1, Int(hypot(to.x - from.x, to.y - from.y) / 8))
                for step in 1...pieces {
                    let t = CGFloat(step) / CGFloat(pieces)
                    ring.append(CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t))
                }
            case .closeSubpath:
                if ring.count > 2 { rings.append(ring.map(place)) }
                ring = []
            default: break
            }
        }
        let shape = Shape(width: box.isNull ? 0 : Double(box.width) / cap, rings: rings)
        if cache.count > 1_500 { cache.removeAll() }
        cache[text] = shape
        return shape
    }
}
