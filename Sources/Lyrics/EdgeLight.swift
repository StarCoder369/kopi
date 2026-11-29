import SwiftUI
import LyricsCore

/// Soft light around the screen that breathes with the tempo and flares on each line.
struct EdgeLight: View {
    var accent: Color
    var tempo: Double?
    /// When the current line began.
    var lineStart: Double?
    var time: Double
    var heard: Double? = nil
    var punch = 1.0

    var body: some View {
        let flare = lineStart.map { exp(-3 * max(0, time - $0)) } ?? 0
        // Calm songs get a slow breath instead of flashes.
        let breath = 0.06 * sin(time * 0.9) * (1 - punch)
        let hits = 0.45 * (heard ?? Beat.pulse(at: time, tempo: tempo)) + 0.4 * flare
        let strength = min(1, 0.42 + 0.08 * punch + breath + hits * punch * punch)
        // The gradients never change; only their overall strength does, which is cheap to redraw.
        EdgeGlow(accent: accent)
            .equatable()
            // In steps, so a change too small to see does not redraw the screen.
            .opacity((strength * 50).rounded() / 50)
            .allowsHitTesting(false)
    }
}

private struct EdgeGlow: View, Equatable {
    var accent: Color

    var body: some View {
        GeometryReader { space in
            let depth = min(space.size.width, space.size.height) * 0.1
            ZStack {
                edge(.top, .bottom, accent.opacity(0.75))
                    .frame(height: depth).frame(maxHeight: .infinity, alignment: .top)
                edge(.bottom, .top, accent.opacity(0.75))
                    .frame(height: depth).frame(maxHeight: .infinity, alignment: .bottom)
                edge(.leading, .trailing, accent)
                    .frame(width: depth).frame(maxWidth: .infinity, alignment: .leading)
                edge(.trailing, .leading, accent)
                    .frame(width: depth).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .drawingGroup()
    }

    private func edge(_ from: UnitPoint, _ to: UnitPoint, _ color: Color) -> some View {
        LinearGradient(stops: [.init(color: color, location: 0), .init(color: color.opacity(0.3), location: 0.3),
                               .init(color: .clear, location: 1)], startPoint: from, endPoint: to)
    }
}
