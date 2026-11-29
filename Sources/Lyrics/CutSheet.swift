import SwiftUI
import LyricsCore

/// Motion graphics cut from flat color: every phrase is a fresh sheet that wipes over the last, and
/// every word slams in on its own block, set as large as the block allows.
struct CutSheetView: View {
    var input: SceneInput
    /// Over the desktop the sheet is a poster in the middle; elsewhere it fills the space.
    var onDesktop = false

    var body: some View {
        Canvas { context, size in
            draw(in: &context, size: size)
        }
    }

    /// Seconds a new sheet takes to cross, and a word's block to open.
    private static let wipe = 0.34
    private static let open = 0.26

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        let clock = input.time + Pop.lead
        guard let now = input.words.index(at: clock) else { return }
        let stops = Flight.stops(input.words.words.map(\.start))
        let current = stops.words[now].stop

        let full = CGRect(origin: .zero, size: size)
        var sheet = full
        if onDesktop {
            let width = min(size.width * 0.66, size.height * 1.25)
            let height = min(size.height * 0.62, width * 0.68)
            sheet = CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height)
            context.clip(to: Path(roundedRect: sheet, cornerRadius: height * 0.03, style: .continuous))
        }

        let palette = Palette(accent: input.accent)
        let age = clock - stops.times[current]
        // The sheet before shows until the new one has covered it.
        if current > 0, age < Self.wipe + 0.08 {
            page(current - 1, stops: stops, sheet: sheet, palette: palette, clock: clock, in: &context)
        }
        // A bright leading strip goes first, the sheet itself a moment behind.
        let side = current % 4
        if current > 0, age < Self.wipe + 0.08 {
            context.fill(Path(Self.revealed(sheet, from: side, by: Self.ease(age / Self.wipe))),
                         with: .color(palette.scheme(current).second))
        }
        let covered = current > 0 ? Self.ease((age - 0.07) / Self.wipe) : Self.ease(age / Self.wipe)
        var top = context
        top.clip(to: Path(Self.revealed(sheet, from: side, by: covered)))
        page(current, stops: stops, sheet: sheet, palette: palette, clock: clock, in: &top)
    }

    /// One phrase's sheet with the words sung so far.
    private func page(_ stop: Int, stops: (words: [(stop: Int, line: Int)], times: [Double]), sheet: CGRect,
                      palette: Palette, clock: Double, in context: inout GraphicsContext) {
        let colors = palette.scheme(stop)
        context.fill(Path(sheet), with: .color(colors.ground))
        guard let first = stops.words.firstIndex(where: { $0.stop == stop }) else { return }
        var members: [Int] = []
        var index = first
        while index < stops.words.count, stops.words[index].stop == stop {
            members.append(index)
            index += 1
        }

        // The whole sheet pushes in slowly and kicks a little on the beat.
        let held = max(0, clock - stops.times[stop])
        let zoom = 1 + min(0.035, held * 0.012) + 0.012 * input.beat * input.punch
        var layer = context
        layer.translateBy(x: sheet.midX, y: sheet.midY)
        let tilted = stop % 3 == 2
        if tilted { layer.rotate(by: .degrees(stop % 2 == 0 ? -7 : 6)) }
        layer.scaleBy(x: zoom, y: zoom)
        layer.translateBy(x: -sheet.midX, y: -sheet.midY)

        let inset = min(sheet.width, sheet.height) * (tilted ? 0.1 : 0.055)
        let blocks = layout(members, style: stop % 3, in: sheet.insetBy(dx: inset, dy: inset), context: layer)
        for (rank, block) in blocks.enumerated() {
            let word = input.words.stars[block.index].word
            // The first word waits for the sheet to be mostly across.
            let age = clock - max(word.start, stops.times[stop] + 0.1)
            guard age >= 0 else { continue }
            let p = Self.ease(age / Self.open)
            let from = (rank + stop) % 2 == 0 ? 0 : 2
            let fill = rank % 2 == 0 ? colors.first : colors.second
            let shown = Self.revealed(block.rect, from: block.upright ? 1 : from, by: p)
            var inside = layer
            inside.clip(to: Path(shown))
            inside.fill(Path(block.rect), with: .color(fill))
            // The lettering follows its block in, arriving a touch late.
            let late = 1 - Self.ease((age - 0.04) / (Self.open + 0.08))
            let travel = (from == 0 ? -1.0 : 1.0) * late * block.rect.width * 0.45
            inside.translateBy(x: block.rect.midX + (block.upright ? 0 : travel),
                               y: block.rect.midY + (block.upright ? -late * block.rect.height * 0.45 : 0))
            if block.upright { inside.rotate(by: .degrees(-90)) }
            set(word.text, color: palette.text(on: fill),
                width: (block.upright ? block.rect.height : block.rect.width) * 0.9,
                height: (block.upright ? block.rect.width : block.rect.height) * 0.92, in: &inside)
        }
    }

    private struct Block {
        var index: Int
        var rect: CGRect
        var upright = false
    }

    /// Where each word's block goes: stacked rows, one big word over a row, or rows beside an
    /// upright first word.
    private func layout(_ members: [Int], style: Int, in area: CGRect, context: GraphicsContext) -> [Block] {
        // Rows as tall as their words need to span the width: short words come out large.
        func rows(_ list: [Int], in rect: CGRect) -> [Block] {
            let weights: [Double] = list.map { 1 / max(2.6, Double(input.words.stars[$0].word.text.count)) + 0.08 }
            let total = weights.reduce(0, +)
            var y = rect.minY
            return zip(list, weights).map { index, weight in
                let height = rect.height * weight / total
                defer { y += height }
                return Block(index: index, rect: CGRect(x: rect.minX, y: y, width: rect.width, height: height))
            }
        }
        guard members.count > 1 else { return rows(members, in: area) }
        switch style {
        case 1 where members.count > 2:
            let head = CGRect(x: area.minX, y: area.minY, width: area.width, height: area.height * 0.64)
            let rest = Array(members.dropFirst())
            let weights: [Double] = rest.map { Double(max(2, input.words.stars[$0].word.text.count)) + 1 }
            let total = weights.reduce(0, +)
            var x = area.minX
            var blocks = [Block(index: members[0], rect: head)]
            for (index, weight) in zip(rest, weights) {
                let width = area.width * weight / total
                blocks.append(Block(index: index, rect: CGRect(x: x, y: head.maxY, width: width,
                                                               height: area.height - head.height)))
                x += width
            }
            return blocks
        case 0 where members.count > 2:
            let spine = CGRect(x: area.minX, y: area.minY, width: area.width * 0.26, height: area.height)
            let side = CGRect(x: spine.maxX, y: area.minY, width: area.width - spine.width, height: area.height)
            return [Block(index: members[0], rect: spine, upright: true)] + rows(Array(members.dropFirst()), in: side)
        default:
            return rows(members, in: area)
        }
    }

    /// Draws a word centered on the origin, filling the room it has without being badly stretched.
    private func set(_ text: String, color: Color, width: Double, height: Double, in context: inout GraphicsContext) {
        let base = 200.0
        let resolved = context.resolve(Text(text).font(input.font(base, .black)).foregroundColor(color))
        let natural = resolved.measure(in: CGSize(width: 10000, height: 1000))
        guard natural.width > 0, natural.height > 0 else { return }
        // Capitals and most letters fill about this much of the line's height.
        let tall = height / (natural.height * 0.84)
        let wide = width / natural.width
        let scale = min(tall, wide)
        context.scaleBy(x: min(wide, scale * 1.35), y: min(tall, scale * 1.35))
        context.draw(resolved, at: .zero, anchor: .center)
    }

    /// Fast start, long settle.
    private static func ease(_ t: Double) -> Double {
        let p = min(1, max(0, t))
        return p >= 1 ? 1 : 1 - pow(2, -9 * p)
    }

    /// The part of `rect` uncovered so far, growing from the left, top, right or bottom.
    private static func revealed(_ rect: CGRect, from side: Int, by p: Double) -> CGRect {
        let w = rect.width * p, h = rect.height * p
        switch side {
        case 0: return CGRect(x: rect.minX, y: rect.minY, width: w, height: rect.height)
        case 1: return CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: h)
        case 2: return CGRect(x: rect.maxX - w, y: rect.minY, width: w, height: rect.height)
        default: return CGRect(x: rect.minX, y: rect.maxY - h, width: rect.width, height: h)
        }
    }

    /// Four flat colors grown from the song's own.
    private struct Palette {
        let ink, hot, paper, deep: Color

        init(accent: Color) {
            let base = NSColor(accent).usingColorSpace(.deviceRGB) ?? .systemRed
            let hue = Double(base.hueComponent)
            ink = Color(hue: hue, saturation: 0.6, brightness: 0.1)
            hot = Color(hue: hue, saturation: 0.82, brightness: 0.98)
            paper = Color(hue: hue, saturation: 0.05, brightness: 0.97)
            // Navy beside a warm color, crimson beside a cool one: nothing muddy in between.
            let warm = hue < 0.2 || hue > 0.75
            deep = Color(hue: warm ? 0.62 : 0.97, saturation: 0.8, brightness: 0.52)
        }

        func scheme(_ stop: Int) -> (ground: Color, first: Color, second: Color) {
            switch stop % 4 {
            case 0: (ink, hot, paper)
            case 1: (hot, ink, paper)
            case 2: (paper, deep, hot)
            default: (deep, paper, ink)
            }
        }

        /// Dark lettering on light blocks and light on dark.
        func text(on fill: Color) -> Color {
            let c = NSColor(fill).usingColorSpace(.deviceRGB) ?? .black
            let light = 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent
            return light > 0.42 ? ink : paper
        }
    }
}
