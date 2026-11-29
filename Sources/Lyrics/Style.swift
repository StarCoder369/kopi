import SwiftUI
import AppKit

enum LyricFont: String, CaseIterable {
    case system = "System", rounded = "Rounded", serif = "Serif", helvetica = "Helvetica Neue"
    case avenir = "Avenir Next", futura = "Futura", didot = "Didot"

    /// The name people know the typeface by. Raw values stay as saved settings.
    var title: String {
        switch self {
        case .system: "SF Pro"
        case .rounded: "SF Rounded"
        case .serif: "New York"
        default: rawValue
        }
    }

    func font(_ size: Double, _ weight: Font.Weight = .regular) -> Font {
        switch self {
        case .system: .system(size: size, weight: weight)
        case .rounded: .system(size: size, weight: weight, design: .rounded)
        case .serif: .system(size: size, weight: weight, design: .serif)
        default: .custom(rawValue, size: size).weight(weight)
        }
    }
}

/// The user's look settings, read as the themes draw.
/// How many pictures a second the lyrics are drawn at. Fewer uses less power.
enum Pace {
    @MainActor
    static var lyrics: Double {
        UserDefaults.standard.bool(forKey: "savePower") || ProcessInfo.processInfo.isLowPowerModeEnabled ? 20 : 30
    }
}

enum Style {
    static let sentBlue = "1482FF", receivedGray = "262629", defaultAccent = "7AA2FF"
    private static var defaults: UserDefaults { .standard }

    static var font: LyricFont { LyricFont(rawValue: defaults.string(forKey: "font") ?? "") ?? .system }
    static var matchSong: Bool { defaults.object(forKey: "matchSong") as? Bool ?? true }

    /// Nil unless the user picked their own colour.
    static func custom(_ key: String) -> Color? { defaults.string(forKey: key).flatMap(Color.init(hex:)) }
}

extension Color {
    init?(hex: String) {
        guard hex.count == 6, let value = Int(hex, radix: 16) else { return nil }
        self.init(red: Double(value >> 16) / 255, green: Double((value >> 8) & 255) / 255,
                  blue: Double(value & 255) / 255)
    }

    var hex: String {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return "FFFFFF" }
        let part = { (v: CGFloat) in Int((min(1, max(0, v)) * 255).rounded()) }
        return String(format: "%02X%02X%02X", part(c.redComponent), part(c.greenComponent), part(c.blueComponent))
    }
}
