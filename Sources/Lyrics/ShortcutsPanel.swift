import SwiftUI
import LyricsCore

/// Set the keys that switch things on and off from any app.
struct ShortcutsPanel: View {
    @ObservedObject var keys: HotKeys

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Click a box, then press the keys. Escape cancels, Delete clears.")
                .font(.system(size: 12)).foregroundStyle(.secondary)
            ForEach(ShortcutAction.allCases, id: \.self) { action in row(action) }
            if let hint = keys.hint { Text(hint).font(.caption).foregroundStyle(.yellow) }
        }
        // Leaving the page must not keep swallowing key presses.
        .onDisappear { keys.stopRecording() }
    }

    private func row(_ action: ShortcutAction) -> some View {
        let shortcut = keys.shortcut(for: action)
        let active = keys.recording == action
        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(action.title).font(.system(size: 13))
                Spacer()
                Button { active ? keys.stopRecording() : keys.record(action) } label: {
                    Text(active ? "Press keys…" : shortcut?.label ?? "Set")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(active ? Color.black : shortcut == nil ? Color.secondary : Color.white)
                        .frame(minWidth: 104).padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.white.opacity(active ? 0.95 : 0.12)))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.18)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Shortcut for \(action.title)")
                Button { keys.clear(action) } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .opacity(shortcut == nil ? 0 : 1).disabled(shortcut == nil)
                    .accessibilityLabel("Remove shortcut for \(action.title)")
            }
            if keys.refused.contains(action) {
                Text("macOS refused these keys. Something else may be using them.")
                    .font(.caption).foregroundStyle(.yellow)
            }
        }
    }
}
