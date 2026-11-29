import AppKit
import SwiftUI

/// Lyrics over the lock screen.
///
/// macOS has no public way to do this. The window is placed in a window-server space that sits above
/// the lock screen, using private SkyLight calls, so a macOS update can break it. The approach and
/// call signatures follow the MIT-licensed SkyLightWindow package by Lakr233.
/// The lyrics window ignores all clicks and keys. While the Mac is left alone it covers the whole
/// screen, so none of the wallpaper shows, and draws its own clock. The moment a key or the pointer
/// is used it gets out of the way, showing the real clock and password field. A second, small window
/// holds one show or hide button.
@MainActor
final class LockScreen {
    private let model: AppModel
    private var panels: [NSPanel] = []
    private var buttons: [NSPanel] = []
    private var watch: Timer?
    /// The buttons stay up until this moment even with the pointer elsewhere.
    private var keepUntil = Date.distantPast
    private var pointer = CGPoint.zero
    private var pointerMoved = Date.distantPast
    private var lockedAt = Date.distantPast
    /// After the pointer or a key is used, the lyrics come back following this many quiet seconds.
    private static let quiet = 3.0
    /// Input this soon after locking belongs to the act of locking, such as the keys that did it.
    private static let settling = 1.0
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
                SyncLog.write("lock screen: window placed, result \(space.add(window)), playing=\(model.isPlaying)")
                panels.append(window)
            }
            buttons.append(button)
        }
        // Shown for a few seconds at first, then whenever the pointer comes near.
        keepUntil = Date().addingTimeInterval(5)
        pointer = NSEvent.mouseLocation
        pointerMoved = .distantPast
        lockedAt = Date()
        // The lyrics show straight away.
        LockCover.shared.covering = true
        watch = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.watchInput() }
        }
        // Keeps the app from being put to sleep while the screen is locked.
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep,
                                                         reason: "Showing lyrics on the lock screen")
    }

    private func hide() {
        watch?.invalidate()
        watch = nil
        LockCover.shared.covering = false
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

    /// Seconds since the keyboard, pointer or trackpad was last used.
    private func idle() -> Double {
        let now = NSEvent.mouseLocation
        if hypot(now.x - pointer.x, now.y - pointer.y) > 2 {
            pointer = now
            pointerMoved = Date()
        }
        let kinds: [CGEventType] = [.keyDown, .flagsChanged, .mouseMoved, .leftMouseDown, .rightMouseDown,
                                    .leftMouseDragged, .scrollWheel]
        let events = kinds.map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }
        return min(events.min() ?? .infinity, Date().timeIntervalSince(pointerMoved))
    }

    private func watchInput() {
        let still = idle()
        // Nothing touched since the lock settled, or left alone again for a moment.
        let untouched = Date().addingTimeInterval(-still) < lockedAt.addingTimeInterval(Self.settling)
        let covering = untouched || still > Self.quiet
        if covering != LockCover.shared.covering {
            LockCover.shared.covering = covering
            SyncLog.write("lock screen: lyrics \(covering ? "covering" : "stepped aside") after \(Int(still)) s quiet, playing=\(model.isPlaying)")
        }
        let pointer = NSEvent.mouseLocation
        for button in buttons {
            if button.frame.insetBy(dx: -140, dy: -110).contains(pointer) {
                keepUntil = max(keepUntil, Date().addingTimeInterval(2))
            }
        }
        let shown = !covering && Date() < keepUntil
        for button in buttons {
            // A faded button must not catch clicks.
            button.ignoresMouseEvents = !shown
            let wanted: CGFloat = shown ? 1 : 0
            guard abs(button.alphaValue - wanted) > 0.01 else { continue }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.2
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

/// Whether the lyrics currently have the whole locked screen.
@MainActor
final class LockCover: ObservableObject {
    static let shared = LockCover()
    @Published var covering = false
}

/// The lyrics as drawn on the lock screen: the whole screen, with a clock at the top.
struct LockStage: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var cover = LockCover.shared
    @AppStorage("lockShown") private var shown = true
    /// Draws as if the Mac had been left alone, for checking the picture.
    var forceCover = false

    /// Styles that paint every part of the screen themselves.
    private var paintsAll: Bool { model.theme == .walk || model.theme == .river }

    var body: some View {
        let visible = shown && model.isPlaying && (cover.covering || forceCover)
        GeometryReader { space in
            ZStack {
                // Solid underneath everything, so the wallpaper never shows in patches.
                Color.black
                if !paintsAll { background }
                // Lyrics stay in the middle, below the clock; a style that is a whole picture fills
                // the screen.
                LiveStage(model: model, overlay: true, onLockScreen: true)
                    .frame(width: space.size.width, height: space.size.height * (paintsAll ? 1 : 0.62))
                    // Older lines fade out at the top of their band rather than being cut off.
                    .mask(LinearGradient(stops: [.init(color: paintsAll ? .black : .clear, location: 0),
                                                 .init(color: .black, location: 0.14)],
                                         startPoint: .top, endPoint: .bottom))
                    .position(x: space.size.width / 2, y: space.size.height * (paintsAll ? 0.5 : 0.56))
                // Shade at both ends keeps the clock and the hint readable over any picture.
                LinearGradient(stops: [.init(color: .black.opacity(0.7), location: 0),
                                       .init(color: .clear, location: 0.3),
                                       .init(color: .clear, location: 0.84),
                                       .init(color: .black.opacity(0.55), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                LockClock(size: space.size.height * 0.11)
                    .position(x: space.size.width / 2, y: space.size.height * 0.13)
                Text("Move the pointer to unlock")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .position(x: space.size.width / 2, y: space.size.height * 0.95)
            }
            .frame(width: space.size.width, height: space.size.height)
        }
        .opacity(visible ? 1 : 0)
        // Out of the way at once; back gently.
        .animation(visible ? .easeInOut(duration: 0.7) : .easeOut(duration: 0.18), value: visible)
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

private struct LockClock: View {
    var size: Double

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            VStack(spacing: 0) {
                Text(context.date.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.system(size: size * 0.24, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                Text(context.date.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()))
                    .font(.system(size: size, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
            .shadow(color: .black.opacity(0.35), radius: 12, y: 3)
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
