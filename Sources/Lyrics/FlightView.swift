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
        // No beat shoves here: a jump on each hit reads as a glitch.
        let stops = Flight.stops(input.words.words.map(\.start))
        // The camera sets off as a phrase begins, following its first word.
        let travel = 0.95 - 0.3 * input.punch
        let arrivals = Flight.arrivals(stops.times, lag: travel)
        let camera = Flight.camera(at: input.time + Pop.lead, arrivals: arrivals, travel: travel, energy: input.punch)
        let half: Double = min(size.height / 2, size.width / 3)
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let current = stops.words[now].stop
        // This phrase and the two before it, which are fading away.
        let first = stops.words.firstIndex { $0.stop >= current - 2 } ?? now

        return ZStack {
            world(camera: camera, stop: current, center: center, half: half)
            // Farthest first, so nearer words cover them.
            ForEach(Array(first...now), id: \.self) { index in
                let stop = stops.words[index].stop
                let members = stops.words.indices.filter { stops.words[$0].stop == stop }
                // Seconds since the phrase after this one began.
                let left: Double = stop + 1 < stops.times.count ? input.time + Pop.lead - stops.times[stop + 1] : -1
                // How far the flight to this phrase has got.
                let flight: Double = min(1, max(0, (input.time + Pop.lead - stops.times[stop])
                                                    / max(0.05, arrivals[stop] - stops.times[stop])))
                lettering(index, stop: stop, members: members, left: left, flight: flight, current: index == now,
                          camera: camera, center: center, half: half)
            }
        }
        .opacity(input.presence(after: word))
    }

    // MARK: - Words

    /// A word's size in its phrase, in ems: short words are set large and long ones small, so the
    /// stacked block comes out roughly even.
    private func weight(_ index: Int) -> Double {
        max(0.45, min(1.45, 4.8 / max(3.3, Double(input.words.stars[index].word.text.count))))
    }

    private func lettering(_ index: Int, stop: Int, members: [Int], left: Double, flight: Double, current: Bool,
                           camera: Flight.Camera, center: CGPoint, half: Double) -> some View {
        let word = input.words.stars[index].word
        let station = Flight.station(stop)
        // The block is laid out for the whole phrase from the start, so nothing shifts as words arrive.
        let advance: Double = 2.5
        let total: Double = members.reduce(0) { $0 + weight($1) * advance }
        let fit: Double = min(1, 5.6 / max(0.1, total))
        let above: Double = members.filter { $0 < index }.reduce(0) { $0 + weight($1) * advance }
        let rank = index - (members.first ?? index)

        // Each word springs into its place from a different side, overshooting a touch.
        let age: Double = input.time + Pop.lead - word.start
        let p: Double = min(1, max(0, age / (0.5 - 0.18 * input.punch)))
        let back: Double = 1.3
        let spring: Double = 1 + (back + 1) * pow(p - 1, 3) + back * pow(p - 1, 2)
        let rest: Double = 1 - spring
        let entry = (index + stop) % 4
        // The first word of a phrase carries the camera there instead.
        let carrier = rank == 0 && stop > 0
        let slide: Double = carrier ? 0 : entry == 0 ? -3.5 * rest : entry == 2 ? 3.5 * rest : 0
        let rise: Double = carrier ? 0 : entry == 1 ? 2 * rest : 0
        let grow: Double = !carrier && entry == 3 ? 1 + 0.8 * rest : 1
        let hinge: Double = !carrier && entry == 1 ? 1.2 * rest : 0

        // Lines alternate a little left and right of the middle.
        let stagger: Double = members.count > 1 ? (rank.isMultiple(of: 2) ? -0.35 : 0.35) : 0
        let across: Double = (stagger + slide) * fit
        let down: Double = (above + weight(index) * advance / 2 - total / 2 + rise) * fit
        var spot = station.point
        spot.x += cos(station.yaw) * across
        spot.z -= sin(station.yaw) * across
        spot.y += down

        // It leaves from where the last phrase was and travels a little ahead of the camera: falling
        // and landing for a drop, whipping across, or sinking away into the distance.
        var stretch = CGSize(width: 1, height: 1)
        if carrier, flight < 1 {
            let move = Flight.move(into: stop)
            let from = Flight.station(stop - 1).point
            let ahead = min(1, flight * 1.12)
            let glide = ahead * ahead * ahead * (ahead * (ahead * 6 - 15) + 10)
            var progress = glide
            if move == .drop {
                // Gathers speed like something falling, then settles with one small bounce.
                let fall = min(1, ahead / 0.78)
                progress = ahead < 0.78 ? fall * fall * (2 - fall * fall)
                    : 1 - 0.035 * sin((ahead - 0.78) / 0.22 * .pi)
                let speed = ahead < 0.78 ? sin(fall * .pi) : 0
                let landing = ahead >= 0.78 ? sin((ahead - 0.78) / 0.22 * .pi) : 0
                stretch = CGSize(width: 1 - 0.14 * speed + 0.18 * landing,
                                 height: 1 + 0.26 * speed - 0.2 * landing)
            } else if move != .deeper {
                let speed = sin(glide * .pi)
                stretch = CGSize(width: 1 + 0.22 * speed, height: 1 - 0.08 * speed)
            }
            // Just past the edge of the last phrase, so it does not cross the words already there.
            let start = Flight.Point(from.x + (move == .right ? 4.5 : move == .left ? -4.5 : 0),
                                     from.y + (move == .drop ? 4.4 : move == .deeper ? 3.6 : 0),
                                     from.z - (move == .deeper ? 2 : 0))
            spot = .mix(start, spot, progress)
        }
        let shown = Flight.project(spot, camera)
        let scale: Double = shown?.scale ?? 0
        let size: Double = half * 0.5 * min(3.2, scale) * weight(index) * fit

        // A phrase left behind dims at once, then fades out, sooner if it looms close.
        let gone: Double = max(0, left)
        let dim: Double = 1 - 0.6 * min(1, gone / 0.25)
        let fade: Double = max(0, 1 - gone / 1.5) * (gone > 0 ? max(0, 1 - max(0, scale - 1.1) * 0.9) : 1)
        let alpha: Double = shown == nil ? 0 : min(1, p * 2.5) * dim * fade
        // The word keeps facing its own way, so the camera sees it turn as it moves around.
        let turnY: Double = max(-1.3, min(1.3, station.yaw - camera.yaw))
        let turnX: Double = max(-1.0, min(1.0, station.pitch - camera.pitch))
        let lean = CGSize(width: sin(turnY) * 0.03, height: 0.012 - sin(turnX) * 0.03)
        let playing = input.effectsOn && current && word.effect.map { age < $0.duration } == true

        // Rounded, so the picture of the word is redrawn only when its look changes noticeably.
        let steady = CGSize(width: (lean.width * 250).rounded() / 250, height: (lean.height * 250).rounded() / 250)
        let base = Double(SolidText.base)
        let solid = SolidText(text: word.text, font: input.font(base, .heavy), lean: steady,
                              face: .white, side: input.accent)
            .equatable()
        // In every other phrase one word, the longest, gets a slab of color wiped in behind it.
        let longest = members.max { input.words.stars[$0].word.text.count < input.words.stars[$1].word.text.count }
        let slab: Bool = index == longest && !stop.isMultiple(of: 2)
        let wipe: Double = 1 - pow(1 - min(1, max(0, (age - 0.08) / 0.35)), 3)
        let placed = solid
            .background {
                if slab {
                    Rectangle().fill(input.accent.opacity(0.55))
                        .padding(.horizontal, base * 0.18).padding(.vertical, base * 0.24)
                        .scaleEffect(x: wipe, y: 1, anchor: .leading)
                }
            }
            .scaleEffect(max(0.01, size / base))
            .modifier(EffectLook(effect: playing ? word.effect : nil, elapsed: max(0, age), punch: input.punch,
                                 unit: size * 0.4))
            .scaleEffect(grow)
            .scaleEffect(x: stretch.width, y: stretch.height)
            .rotation3DEffect(.radians(-turnY), axis: (x: 0, y: 1, z: 0), perspective: 0.7)
            .rotation3DEffect(.radians(turnX + hinge), axis: (x: 1, y: 0, z: 0), perspective: 0.7)
            .rotationEffect(.radians(camera.roll))
        return placed
            .opacity(alpha)
            .position(x: center.x + (shown?.x ?? 0) * half, y: center.y + (shown?.y ?? 0) * half)
    }

    // MARK: - Surroundings

    private static let edges = [(0, 1), (2, 3), (4, 5), (6, 7), (0, 2), (1, 3), (4, 6), (5, 7), (0, 4), (1, 5), (2, 6), (3, 7)]

    private func world(camera: Flight.Camera, stop: Int, center: CGPoint, half: Double) -> some View {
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

            let look = camera.target
            // Specks on a loose lattice all around, near ones sliding past faster than far ones.
            var specks: [Int: Path] = [:]
            let cell = 6.0
            let bx = Int((look.x / cell).rounded()), by = Int((look.y / cell).rounded()),
                bz = Int((look.z / cell).rounded())
            for ix in (bx - 5)...(bx + 5) {
                for iy in (by - 4)...(by + 4) {
                    for iz in (bz)...(bz + 5) {
                        let seed = ix &* 73 &+ iy &* 179 &+ iz &* 283
                        let p = Flight.Point(Double(ix) * cell + 4 * (WordTrack.noise(seed) - 0.5),
                                             Double(iy) * cell + 4 * (WordTrack.noise(seed &+ 1) - 0.5),
                                             Double(iz) * cell + 4 * (WordTrack.noise(seed &+ 2) - 0.5))
                        // Faded toward the edges of the lattice, so none appear or vanish suddenly.
                        let edge = min(1, max(0, (28 - abs(p.x - look.x)) / 8)) * min(1, max(0, (22 - abs(p.y - look.y)) / 7))
                            * min(1, max(0, (30 - (p.z - look.z)) / 10)) * min(1, max(0, (p.z - look.z + 1) / 4))
                        guard edge > 0.05, let at = screen(p) else { continue }
                        let r = min(4, 1.7 * at.1)
                        specks[Int(edge * 3.99), default: Path()].addEllipse(
                            in: CGRect(x: at.0.x - r, y: at.0.y - r, width: r * 2, height: r * 2))
                    }
                }
            }
            for (level, path) in specks {
                context.fill(path, with: .color(.white.opacity(0.14 + 0.13 * Double(level))))
            }

            // Tumbling cubes and sparks scattered all around the route.
            for slot in (stop - 2)..<(stop + 5) {
                for copy in 0..<2 {
                    let key = slot * 2 + copy
                    let a = WordTrack.noise(key * 7 + 1), b = WordTrack.noise(key * 13 + 2), c = WordTrack.noise(key * 29 + 3)
                    let path = Flight.station(max(0, slot)).point
                    // Pushed well away from the word itself, in any direction.
                    let angle: Double = a * 6.28
                    let away: Double = 7 + b * 9
                    let middle = Flight.Point(path.x + cos(angle) * away, path.y + sin(angle) * away * 0.7,
                                              path.z + (c - 0.5) * 9)
                    let r: Double = (0.45 + c * 1.1) * (1 + 0.18 * input.beat * input.punch)
                    let spin: Double = input.time * (0.4 + a) * (0.4 + input.punch) + b * 6
                    let corners: [Flight.Point] = (0..<8).map { i in
                        let x: Double = i & 1 == 0 ? -r : r, y: Double = i & 2 == 0 ? -r : r, z: Double = i & 4 == 0 ? -r : r
                        let rx = x * cos(spin) - z * sin(spin), rz = x * sin(spin) + z * cos(spin)
                        let ry = y * cos(spin * 0.7) - rz * sin(spin * 0.7), rz2 = y * sin(spin * 0.7) + rz * cos(spin * 0.7)
                        return .init(middle.x + rx, middle.y + ry, middle.z + rz2)
                    }
                    for (i, j) in Self.edges { line(corners[i], corners[j], key.isMultiple(of: 3), true) }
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
