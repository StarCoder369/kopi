import SwiftUI
import ServiceManagement
import LyricsCore

/// The panel under the menu bar icon: what is playing and the things you change mid-song.
struct MenuPanel: View {
    @ObservedObject var model: AppModel
    let delegate: AppDelegate

    @AppStorage("hidden") private var hidden = false
    @AppStorage("theme") private var theme = ""
    @AppStorage("pinned") private var pinned = ""
    @AppStorage("edgeLight") private var edgeLight = true
    @AppStorage("wordTiming") private var wordTiming = false
    @State private var atLogin = SMAppService.mainApp.status == .enabled
    @State private var loginProblem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            nowPlaying
            transport
            Divider()
            styles
            Toggle("Show lyrics", isOn: Binding(get: { !hidden }, set: { hidden = !$0; delegate.surfaces.refresh() }))
            Toggle("Edge light", isOn: $edgeLight)
            Toggle("Open Kopi at login", isOn: Binding(get: { atLogin }, set: setLogin))
            if let loginProblem { Text(loginProblem).font(.caption).foregroundStyle(.secondary) }
            if wordTiming {
                Button("Time this song by tapping…") { delegate.showTapping() }
                    .disabled(model.source == nil || model.isDemo)
            }
            if case .denied = model.phase {
                Button("Open Automation settings") { AppDelegate.openAutomationSettings() }
            }
            Divider()
            HStack {
                Button("Open Kopi") { delegate.showControls() }.keyboardShortcut("o")
                Spacer()
                Button("Quit") { AppDelegate.quit(model) }.keyboardShortcut("q")
            }
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .padding(14)
        .frame(width: 300)
        .onChange(of: theme) { model.chooseTheme() }
        .onChange(of: edgeLight) { delegate.surfaces.refresh() }
    }

    private var nowPlaying: some View {
        HStack(spacing: 10) {
            Group {
                if let cover = model.artwork?.image {
                    Image(nsImage: cover).resizable()
                } else {
                    RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.1))
                        .overlay(Image(systemName: "music.note").foregroundStyle(.secondary))
                }
            }
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(model.track?.title ?? "Nothing playing").font(.headline).lineLimit(1)
                Text(model.track?.artist ?? "Play a song in Spotify or Music")
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                Text(status).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }

    private var status: String {
        switch model.phase {
        case .ready: model.source.map { "Lyrics: \($0.rawValue)" } ?? "Lyrics ready"
        case .loading: "Looking for lyrics"
        case .message(let text): text
        case .denied(let player): "\(player) needs permission"
        case .idle: ""
        }
    }

    private var transport: some View {
        HStack(spacing: 28) {
            button("backward.fill", "Previous song", .previous)
            button(model.isPlaying ? "pause.fill" : "play.fill", model.isPlaying ? "Pause" : "Play", .playPause)
            button("forward.fill", "Next song", .next)
        }
        .frame(maxWidth: .infinity)
        .disabled(model.track == nil || model.isDemo)
    }

    private func button(_ symbol: String, _ name: String, _ command: PlayerCommand) -> some View {
        Button { model.control(command) } label: {
            Image(systemName: symbol).font(.system(size: 17)).frame(width: 34, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .help(name)
    }

    private var styles: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Style", selection: $theme) {
                Text("Automatic (\(model.theme.rawValue))").tag("")
                ForEach(Theme.allCases, id: \.rawValue) { Text($0.rawValue).tag($0.rawValue) }
            }
            // Pinned styles are one click away.
            let names = pinned.split(separator: "|").map(String.init)
            if !names.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach(names, id: \.self) { name in
                        Button { theme = name } label: {
                            Text(name).font(.caption).lineLimit(1).frame(maxWidth: .infinity).padding(.vertical, 5)
                                .background(RoundedRectangle(cornerRadius: 7)
                                    .fill(theme == name ? Color.accentColor.opacity(0.35) : Color.primary.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginProblem = nil
        } catch {
            loginProblem = "macOS refused. Install Kopi in Applications, then try again."
        }
        atLogin = SMAppService.mainApp.status == .enabled
    }
}
