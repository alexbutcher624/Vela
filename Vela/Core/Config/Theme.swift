import SwiftUI

public struct VelaTheme {
    public let mode: ThemeMode
    public let accent: AccentTheme
    public let systemScheme: ColorScheme

    public init(mode: ThemeMode, accent: AccentTheme, systemScheme: ColorScheme) {
        self.mode = mode
        self.accent = accent
        self.systemScheme = systemScheme
    }

    public var isDark: Bool {
        switch mode {
        case .amoled, .dark: return true
        case .light: return false
        case .system: return systemScheme == .dark
        }
    }

    public var isAMOLED: Bool { mode == .amoled }

    /// Authentic YouTube backgrounds: #0F0F0F Dark, #000000 AMOLED, #FFFFFF Light
    public var background: Color {
        if isAMOLED { return .black }
        return isDark ? Color(red: 0.059, green: 0.059, blue: 0.059) : .white
    }

    public var surface: Color {
        if isAMOLED { return Color(red: 0.055, green: 0.055, blue: 0.055) }
        return isDark ? Color(red: 0.129, green: 0.129, blue: 0.129) : Color(red: 0.96, green: 0.96, blue: 0.96)
    }

    /// Authentic YouTube pill button background (#272727 dark / #F2F2F2 light)
    public var elevatedSurface: Color {
        if isAMOLED { return Color(red: 0.12, green: 0.12, blue: 0.12) }
        return isDark ? Color(red: 0.153, green: 0.153, blue: 0.153) : Color(red: 0.949, green: 0.949, blue: 0.949)
    }

    public var subtleBorder: Color {
        isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.08)
    }

    public var textPrimary: Color {
        isDark ? .white : Color(red: 0.059, green: 0.059, blue: 0.059)
    }

    public var textSecondary: Color {
        isDark ? Color(white: 0.67) : Color(red: 0.376, green: 0.376, blue: 0.376)
    }

    public var textTertiary: Color {
        isDark ? Color(white: 0.48) : Color(red: 0.55, green: 0.55, blue: 0.55)
    }

    public var chipSelectedBg: Color { isDark ? .white : Color(red: 0.059, green: 0.059, blue: 0.059) }
    public var chipSelectedText: Color { isDark ? .black : .white }

    public var subscribeBg: Color { isDark ? .white : Color(red: 0.059, green: 0.059, blue: 0.059) }
    public var subscribeText: Color { isDark ? .black : .white }

    public var accentColor: Color { accent.color }
    public var accentGradient: LinearGradient { accent.gradient }

    public var destructive: Color { Color(red: 1.0, green: 0.25, blue: 0.25) }
    public var success: Color { Color(red: 0.18, green: 0.80, blue: 0.44) }
    public var warning: Color { Color(red: 1.0, green: 0.72, blue: 0.16) }
}

private struct VelaThemeKey: EnvironmentKey {
    static let defaultValue = VelaTheme(mode: .dark, accent: .youtubeRed, systemScheme: .dark)
}

public extension EnvironmentValues {
    var velaTheme: VelaTheme {
        get { self[VelaThemeKey.self] }
        set { self[VelaThemeKey.self] = newValue }
    }
}

public struct VelaCardModifier: ViewModifier {
    @Environment(\.velaTheme) private var theme
    public var cornerRadius: CGFloat = 12

    public func body(content: Content) -> some View {
        content
            .background(theme.elevatedSurface)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

public extension View {
    func velaCard(cornerRadius: CGFloat = 12) -> some View {
        modifier(VelaCardModifier(cornerRadius: cornerRadius))
    }
}

public extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = (int >> 16, int >> 8 & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (255, 0, 51)
        }
        self.init(.sRGB, red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, opacity: 1)
    }
}
