import SwiftUI
import LyricsCore

/// What the moving styles show when the system asks for less motion: the line being sung, held
/// still, each word brightening as it arrives. Lines change with a short cross-fade.
struct StillLyrics: View {
    var input: SceneInput

    var body: some View {
        GeometryReader { space in
            let unit = min(space.size.width, space.size.height * 1.6) * 0.055
            if let bubble = input.timeline.visible(at: input.time + Pop.lead, limit: 1).last,
               let last = bubble.line.words.last {
                WordFlow(spacing: unit * 0.3) {
                    ForEach(Array(bubble.line.words.enumerated()), id: \.offset) { _, word in
                        Text(word.text)
                            .font(input.font(unit, .bold))
                            .foregroundStyle(.white.opacity(input.time + Pop.lead >= word.start ? 1 : 0.55))
                            .layoutValue(key: WordFlow.Joined.self, value: !word.spaceBefore)
                    }
                }
                .frame(maxWidth: space.size.width * 0.72)
                .padding(.horizontal, unit * 0.8).padding(.vertical, unit * 0.5)
                .background(RoundedRectangle(cornerRadius: unit * 0.6, style: .continuous)
                    .fill(Color.black.opacity(0.72)))
                .overlay(RoundedRectangle(cornerRadius: unit * 0.6, style: .continuous)
                    .strokeBorder(input.accent.opacity(0.7), lineWidth: 2))
                .id(bubble.id)
                .transition(.opacity)
                .opacity(input.presence(after: last))
                .frame(width: space.size.width, height: space.size.height)
                .animation(.easeOut(duration: 0.2), value: bubble.id)
            }
        }
    }
}
