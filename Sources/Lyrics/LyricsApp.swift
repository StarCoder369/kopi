import SwiftUI
import LyricsCore

@main
enum Main {
    @MainActor
    static func main() {
        // `Lyrics --snapshot <folder>` renders the demo thread to PNG files and exits.
        let args = CommandLine.arguments
        if let flag = args.firstIndex(of: "--snapshot"), args.count > flag + 1 {
            let folder = URL(fileURLWithPath: args[flag + 1], isDirectory: true)
            _ = NSApplication.shared
            Task { @MainActor in
                await Snapshot.write(to: folder)
                exit(0)
            }
            RunLoop.main.run()
        } else {
            LyricsApp.main()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    /// SwiftUI wraps the delegate, so pages reach it through here.
    static weak var current: AppDelegate?
    let model = AppModel()
    private(set) lazy var surfaces = Surfaces(model: model)
    private var controls: NSWindow?
    private var tapping: NSWindow?

    func showTapping() {
        if tapping == nil {
            let window = NSWindow(contentViewController: NSHostingController(
                rootView: TapView(model: model) { [weak self] in self?.tapping?.close() }))
            window.title = "Time the words"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.level = .modalPanel
            window.delegate = self
            window.center()
            tapping = window
        }
        model.isTapping = true
        tapping?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Opens the gallery and settings window.
    func showControls() {
        if controls == nil {
            let window = NSWindow(contentViewController:
                NSHostingController(rootView: GalleryView(model: model, surfaces: surfaces)))
            window.title = "Kopi"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.isReleasedWhenClosed = false
            // An ordinary window to Mission Control and Spaces: it can be moved between desktops,
            // cycled with the keyboard and taken full screen.
            window.collectionBehavior = [.managed, .participatesInCycle, .fullScreenPrimary]
            window.setContentSize(NSSize(width: 1080, height: 720))
            window.delegate = self
            window.center()
            window.setFrameAutosaveName("gallery")
            controls = window
        }
        controls?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // The lyrics step aside while this window is being used. Its level is never changed:
    // doing so while Mission Control was bringing it forward dropped it behind other windows.
    func windowDidBecomeKey(_ notification: Notification) {
        if notification.object as? NSWindow === controls { model.isBrowsing = true }
    }
    func windowDidResignKey(_ notification: Notification) {
        if notification.object as? NSWindow === controls { model.isBrowsing = false }
    }

    /// Released on close, so previews stop drawing.
    func windowWillClose(_ notification: Notification) {
        if notification.object as? NSWindow === tapping {
            model.isTapping = false
            tapping?.contentViewController = nil
            tapping = nil
            return
        }
        model.isBrowsing = false
        controls?.contentViewController = nil
        controls = nil
    }

    static func openAutomationSettings() {
        let url = "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"
        NSWorkspace.shared.open(URL(string: url)!)
    }

    static func quit(_ model: AppModel) {
        model.listener.follow(nil)
        NSApp.terminate(nil)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.current = self
        if CommandLine.arguments.contains("--demo") { model.setDemo(true) }
        // A fresh launch always shows the lyrics.
        UserDefaults.standard.set(false, forKey: "hidden")
        // A Dock icon, so the settings are always easy to reach.
        NSApp.setActivationPolicy(.regular)
        surfaces.refresh()
        model.start()
        // `--no-window` is for measuring the lyrics alone.
        if !CommandLine.arguments.contains("--no-window") { showControls() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Clicking the Dock icon or opening the app again shows the settings.
        showControls()
        return false
    }
}

struct LyricsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    /// The icon's shape in one color, which macOS tints for the menu bar.
    private static let glyph: NSImage = {
        let image = Bundle.main.url(forResource: "MenuBar", withExtension: "png").flatMap { NSImage(contentsOf: $0) }
            ?? NSImage(systemSymbolName: "waveform", accessibilityDescription: "Kopi")!
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        return image
    }()

    var body: some Scene {
        MenuBarExtra {
            MenuPanel(model: delegate.model, delegate: delegate)
        } label: {
            Image(nsImage: Self.glyph).accessibilityLabel("Kopi")
        }
        // A panel rather than a plain menu, so it can show the cover and playback buttons.
        .menuBarExtraStyle(.window)
    }
}
