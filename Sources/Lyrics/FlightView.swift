import SwiftUI
import LyricsCore

/// Motion graphics in depth: the camera flies through thick lettering while shapes tumble past.
struct FlightView: View {
    var input: SceneInput

    var body: some View {
        GeometryReader { space in
            scene(in: space.size)
        }
    }

    @ViewBuilder
    private func scene(in size: CGSize) -> some View {
        if let now = input.words.index(at: input.time + Pop.lead) {
            stage(now, size: size)
        }
    }

    private func stage(_ now: Int, size: CGSize) -> some View {
        let word = input.words.stars[now].word
        let age: Double = input.time + Pop.lead - word.start
        // No beat shoves here: a jump on each hit reads as a glitch.
        let stops = Flight.stops(input.words.words.map(\.start))
        let camera = Flight.camera(at: input.time, arrivals: Flight.arrivals(stops.times),
                                   travel: 0.9 - 0.4 * input.punch, energy: input.punch)
        let half: Double = min(size.height / 2, size.width / 3)
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let view = camera

        return ZStack {
            world(camera: view, center: center, half: half)
            // Farthest first, so nearer words cover them.
            ForEach(Array((max(0, now - 3)...now)), id: \.self) { index in
                lettering(index, stop: stops.words[index],
                          lines: stops.words.filter { $0.stop == stops.words[index].stop }.count, current: index == now, camera: view, center: center, half: half)
            }
        }
        .opacity(input.presence(after: word))
    }

    // MARK: - Words

    private func lettering(_ index: Int, stop: (stop: Int, line: Int), lines: Int, current: Bool, camera: Flight.Camera, center: CGPoint, half: Double) -> some View {
        let word = input.words.stars[index].word
        let station = Flight.station(stop.stop)
        var spot = station.point
        // A stack is centered on its stop, where the camera is looking.
        spot.y += (Double(stop.line) - Double(lines - 1) / 2) * Flight.line
        let shown = Flight.project(spot, camera)
        let age: Double = input.time + Pop.lead - word.start
        let pop = current ? Pop.at(age, punch: input.punch) : Pop()
        let scale: Double = shown?.scale ?? 0
        let size: Double = half * 0.5 * min(3.2, scale)
        // Words left behind fade, faster when they loom close.
        let passed: Double = current ? 0 : min(1, max(0, (input.time + Pop.lead - input.words.stars[index + 1].word.start) / 0.35))
        let faded: Double = max(0, 0.65 - max(0, scale - 1) * 0.6)
        let alpha: Double = shown == nil ? 0 : current ? pop.opacity : 1 + (faded - 1) * passed
        // The word keeps facing its own way, so the camera sees it turn as it moves around.
        let turnY: Double = max(-1.3, min(1.3, station.yaw - camera.yaw))
        let turnX: Double = max(-1.0, min(1.0, station.pitch - camera.pitch))
        let lean = CGSize(width: sin(turnY) * 0.03, height: 0.012 - sin(turnX) * 0.03)
        let playing = input.effectsOn && current && word.effect.map { age < $0.duration } == true
        let blur: Double = pop.blur * size

        // Rounded, so the picture of the word is redrawn only when its look changes noticeably.
        let steady = CGSize(width: (lean.width * 250).rounded() / 250, height: (lean.height * 250).rounded() / 250)
        let base = Double(SolidText.base)
        let solid = SolidText(text: word.text, font: input.font(base, .heavy), lean: steady,
                              face: current || passed < 0.5 ? .white : input.accent, side: input.accent)
            .equatable()
        let placed = solid
            .scaleEffect(max(0.01, size / base))
            .modifier(EffectLook(effect: playing ? word.effect : nil, elapsed: max(0, age), punch: input.punch,
                                 unit: size * 0.4))
            .scaleEffect(pop.scale)
            .rotation3DEffect(.radians(-turnY), axis: (x: 0, y: 1, z: 0), perspective: 0.7)
            .rotation3DEffect(.radians(turnX), axis: (x: 1, y: 0, z: 0), perspective: 0.7)
            .rotationEffect(.radians(camera.roll))
        return placed
            .modifier(SoftBlur(radius: blur))
            .opacity(alpha)
            .position(x: center.x + (shown?.x ?? 0) * half, y: center.y + (shown?.y ?? 0) * half)
    }

    // MARK: - Surroundings

    private static let edges = [(0, 1), (2, 3), (4, 5), (6, 7), (0, 2), (1, 3), (4, 6), (5, 7), (0, 4), (1, 5), (2, 6), (3, 7)]

