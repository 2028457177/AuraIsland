import SwiftUI

// MARK: - Color Hex Helper

public extension Color {
    /// Creates a Color from a 24-bit RGB hex literal (e.g. `0x000000`).
    init(hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

// MARK: - Core Neutral & Semantic Palette

/// Foundational Hardware-Fused Pure Black & Semantic Tokens shared across all AuraIsland themes.
public enum IslandColors {
    // Hardware bezel fusion
    /// Pure `#000000` black matching the physical MacBook display bezel and hardware camera notch 1:1.
    public static let hardwareBlack = Color(hex: 0x000000)
    /// Pure `#000000` fill for collapsed states so the software wings fuse invisibly into the hardware notch.
    public static let collapsedHardwareFill = Color(hex: 0x000000)

    // Neutral fallback surfaces (legacy compatibility; prefer `theme.*` in views)
    public static let obsidianBase = Color(hex: 0x000000)
    public static let obsidianMid = Color(hex: 0x090A0D)
    public static let obsidianDeep = Color(hex: 0x111318)
    public static let obsidianElevated = Color(hex: 0xFFFFFF, opacity: 0.055)
    public static let obsidianElevatedHover = Color(hex: 0xFFFFFF, opacity: 0.10)
    public static let obsidianPressed = Color(hex: 0xFFFFFF, opacity: 0.15)
    public static let obsidianControlTrack = Color(hex: 0xFFFFFF, opacity: 0.11)

    public static var obsidianBodyGradient: LinearGradient {
        IslandTheme.defaultTheme.bodyGradient
    }

    // Legacy named accents (used only by fallback helpers)
    public static let roseQuartz = Color(hex: 0xF472B6)
    public static let sakuraVelvet = Color(hex: 0xF9A8D4)
    public static let champagneBlush = Color(hex: 0xFCE7F3)
    public static let deepBerryGlow = Color(hex: 0x9D174D)

    // Neutral hairlines
    public static let hairlineSubtle = Color(hex: 0xFFFFFF, opacity: 0.075)
    public static let hairlineMedium = Color(hex: 0xFFFFFF, opacity: 0.13)
    public static let hairlineBright = Color(hex: 0xFFFFFF, opacity: 0.24)

    // Neutral typography hierarchy
    public static let textPrimary = Color(hex: 0xF8FAFC)
    public static let textSecondary = Color(hex: 0x94A3B8)
    public static let textTertiary = Color(hex: 0x64748B)

    // Harmonized dark-mode semantic colors
    public static let statusSuccess = Color(hex: 0x34D399)
    public static let statusWarning = Color(hex: 0xFBBF24)
    public static let statusCritical = Color(hex: 0xFB7185)
    public static let statusInfo = Color(hex: 0x60A5FA)
}

// MARK: - Curated Multi-Style Theme System

/// Six sharply distinct, high-craft visual themes for AuraIsland.
/// Every theme preserves strict `#000000` physical MacBook notch bezel fusion at `y = 0...notchHeight`
/// while transforming body materiality, lighting, specular rims, card geometry, typography vibe, and accents.
public enum IslandTheme: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    /// Apple Pro / visionOS-inspired pure liquid titanium obsidian & optical ice refraction.
    case titaniumGlass = "titanium-glass"
    /// Dieter Rams / Braun / Teenage Engineering matte anodized charcoal & crisp Signal Orange.
    case braunHardware = "braun-hardware"
    /// Nordic frosted arctic glass with luminous cyan & aurora mint specular highlights.
    case glacierAurora = "glacier-aurora"
    /// Wabi-Sabi Kyoto sumi-ink charcoal, warm washi cream & serene celadon jade.
    case kyotoMatcha = "kyoto-matcha"
    /// Linear / Raycast-inspired deep void indigo with vivid periwinkle & cyan highlights.
    case cyberCobalt = "cyber-cobalt"
    /// Elevated, de-muddied Noir Rose obsidian with refined champagne-blush silk highlights.
    case midnightRose = "midnight-rose"

    /// Default flagship theme on first launch.
    public static let defaultTheme: IslandTheme = .titaniumGlass

    /// Backwards-compatible convenience alias.
    public static let current: IslandTheme = .defaultTheme

    public var id: String { rawValue }

    /// Cycles to the next theme in order.
    public var nextTheme: IslandTheme {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .defaultTheme }
        return all[(idx + 1) % all.count]
    }

    // MARK: - Naming & Identity

    public var displayName: String {
        switch self {
        case .titaniumGlass: return "Titanium Glass"
        case .braunHardware: return "Braun Hardware"
        case .glacierAurora: return "Glacier Aurora"
        case .kyotoMatcha: return "Kyoto Ink"
        case .cyberCobalt: return "Midnight Linear"
        case .midnightRose: return "Velvet Rose"
        }
    }

    public var localizedName: String {
        switch self {
        case .titaniumGlass: return "液态钛银"
        case .braunHardware: return "博朗机械"
        case .glacierAurora: return "冰川极光"
        case .kyotoMatcha: return "京都墨玉"
        case .cyberCobalt: return "午夜线性"
        case .midnightRose: return "丝绒玫瑰"
        }
    }

    /// Ultra-compact 2-char Chinese label for the inline Theme Dock strip.
    public var shortName: String {
        switch self {
        case .titaniumGlass: return "钛银"
        case .braunHardware: return "博朗"
        case .glacierAurora: return "极光"
        case .kyotoMatcha: return "墨玉"
        case .cyberCobalt: return "线性"
        case .midnightRose: return "玫瑰"
        }
    }

    /// Concise editorial style descriptor for menus & tooltips.
    public var tagline: String {
        switch self {
        case .titaniumGlass: return "Apple Pro 液态极简"
        case .braunHardware: return "工业机械 · 信号橙"
        case .glacierAurora: return "北欧通透冷光玻璃"
        case .kyotoMatcha: return "东方墨韵 · 玉青温润"
        case .cyberCobalt: return "极客暗黑 · 电光蓝紫"
        case .midnightRose: return "高定黑曜 · 暗夜柔粉"
        }
    }

    public var iconName: String {
        switch self {
        case .titaniumGlass: return "circle.hexagongrid.fill"
        case .braunHardware: return "dial.medium.fill"
        case .glacierAurora: return "snowflake"
        case .kyotoMatcha: return "leaf.fill"
        case .cyberCobalt: return "sparkles"
        case .midnightRose: return "moon.stars.fill"
        }
    }

    // MARK: - Material & Geometry Personality

