import AppKit
import Carbon.HIToolbox
import LyricsCore

/// Shortcuts that work from any app. Uses the system's hot key service, which needs no
/// Accessibility permission and only reports the combinations that were registered.
@MainActor
final class HotKeys: ObservableObject {
    /// The action whose keys are being recorded.
    @Published private(set) var recording: ShortcutAction?
    /// Actions whose keys the system refused, usually because something else owns them.
    @Published private(set) var refused: Set<ShortcutAction> = []
    @Published private(set) var hint: String?

    private let store = ShortcutStore()
    private var registered: [EventHotKeyRef] = []
    private var monitor: Any?
    private var resigned: NSObjectProtocol?
    var perform: (ShortcutAction) -> Void = { _ in }

    func start() {
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let me = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard let context else { return noErr }
            let keys = Unmanaged<HotKeys>.fromOpaque(context).takeUnretainedValue()
            // Hot key events arrive on the main thread.
            MainActor.assumeIsolated {
                let all = ShortcutAction.allCases
                if Int(id.id) < all.count { keys.perform(all[Int(id.id)]) }
            }
            return noErr
        }, 1, &type, me, nil)
        register()
    }

    func shortcut(for action: ShortcutAction) -> Shortcut? { store.shortcut(for: action) }

    private func register() {
        unregister()
        var failed: Set<ShortcutAction> = []
        for (index, action) in ShortcutAction.allCases.enumerated() {
            guard let keys = store.shortcut(for: action) else { continue }
            var reference: EventHotKeyRef?
            let id = EventHotKeyID(signature: 0x4B4F5049, id: UInt32(index)) // "KOPI"
            let status = RegisterEventHotKey(keys.keyCode, keys.modifiers, id, GetApplicationEventTarget(), 0, &reference)
            if status == noErr, let reference { registered.append(reference) } else { failed.insert(action) }
        }
        refused = failed
    }

    private func unregister() {
        registered.forEach { UnregisterEventHotKey($0) }
        registered = []
    }

    // MARK: - Recording

    /// Waits for the next key combination. Escape cancels; Delete clears.
    func record(_ action: ShortcutAction) {
        stopRecording()
        recording = action
        hint = nil
        // Otherwise pressing an existing shortcut would run it instead of being recorded.
        unregister()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // Quit still quits, rather than being recorded as a shortcut.
            if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
               event.charactersIgnoringModifiers == "q" { return event }
            MainActor.assumeIsolated { self?.take(event) }
            return nil
        }
        // Clicking away ends the recording, so typing works again.
        resigned = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.stopRecording() }
            }
    }

    func clear(_ action: ShortcutAction) {
        store.set(nil, for: action)
        stopRecording()
    }

    func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let resigned { NotificationCenter.default.removeObserver(resigned) }
        resigned = nil
        recording = nil
        hint = nil
        register()
    }

    private func take(_ event: NSEvent) {
        guard let action = recording else { return }
        let flags = event.modifierFlags
        let code = UInt32(event.keyCode)
        if code == 53 { return stopRecording() }
        if code == 51, flags.intersection([.command, .option, .control, .shift]).isEmpty { return clear(action) }
        var modifiers: UInt32 = 0
        if flags.contains(.command) { modifiers |= Shortcut.command }
        if flags.contains(.shift) { modifiers |= Shortcut.shift }
        if flags.contains(.option) { modifiers |= Shortcut.option }
        if flags.contains(.control) { modifiers |= Shortcut.control }
        let shortcut = Shortcut(keyCode: code, modifiers: modifiers,
                                key: Shortcut.name(keyCode: code, characters: event.charactersIgnoringModifiers ?? "?"))
        guard shortcut.isUsable else {
            hint = "Add ⌘, ⌥ or ⌃ to that key."
            return
        }
        store.set(shortcut, for: action)
        hint = nil
        stopRecording()
    }
}
