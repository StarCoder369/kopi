import SwiftUI
import AppKit
import LyricsCore

struct SizePanel: View {
    @AppStorage("textSize") private var textSize = BubbleSize.medium.rawValue

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Lyric size").font(.headline)
            Slider(value: $textSize, in: 14...48, step: 1)
            HStack {
                Text("\(Int(textSize)) pt").monospacedDigit().foregroundStyle(.secondary)
                Spacer()
                Button("Reset") { textSize = BubbleSize.medium.rawValue }
            }
        }
    }
}

struct FontPanel: View {
    @AppStorage("font") private var font = LyricFont.system.rawValue

    var body: some View {
        VStack(spacing: 8) {
            ForEach(LyricFont.allCases, id: \.rawValue) { choice in
                let on = font == choice.rawValue
                Button { font = choice.rawValue } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("words that move").font(choice.font(22, .semibold))
                            Text(choice.rawValue).font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if on { Image(systemName: "checkmark.circle.fill").font(.system(size: 18)) }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(on ? 0.18 : 0.06)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(LiftStyle(amount: 1.015))
            }
        }
    }
}

struct ScreenPanel: View {
    let surfaces: Surfaces
    @AppStorage("mode") private var mode = DisplayMode.overlay.rawValue
    @AppStorage("layout") private var layout = OverlaySide.playful.rawValue
    @AppStorage("screen") private var screen = ""
    @AppStorage("onTop") private var onTop = false
    @AppStorage("edgeLight") private var edgeLight = true
    @AppStorage("keepAwake") private var keepAwake = false
    @AppStorage("hideWhenQuiet") private var hideWhenQuiet = true
    @AppStorage("darkStage") private var darkStage = true

    var body: some View {
        Form {
            Picker("Show lyrics", selection: $mode) {
                ForEach(DisplayMode.allCases, id: \.rawValue) { Text($0.rawValue).tag($0.rawValue) }
            }
            if mode == DisplayMode.overlay.rawValue {
                Section("Message layout") {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(OverlaySide.allCases, id: \.rawValue) { choice in
                            Button { layout = choice.rawValue } label: {
                                VStack(spacing: 6) {
                                    LayoutPicture(layout: choice).frame(height: 84)
                                    Text(choice.rawValue).font(.system(size: 11)).lineLimit(1)
                                }
                                .padding(8)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(Color.white.opacity(layout == choice.rawValue ? 0.9 : 0.12),
                                                  lineWidth: layout == choice.rawValue ? 2 : 1))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(LiftStyle())
                        }
                    }
                }
                Picker("Display", selection: $screen) {
                    Text("Main display").tag("")
                    ForEach(NSScreen.screens.map(\.localizedName), id: \.self) { Text($0).tag($0) }
                }
            } else {
                Toggle("Keep window on top", isOn: Binding(get: { onTop }, set: { surfaces.setOnTop($0) }))
            }
            Toggle("Hide lyrics when no music is playing", isOn: $hideWhenQuiet)
            Toggle("Darken the screen behind type styles", isOn: $darkStage)
            Toggle("Edge light", isOn: $edgeLight)
            Toggle("Keep screen awake while music plays", isOn: $keepAwake)
        }
        .pageForm()
        .onChange(of: [mode, layout, screen]) { surfaces.refresh() }
        .onChange(of: edgeLight) { surfaces.refresh() }
    }
}

struct ColorPanel: View {
    @AppStorage("matchSong") private var matchSong = true
    @AppStorage("accentHex") private var accent = Style.defaultAccent
    @AppStorage("sentHex") private var sent = Style.sentBlue
    @AppStorage("receivedHex") private var received = Style.receivedGray

    var body: some View {
        Form {
            Toggle("Give each song its own accent", isOn: $matchSong)
            if !matchSong { picker("Accent (type, stars, light)", $accent) }
            picker("Sent bubble", $sent)
            picker("Received bubble", $received)
            Button("Reset colors") {
                matchSong = true
                accent = Style.defaultAccent
                sent = Style.sentBlue
                received = Style.receivedGray
            }
        }
        .pageForm()
    }

    private func picker(_ label: String, _ hex: Binding<String>) -> some View {
        ColorPicker(label, selection: Binding(get: { Color(hex: hex.wrappedValue) ?? .white },
                                              set: { hex.wrappedValue = $0.hex }), supportsOpacity: false)
    }
}

struct EffectsPanel: View {
    @ObservedObject var model: AppModel
    let surfaces: Surfaces
    @AppStorage("wordByWord") private var wordByWord = true
    @AppStorage("wordEffects") private var wordEffects = true
    @AppStorage("showMaps") private var showMaps = true
    @AppStorage("cameraMotion") private var cameraMotion = true
    @AppStorage("listen") private var listen = true

