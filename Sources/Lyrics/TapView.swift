import SwiftUI
import LyricsCore

/// Tap along with the song to time its words.
struct TapView: View {
    @ObservedObject var model: AppModel
    var close: () -> Void

    @State private var unit = TapSession.Unit.words
    @State private var session: TapSession?
    @State private var pressed = false

    var body: some View {
        ZStack {
            Backdrop(colors: Page.song.colors)
            VStack(spacing: 18) {
                header
                Spacer(minLength: 0)
                if let session { lyric(session) } else { Text("Waiting for lyrics").foregroundStyle(.secondary) }
                Spacer(minLength: 0)
                controls
            }
            .padding(28)
        }
        .frame(width: 760, height: 520)
        .preferredColorScheme(.dark)
        .onAppear(perform: begin)
        .onChange(of: unit) { begin() }
        // Lyrics that arrive after the window opened start a session, as long as nothing is tapped.
        .onChange(of: model.phase) { if (session?.done ?? 0) == 0 { begin() } }
        // A new song ends this one's session without saving.
        .onChange(of: model.track?.id) { close() }
    }

    private var header: some View {
        VStack(spacing: 6) {
            Text("Time the words").font(.system(size: 28, weight: .bold, design: .serif))
            Text(model.track.map { "\($0.title) · \($0.artist)" } ?? "Nothing playing")
                .foregroundStyle(.secondary)
            Picker("", selection: $unit) {
                ForEach(TapSession.Unit.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 260)
            Text(unit == .words ? "Press Space as each highlighted word is sung."
                                : "Press Space as each highlighted line begins.")
                .font(.system(size: 13)).foregroundStyle(.white.opacity(0.75))
            if !model.isPlaying {
                Text("The song is paused. Press play in your music app.").foregroundStyle(.yellow)
            }
        }
    }

    private func lyric(_ session: TapSession) -> some View {
        let target = session.next
        // The line being tapped, with the one before and the two after.
        let sung = session.original.indices.filter { !session.original[$0].words.isEmpty }
        let here = target.flatMap { sung.firstIndex(of: $0.line) } ?? sung.count
        let shown = sung[max(0, here - 1)..<min(sung.count, here + 3)]
        return VStack(spacing: 14) {
            if target == nil { Text("All done. Save to keep your timing.").font(.title2) }
            ForEach(Array(shown), id: \.self) { index in
                let line = session.original[index]
                if index == target?.line {
                    WordFlow(spacing: 10) {
                        ForEach(Array(line.words.enumerated()), id: \.offset) { w, word in
                            let current = unit == .lines || w == target?.word
                            Text(word.text)
                                .font(.system(size: 30, weight: .bold))
                                .foregroundStyle(current ? Color.black : Color.white.opacity(w < (target?.word ?? 0) ? 1 : 0.5))
                                .padding(.horizontal, current ? 6 : 0)
                                .background(current ? Color.white : .clear, in: RoundedRectangle(cornerRadius: 8))
                                .layoutValue(key: WordFlow.Joined.self, value: !word.spaceBefore)
                        }
                    }
                    .frame(maxWidth: 640)
                } else {
                    Text(line.text).font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.white.opacity(0.4)).lineLimit(1)
                }
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 14) {
            Button { tap() } label: {
                Text("Tap  (Space)").font(.system(size: 18, weight: .semibold)).foregroundStyle(.black)
                    .frame(width: 300, height: 52)
                    .background(Capsule().fill(Color.white.opacity(pressed ? 0.7 : 1)))
                    .scaleEffect(pressed ? 0.96 : 1)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.space, modifiers: [])
            HStack(spacing: 12) {
                Button("Undo  (Delete)") { session?.undo() }.keyboardShortcut(.delete, modifiers: [])
                Button("Restart song") {
                    model.restartSong()
                    begin(from: 0)
                }
                Spacer()
                Text("\(session?.done ?? 0) tapped, \(session?.remaining ?? 0) left")
                    .monospacedDigit().foregroundStyle(.secondary)
                Spacer()
                Button("Cancel", action: close).keyboardShortcut(.cancelAction)
                Button("Save") {
                    if let session, session.done > 0 { model.saveTiming(session.result()) }
                    close()
                }
                .buttonStyle(.borderedProminent)
                .disabled((session?.done ?? 0) == 0)
            }
        }
    }

    private func begin() { begin(from: model.songPosition) }

    private func begin(from position: Double) {
        guard !model.lyricLines.isEmpty else { return session = nil }
        session = TapSession(lines: model.lyricLines, unit: unit, from: position)
    }

    private func tap() {
        guard model.isPlaying else { return }
        session?.tap(at: model.songPosition)
        pressed = true
        Task {
            try? await Task.sleep(for: .milliseconds(90))
            pressed = false
        }
    }
}
