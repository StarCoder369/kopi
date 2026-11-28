import SwiftUI
import LyricsCore

/// Wraps words like text, but as separate views so each can move on its own.
/// Every word takes its place from the start, so a bubble never changes size.
struct WordFlow: Layout {
    var spacing: CGFloat

    /// Set on words that follow the previous one without a space.
    struct Joined: LayoutValueKey { static let defaultValue = false }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            var gap = x == 0 || view[Joined.self] ? 0 : spacing
            if x > 0, x + gap + size.width > width {
                x = 0
                y += row
                row = 0
                gap = 0
            }
            points.append(CGPoint(x: x + gap, y: y))
            x += gap + size.width
            row = max(row, size.height)
            widest = max(widest, x)
        }
        return (points, CGSize(width: widest, height: y + row))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let points = arrange(subviews, width: bounds.width + 0.5).points
        for (view, point) in zip(subviews, points) {
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y),
                       anchor: .topLeading, proposal: .unspecified)
        }
    }
}

/// One word: hidden until sung, then it jumps in. A held word lights softly from left to right.
struct SungWord: View {
    var word: Word
    var time: Double
    var color: Color
    var unit: Double
    var animated: Bool
    var punch: Double

    var body: some View {
        let pop = animated ? Pop.at(time - word.start + Pop.lead, punch: punch) : Pop()
        if pop == Pop() {
            Text(word.text).foregroundStyle(fill)
        } else {
            Text(word.text)
                .foregroundStyle(fill)
                // Grows toward the words not sung yet, so it never covers a visible one.
                .scaleEffect(pop.scale, anchor: .bottomLeading)
                .offset(y: pop.drop * unit)
                .blur(radius: pop.blur * unit)
                .opacity(pop.opacity)
        }
    }

    private var fill: AnyShapeStyle {
        let length = word.end - word.start
        guard animated, length > 0.7, time < word.end else { return AnyShapeStyle(color) }
        // A wide soft edge, so letters brighten gradually instead of one at a time.
        let edge = 0.45
        let front = max(0, (time - word.start) / length) * (1 + edge)
        return AnyShapeStyle(LinearGradient(
            stops: [.init(color: color, location: min(1, max(0, front - edge))),
                    .init(color: color.opacity(0.45), location: min(1, max(0.001, front)))],
            startPoint: .leading, endPoint: .trailing))
    }
}

/// A line's words. Equal inputs are not drawn again, so finished lines cost nothing per frame.
struct LineWords: View, Equatable {
    var words: [Word]
    /// Held still once the line is over (see `settled`).
    var time: Double
    var color: Color
    var unit: Double
    var weight: Font.Weight
    var font: LyricFont
    var animated: Bool
    var punch: Double

    /// A time that stops changing shortly after the last word ends.
    static func settled(_ time: Double, words: [Word]) -> Double {
        min(time, (words.last?.end ?? 0) + Pop.duration + 0.3)
    }

    var body: some View {
        WordFlow(spacing: unit * 0.26) {
            ForEach(Array(words.enumerated()), id: \.offset) { _, word in
                SungWord(word: word, time: time, color: color, unit: unit, animated: animated, punch: punch)
                    .layoutValue(key: WordFlow.Joined.self, value: !word.spaceBefore)
            }
        }
        .font(font.font(unit, weight))
    }
}