    var body: some View {
        Form {
            Toggle("Words appear as they are sung", isOn: $wordByWord)
            Toggle("Word effects (break, burn, rain, hearts, fall and more)", isOn: $wordEffects)
            Toggle("Map cards", isOn: $showMaps)
            Toggle("Swaying, thumping messages", isOn: $cameraMotion)
            Toggle("Listen to the player for beats", isOn: $listen)
            LabeledContent("Beats", value: model.hearing)
        }
        .pageForm()
        .onChange(of: listen) { model.listen() }
    }
}

struct SongPanel: View {
    @ObservedObject var model: AppModel
    @AppStorage("wordTiming") private var wordTiming = false

    var body: some View {
        Form {
            LabeledContent("Song", value: model.track.map { "\($0.title) · \($0.artist)" } ?? "Nothing playing")
            if let source = model.source {
                LabeledContent("Lyrics", value: "\(source.rawValue), \(source.timesWords ? "real" : "estimated") words")
            }
            Picker("Movement", selection: Binding(get: { model.punchChoice }, set: { model.setPunch($0) })) {
                Text("Automatic (\(Intensity.name(model.punch)))").tag(-1.0)
                Text("Calm").tag(0.08)
                Text("Medium").tag(0.5)
                Text("Intense").tag(1.0)
            }
            LabeledContent("Timing") {
                HStack {
                    Text(String(format: "%+.1f s", model.offset)).monospacedDigit()
                    Button("Later") { model.setOffset(model.offset - 0.1) }
                    Button("Earlier") { model.setOffset(model.offset + 0.1) }
                    Button("Reset") { model.setOffset(0) }
                }
            }
            Section("Word timing") {
                Toggle("Time words myself by tapping", isOn: $wordTiming)
                if wordTiming {
                    Button("Start tapping…") { AppDelegate.current?.showTapping() }
                        .disabled(model.source == nil || model.isDemo)
                    if model.source == .tapped { Button("Remove my timing for this song") { model.removeTiming() } }
                } else {
                    Text("Off. Saved taps are kept but not used.").font(.caption).foregroundStyle(.secondary)
                }
            }
            Button("Look for lyrics again") { model.lookAgain() }.disabled(model.track == nil || model.isDemo)
            Toggle("Play the practice song", isOn: Binding(get: { model.isDemo }, set: { model.setDemo($0) }))
        }
        .pageForm()
        .onChange(of: wordTiming) { model.reload() }
    }
}

/// One dot per player, with a checklist of what lyrics need.
struct PlayerDots: View {
    @ObservedObject var model: AppModel
    @State private var showing: Player?

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Player.allCases, id: \.self) { player in
                Button { showing = player } label: {
                    HStack(spacing: 5) {
                        Circle().fill(color(player)).frame(width: 8, height: 8)
                        Text(player.rawValue).font(.system(size: 12, weight: .medium))
                    }
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .popover(isPresented: Binding(get: { showing == player },
                                              set: { if !$0 && showing == player { showing = nil } }),
                         arrowEdge: .bottom) { checklist(player) }
            }
        }
        .padding(.horizontal, 4)
        .glass(Capsule())
    }

    private func isOpen(_ player: Player) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: player.bundleID).isEmpty
    }

    private func isFollowed(_ player: Player) -> Bool {
        model.track?.id.hasPrefix(player.rawValue + ":") == true
    }

    private func isDenied(_ player: Player) -> Bool { model.phase == .denied(player.rawValue) }

    private func color(_ player: Player) -> Color {
        isDenied(player) ? .red : isFollowed(player) ? .green : isOpen(player) ? .yellow : .gray
    }

    private func checklist(_ player: Player) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(player.rawValue).font(.headline)
            row(isOpen(player), isOpen(player) ? "The app is open" : "The app is not open")
            row(!isDenied(player), isDenied(player) ? "Permission was refused" : "No permission problem seen")
            row(isFollowed(player), isFollowed(player)
                ? "Following: \(model.track?.title ?? "")" : "Not following a song from it")
            if isFollowed(player) {
                row(model.source != nil, model.source.map { "Lyrics from \($0.rawValue)" } ?? "No timed lyrics yet")
            }
            if isDenied(player) { Button("Open Automation settings") { AppDelegate.openAutomationSettings() } }
        }
        .padding(16)
        .frame(width: 290, alignment: .leading)
    }

    private func row(_ good: Bool, _ text: String) -> some View {
        Label(text, systemImage: good ? "checkmark.circle.fill" : "circle.dashed")
            .foregroundStyle(good ? Color.primary : Color.secondary)
    }
}

private extension View {
    /// A grouped form that sits on the page's own glass and grows to fit.
    func pageForm() -> some View {
        formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
    }
}
