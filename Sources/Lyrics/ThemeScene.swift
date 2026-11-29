import SwiftUI
import LyricsCore

/// Draws any style except Messages, which has its own view and settings.
struct ThemeScene: View {
    var theme: Theme
    var words: WordTrack
    var timeline: ChatTimeline
    var accent: Color
    var tempo: Double?
    var time: Double
    var heard: Double?
    var punch: Double
    /// Darkens what is behind the type styles, so thin lines and small words read.
    var darken = false
    /// Draws the still version whatever the system setting, for checking it.
    var forceStill = false
    /// Drawn over the user's desktop, where a style must leave room around itself.
    var onDesktop = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var input: SceneInput {
        let beat = (heard ?? Beat.pulse(at: time, tempo: tempo)) * timeline.singing(at: time)
        return SceneInput(words: words, timeline: timeline, accent: accent, time: time, beat: beat, punch: punch)
    }

    var body: some View {
        let presence = timeline.presence(at: time + Pop.lead)
        ZStack {
            // Nothing is drawn while a style is gone. Map walk stays, so its map keeps loading.
            if presence <= 0, theme != .walk {
                Color.clear
            } else {
                if darken, theme.wantsDarkStage {
                    Color.black.opacity(0.84)
                }
                // Drawn on the graphics chip, which handles big moving lettering far better than the processor.
                if reduceMotion || forceStill { StillLyrics(input: input) }
                else if theme.drawsOnGPU { scene.drawingGroup() } else { scene }
            }
        }
        // Every style leaves the screen through a long blank pause.
        .opacity(presence)
    }

    @ViewBuilder
    private var scene: some View {
        switch theme {
        case .messages: EmptyView()
        case .constellation:
            ConstellationView(words: words, accent: accent, tempo: tempo, time: time, heard: heard, punch: punch)
        case .lens: LensStackView(input: input)
        case .wall: WordWallView(input: input)
        case .walk: MapWalkView(input: input)
        case .river: LotusRiverView(input: input)
        case .flight: FlightView(input: input)
        case .orbit: OrbitView(input: input)
        case .cut: CutSheetView(input: input, onDesktop: onDesktop)
        case .rings: RingAroundView(input: input, onDesktop: onDesktop)
        }
    }
}
