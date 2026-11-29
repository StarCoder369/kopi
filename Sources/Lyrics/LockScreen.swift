import AppKit
import SwiftUI

/// Lyrics over the lock screen.
///
/// macOS has no public way to do this. The window is placed in a window-server space that sits above
/// the lock screen, using private SkyLight calls, so a macOS update can break it. The approach and
/// call signatures follow the MIT-licensed SkyLightWindow package by Lakr233.
/// The lyrics window ignores all clicks and keys. A second, small window holds one show or hide
/// button. Neither covers the password field.
@MainActor
final class LockScreen {
    private let model: AppModel
    private var panels: [NSPanel] = []
    private var buttons: [NSPanel] = []
    private var watch: Timer?
    /// The buttons stay up until this moment even with the pointer elsewhere.
    private var keepUntil = Date.distantPast
    private var activity: NSObjectProtocol?
    private var observers: [NSObjectProtocol] = []
    private var space: SkyLightSpace?
    private(set) var isLocked = false

    init(model: AppModel) {
        self.model = model
        for (name, locked) in [("com.apple.screenIsLocked", true), ("com.apple.screenIsUnlocked", false)] {
            observers.append(DistributedNotificationCenter.default().addObserver(
                forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.changed(locked) }
                })
        }
        // A display plugged in or removed while locked moves the lyrics to match.
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.isLocked, Self.isEnabled else { return }
                    self.hide()
                    self.show()
                }
            })
    }

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: "lockScreen") }

    /// Whether the lyrics go on this display. Until chosen otherwise, only the main one.
    static func shows(on display: String) -> Bool {
        let chosen = UserDefaults.standard.dictionary(forKey: "lockDisplays") as? [String: Bool]
        return chosen?[display] ?? (display == NSScreen.screens.first?.localizedName)
    }

    static func set(_ on: Bool, display: String) {
        var chosen = UserDefaults.standard.dictionary(forKey: "lockDisplays") as? [String: Bool] ?? [:]
        chosen[display] = on
        UserDefaults.standard.set(chosen, forKey: "lockDisplays")
    }

    private func changed(_ locked: Bool) {
        isLocked = locked
        // Hiding from the lock screen button lasts for that lock only.
        if locked { UserDefaults.standard.set(true, forKey: "lockShown") }
        SyncLog.write("lock screen: \(locked ? "locked" : "unlocked") enabled=\(Self.isEnabled)")
        if locked, Self.isEnabled { show() } else { hide() }
    }

    private func show() {
        let screens = NSScreen.screens.filter { Self.shows(on: $0.localizedName) }
        guard panels.isEmpty, !screens.isEmpty else { return }
        if space == nil { space = SkyLightSpace() }
        guard let space else { return SyncLog.write("lock screen: not available on this macOS") }

        for screen in screens {
            let panel = Self.makePanel(model: model)
            // The whole screen. The picture itself leaves the clock and password field clear.
            let full = screen.frame
            panel.setFrame(full, display: true)
            let button = Self.makeButton()
            let size = NSSize(width: 170, height: 44)
            button.setFrame(NSRect(x: full.maxX - size.width - 24, y: full.minY + full.height * 0.27,
                                   width: size.width, height: size.height), display: true)
            for window in [panel, button] {
                window.orderFrontRegardless()
                SyncLog.write("lock screen: window placed, result \(space.add(window))")
                panels.append(window)
            }
            buttons.append(button)
        }
        // Shown for a few seconds at first, then whenever the pointer comes near.
        keepUntil = Date().addingTimeInterval(5)
        watch = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.revealButtons() }
        }
        // Keeps the app from being put to sleep while the screen is locked.
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep,
                                                         reason: "Showing lyrics on the lock screen")
    }

    private func hide() {
        watch?.invalidate()
        watch = nil
        for panel in panels { panel.close() }
        panels = []
        buttons = []
        // The space must not outlive the lock: left behind above everything, it disturbs
        // Mission Control after unlocking.
        space?.remove()
        space = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }

    private func revealButtons() {
        let pointer = NSEvent.mouseLocation
        for button in buttons {
            if button.frame.insetBy(dx: -140, dy: -110).contains(pointer) {
                keepUntil = max(keepUntil, Date().addingTimeInterval(2))
            }
        }
        let shown = Date() < keepUntil
        for button in buttons {
            // A faded button must not catch clicks.
            button.ignoresMouseEvents = !shown
            let wanted: CGFloat = shown ? 1 : 0
            guard abs(button.alphaValue - wanted) > 0.01 else { continue }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.35
                button.animator().alphaValue = wanted
            }
        }
    }

    private static func makePanel(model: AppModel) -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.canBecomeVisibleWithoutLogin = true
        let host = NSHostingView(rootView: LockStage(model: model))
        host.sizingOptions = []
        panel.contentView = host
        return panel
    }

    private static func makeButton() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.canBecomeVisibleWithoutLogin = true
        let host = FirstClickView(rootView: LockButton())
        host.sizingOptions = []
        panel.contentView = host
        return panel
    }

    /// Checks that the private calls exist and accept an invisible window, without locking anything.
    static func selfTest(model: AppModel) -> String {
        guard let space = SkyLightSpace() else { return "SkyLight calls not found" }
        let panel = makePanel(model: model)
        panel.alphaValue = 0
        panel.setFrame(NSRect(x: 0, y: 0, width: 10, height: 10), display: false)
        panel.orderFrontRegardless()
        let result = space.add(panel)
        panel.close()
        let removed = space.remove()
        return "space \(space.id), adding a window returned \(result), removing the space \(removed ? "worked" : "is not available")"
    }
}

