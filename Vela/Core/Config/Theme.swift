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

    public var background: Color {
        if isAMOLED { return .black }
        return isDark ? Color(red: 0.055, green: 0.063, blue: 0.090) : Color(red: 0.965, green: 0.970, blue: 0.985)
    }

    public var surface: Color {
        if isAMOLED { return Color(red: 0.065, green: 0.065, blue: 0.075) }
        return isDark ? Color(red: 0.098, green: 0.110, blue: 0.150) : .white
    }

    public var elevatedSurface: Color {
        if isAMOLED { return Color(red: 0.11, green: 0.11, blue: 0.125) }
        return isDark ? Color(red: 0.135, green: 0.150, blue: 0.200) : Color(red: 0.935, green: 0.945, blue: 0.970)
    }

    public var subtleBorder: Color {
        isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.07)
    }

    public var textPrimary: Color {
        isDark ? Color(white: 0.96) : Color(red: 0.08, green: 0.09, blue: 0.13)
    }

    public var textSecondary: Color {
        isDark ? Color(white: 0.64) : Color(red: 0.36, green: 0.39, blue: 0.46)
    }

    public var textTertiary: Color {
        isDark ? Color(white: 0.44) : Color(red: 0.56, green: 0.59, blue: 0.66)
    }

    public var accentColor: Color { accent.color }
    public var accentGradient: LinearGradient { accent.gradient }

    public var destructive: Color { Color(red: 1.0, green: 0.27, blue: 0.29) }
    public var success: Color { Color(red: 0.12, green: 0.80, blue: 0.45) }
    public var warning: Color { Color(red: 1.0, green: 0.72, blue: 0.16) }
}

private struct VelaThemeKey: EnvironmentKey {
    static let defaultValue = VelaTheme(mode: .amoled, accent: .coral, systemScheme: .dark)
}

public extension EnvironmentValues {
    var velaTheme: VelaTheme {
        get { self[VelaThemeKey.self] }
        set { self[VelaThemeKey.self] = newValue }
    }
}

public struct VelaCardModifier: ViewModifier {
    @Environment(\.velaTheme) private var theme
    public var cornerRadius: CGFloat = 16

    public func body(content: Content) -> some View {
        content
            .background(theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(theme.subtleBorder, lineWidth: 1)
            )
    }
}

public extension View {
    func velaCard(cornerRadius: CGFloat = 16) -> some View {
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
            (r, g, b) = (255, 94, 91)
        }
        self.init(.sRGB, red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, opacity: 1)
    }
}