    /// Scales inner card corner radii so Braun Hardware feels machined & crisp while Glass themes feel liquid.
    public var cardRadiusScale: CGFloat {
        switch self {
        case .braunHardware: return 0.68
        case .kyotoMatcha: return 0.90
        default: return 1.0
        }
    }

    /// Whether secondary labels/headers favor crisp monospaced industrial styling.
    public var usesTechnicalTypography: Bool {
        self == .braunHardware
    }

    /// Whether precision watch-dial tick marks & oscilloscope grid lines are rendered (Braun Hardware signature).
    public var usesPrecisionDialDetails: Bool {
        self == .braunHardware
    }

    /// Subtle inner bottom caustic reflection color for Liquid Glass optical depth.
    public var bottomCausticColor: Color {
        switch self {
        case .titaniumGlass: return Color(hex: 0xE2E8F0, opacity: 0.14)
        case .braunHardware: return Color(hex: 0xF5EFE6, opacity: 0.08)
        case .glacierAurora: return Color(hex: 0x7DD3FC, opacity: 0.22)
        case .kyotoMatcha: return Color(hex: 0xE6D5A9, opacity: 0.15)
        case .cyberCobalt: return Color(hex: 0xA5B4FC, opacity: 0.20)
        case .midnightRose: return Color(hex: 0xFBCFE8, opacity: 0.16)
        }
    }

    /// Controls audio visualizer bar corner roundness (crisp LED ticks for Braun vs liquid capsules).
    public var usesSegmentedBars: Bool {
        self == .braunHardware
    }

    /// Multiplier for rotating aurora rim visibility (kept whisper-quiet on Titanium & Braun).
    public var auroraOpacityScale: Double {
        switch self {
        case .titaniumGlass: return 0.24
        case .braunHardware: return 0.10
        case .glacierAurora: return 0.82
        case .kyotoMatcha: return 0.34
        case .cyberCobalt: return 0.72
        case .midnightRose: return 0.56
        }
    }

    /// Multiplier for specular glass sweep shimmer.
    public var shimmerOpacityScale: Double {
        switch self {
        case .titaniumGlass: return 1.15
        case .braunHardware: return 0.18
        case .glacierAurora: return 1.25
        case .kyotoMatcha: return 0.48
        case .cyberCobalt: return 0.92
        case .midnightRose: return 0.72
        }
    }

    /// Multiplier for subtle ambient halo beneath the expanded island.
    public var haloOpacityScale: Double {
        switch self {
        case .titaniumGlass: return 0.42
        case .braunHardware: return 0.28
        case .glacierAurora: return 0.95
        case .kyotoMatcha: return 0.55
        case .cyberCobalt: return 0.90
        case .midnightRose: return 0.72
        }
    }

    /// Intensity of internal ambient glow pool inside the expanded shell.
    public var atmosphereIntensity: Double {
        switch self {
        case .titaniumGlass: return 0.52
        case .braunHardware: return 0.22
        case .glacierAurora: return 1.00
        case .kyotoMatcha: return 0.62
        case .cyberCobalt: return 0.92
        case .midnightRose: return 0.72
        }
    }

    // MARK: - Shell Body Gradients (Strict #000000 Top Bezel Fusion)

    public var bodyMidColor: Color {
        switch self {
        case .titaniumGlass: return Color(hex: 0x0A0B0E)
        case .braunHardware: return Color(hex: 0x111110)
        case .glacierAurora: return Color(hex: 0x060D16)
        case .kyotoMatcha: return Color(hex: 0x080D0B)
        case .cyberCobalt: return Color(hex: 0x080814)
        case .midnightRose: return Color(hex: 0x090609)
        }
    }

    public var bodyDeepColor: Color {
        switch self {
        case .titaniumGlass: return Color(hex: 0x13161D)
        case .braunHardware: return Color(hex: 0x1A1917)
        case .glacierAurora: return Color(hex: 0x0C1A2B)
        case .kyotoMatcha: return Color(hex: 0x101A15)
        case .cyberCobalt: return Color(hex: 0x121228)
        case .midnightRose: return Color(hex: 0x140B12)
        }
    }

