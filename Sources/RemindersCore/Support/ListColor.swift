import CoreGraphics
import Foundation

/// List colors as `#RRGGBB` text, accepting the Reminders palette by name too.
enum ListColor {
    /// The Reminders app's list colors.
    static let named: [String: String] = [
        "red": "#FF3B30", "orange": "#FF9500", "yellow": "#FFCC00", "green": "#34C759", "teal": "#30B0C7",
        "blue": "#007AFF", "indigo": "#5856D6", "purple": "#AF52DE", "pink": "#FF2D55", "brown": "#A2845E",
        "gray": "#8E8E93",
    ]

    /// `#RRGGBB` for a hex string (with or without `#`) or a color name.
    static func normalize(_ text: String) throws(RemindersError) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespaces).lowercased()
        if let hex = named[trimmed] { return hex }
        let digits = trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed
        guard digits.count == 6, UInt32(digits, radix: 16) != nil else {
            let names = named.keys.sorted().joined(separator: ", ")
            throw .invalidInput("Color '\(text)' isn't #RRGGBB or one of: \(names).")
        }
        return "#" + digits.uppercased()
    }

    static func cgColor(hex: String) -> CGColor? {
        guard let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        return CGColor(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }

    static func hex(of color: CGColor?) -> String? {
        guard let color, let space = CGColorSpace(name: CGColorSpace.sRGB),
            let srgb = color.converted(to: space, intent: .defaultIntent, options: nil),
            let components = srgb.components, components.count >= 3
        else { return nil }
        let bytes = components.prefix(3).map { Int((min(max($0, 0), 1) * 255).rounded()) }
        return "#"
            + bytes.map { byte in
                let digits = String(byte, radix: 16, uppercase: true)
                return digits.count == 1 ? "0" + digits : digits
            }.joined()
    }
}
