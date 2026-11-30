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
/// holds the show or hide button and, unless switched off, a list of styles under it.
@MainActor
final class LockScreen {
    private let model: AppModel
    private var panels: [NSPanel] = []
    private var buttons: [NSPanel] = []
    /// Each lyrics window and the display it has to fill.
    private var covers: [(panel: NSPanel, display: NSNumber?)] = []
    private var resizes = 0
    /// Whether the windows have already been made again during this lock.
    private var remade = false
    private var watch: Timer?
    /// The buttons stay up until this moment even with the pointer elsewhere.
    private var keepUntil = Date.distantPast
    private var pointer = CGPoint.zero
    private var pointerMoved = Date.distantPast
    private var lockedAt = Date.distantPast
    /// After the pointer or a key is used, the lyrics come back following this many quiet seconds.
    private static let quiet = 3.0
    /// How long an open style list stays without any input.
    private static let patience = 12.0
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
        model.isLocked = locked
        remade = false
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
            covers.append((panel, Self.number(of: screen)))
            SyncLog.write("lock screen: screen \(full) scale \(screen.backingScaleFactor)")
            let button = Self.makeButton(model: model)
            // Tall enough for the open list. Its empty parts let clicks through.
            let size = LockButtons.size
            let top = full.minY + max(size.height + 8, full.height * 0.5)
            button.setFrame(NSRect(x: full.maxX - size.width - 24, y: top - size.height,
                                   width: size.width, height: size.height), display: true)
            for window in [panel, button] {
                window.orderFrontRegardless()
                SyncLog.write("lock screen: window placed, result \(space.add(window)), playing=\(model.isPlaying)")
                panels.append(window)
            }
            buttons.append(button)
            Self.measure(panel, "placed")
            // Again once macOS has settled the window. If it still shows another size, so that the
            // wallpaper is round it, the windows are made afresh, once.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(0.7))
                guard let self, self.covers.contains(where: { $0.panel === panel }),
                      let shown = Self.measure(panel, "settled"), shown != panel.frame.size, !self.remade else { return }
                self.remade = true
                SyncLog.write("lock screen: shown at the wrong size, making the windows again")
                self.hide()
                self.show()
            }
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
        LockCover.shared.choosing = false
        for panel in panels { panel.close() }
        panels = []
        buttons = []
        covers = []
        resizes = 0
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

    private static func number(of screen: NSScreen) -> NSNumber? {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
    }

    /// The size kopi asked for, the size of what it draws, and the size the window server shows.
    @discardableResult
    private static func measure(_ panel: NSPanel, _ moment: String) -> CGSize? {
        let listed = CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(panel.windowNumber)) as? [[String: Any]]
        let bounds = (listed?.first?[kCGWindowBounds as String] as? NSDictionary)
            .flatMap { CGRect(dictionaryRepresentation: $0) }
        SyncLog.write("lock screen: \(moment), window \(panel.frame.size), content \(panel.contentView?.frame.size ?? .zero), "
                      + "shown \(bounds.map { "\($0.size)" } ?? "unknown")")
        return bounds?.size
    }

    /// Keeps each lyrics window the size of its display, so the wallpaper cannot show around it if the
    /// two ever differ. Not seen to happen. Limited, in case macOS refuses a size.
    private func fill() {
        for cover in covers {
            guard resizes < 20,
                  let screen = NSScreen.screens.first(where: { Self.number(of: $0) == cover.display }),
                  cover.panel.frame != screen.frame else { continue }
            resizes += 1
            SyncLog.write("lock screen: window was \(cover.panel.frame), screen is \(screen.frame), resizing")
            cover.panel.setFrame(screen.frame, display: true)
        }
    }

    private func watchInput() {
        fill()
        let still = idle()
        // Nothing touched since the lock settled, or left alone again for a moment.
        let untouched = Date().addingTimeInterval(-still) < lockedAt.addingTimeInterval(Self.settling)
        // An open style list waits to be used, and closes if left alone.
        if LockCover.shared.choosing, still > Self.patience { LockCover.shared.choosing = false }
        let choosing = LockCover.shared.choosing
        if choosing { keepUntil = max(keepUntil, Date().addingTimeInterval(2)) }
        let covering = !choosing && (untouched || still > Self.quiet)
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
        let panel = NSPanel.seeThrough(NSHostingView(rootView: LockStage(model: model)))
        panel.ignoresMouseEvents = true
        prepare(panel)
        return panel
    }

    private static func prepare(_ panel: NSPanel) {
        panel.canBecomeVisibleWithoutLogin = true
        // macOS opens a panel by growing it from nine tenths of its size. Moved to the lock screen's
        // space in the middle of that, it can stay small, with the wallpaper round it.
        panel.animationBehavior = .none
    }

    private static func makeButton(model: AppModel) -> NSPanel {
        let panel = NSPanel.seeThrough(FirstClickView(rootView: LockButtons(model: model)))
        prepare(panel)
        return panel
    }

}

/// Whether the lyrics currently have the whole locked screen.
@MainActor
final class LockCover: ObservableObject {
    static let shared = LockCover()
    @Published var covering = false
    /// True while the style list is open.
    @Published var choosing = false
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
                LiveStage(model: model, overlay: true, onLockScreen: true, resting: !visible)
                    .environment(\.underLockClock, true)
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
            LiveWallpaper(model: model, onLockScreen: true, resting: !(shown && cover.covering) && !forceCover)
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

/// Shows or hides the lyrics, and picks their style, without unlocking. The list is drawn in the
/// same window: a system menu would open beneath the lock screen.
private struct LockButtons: View {
    static let size = NSSize(width: 230, height: 440)

    @ObservedObject var model: AppModel
    @ObservedObject private var cover = LockCover.shared
    @AppStorage("lockShown") private var shown = true
    @AppStorage("lockStyleButton") private var changesStyle = true
    @AppStorage("theme") private var selected = ""

    var body: some View {
        VStack(alignment: .trailing, spacing: 8) {
            Button { shown.toggle(); cover.choosing = false } label: {
                capsule(Label(shown ? "Hide lyrics" : "Show lyrics",
                              systemImage: shown ? "eye.slash.fill" : "eye.fill"))
            }
            if changesStyle, shown {
                Button { cover.choosing.toggle() } label: {
                    capsule(HStack(spacing: 6) {
                        Label("Style: \(current)", systemImage: "paintpalette.fill")
                        Image(systemName: cover.choosing ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                    })
                }
                .accessibilityHint("Opens the list of styles")
                if cover.choosing { list }
            }
        }
        .buttonStyle(PressStyle())
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
    }

    private var current: String { StyleInfo.all.first { $0.id == selected }?.name ?? model.theme.rawValue }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(StyleInfo.all) { style in
                let on = style.id == selected
                Button {
                    selected = style.id
                    model.chooseTheme()
                    cover.choosing = false
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: MenuPanel.symbol(style.theme)).frame(width: 18)
                        Text(style.name)
                        Spacer(minLength: 0)
                        if on { Image(systemName: "checkmark") }
                    }
                    .font(.system(size: 13, weight: on ? .bold : .medium))
                    .padding(.horizontal, 10).frame(height: 28)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.white.opacity(on ? 0.18 : 0)))
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(6)
        .frame(width: 200)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.black.opacity(0.72)))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
            .strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
    }

    private func capsule(_ content: some View) -> some View {
        content
            .font(.system(size: 13, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, 14).frame(height: 36)
            .background(Capsule().fill(Color.black.opacity(0.5)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
            .contentShape(Capsule())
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