    /// Hardware-fused vertical shell gradient: strictly `#000000` across the physical notch band (`0...22%`).
    public var bodyGradient: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: IslandColors.hardwareBlack, location: 0.0),
                .init(color: IslandColors.hardwareBlack, location: 0.22),
                .init(color: bodyMidColor, location: 0.58),
                .init(color: bodyDeepColor, location: 1.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    // MARK: - Surface & Glass Tokens

    public var cardFill: Color {
        switch self {
        case .titaniumGlass: return Color(hex: 0xFFFFFF, opacity: 0.052)
        case .braunHardware: return Color(hex: 0xF5EFE6, opacity: 0.052)
        case .glacierAurora: return Color(hex: 0xBAE6FD, opacity: 0.062)
        case .kyotoMatcha: return Color(hex: 0xECFDF5, opacity: 0.048)
        case .cyberCobalt: return Color(hex: 0xC7D2FE, opacity: 0.058)
        case .midnightRose: return Color(hex: 0xFFF1F5, opacity: 0.048)
        }
    }

    public var cardHoverFill: Color {
        switch self {
        case .titaniumGlass: return Color(hex: 0xFFFFFF, opacity: 0.095)
        case .braunHardware: return Color(hex: 0xF5EFE6, opacity: 0.092)
        case .glacierAurora: return Color(hex: 0xBAE6FD, opacity: 0.105)
        case .kyotoMatcha: return Color(hex: 0xECFDF5, opacity: 0.088)
        case .cyberCobalt: return Color(hex: 0xC7D2FE, opacity: 0.105)
        case .midnightRose: return Color(hex: 0xFFF1F5, opacity: 0.092)
        }
    }

    public var controlTrackFill: Color {
        switch self {
        case .titaniumGlass: return Color(hex: 0xFFFFFF, opacity: 0.11)
        case .braunHardware: return Color(hex: 0xF5EFE6, opacity: 0.11)
        case .glacierAurora: return Color(hex: 0xBAE6FD, opacity: 0.13)
        case .kyotoMatcha: return Color(hex: 0xD1FAE5, opacity: 0.11)
        case .cyberCobalt: return Color(hex: 0xC7D2FE, opacity: 0.13)
        case .midnightRose: return Color(hex: 0xFFE4EE, opacity: 0.11)
        }
    }

    public var headerTrackFill: Color {
        switch self {
        case .titaniumGlass: return Color(hex: 0xFFFFFF, opacity: 0.04)
        case .braunHardware: return Color(hex: 0xF5EFE6, opacity: 0.045)
        case .glacierAurora: return Color(hex: 0xBAE6FD, opacity: 0.045)
        case .kyotoMatcha: return Color(hex: 0xECFDF5, opacity: 0.04)
        case .cyberCobalt: return Color(hex: 0xC7D2FE, opacity: 0.048)
        case .midnightRose: return Color(hex: 0xFFF1F5, opacity: 0.04)
        }
    }

    public var hairlineSubtle: Color {
        switch self {
        case .titaniumGlass: return Color(hex: 0xFFFFFF, opacity: 0.072)
        case .braunHardware: return Color(hex: 0xF5EFE6, opacity: 0.095)
        case .glacierAurora: return Color(hex: 0xBAE6FD, opacity: 0.105)
        case .kyotoMatcha: return Color(hex: 0xD1FAE5, opacity: 0.082)
        case .cyberCobalt: return Color(hex: 0xC7D2FE, opacity: 0.095)
        case .midnightRose: return Color(hex: 0xFCE7F3, opacity: 0.078)
        }
    }

    public var hairlineMedium: Color {
        switch self {
        case .titaniumGlass: return Color(hex: 0xFFFFFF, opacity: 0.14)
        case .braunHardware: return Color(hex: 0xF5EFE6, opacity: 0.16)
        case .glacierAurora: return Color(hex: 0xBAE6FD, opacity: 0.18)
        case .kyotoMatcha: return Color(hex: 0xD1FAE5, opacity: 0.15)
        case .cyberCobalt: return Color(hex: 0xC7D2FE, opacity: 0.18)
        case .midnightRose: return Color(hex: 0xFCE7F3, opacity: 0.15)
        }
    }

    public var hairlineBright: Color {
        switch self {
        case .titaniumGlass: return Color(hex: 0xFFFFFF, opacity: 0.28)
        case .braunHardware: return Color(hex: 0xF5EFE6, opacity: 0.28)
        case .glacierAurora: return Color(hex: 0xE0F2FE, opacity: 0.30)
        case .kyotoMatcha: return Color(hex: 0xE6D5A9, opacity: 0.28)
        case .cyberCobalt: return Color(hex: 0xE0E7FF, opacity: 0.30)
        case .midnightRose: return Color(hex: 0xFCE7F3, opacity: 0.26)
        }
    }

    public var topSpecularHighlight: Color {
        switch self {
        case .titaniumGlass: return Color.white.opacity(0.085)
        case .braunHardware: return Color(hex: 0xFFF7ED, opacity: 0.045)
        case .glacierAurora: return Color(hex: 0xE0F2FE, opacity: 0.095)
        case .kyotoMatcha: return Color(hex: 0xF4F1EA, opacity: 0.055)
        case .cyberCobalt: return Color(hex: 0xE0E7FF, opacity: 0.080)
        case .midnightRose: return Color(hex: 0xFCE7F3, opacity: 0.060)
        }
    }

    // MARK: - Signature Accents

    public var primaryAccent: Color {
        switch self {
        case .titaniumGlass: return Color(hex: 0xE2E8F0)
        case .braunHardware: return Color(hex: 0xFF5C1A)
        case .glacierAurora: return Color(hex: 0x38BDF8)
        case .kyotoMatcha: return Color(hex: 0x5EEAD4)
        case .cyberCobalt: return Color(hex: 0x818CF8)
        case .midnightRose: return Color(hex: 0xF472B6)
        }
    }

    public var secondaryAccent: Color {
        switch self {
        case .titaniumGlass: return Color(hex: 0x93C5FD)
        case .braunHardware: return Color(hex: 0xFF9F43)
        case .glacierAurora: return Color(hex: 0x2DD4BF)
        case .kyotoMatcha: return Color(hex: 0xE6D5A9)
        case .cyberCobalt: return Color(hex: 0x38BDF8)
        case .midnightRose: return Color(hex: 0xF9A8D4)
        }
    }

    public var tertiaryAccent: Color {
        switch self {
        case .titaniumGlass: return Color(hex: 0xF8FAFC)
        case .braunHardware: return Color(hex: 0xF4EFE6)
        case .glacierAurora: return Color(hex: 0xE0F2FE)
        case .kyotoMatcha: return Color(hex: 0xF4F1EA)
        case .cyberCobalt: return Color(hex: 0xE0E7FF)
        case .midnightRose: return Color(hex: 0xFCE7F3)
        }
    }

    public var deepAccent: Color {
        switch self {
        case .titaniumGlass: return Color(hex: 0x64748B)
        case .braunHardware: return Color(hex: 0xC2410C)
        case .glacierAurora: return Color(hex: 0x0284C7)
        case .kyotoMatcha: return Color(hex: 0x0F766E)
        case .cyberCobalt: return Color(hex: 0x4F46E5)
        case .midnightRose: return Color(hex: 0x9D174D)
        }
    }

    /// Dual-color swatch displayed inside the compact Theme Orb and Theme Dock pills.
    public var swatchColors: [Color] {
        switch self {
        case .titaniumGlass: return [Color(hex: 0xF8FAFC), Color(hex: 0x94A3B8)]
        case .braunHardware: return [Color(hex: 0xFF5C1A), Color(hex: 0x292524)]
        case .glacierAurora: return [Color(hex: 0x38BDF8), Color(hex: 0x2DD4BF)]
        case .kyotoMatcha: return [Color(hex: 0x5EEAD4), Color(hex: 0xD6C296)]
        case .cyberCobalt: return [Color(hex: 0x818CF8), Color(hex: 0x38BDF8)]
        case .midnightRose: return [Color(hex: 0xF472B6), Color(hex: 0xFBCFE8)]
        }
    }

    public var accentColors: [Color] {
        switch self {
        case .titaniumGlass: return [Color(hex: 0x93C5FD), Color(hex: 0xE2E8F0), Color(hex: 0xF8FAFC)]
        case .braunHardware: return [Color(hex: 0xFF5C1A), Color(hex: 0xFF8C42), Color(hex: 0xF4EFE6)]
        case .glacierAurora: return [Color(hex: 0x38BDF8), Color(hex: 0x2DD4BF), Color(hex: 0xE0F2FE)]
        case .kyotoMatcha: return [Color(hex: 0x34D399), Color(hex: 0x6EE7B7), Color(hex: 0xE6D5A9)]
        case .cyberCobalt: return [Color(hex: 0x818CF8), Color(hex: 0xA78BFA), Color(hex: 0x38BDF8)]
        case .midnightRose: return [Color(hex: 0xF472B6), Color(hex: 0xF9A8D4), Color(hex: 0xFCE7F3)]
        }
    }

    public var accentGradient: LinearGradient {
        LinearGradient(
            colors: [primaryAccent, secondaryAccent],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public var horizontalAccentGradient: LinearGradient {
        switch self {
        case .titaniumGlass:
            return LinearGradient(
                colors: [Color(hex: 0x60A5FA), Color(hex: 0xCBD5E1), Color(hex: 0xF8FAFC)],
                startPoint: .leading,
                endPoint: .trailing
            )
        default:
            return LinearGradient(
                colors: [deepAccent, primaryAccent, secondaryAccent],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
    }

    /// High-contrast focal button fill (Play/Pause, Send Batch, Add Task).
    public var primaryButtonGradient: LinearGradient {
        switch self {
        case .titaniumGlass:
            return LinearGradient(
                colors: [Color(hex: 0xFFFFFF), Color(hex: 0xE2E8F0)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .braunHardware:
            return LinearGradient(
                colors: [Color(hex: 0xFF6B2B), Color(hex: 0xEA4C0E)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .glacierAurora:
            return LinearGradient(
                colors: [Color(hex: 0xE0F2FE), Color(hex: 0x7DD3FC)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .kyotoMatcha:
            return LinearGradient(
                colors: [Color(hex: 0xF4F0E2), Color(hex: 0xD8CEB2)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .cyberCobalt:
            return LinearGradient(
                colors: [Color(hex: 0xEEF2FF), Color(hex: 0xA5B4FC)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .midnightRose:
            return LinearGradient(
                colors: [Color(hex: 0xFFF5F8), Color(hex: 0xFBCFE8)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    /// Ink color placed on top of `primaryButtonGradient` for maximum legibility.
    public var primaryButtonForeground: Color {
        switch self {
        case .braunHardware: return Color(hex: 0xFFFDFB)
        default: return Color(hex: 0x0A0B0F)
        }
    }

    /// Dual-tone CPU & MEM sparkline color sets for `SystemTabView`.
    public var cpuSparklineColors: [Color] {
        switch self {
        case .titaniumGlass: return [Color(hex: 0x60A5FA), Color(hex: 0xE2E8F0)]
        case .braunHardware: return [Color(hex: 0xFF5C1A), Color(hex: 0xFF9F43)]
        case .glacierAurora: return [Color(hex: 0x38BDF8), Color(hex: 0x7DD3FC)]
        case .kyotoMatcha: return [Color(hex: 0x34D399), Color(hex: 0x6EE7B7)]
        case .cyberCobalt: return [Color(hex: 0x818CF8), Color(hex: 0xC4B5FD)]
        case .midnightRose: return [Color(hex: 0xF472B6), Color(hex: 0xF9A8D4)]
        }
    }

    public var memSparklineColors: [Color] {
        switch self {
        case .titaniumGlass: return [Color(hex: 0x94A3B8), Color(hex: 0xF8FAFC)]
        case .braunHardware: return [Color(hex: 0xD6C7B2), Color(hex: 0xF4EFE6)]
        case .glacierAurora: return [Color(hex: 0x2DD4BF), Color(hex: 0xCCFBF1)]
        case .kyotoMatcha: return [Color(hex: 0xD4BE8A), Color(hex: 0xF4EBD0)]
        case .cyberCobalt: return [Color(hex: 0x38BDF8), Color(hex: 0xBAE6FD)]
        case .midnightRose: return [Color(hex: 0xF9A8D4), Color(hex: 0xFCE7F3)]
        }
    }

    public var glowColor: Color {
        switch self {
        case .titaniumGlass: return Color(hex: 0x94A3B8)
        case .braunHardware: return Color(hex: 0xFF5C1A)
        case .glacierAurora: return Color(hex: 0x0EA5E9)
        case .kyotoMatcha: return Color(hex: 0x10B981)
        case .cyberCobalt: return Color(hex: 0x6366F1)
        case .midnightRose: return Color(hex: 0x9D174D)
        }
    }

    public var surfaceTint: Color {
        switch self {
        case .titaniumGlass: return Color(hex: 0xFFFFFF, opacity: 0.115)
        case .braunHardware: return Color(hex: 0xFF5C1A, opacity: 0.16)
        case .glacierAurora: return Color(hex: 0x38BDF8, opacity: 0.15)
        case .kyotoMatcha: return Color(hex: 0x5EEAD4, opacity: 0.13)
        case .cyberCobalt: return Color(hex: 0x818CF8, opacity: 0.16)
        case .midnightRose: return Color(hex: 0xF472B6, opacity: 0.14)
        }
    }

    public var cardTint: Color {
        primaryAccent.opacity(0.05)
    }

    public var pillBorder: Color {
        switch self {
        case .titaniumGlass: return Color(hex: 0xFFFFFF, opacity: 0.24)
        case .braunHardware: return Color(hex: 0xFF5C1A, opacity: 0.45)
        case .glacierAurora: return Color(hex: 0x7DD3FC, opacity: 0.36)
        case .kyotoMatcha: return Color(hex: 0x6EE7B7, opacity: 0.32)
        case .cyberCobalt: return Color(hex: 0xA5B4FC, opacity: 0.38)
        case .midnightRose: return Color(hex: 0xF9A8D4, opacity: 0.34)
        }
    }

    // MARK: - Specular Rim & Aurora Edge Stops

    public var specularBorderGradient: LinearGradient {
        switch self {
        case .titaniumGlass:
            return LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: .clear, location: 0.14),
                    .init(color: Color.white.opacity(0.20), location: 0.45),
                    .init(color: Color(hex: 0xCBD5E1, opacity: 0.14), location: 0.78),
                    .init(color: Color.white.opacity(0.11), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .braunHardware:
            return LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: .clear, location: 0.14),
                    .init(color: Color(hex: 0xF5EFE6, opacity: 0.18), location: 0.48),
                    .init(color: Color(hex: 0xFF5C1A, opacity: 0.14), location: 0.85),
                    .init(color: Color(hex: 0xF5EFE6, opacity: 0.12), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        default:
            return LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: .clear, location: 0.14),
                    .init(color: primaryAccent.opacity(0.25), location: 0.46),
                    .init(color: secondaryAccent.opacity(0.17), location: 0.78),
                    .init(color: tertiaryAccent.opacity(0.13), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    public var collapsedRimGradient: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0.0),
                .init(color: .clear, location: 0.50),
                .init(color: primaryAccent.opacity(0.14), location: 0.84),
                .init(color: tertiaryAccent.opacity(0.09), location: 1.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    public var auroraRimColors: [Color] {
        [
            tertiaryAccent.opacity(0.08),
            primaryAccent.opacity(0.32),
            deepAccent.opacity(0.06),
            secondaryAccent.opacity(0.26),
            tertiaryAccent.opacity(0.16),
            tertiaryAccent.opacity(0.08)
        ]
    }

    // MARK: - Typography Palette

    public var textPrimary: Color {
        switch self {
        case .titaniumGlass: return Color(hex: 0xF8FAFC)
        case .braunHardware: return Color(hex: 0xF5F2EB)
        case .glacierAurora: return Color(hex: 0xF0F9FF)
        case .kyotoMatcha: return Color(hex: 0xF4F2EA)
        case .cyberCobalt: return Color(hex: 0xF1F5FF)
        case .midnightRose: return Color(hex: 0xFAF5F7)
        }
    }

    public var textSecondary: Color {
        switch self {
        case .titaniumGlass: return Color(hex: 0x94A3B8)
        case .braunHardware: return Color(hex: 0xA8A29E)
        case .glacierAurora: return Color(hex: 0x93C5DF)
        case .kyotoMatcha: return Color(hex: 0x9FB0A5)
        case .cyberCobalt: return Color(hex: 0x9CA7CC)
        case .midnightRose: return Color(hex: 0xB3A4AB)
        }
    }

    public var textTertiary: Color {
        switch self {
        case .titaniumGlass: return Color(hex: 0x8897AA)
        case .braunHardware: return Color(hex: 0x9E968F)
        case .glacierAurora: return Color(hex: 0x7BA8C0)
        case .kyotoMatcha: return Color(hex: 0x899E92)
        case .cyberCobalt: return Color(hex: 0x8C97BD)
        case .midnightRose: return Color(hex: 0xA4919C)
        }
    }

    /// Snapshot wallpaper backdrop stops tailored to preview each theme authentically.
    public var snapshotWallpaperColors: [Color] {
        switch self {
        case .titaniumGlass: return [Color(hex: 0x0B0E14), Color(hex: 0x151B26), Color(hex: 0x0A0D12)]
        case .braunHardware: return [Color(hex: 0x141311), Color(hex: 0x1E1C19), Color(hex: 0x100F0D)]
        case .glacierAurora: return [Color(hex: 0x07131F), Color(hex: 0x0D2236), Color(hex: 0x06101B)]
        case .kyotoMatcha: return [Color(hex: 0x0B130F), Color(hex: 0x14221B), Color(hex: 0x09100C)]
        case .cyberCobalt: return [Color(hex: 0x0A0A1A), Color(hex: 0x151533), Color(hex: 0x080814)]
        case .midnightRose: return [Color(hex: 0x0E0811), Color(hex: 0x1A0E18), Color(hex: 0x0B060D)]
        }
    }
}

// MARK: - Commercial Control Tokens

/// Precision geometry tokens for System quick-control bar, status pill, and Shelf actions.
public enum IslandControlTokens {
    // System quick-control bar
    public static let quickControlBarHeight: CGFloat = 35
    public static let volumeTrackHeight: CGFloat = 4.5
    public static let volumeThumbDiameter: CGFloat = 12.5
    public static let volumeMutedTrack = Color(hex: 0xFFFFFF, opacity: 0.10)

    public static func volumeFillGradient(for theme: IslandTheme) -> LinearGradient {
        theme.horizontalAccentGradient
    }

    public static var volumeFillGradient: LinearGradient {
        IslandTheme.defaultTheme.horizontalAccentGradient
    }

    public static let actionCapsuleFill = Color(hex: 0xFFFFFF, opacity: 0.055)
    public static let actionCapsuleHoverFill = Color(hex: 0xFFFFFF, opacity: 0.105)

    // Expanded top-right wing live status pill
    public static let statusPillHeight: CGFloat = 24
    public static let statusPillHorizontalPadding: CGFloat = 9

    // Shelf file card inline action buttons
    public static let fileActionButtonSize: CGFloat = 24
    public static let fileActionCornerRadius: CGFloat = 7
    public static let fileActionDestructiveHoverFill = IslandColors.statusCritical.opacity(0.20)
    public static let fileActionDestructiveBorder = IslandColors.statusCritical.opacity(0.42)
}

// MARK: - Dynamic Hardware Notch Protocol & Context

public protocol NotchMetricsProviding: Sendable {
    var width: CGFloat { get }
    var height: CGFloat { get }
    var menuBarHeight: CGFloat { get }
    var hasNotch: Bool { get }
    var cameraSafeWidth: CGFloat { get }
}

extension HardwareNotchMetrics: NotchMetricsProviding {}

public struct NotchLayoutContext: NotchMetricsProviding, Equatable, Hashable, Sendable {
    public let width: CGFloat
    public let height: CGFloat
    public let menuBarHeight: CGFloat
    public let hasNotch: Bool
    public let cameraSafeWidth: CGFloat

    public init(
        width: CGFloat,
        height: CGFloat,
        menuBarHeight: CGFloat,
        hasNotch: Bool,
        cameraSafeWidth: CGFloat? = nil
    ) {
        self.width = max(0, width)
        self.height = max(0, height)
        self.menuBarHeight = max(0, menuBarHeight)
        self.hasNotch = hasNotch
        self.cameraSafeWidth = cameraSafeWidth ?? (hasNotch ? max(0, width) + 20 : 0)
    }

    public static let macBookAirM5 = NotchLayoutContext(
        width: 185.0,
        height: 33.5,
        menuBarHeight: 34.0,
        hasNotch: true,
        cameraSafeWidth: 205.0
    )

    public static let noNotch = NotchLayoutContext(
        width: 0,
        height: 0,
        menuBarHeight: 24.0,
        hasNotch: false,
        cameraSafeWidth: 0
    )
}

public enum IslandPresentationStyle: String, Sendable, Equatable, CaseIterable {
    case collapsedIdle
    case collapsedActive
    case peek
    case expanded
    case transientHUD
    case dragHover
}

// MARK: - Precision Layout & Dimension Matrix

public struct IslandDimensions: Equatable, Hashable, Sendable {
    public let width: CGFloat
    public let height: CGFloat
    public let bottomCornerRadius: CGFloat
    public let topEarRadius: CGFloat
    public let topPadding: CGFloat
    public let leadingPadding: CGFloat
    public let bottomPadding: CGFloat
    public let trailingPadding: CGFloat
    public let topSafeInset: CGFloat
    public let cameraSafeWidth: CGFloat

    public init(
        width: CGFloat,
        height: CGFloat,
        bottomCornerRadius: CGFloat,
        topEarRadius: CGFloat,
        topPadding: CGFloat,
        leadingPadding: CGFloat,
        bottomPadding: CGFloat,
        trailingPadding: CGFloat,
        topSafeInset: CGFloat = 0,
        cameraSafeWidth: CGFloat = 0
    ) {
        self.width = width
        self.height = height
        self.bottomCornerRadius = bottomCornerRadius
        self.topEarRadius = topEarRadius
        self.topPadding = topPadding
        self.leadingPadding = leadingPadding
        self.bottomPadding = bottomPadding
        self.trailingPadding = trailingPadding
        self.topSafeInset = topSafeInset
        self.cameraSafeWidth = cameraSafeWidth
    }

    public var innerWidth: CGFloat {
        max(0, width - topEarRadius * 2)
    }

    public var wingWidth: CGFloat {
        guard cameraSafeWidth > 0 else { return 0 }
        return max(0, (innerWidth - cameraSafeWidth) * 0.5)
    }

    public var usableWingWidth: CGFloat {
        guard wingWidth > 0 else { return 0 }
        let outerWallMargin = max(0, leadingPadding - topEarRadius)
        return max(0, wingWidth - outerWallMargin)
    }

    public var hasHardwareNotch: Bool {
        cameraSafeWidth > 0
    }

    public var size: CGSize {
        CGSize(width: width, height: height)
    }

    public var contentPadding: EdgeInsets {
        EdgeInsets(
            top: topPadding,
            leading: leadingPadding,
            bottom: bottomPadding,
            trailing: trailingPadding
        )
    }
}

public enum IslandLayout {
    public static let hardwareNotchBottomRadius: CGFloat = 10.5
    public static let hardwareNotchTopEarRadius: CGFloat = 10.0
    public static let splitHeaderWingPadding: CGFloat = 14.0
    public static let belowNotchContentGap: CGFloat = 5.0
    public static let expandedHeaderBottomGap: CGFloat = 8.5

    public static func dimensions(
        for style: IslandPresentationStyle,
        notch: any NotchMetricsProviding
    ) -> IslandDimensions {
        dimensions(
            for: style,
            notchWidth: notch.width,
            notchHeight: notch.height,
            cameraSafeWidth: notch.cameraSafeWidth,
            hasNotch: notch.hasNotch
        )
    }

    public static func dimensions(
        for style: IslandPresentationStyle,
        notchWidth: CGFloat,
        notchHeight: CGFloat,
        cameraSafeWidth: CGFloat? = nil,
        hasNotch: Bool
    ) -> IslandDimensions {
        guard hasNotch, notchWidth > 40, notchHeight > 16 else {
            return fallbackDimensions(for: style)
        }

        let safeCamera = max(notchWidth + 16, cameraSafeWidth ?? (notchWidth + 20))
        let hNotch = notchHeight

        switch style {
        case .collapsedIdle:
            let ear = hardwareNotchTopEarRadius
            let totalWidth = notchWidth + ear * 2
            return IslandDimensions(
                width: totalWidth,
                height: hNotch,
                bottomCornerRadius: hardwareNotchBottomRadius,
                topEarRadius: ear,
                topPadding: 0,
                leadingPadding: ear,
                bottomPadding: 0,
                trailingPadding: ear,
                topSafeInset: 0,
                cameraSafeWidth: notchWidth
            )

        case .collapsedActive:
            let ear = hardwareNotchTopEarRadius
            let wingSpan: CGFloat = 54.5
            let totalWidth = safeCamera + wingSpan * 2 + ear * 2
            return IslandDimensions(
                width: totalWidth,
                height: hNotch,
                bottomCornerRadius: hardwareNotchBottomRadius,
                topEarRadius: ear,
                topPadding: 4,
                leadingPadding: ear + 10,
                bottomPadding: 4,
                trailingPadding: ear + 10,
                topSafeInset: 0,
                cameraSafeWidth: safeCamera
            )

        case .peek:
            let ear: CGFloat = 14
            let totalWidth = max(416, safeCamera + 211)
            let belowNotchHeight: CGFloat = 70.5
            let totalHeight = hNotch + belowNotchHeight
            return IslandDimensions(
                width: totalWidth,
                height: totalHeight,
                bottomCornerRadius: 24,
                topEarRadius: ear,
                topPadding: hNotch + 4.5,
                leadingPadding: ear + 14,
                bottomPadding: 12,
                trailingPadding: ear + 14,
                topSafeInset: hNotch,
                cameraSafeWidth: safeCamera
            )

        case .expanded:
            let ear: CGFloat = 18
            let minWingWidth: CGFloat = 181.5
            let totalWidth = max(604, safeCamera + minWingWidth * 2 + ear * 2)
            let belowNotchBodyHeight: CGFloat = 232.5
            let totalHeight = hNotch + belowNotchBodyHeight
            return IslandDimensions(
                width: totalWidth,
                height: totalHeight,
                bottomCornerRadius: 32,
                topEarRadius: ear,
                topPadding: hNotch + expandedHeaderBottomGap,
                leadingPadding: ear + 16,
                bottomPadding: 18,
                trailingPadding: ear + 16,
                topSafeInset: hNotch,
                cameraSafeWidth: safeCamera
            )

        case .transientHUD:
            let ear = hardwareNotchTopEarRadius
            let wingSpan: CGFloat = 141.5
            let totalWidth = safeCamera + wingSpan * 2 + ear * 2
            return IslandDimensions(
                width: totalWidth,
                height: hNotch,
                bottomCornerRadius: hardwareNotchBottomRadius,
                topEarRadius: ear,
                topPadding: 3,
                leadingPadding: ear + 10,
                bottomPadding: 3,
                trailingPadding: ear + 10,
                topSafeInset: 0,
                cameraSafeWidth: safeCamera
            )

        case .dragHover:
            let ear: CGFloat = 15
            let totalWidth = max(476, safeCamera + 271)
            let belowNotchHeight: CGFloat = 96.5
            let totalHeight = hNotch + belowNotchHeight
            return IslandDimensions(
                width: totalWidth,
                height: totalHeight,
                bottomCornerRadius: 28,
                topEarRadius: ear,
                topPadding: hNotch + 6.5,
                leadingPadding: ear + 14,
                bottomPadding: 14,
                trailingPadding: ear + 14,
                topSafeInset: hNotch,
                cameraSafeWidth: safeCamera
            )
        }
    }

    private static func fallbackDimensions(for style: IslandPresentationStyle) -> IslandDimensions {
        switch style {
        case .collapsedIdle:
            return IslandDimensions(
                width: 156,
                height: 32,
                bottomCornerRadius: 14,
                topEarRadius: 10,
                topPadding: 4,
                leadingPadding: 18,
                bottomPadding: 4,
                trailingPadding: 18
            )
        case .collapsedActive: return collapsed
        case .peek: return peek
        case .expanded: return expanded
        case .transientHUD: return transientHUD
        case .dragHover: return dragHover
        }
    }

    public static let collapsed = IslandDimensions(
        width: 248,
        height: 36,
        bottomCornerRadius: 16,
        topEarRadius: 12,
        topPadding: 4,
        leadingPadding: 22,
        bottomPadding: 4,
        trailingPadding: 22
    )

    public static let peek = IslandDimensions(
        width: 376,
        height: 62,
        bottomCornerRadius: 24,
        topEarRadius: 14,
        topPadding: 10,
        leadingPadding: 28,
        bottomPadding: 12,
        trailingPadding: 28
    )

    public static let expanded = IslandDimensions(
        width: 520,
        height: 228,
        bottomCornerRadius: 32,
        topEarRadius: 18,
        topPadding: 14,
        leadingPadding: 36,
        bottomPadding: 18,
        trailingPadding: 36
    )

    public static let transientHUD = IslandDimensions(
        width: 332,
        height: 54,
        bottomCornerRadius: 22,
        topEarRadius: 14,
        topPadding: 8,
        leadingPadding: 26,
        bottomPadding: 10,
        trailingPadding: 26
    )

    public static let dragHover = IslandDimensions(
        width: 444,
        height: 102,
        bottomCornerRadius: 26,
        topEarRadius: 14,
        topPadding: 12,
        leadingPadding: 28,
        bottomPadding: 12,
        trailingPadding: 28
    )

    public static let panelCanvasSize = CGSize(width: 740, height: 396)
    public static let collapsedNotchCenterGap: CGFloat = 112
    public static let collapsedArtworkSize: CGFloat = 22
    public static let peekArtworkSize: CGFloat = 40
    public static let expandedArtworkSize: CGFloat = 98
    public static let headerBarHeight: CGFloat = 33.5
    public static let timerRingDiameter: CGFloat = 116
    public static let batteryRingDiameter: CGFloat = 72
    public static let iconButtonSize: CGFloat = 26
    public static let primaryControlSize: CGFloat = 34
}

// MARK: - Spacing, Radius, Stroke & Shadow Tokens

public enum IslandSpacing {
    public static let xxs: CGFloat = 4
    public static let xs: CGFloat = 6
    public static let sm: CGFloat = 8
    public static let md: CGFloat = 12
    public static let lg: CGFloat = 16
    public static let xl: CGFloat = 20
    public static let xxl: CGFloat = 24
}

public enum IslandRadius {
    public static let micro: CGFloat = 6
    public static let actionButton: CGFloat = 7
    public static let small: CGFloat = 10
    public static let controlBar: CGFloat = 12
    public static let artwork: CGFloat = 14
    public static let card: CGFloat = 16
    public static let dropZone: CGFloat = 18
    public static let pill: CGFloat = 999
}

public enum IslandStroke {
    public static let rimWidth: CGFloat = 0.75
    public static let hairlineWidth: CGFloat = 0.65
    public static let progressRingWidth: CGFloat = 6.0
    public static let miniRingWidth: CGFloat = 5.0
    public static var dropZoneStyle: StrokeStyle {
        StrokeStyle(lineWidth: 1.15, lineCap: .round, dash: [5, 4])
    }
}

public enum IslandShadow {
    public static let contactColor = Color.black.opacity(0.50)
    public static let contactRadius: CGFloat = 10
    public static let contactY: CGFloat = 4

    public static let ambientColor = Color.black.opacity(0.38)
    public static let ambientRadius: CGFloat = 28
    public static let ambientY: CGFloat = 12

    public static let haloOpacityRest: Double = 0.14
    public static let haloOpacityActive: Double = 0.22
    public static let haloRadius: CGFloat = 26
}

// MARK: - Typography Helpers

public enum IslandTypography {
    public static var displayTimer: Font {
        .system(size: 30, weight: .semibold, design: .rounded)
    }

    public static var heroTitle: Font {
        .system(size: 15.5, weight: .semibold, design: .default)
    }

    public static var sectionTitle: Font {
        .system(size: 13, weight: .semibold, design: .default)
    }

    public static var body: Font {
        .system(size: 12, weight: .medium, design: .default)
    }

    public static var caption: Font {
        .system(size: 11, weight: .medium, design: .default)
    }

    public static var micro: Font {
        .system(size: 10, weight: .medium, design: .default)
    }

    public static var monoValue: Font {
        .system(size: 12.5, weight: .semibold, design: .monospaced)
    }

    public static var monoMicro: Font {
        .system(size: 10, weight: .medium, design: .monospaced)
    }
}

// MARK: - Reusable Theme-Aware Design Surface Modifiers

public extension View {
    /// Applies tabular monospaced digits so timers, percentages, and scrubbers never jitter.
    func islandTabularNumbers() -> some View {
        self.monospacedDigit()
    }

    /// Clean, anti-clutter elevated glass surface for internal cards (adapts material, corner radius & sheen per theme).
    func islandCardSurface(
        theme: IslandTheme = .defaultTheme,
        cornerRadius: CGFloat = IslandRadius.card,
        isHighlighted: Bool = false
    ) -> some View {
        let effectiveRadius = cornerRadius * theme.cardRadiusScale
        let shape = SquircleCardShape(cornerRadius: effectiveRadius)
        return self
            .background(
                ZStack {
                    shape.fill(isHighlighted ? theme.cardHoverFill : theme.cardFill)
                    shape.fill(
                        LinearGradient(
                            colors: [
                                theme.topSpecularHighlight.opacity(isHighlighted ? 1.35 : 0.85),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
                }
            )
            .overlay(
                shape.strokeBorder(
                    isHighlighted ? theme.pillBorder.opacity(0.85) : theme.hairlineSubtle,
                    lineWidth: IslandStroke.hairlineWidth
                )
            )
            .clipShape(shape)
    }

    /// Quiet separators at rest, a full-width target on hover or selection.
    func islandListRowSurface(
        theme: IslandTheme,
        isHovered: Bool,
        isSelected: Bool = false
    ) -> some View {
        let shape = SquircleCardShape(cornerRadius: 10 * theme.cardRadiusScale)
        return self
            .background {
                shape.fill(isSelected ? theme.surfaceTint : (isHovered ? theme.cardHoverFill : .clear))
                if isSelected {
                    shape.strokeBorder(theme.pillBorder, lineWidth: IslandStroke.hairlineWidth)
                }
            }
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(theme.hairlineMedium)
                    .frame(height: 0.5)
                    .padding(.leading, 36)
                    .padding(.trailing, 10)
                    .opacity(isSelected || isHovered ? 0 : 1)
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
    }

    /// Tactile pill / capsule button surface for tabs, filters, and action chips.
    func islandPillSurface(
        theme: IslandTheme = .defaultTheme,
        isActive: Bool = false
    ) -> some View {
        let shape = CapsulePillShape()
        return self
            .background(
                shape.fill(isActive ? theme.surfaceTint : theme.cardFill)
            )
            .overlay(
                shape.strokeBorder(
                    isActive ? theme.pillBorder : Color.clear,
                    lineWidth: IslandStroke.hairlineWidth
                )
            )
            .clipShape(shape)
    }

    /// Unified sleek control dock surface for the System tab bottom strip.
    func islandControlBarSurface(
        theme: IslandTheme = .defaultTheme,
        isHighlighted: Bool = false,
        cornerRadius: CGFloat = IslandRadius.controlBar
    ) -> some View {
        let effectiveRadius = cornerRadius * theme.cardRadiusScale
        let shape = SquircleCardShape(cornerRadius: effectiveRadius)
        return self
            .background(
                ZStack {
                    shape.fill(isHighlighted ? theme.surfaceTint : theme.cardFill)
                    shape.fill(
                        LinearGradient(
                            colors: [
                                theme.topSpecularHighlight.opacity(0.75),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }
            )
            .overlay(
                shape.strokeBorder(
                    isHighlighted ? theme.pillBorder : theme.hairlineSubtle,
                    lineWidth: IslandStroke.hairlineWidth
                )
            )
            .clipShape(shape)
    }

    /// Refined toggle / action pill surface for Keep Awake and quick-screenshot controls.
    func islandQuickTogglePill(
        theme: IslandTheme = .defaultTheme,
        isActive: Bool
    ) -> some View {
        let shape = CapsulePillShape()
        return self
            .background(
                shape.fill(isActive ? theme.surfaceTint : theme.cardFill)
            )
            .overlay(
                shape.strokeBorder(
                    isActive ? theme.pillBorder : theme.hairlineSubtle,
                    lineWidth: IslandStroke.hairlineWidth
                )
            )
            .shadow(
                color: isActive ? theme.primaryAccent.opacity(0.22 * theme.haloOpacityScale) : .clear,
                radius: isActive ? 7 : 0,
                x: 0,
                y: 0
            )
            .clipShape(shape)
    }

    /// Compact live status pill surface for the Expanded right-wing header.
    /// Quiet borderless pill at rest; crisp theme-lit highlight when emphasized.
    func islandStatusPillSurface(
        theme: IslandTheme = .defaultTheme,
        isEmphasized: Bool = false
    ) -> some View {
        let shape = CapsulePillShape()
        return self
            .frame(height: IslandControlTokens.statusPillHeight)
            .background(
                shape.fill(isEmphasized ? theme.surfaceTint : theme.headerTrackFill)
            )
            .overlay(
                shape.strokeBorder(
                    isEmphasized ? theme.pillBorder : Color.clear,
                    lineWidth: IslandStroke.hairlineWidth
                )
            )
            .clipShape(shape)
    }

    /// Frameless-at-rest 24×24 tactile squircle surface for inline file/todo row actions.
    /// Eliminates tiny nested box clutter at rest and illuminates crisply on hover.
    func islandFileActionButtonSurface(
        theme: IslandTheme = .defaultTheme,
        isHovered: Bool = false,
        isDestructive: Bool = false
    ) -> some View {
        let effectiveRadius = IslandControlTokens.fileActionCornerRadius * theme.cardRadiusScale
        let shape = SquircleCardShape(cornerRadius: effectiveRadius)
        let fill: Color
        let border: Color
        if isHovered {
            fill = isDestructive ? IslandControlTokens.fileActionDestructiveHoverFill : theme.surfaceTint
            border = isDestructive ? IslandControlTokens.fileActionDestructiveBorder : theme.pillBorder
        } else {
            fill = Color.clear
            border = Color.clear
        }
        return self
            .frame(width: IslandControlTokens.fileActionButtonSize, height: IslandControlTokens.fileActionButtonSize)
            .background(shape.fill(fill))
            .overlay(shape.strokeBorder(border, lineWidth: IslandStroke.hairlineWidth))
            .clipShape(shape)
    }

    /// Dual-layer obsidian physical elevation shadow + restrained theme-tuned ambient glow.
    func islandElevationShadow(
        theme: IslandTheme = .defaultTheme,
        isExpanded: Bool = false,
        glowIntensity: Double = 1.0
    ) -> some View {
        let haloAlpha = (isExpanded ? IslandShadow.haloOpacityActive : IslandShadow.haloOpacityRest)
            * glowIntensity
            * theme.haloOpacityScale
        return self
            .shadow(
                color: theme.glowColor.opacity(haloAlpha),
                radius: isExpanded ? IslandShadow.haloRadius : 14,
                x: 0,
                y: isExpanded ? 10 : 4
            )
            .shadow(
                color: IslandShadow.contactColor.opacity(isExpanded ? 1.0 : 0.55 * glowIntensity),
                radius: isExpanded ? IslandShadow.contactRadius : 6,
                x: 0,
                y: isExpanded ? IslandShadow.contactY : 2
            )
            .shadow(
                color: IslandShadow.ambientColor.opacity(isExpanded ? 1.0 : 0.45 * glowIntensity),
                radius: isExpanded ? IslandShadow.ambientRadius : 12,
                x: 0,
                y: isExpanded ? IslandShadow.ambientY : 4
            )
    }
}