/// The lyrics as drawn on the lock screen, fading out toward the window's edges so no line shows
/// where it stops.
struct LockStage: View {
    @ObservedObject var model: AppModel
    @AppStorage("lockShown") private var shown = true

    /// Styles that paint every part of the screen themselves.
    private var paintsAll: Bool { model.theme == .walk || model.theme == .river }

    var body: some View {
        GeometryReader { space in
            ZStack {
                if !paintsAll { background }
                // Lyrics stay in the middle, away from the clock and password; a style that is a
                // whole picture fills the screen.
                LiveStage(model: model, overlay: true, onLockScreen: true)
                    .frame(width: space.size.width, height: space.size.height * (paintsAll ? 1 : 0.5))
                    // Older lines fade out at the top of their band rather than being cut off.
                    .mask(LinearGradient(stops: [.init(color: paintsAll ? .black : .clear, location: 0),
                                                 .init(color: .black, location: 0.16)],
                                         startPoint: .top, endPoint: .bottom))
                    .position(x: space.size.width / 2, y: space.size.height * 0.5)
            }
            .frame(width: space.size.width, height: space.size.height)
        }
        .mask { LockOpenings() }
        .opacity(shown && model.isPlaying ? 1 : 0)
        .animation(.easeInOut(duration: 0.4), value: shown && model.isPlaying)
        .ignoresSafeArea()
    }

    /// The album cover when that is chosen, otherwise the style's own colors.
    @ViewBuilder
    private var background: some View {
        if UserDefaults.standard.bool(forKey: "coverWallpaper"), model.artwork != nil {
            LiveWallpaper(model: model)
        } else {
            let colors = (StyleInfo.all.first { $0.theme == model.theme } ?? StyleInfo.all[0]).colors
            ZStack {
                colors[0]
                RadialGradient(colors: [(model.artwork?.accent ?? colors[1]).opacity(0.6), .clear],
                               center: UnitPoint(x: 0.75, y: 0.25), startRadius: 0, endRadius: 900)
                RadialGradient(colors: [colors[1].opacity(0.45), .clear],
                               center: UnitPoint(x: 0.15, y: 0.8), startRadius: 0, endRadius: 760)
                Grain().opacity(0.14)
            }
        }
    }
}

