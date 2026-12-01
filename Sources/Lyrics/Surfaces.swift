import AppKit
import SwiftUI
import Combine
import LyricsCore

enum DisplayMode: String, CaseIterable {
    case overlay = "Over the desktop"
    case window = "In a window"
}

/// Where the message thread sits on the screen.
enum OverlaySide: String, CaseIterable {
    case playful = "Full screen, playful"
    case spread = "Spread to the edges"
    case left = "Left column", center = "Center column", right = "Right column"
}

enum BubbleSize: Double, CaseIterable {
    case small = 20, medium = 24, large = 30
    var name: String { self == .small ? "Small" : self == .medium ? "Medium" : "Large" }
}

extension NSPanel {
    /// A borderless, see-through panel that never takes over from the app in use.
    static func seeThrough(_ content: NSHostingView<some View>) -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        // The content must follow the panel's size, never set it.
        content.sizingOptions = []
        panel.contentView = content
        return panel
    }
}

/// Owns whichever surface is showing the lyrics.
@MainActor
final class Surfaces {
    private let model: AppModel
    private var window: NSWindow?
    private var overlay: NSPanel?
    private var light: NSPanel?
    /// One per display, just above the Mac's own wallpaper and under its desktop icons.
    private var wallpapers: [NSPanel] = []
    private var screenObserver: NSObjectProtocol?
    private var themeWatch: AnyCancellable?
    private let defaults = UserDefaults.standard

    var mode: DisplayMode { DisplayMode(rawValue: defaults.string(forKey: "mode") ?? "") ?? .overlay }
    var side: OverlaySide { OverlaySide(rawValue: defaults.string(forKey: "layout") ?? "") ?? .playful }
    var isHidden: Bool { defaults.bool(forKey: "hidden") }
    /// The display chosen for the lyrics and edge light.
    var screen: NSScreen? {
        let wanted = defaults.string(forKey: "screen") ?? ""
        // "Main display" is the first screen. NSScreen.main follows the key window instead.
        return NSScreen.screens.first(where: { $0.localizedName == wanted }) ?? NSScreen.screens.first
    }
    /// Called when the lyrics may have moved to another display.
    var moved: () -> Void = {}

    init(model: AppModel) {
        self.model = model
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.refreshWallpaper()
                    self?.placeOverlay()
                    self?.moved()
                }
            }
        // Themes that fill the screen need a wider overlay than the message column.
        themeWatch = model.$theme.receive(on: RunLoop.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.placeOverlay() }
        }
    }

    /// Shows the chosen surface and closes the other one.
    func refresh() {
        if isHidden || mode != .overlay { overlay?.close(); overlay = nil }
        if isHidden || mode != .window { window?.orderOut(nil) }
        // The edge light and wallpaper have their own switches, so they work with lyrics hidden too.
        refreshLight()
        refreshWallpaper()
        moved()
        guard !isHidden else { return }
        if mode == .overlay { showOverlay() } else { showWindow() }
    }

    func setOnTop(_ on: Bool) {
        defaults.set(on, forKey: "onTop")
        window?.level = on ? .floating : .normal
    }

    var showsLight: Bool { defaults.object(forKey: "edgeLight") as? Bool ?? true }

    /// A see-through, click-through panel floating above other windows.
    private func floatingPanel(_ content: some View) -> NSPanel {
        let panel = NSPanel.seeThrough(NSHostingView(rootView: content))
        // Above ordinary windows but below the menu bar and its menus.
        panel.level = .floating
        panel.hidesOnDeactivate = false
        // Clicks go to whatever is underneath.
        panel.ignoresMouseEvents = true
        // Transient: Mission Control hides it. A stationary panel would stay full size on top of
        // the shrunken windows.
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        return panel
    }

    private func refreshWallpaper() {
        let wanted = defaults.bool(forKey: "coverWallpaper") ? NSScreen.screens : []
        if wallpapers.map(\.frame) == wanted.map(\.frame) { return }
        wallpapers.forEach { $0.close() }
        wallpapers = wanted.map { screen in
            let panel = floatingPanel(LiveWallpaper(model: model))
            panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
            // A wallpaper stays put in Mission Control and on every desktop.
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            panel.setFrame(screen.frame, display: true)
            panel.orderFrontRegardless()
            return panel
        }
    }

    private func refreshLight() {
        guard showsLight else { light?.close(); light = nil; return }
        if light == nil { light = floatingPanel(LiveEdgeLight(model: model)) }
        // One step above the lyrics, so a style's dark backdrop does not cover the glow.
        light?.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        placeOverlay()
        light?.orderFrontRegardless()
    }

    private func showOverlay() {
        if overlay == nil { overlay = floatingPanel(LiveStage(model: model, overlay: true)) }
        placeOverlay()
        overlay?.orderFrontRegardless()
    }

    /// Messages use a full-height column; other themes use the whole screen.
    private func placeOverlay() {
        guard let screen else { return }
        light?.setFrame(screen.frame, display: true)
        guard let overlay else { return }
        let area = screen.visibleFrame
        // Styles take the whole screen. They must stay below the Dock's level: Mission Control is
        // drawn by the Dock, and anything above it covers Mission Control.
        overlay.level = .floating
        guard model.theme == .messages else {
            overlay.setFrame(screen.frame, display: true)
            return
        }
        guard side != .spread, side != .playful else {
            overlay.setFrame(area, display: true)
            return
        }
        let width = min(760, area.width)
        let x: CGFloat
        switch side {
        case .left: x = area.minX
        case .center: x = area.midX - width / 2
        case .right, .spread, .playful: x = area.maxX - width
        }
        overlay.setFrame(NSRect(x: x, y: area.minY, width: width, height: area.height), display: true)
    }

    /// Puts the lyrics window in front, when asked.
    func bringWindowForward() {
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func showWindow() {
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 460, height: 680),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered, defer: false)
            window.title = "kopi"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.contentMinSize = NSSize(width: 320, height: 420)
            window.collectionBehavior = [.fullScreenPrimary]
            let host = NSHostingView(rootView: WindowStage(model: model))
            host.sizingOptions = []
            window.contentView = host
            window.backgroundColor = .black
            window.appearance = NSAppearance(named: .darkAqua)
            // At the right side of the screen, out of the way of the main window.
            if let area = NSScreen.main?.visibleFrame {
                window.setFrameOrigin(NSPoint(x: area.maxX - 480, y: area.midY - 360))
                window.setContentSize(NSSize(width: 460, height: 680))
            }
            window.setFrameAutosaveName("lyricsWindow")
            self.window = window
            setOnTop(defaults.bool(forKey: "onTop"))
        }
        // Shown without taking over: when it is chosen in the main window, that window stays in
        // front and keeps the keyboard.
        if let working = NSApp.keyWindow, working !== window {
            window?.order(.below, relativeTo: working.windowNumber)
        } else {
            window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}
