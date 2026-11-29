import Foundation

/// Something a keyboard shortcut can do.
public enum ShortcutAction: String, CaseIterable, Sendable {
    case lyrics, edgeLight, lockScreen, wordEffects, maps, nextStyle, openKopi

    public var title: String {
        switch self {
        case .lyrics: "Show or hide lyrics"
        case .edgeLight: "Edge light on or off"
        case .lockScreen: "Lock screen lyrics on or off"
        case .wordEffects: "Word effects on or off"
        case .maps: "Map cards on or off"
        case .nextStyle: "Next style"
        case .openKopi: "Open kopi"
        }
    }
}

/// A key with its modifiers, in the numbers the system's hot key service uses.
public struct Shortcut: Equatable, Sendable, Codable {
    public static let command: UInt32 = 256, shift: UInt32 = 512, option: UInt32 = 2048, control: UInt32 = 4096

    public var keyCode: UInt32
    public var modifiers: UInt32
    /// The key's name as typed, such as "L" or "Space".
    public var key: String

    public init(keyCode: UInt32, modifiers: UInt32, key: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.key = key
    }

    /// Written the way macOS menus show it.
    public var label: String {
        [(Self.control, "⌃"), (Self.option, "⌥"), (Self.shift, "⇧"), (Self.command, "⌘")]
            .filter { modifiers & $0.0 != 0 }.map(\.1).joined() + (Self.digits[keyCode] ?? key)
    }

    private static let functionKeys: Set<UInt32> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]

    /// A plain letter would be swallowed in every app, so it needs Command, Option or Control
    /// unless it is a function key.
    public var isUsable: Bool {
        modifiers & (Self.command | Self.option | Self.control) != 0 || Self.functionKeys.contains(keyCode)
    }

    public func sameKeys(as other: Shortcut) -> Bool { keyCode == other.keyCode && modifiers == other.modifiers }

    /// Names for keys that type nothing visible.
    /// The number row, which Shift would otherwise turn into symbols.
    static let digits: [UInt32: String] = [18: "1", 19: "2", 20: "3", 21: "4", 23: "5",
                                           22: "6", 26: "7", 28: "8", 25: "9", 29: "0"]

    public static func name(keyCode: UInt32, characters: String) -> String {
        let special: [UInt32: String] = [
            49: "Space", 36: "Return", 48: "Tab", 123: "←", 124: "→", 125: "↓", 126: "↑",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
            101: "F9", 109: "F10", 103: "F11", 111: "F12",
        ]
        return special[keyCode] ?? digits[keyCode] ?? characters.uppercased()
    }
}

/// The saved shortcuts.
public struct ShortcutStore {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    private func key(_ action: ShortcutAction) -> String { "shortcut.\(action.rawValue)" }

    public func shortcut(for action: ShortcutAction) -> Shortcut? {
        defaults.data(forKey: key(action)).flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) }
    }

    /// Saves a shortcut, taking it away from any other action that had the same keys.
    public func set(_ shortcut: Shortcut?, for action: ShortcutAction) {
        guard let shortcut else { return defaults.removeObject(forKey: key(action)) }
        for other in ShortcutAction.allCases where other != action {
            if self.shortcut(for: other)?.sameKeys(as: shortcut) == true { defaults.removeObject(forKey: key(other)) }
        }
        defaults.set(try? JSONEncoder().encode(shortcut), forKey: key(action))
    }
}