/// Solid everywhere except soft openings where macOS draws the clock, the password field and the
/// status symbols, so those show through untouched.
private struct LockOpenings: View {
    /// Center and half size of each opening, as fractions of the screen.
    private static let openings: [(x: Double, y: Double, wide: Double, tall: Double)] = [
        (0.5, 0.15, 0.3, 0.2),   // date and clock
        (0.5, 0.87, 0.24, 0.2),  // picture, name and password field
        (0.93, 0.02, 0.16, 0.08), // battery and network
    ]

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            for opening in Self.openings {
                var hole = context
                hole.blendMode = .destinationOut
                hole.translateBy(x: size.width * opening.x, y: size.height * opening.y)
                hole.scaleBy(x: size.width * opening.wide, y: size.height * opening.tall)
                hole.fill(Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)), with: .radialGradient(
                    Gradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.55),
                                     .init(color: .clear, location: 1)]),
                    center: .zero, startRadius: 0, endRadius: 1))
            }
        }
    }
}

/// Shows or hides the lyrics without unlocking.
private struct LockButton: View {
    @AppStorage("lockShown") private var shown = true

    var body: some View {
        Button { shown.toggle() } label: {
            Label(shown ? "Hide lyrics" : "Show lyrics", systemImage: shown ? "eye.slash.fill" : "eye.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(Capsule().fill(Color.black.opacity(0.5)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
    }
}

/// Takes a click even though its window is never the active one.
private final class FirstClickView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// A window-server space above the lock screen.
@MainActor
private struct SkyLightSpace {
    private typealias MainConnection = @convention(c) () -> Int32
    private typealias Create = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias SetLevel = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias Show = @convention(c) (Int32, CFArray) -> Int32
    private typealias Add = @convention(c) (Int32, Int32, CFArray, Int32) -> Int32
    private typealias Destroy = @convention(c) (Int32, Int32) -> Int32

    /// The level of notifications on a locked screen.
    private static let aboveLockScreen: Int32 = 400

    private let connection: Int32
    let id: Int32
    private let addWindows: Add
    private let hideSpace: Show?
    private let destroySpace: Destroy?

    init?() {
        guard let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight", RTLD_NOW),
              let mainConnection = dlsym(library, "SLSMainConnectionID"),
              let create = dlsym(library, "SLSSpaceCreate"),
              let setLevel = dlsym(library, "SLSSpaceSetAbsoluteLevel"),
              let show = dlsym(library, "SLSShowSpaces"),
              let add = dlsym(library, "SLSSpaceAddWindowsAndRemoveFromSpaces") else { return nil }
        connection = unsafeBitCast(mainConnection, to: MainConnection.self)()
        id = unsafeBitCast(create, to: Create.self)(connection, 1, 0)
        guard id != 0 else { return nil }
        _ = unsafeBitCast(setLevel, to: SetLevel.self)(connection, id, Self.aboveLockScreen)
        _ = unsafeBitCast(show, to: Show.self)(connection, [id] as CFArray)
        addWindows = unsafeBitCast(add, to: Add.self)
        hideSpace = dlsym(library, "SLSHideSpaces").map { unsafeBitCast($0, to: Show.self) }
        destroySpace = dlsym(library, "SLSSpaceDestroy").map { unsafeBitCast($0, to: Destroy.self) }
    }

    /// Takes the space off the screen and deletes it. False if macOS lacks the calls.
    @discardableResult
    func remove() -> Bool {
        guard let hideSpace, let destroySpace else { return false }
        _ = hideSpace(connection, [id] as CFArray)
        _ = destroySpace(connection, id)
        return true
    }

    /// Moves a window into this space. Zero means success.
    func add(_ window: NSWindow) -> Int32 {
        addWindows(connection, id, [window.windowNumber] as CFArray, 7)
    }
}