    private func world(camera: Flight.Camera, center: CGPoint, half: Double) -> some View {
        Canvas { context, _ in
            var batches: [Int: Path] = [:]
            func screen(_ p: Flight.Point) -> (CGPoint, Double, Double)? {
                Flight.project(p, camera).map {
                    (CGPoint(x: center.x + $0.x * half, y: center.y + $0.y * half), $0.scale, $0.depth)
                }
            }
            func line(_ a: Flight.Point, _ b: Flight.Point, _ white: Bool, _ heavy: Bool) {
                guard let from = screen(a), let to = screen(b) else { return }
                let near = max(0, min(3, Int((1.3 - min(from.2, to.2) / 40) * 3)))
                guard near > 0 else { return }
                let key = near * 4 + (white ? 2 : 0) + (heavy ? 1 : 0)
                batches[key, default: Path()].move(to: from.0)
                batches[key, default: Path()].addLine(to: to.0)
            }

            // A floor and a ceiling grid, so climbing and diving can be felt.
            let look = camera.target
            let gx = (look.x / 6).rounded(.down) * 6, gz = (look.z / 6).rounded(.down) * 6
            for level in [15.0, -16.0] {
                for row in -4...7 {
                    let z = gz + Double(row) * 6
                    for column in -5..<5 {
                        let x = gx + Double(column) * 6
                        line(.init(x, level, z), .init(x + 6, level, z), false, false)
                        line(.init(x, level, z), .init(x, level, z + 6), false, false)
                    }
                }
            }

            // Tumbling cubes and sparks scattered all around the route.
            let here = Int((look.z / 6.5).rounded())
            for slot in (here - 5)..<(here + 9) {
                for copy in 0..<2 {
                    let key = slot * 2 + copy
                    let a = WordTrack.noise(key * 7 + 1), b = WordTrack.noise(key * 13 + 2), c = WordTrack.noise(key * 29 + 3)
                    let path = Flight.station(max(0, slot)).point
                    // Pushed well away from the word itself, in any direction.
                    let angle: Double = a * 6.28
                    let away: Double = 7 + b * 9
                    let middle = Flight.Point(path.x + cos(angle) * away, path.y + sin(angle) * away * 0.7,
                                              path.z + (c - 0.5) * 9)
                    let r: Double = (0.45 + c * 1.1) * (1 + 0.45 * input.beat * input.punch)
                    let spin: Double = input.time * (0.4 + a) * (0.4 + input.punch) + b * 6
                    let corners: [Flight.Point] = (0..<8).map { i in
                        let x: Double = i & 1 == 0 ? -r : r, y: Double = i & 2 == 0 ? -r : r, z: Double = i & 4 == 0 ? -r : r
                        let rx = x * cos(spin) - z * sin(spin), rz = x * sin(spin) + z * cos(spin)
                        let ry = y * cos(spin * 0.7) - rz * sin(spin * 0.7), rz2 = y * sin(spin * 0.7) + rz * cos(spin * 0.7)
                        return .init(middle.x + rx, middle.y + ry, middle.z + rz2)
                    }
                    for (i, j) in Self.edges { line(corners[i], corners[j], key.isMultiple(of: 3), true) }
                    if let spark = screen(.init(path.x - (middle.x - path.x) * 0.5, path.y - (middle.y - path.y) * 0.8, middle.z + 2)) {
                        let d = 4.5 * min(3, spark.1)
                        context.fill(Path(ellipseIn: CGRect(x: spark.0.x - d, y: spark.0.y - d, width: d * 2, height: d * 2)),
                                     with: .color(.white.opacity(max(0, min(0.8, 1.2 - spark.2 / 35)))))
                    }
                }
            }
            for (key, path) in batches {
                let near = Double(key / 4) / 3
                // The grids stay faint so the words stand clear of them.
                let strength = key & 1 != 0 ? near * 0.85 : near * 0.38
                context.stroke(path, with: .color((key & 2 != 0 ? Color.white : input.accent).opacity(strength)),
                               lineWidth: key & 1 != 0 ? 1 + 1.4 * near : 1)
            }
        }
        .drawingGroup()
    }
}

/// Lettering with thickness: darker copies stacked behind the face.
private struct SolidText: View, Equatable {
    /// The one size words are drawn at before being scaled to fit their distance.
    static let base: CGFloat = 130

    var text: String
    var font: Font
    /// Direction the sides extend, as a fraction of the size per layer.
    var lean: CGSize
    var face: Color
    var side: Color

    var body: some View {
        ZStack {
            ForEach(Array((1...5).reversed()), id: \.self) { layer in
                Text(text).font(font)
                    .foregroundStyle(side)
                    .brightness(-0.12 - Double(layer) * 0.07)
                    .offset(x: lean.width * Self.base * 1.8 * Double(layer), y: lean.height * Self.base * 1.8 * Double(layer))
            }
            Text(text).font(font).foregroundStyle(face)
        }
        .lineLimit(1)
        .fixedSize()
        .padding(Self.base * 0.3)
        // Flattened into one layer so turning it moves a single picture.
        .compositingGroup()
    }
}

/// Blurs only while there is something to blur.
private struct SoftBlur: ViewModifier {
    var radius: Double

    func body(content: Content) -> some View {
        if radius > 0.05 { content.blur(radius: radius) } else { content }
    }
}
