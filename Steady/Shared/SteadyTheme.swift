import SwiftUI

// MARK: - Appearance Mode

enum AppearanceMode: String, CaseIterable, Identifiable, Codable {
    case day
    case night
    case system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .day: return "Day"
        case .night: return "Night"
        case .system: return "System"
        }
    }

    var badgeText: String {
        switch self {
        case .day: return "Day Light"
        case .night: return "OLED Night"
        case .system: return "System"
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch self {
        case .day: return .light
        case .night: return .dark
        case .system: return nil
        }
    }
}

// MARK: - Accent Themes (6 Swatches)

enum AccentTheme: String, CaseIterable, Identifiable, Codable {
    case teal
    case cyan
    case coral
    case amber
    case rose
    case violet

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .teal: return "Teal"
        case .cyan: return "Cyan"
        case .coral: return "Coral"
        case .amber: return "Amber"
        case .rose: return "Rose"
        case .violet: return "Violet"
        }
    }

    var primaryHex: UInt {
        switch self {
        case .teal: return 0x14E3A3
        case .cyan: return 0x18D4FF
        case .coral: return 0xFF6B5B
        case .amber: return 0xFFB020
        case .rose: return 0xFF4D8D
        case .violet: return 0x9D7BFF
        }
    }

    var secondaryHex: UInt {
        switch self {
        case .teal: return 0x18D4FF
        case .cyan: return 0x38BDF8
        case .coral: return 0xFF9478
        case .amber: return 0xFFD166
        case .rose: return 0xFF85B3
        case .violet: return 0xC4B5FD
        }
    }

    var primary: Color { Color(hex: primaryHex) }
    var secondary: Color { Color(hex: secondaryHex) }
    var softFill: Color { primary.opacity(0.14) }
    var border: Color { primary.opacity(0.34) }
    var glow: Color { primary.opacity(0.45) }

    var gradient: LinearGradient {
        LinearGradient(
            colors: [primary, secondary],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

// MARK: - Supporting Ring Palette & Semantic Surface Colors

struct SteadyPalette {
    let colorScheme: ColorScheme

    var isDark: Bool { colorScheme == .dark }

    var appBackground: Color {
        isDark ? Color(hex: 0x000000) : Color(hex: 0xF2F2F7)
    }

    var cardBackground: Color {
        isDark ? Color(hex: 0x121316) : Color(hex: 0xFFFFFF)
    }

    var cardElevated: Color {
        isDark ? Color(hex: 0x191B20) : Color(hex: 0xF7F8FA)
    }

    var pillBackground: Color {
        isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.05)
    }

    var borderSubtle: Color {
        isDark ? Color.white.opacity(0.08) : Color(hex: 0x0F172A).opacity(0.07)
    }

    var borderStrong: Color {
        isDark ? Color.white.opacity(0.14) : Color(hex: 0x0F172A).opacity(0.13)
    }

    var textPrimary: Color {
        isDark ? Color(hex: 0xF5F7FA) : Color(hex: 0x0E1116)
    }

    var textSecondary: Color {
        isDark ? Color(hex: 0x98A0AD) : Color(hex: 0x5B6472)
    }

    var textTertiary: Color {
        isDark ? Color(hex: 0x636B78) : Color(hex: 0x8B93A1)
    }

    var ringTrack: Color {
        isDark ? Color.white.opacity(0.09) : Color(hex: 0x0F172A).opacity(0.09)
    }

    var cardShadow: Color {
        isDark ? Color.black.opacity(0.45) : Color(hex: 0x0F172A).opacity(0.05)
    }

    // Supporting Ring Colors
    static let sleepPrimary = Color(hex: 0x22D3EE)
    static let sleepSecondary = Color(hex: 0x38BDF8)

    static let balancePrimary = Color(hex: 0xFF6B5B)
    static let balanceSecondary = Color(hex: 0xFF8A7A)

    static let activityPrimary = Color(hex: 0xFFB020)
    static let activitySecondary = Color(hex: 0xFFD166)

    static let restingGray = Color(hex: 0x94A3B8)
    static let overdoingCoral = Color(hex: 0xFF6B5B)
    static let connectedTeal = Color(hex: 0x14E3A3)
    static let partialAmber = Color(hex: 0xFFB020)
    static let missingGray = Color(hex: 0x7B8392)
}

// MARK: - Color Hex Helper

extension Color {
    init(hex: UInt, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}
