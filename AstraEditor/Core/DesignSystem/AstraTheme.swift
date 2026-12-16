import SwiftUI

enum AstraTheme {
    private static var theme: String {
        UserDefaults.standard.string(forKey: "astra.theme") ?? "Astra Default"
    }

    private static func storedColor(_ key: String, fallback: String) -> Color {
        Color(hex: UserDefaults.standard.string(forKey: key) ?? fallback)
    }

    static var background: Color {
        switch theme {
        case "White Theme": return Color(hex: "#F3F5F8")
        case "Dark Theme (OLED)": return .black
        case "Eye Protection": return Color(hex: "#DCE6D2")
        case "Custom": return storedColor("astra.theme.background", fallback: "#090B0F")
        default: return Color(hex: "#090B0F")
        }
    }

    static var surface: Color {
        switch theme {
        case "White Theme": return Color(hex: "#FFFFFF")
        case "Dark Theme (OLED)": return Color(hex: "#090B0F")
        case "Eye Protection": return Color(hex: "#E8EEDF")
        case "Custom": return storedColor("astra.theme.surface", fallback: "#10141B")
        default: return Color(hex: "#10141B")
        }
    }

    static var elevated: Color {
        switch theme {
        case "White Theme": return Color(hex: "#E8EDF3")
        case "Dark Theme (OLED)": return Color(hex: "#11151C")
        case "Eye Protection": return Color(hex: "#D0DAC5")
        case "Custom": return storedColor("astra.theme.elevated", fallback: "#171D26")
        default: return Color(hex: "#171D26")
        }
    }

    static var raised: Color {
        theme == "White Theme" ? Color(hex: "#DDE5EE") : Color(hex: "#202936")
    }

    static var accent: Color {
        if theme == "Custom" {
            return storedColor("astra.theme.accent", fallback: "#3185FF")
        }
        return theme == "White Theme" || theme == "Eye Protection"
            ? Color(hex: "#1768DB")
            : Color(hex: "#3185FF")
    }

    private static var lightSurface: Bool {
        if theme == "White Theme" || theme == "Eye Protection" { return true }
        guard theme == "Custom" else { return false }
        let hex = UserDefaults.standard.string(forKey: "astra.theme.background") ?? "#090B0F"
        let value = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x090B0F
        let red = Double((value >> 16) & 0xFF) / 255
        let green = Double((value >> 8) & 0xFF) / 255
        let blue = Double(value & 0xFF) / 255
        return 0.2126 * red + 0.7152 * green + 0.0722 * blue > 0.58
    }

    static var primaryText: Color {
        lightSurface ? Color(hex: "#17202B") : Color(hex: "#F3F6FA")
    }

    static var secondaryText: Color {
        lightSurface ? Color(hex: "#526070") : Color(hex: "#929CAB")
    }

    static var subtleText: Color {
        lightSurface ? Color(hex: "#75808C") : Color(hex: "#667181")
    }

    static var separator: Color {
        ["White Theme", "Eye Protection"].contains(theme)
            ? Color.black.opacity(0.10)
            : Color(hex: "#28313D").opacity(0.9)
    }

    static func panel<Content: ShapeStyle>(_ style: Content) -> some View {
        Rectangle().fill(style)
    }
}
