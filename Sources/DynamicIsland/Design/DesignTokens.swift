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

// MARK: - Core Midnight Rose Obsidian Palette

/// Foundational Hardware-Fused Pure Black & Velvet Midnight Rose Obsidian surfaces, typography, and semantic tokens.
public enum IslandColors {
    // Hardware bezel fusion
    /// Pure `#000000` black matching the physical MacBook display bezel and hardware camera notch 1:1.
    public static let hardwareBlack = Color(hex: 0x000000)
    /// Pure `#000000` fill for collapsed states so the software wings fuse invisibly into the hardware notch.
    public static let collapsedHardwareFill = Color(hex: 0x000000)

    // Velvet Midnight Rose obsidian surfaces
    public static let obsidianBase = Color(hex: 0x000000)
    public static let obsidianMid = Color(hex: 0x080508)
    public static let obsidianDeep = Color(hex: 0x10080F)
    public static let obsidianElevated = Color(hex: 0xFFF5F8, opacity: 0.052)
    public static let obsidianElevatedHover = Color(hex: 0xFFF0F5, opacity: 0.095)
    public static let obsidianPressed = Color(hex: 0xFFE8F0, opacity: 0.145)
    public static let obsidianControlTrack = Color(hex: 0xFFEAF2, opacity: 0.12)

    /// Hardware-fused vertical gradient: stays strictly `#000000` across the entire top hardware notch
    /// band (`0%...24%`) so there is zero seam against the physical camera bezel, then glides into
    /// a restrained velvet midnight-rose obsidian floor (`#080508 -> #10080F`).
    public static var obsidianBodyGradient: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: hardwareBlack, location: 0.0),
                .init(color: hardwareBlack, location: 0.24),
                .init(color: obsidianMid, location: 0.62),
                .init(color: obsidianDeep, location: 1.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    // Midnight Rose signature accents
    /// Crisp jewel-toned Rose Quartz (`#FF5E99`).
    public static let roseQuartz = Color(hex: 0xFF5E99)
    /// Soft Sakura Velvet (`#FF94BE`).
    public static let sakuraVelvet = Color(hex: 0xFF94BE)
    /// Delicate Champagne Blush specular highlight (`#FFD6E7`).
    public static let champagneBlush = Color(hex: 0xFFD6E7)
    /// Grounded Deep Berry ambient halo (`#B8326A`).
    public static let deepBerryGlow = Color(hex: 0xB8326A)

    // Hairline borders (warm pearl-rose tint)
    public static let hairlineSubtle = Color(hex: 0xFFEAF2, opacity: 0.085)
    public static let hairlineMedium = Color(hex: 0xFFE0EC, opacity: 0.14)
    public static let hairlineBright = Color(hex: 0xFFD6E7, opacity: 0.24)

    // Typography hierarchy (WCAG AA/AAA on #000000 -> #10080F)
    public static let textPrimary = Color(hex: 0xFAF6F8)
    public static let textSecondary = Color(hex: 0xB3A5AC)
    public static let textTertiary = Color(hex: 0x7A6C73)

    // Harmonized dark-mode semantic colors
    public static let statusSuccess = Color(hex: 0x4ADE80)
    public static let statusWarning = Color(hex: 0xFBBF24)
    public static let statusCritical = Color(hex: 0xFB7185)
    public static let statusInfo = Color(hex: 0xFF94BE)
}

// MARK: - Single Flagship Brand Theme: Midnight Rose

/// Flagship brand theme for AuraIsland 1.0: **Midnight Rose (暗夜玫瑰)**.
public enum IslandTheme: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case midnightRose = "midnight-rose"

    /// Convenience singleton accessor for the flagship Midnight Rose theme.
    public static let current: IslandTheme = .midnightRose

    public var id: String { rawValue }

    /// English editorial brand theme name.
    public var displayName: String { "Midnight Rose" }

    /// Concise Chinese brand theme name.
    public var localizedName: String { "暗夜玫瑰" }

    /// SF Symbol representing the Midnight Rose aesthetic signature.
    public var iconName: String { "moon.stars.fill" }

    /// Primary luminous Rose Quartz accent (`#FF5E99`).
    public var primaryAccent: Color { IslandColors.roseQuartz }

    /// Secondary harmonic Sakura Velvet accent (`#FF94BE`).
    public var secondaryAccent: Color { IslandColors.sakuraVelvet }

    /// Tertiary Champagne Blush highlight stop (`#FFD6E7`).
    public var tertiaryAccent: Color { IslandColors.champagneBlush }

    /// Deep Berry base stop for smooth volume bars and moody ambient halos (`#B8326A`).
    public var deepAccent: Color { IslandColors.deepBerryGlow }

    /// Ordered color palette for gradients, waveforms, sparklines, and ambient halos.
    public var accentColors: [Color] {
        [primaryAccent, secondaryAccent, tertiaryAccent]
    }

    /// Two-stop swatch for brand accents.
    public var swatchColors: [Color] {
        [primaryAccent, secondaryAccent]
    }

    /// Primary linear gradient for active progress rings, scrubbers, and spectrum bars.
    public var accentGradient: LinearGradient {
        LinearGradient(
            colors: [primaryAccent, secondaryAccent],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// Horizontal gradient tailored for audio bars, progress timelines, and sparklines.
    public var horizontalAccentGradient: LinearGradient {
        LinearGradient(
            colors: [deepAccent, primaryAccent, secondaryAccent],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    /// Grounded deep-berry ambient glow diffused beneath the island and active media.
    public var glowColor: Color { IslandColors.deepBerryGlow }

    /// Whisper-soft rose tint applied to active segmented pills and highlighted glass cards.
    public var surfaceTint: Color {
        IslandColors.roseQuartz.opacity(0.13)
    }

    /// Subtle elevated card background tint when inactive.
    public var cardTint: Color {
        IslandColors.roseQuartz.opacity(0.045)
    }

    /// Crisp pill border color for selected tabs and interactive chips.
    public var pillBorder: Color {
        IslandColors.sakuraVelvet.opacity(0.34)
    }

    /// 0.75pt hardware-fused specular rim gradient for `NotchIslandRimShape` in Peek / Expanded / HUD modes.
    /// Stays strictly transparent along the top (`0.0...0.14`) so no seam collides with the hardware bezel.
    public var specularBorderGradient: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: Color.clear, location: 0.0),
                .init(color: Color.clear, location: 0.14),
                .init(color: IslandColors.roseQuartz.opacity(0.24), location: 0.44),
                .init(color: IslandColors.sakuraVelvet.opacity(0.16), location: 0.76),
                .init(color: IslandColors.champagneBlush.opacity(0.13), location: 1.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// Ultra-restrained bottom-only sheen for active collapsed wings; invisible near the hardware notch junction.
    public var collapsedRimGradient: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: Color.clear, location: 0.0),
                .init(color: Color.clear, location: 0.48),
                .init(color: IslandColors.deepBerryGlow.opacity(0.14), location: 0.82),
                .init(color: IslandColors.champagneBlush.opacity(0.09), location: 1.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// Subtle rose-champagne shimmer stops for rotating angular edge highlights.
    public var auroraRimColors: [Color] {
        [
            IslandColors.champagneBlush.opacity(0.08),
            IslandColors.roseQuartz.opacity(0.30),
            IslandColors.deepBerryGlow.opacity(0.06),
            IslandColors.sakuraVelvet.opacity(0.26),
            IslandColors.champagneBlush.opacity(0.18),
            IslandColors.champagneBlush.opacity(0.08)
        ]
    }

    /// Primary high-contrast pearl text color inside the obsidian island.
    public var textPrimary: Color { IslandColors.textPrimary }

    /// Secondary muted text color inside the obsidian island.
    public var textSecondary: Color { IslandColors.textSecondary }

    /// Tertiary whisper text color for timestamps and hints.
    public var textTertiary: Color { IslandColors.textTertiary }
}

// MARK: - 1.0 Commercial Control Tokens (Quick Controls, Status Pill, File Actions)

/// Precision tokens for System quick-control bar (volume slider, Keep Awake, screenshot),
/// Expanded right-wing status pill, and Shelf file card inline action buttons.
public enum IslandControlTokens {
    // System quick-control bar
    public static let quickControlBarHeight: CGFloat = 34
    public static let volumeTrackHeight: CGFloat = 5
    public static let volumeThumbDiameter: CGFloat = 13
    public static let volumeMutedTrack = Color(hex: 0xFFEAF2, opacity: 0.10)

    public static var volumeFillGradient: LinearGradient {
        LinearGradient(
            colors: [
                IslandColors.deepBerryGlow,
                IslandColors.roseQuartz,
                IslandColors.sakuraVelvet
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    public static let keepAwakeActiveFill = IslandColors.roseQuartz.opacity(0.18)
    public static let keepAwakeActiveBorder = IslandColors.sakuraVelvet.opacity(0.42)
    public static let keepAwakeGlow = IslandColors.roseQuartz.opacity(0.28)
    public static let actionCapsuleFill = Color(hex: 0xFFF5F8, opacity: 0.062)
    public static let actionCapsuleHoverFill = Color(hex: 0xFFF0F5, opacity: 0.115)

    // Expanded top-right wing live status pill
    public static let statusPillHeight: CGFloat = 24
    public static let statusPillHorizontalPadding: CGFloat = 9
    public static let statusPillEmphasizedFill = IslandColors.roseQuartz.opacity(0.16)
    public static let statusPillEmphasizedBorder = IslandColors.sakuraVelvet.opacity(0.38)
    public static let statusPillIdleFill = Color(hex: 0xFFF5F8, opacity: 0.055)
    public static let statusPillIdleBorder = IslandColors.hairlineSubtle

    // Shelf file card inline action buttons
    public static let fileActionButtonSize: CGFloat = 24
    public static let fileActionCornerRadius: CGFloat = 7
    public static let fileActionIdleFill = Color(hex: 0xFFF5F8, opacity: 0.055)
    public static let fileActionHoverFill = IslandColors.roseQuartz.opacity(0.18)
    public static let fileActionHoverBorder = IslandColors.sakuraVelvet.opacity(0.36)
    public static let fileActionDestructiveHoverFill = IslandColors.statusCritical.opacity(0.20)
    public static let fileActionDestructiveBorder = IslandColors.statusCritical.opacity(0.40)
}

// MARK: - Dynamic Hardware Notch Protocol & Context

/// Protocol satisfied by `HardwareNotchMetrics` (defined in Backend/Motion) or `NotchLayoutContext`.
public protocol NotchMetricsProviding: Sendable {
    var width: CGFloat { get }
    var height: CGFloat { get }
    var menuBarHeight: CGFloat { get }
    var hasNotch: Bool { get }
    var cameraSafeWidth: CGFloat { get }
}

extension HardwareNotchMetrics: NotchMetricsProviding {}

/// Pure Design-layer hardware notch context for previews, defaults, and non-notch fallback calculations.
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

    /// Measured MacBook Air M5 (`Mac17,4`, 1710×1107 pt @2x) physical hardware notch specification.
    public static let macBookAirM5 = NotchLayoutContext(
        width: 185.0,
        height: 33.5,
        menuBarHeight: 34.0,
        hasNotch: true,
        cameraSafeWidth: 205.0
    )

    /// Standard non-notch / external monitor graceful fallback.
    public static let noNotch = NotchLayoutContext(
        width: 0,
        height: 0,
        menuBarHeight: 24.0,
        hasNotch: false,
        cameraSafeWidth: 0
    )
}

/// High-level visual layout state used by `IslandLayout.dimensions(for:notch:)`.
public enum IslandPresentationStyle: String, Sendable, Equatable, CaseIterable {
    /// Resting collapsed state when no media or timer is active (hugs the hardware notch invisibly).
    case collapsedIdle
    /// Resting collapsed state with active media or focus timer (extends symmetric left/right wings).
    case collapsedActive
    /// Hover quick-preview state (content positioned cleanly below the physical notch).
    case peek
    /// Full interactive control hub (split-wing top bar flanking the camera + below-notch content).
    case expanded
    /// Collapsed transient HUD notification (positioned cleanly below the physical notch).
    case transientHUD
    /// Magnetic drop target when dragging files near the top bezel.
    case dragHover
}

// MARK: - Precision Layout & Dimension Matrix

/// Exact geometry specification for a single AuraIsland presentation state, including hardware notch safe zones.
public struct IslandDimensions: Equatable, Hashable, Sendable {
    /// Total frame width of `NotchIslandShape` (includes both left and right concave ears).
    public let width: CGFloat
    /// Total frame height of `NotchIslandShape` from screen top edge (`y = 0`).
    public let height: CGFloat
    /// Continuous bottom corner radius.
    public let bottomCornerRadius: CGFloat
    /// Concave top ear radius where the island meets the screen top edge.
    public let topEarRadius: CGFloat
    /// Safe content padding inside the total frame (clears concave ears and, when applicable, the top hardware notch).
    public let topPadding: CGFloat
    public let leadingPadding: CGFloat
    public let bottomPadding: CGFloat
    public let trailingPadding: CGFloat
    /// Vertical height occupied by the physical hardware notch at the top (`33.5pt` on MBA M5, `0` on non-notch or collapsed wing content).
    public let topSafeInset: CGFloat
    /// Horizontal center dead-zone width reserved exclusively for the physical camera (`205pt` on MBA M5, `0` on non-notch).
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

    /// Inner obsidian body width excluding left and right top concave ears.
    public var innerWidth: CGFloat {
        max(0, width - topEarRadius * 2)
    }

    /// Exact width of each symmetric side wing flanking `cameraSafeWidth` inside `innerWidth`.
    public var wingWidth: CGFloat {
        guard cameraSafeWidth > 0 else { return 0 }
        return max(0, (innerWidth - cameraSafeWidth) * 0.5)
    }

    /// Usable content width inside each side wing after subtracting outer inner-wall padding.
    public var usableWingWidth: CGFloat {
        guard wingWidth > 0 else { return 0 }
        let outerWallMargin = max(0, leadingPadding - topEarRadius)
        return max(0, wingWidth - outerWallMargin)
    }

    /// Whether this layout is actively adapting around a physical camera notch.
    public var hasHardwareNotch: Bool {
        cameraSafeWidth > 0
    }

    /// Convenience `CGSize` for `.frame(width:height:)`.
    public var size: CGSize {
        CGSize(width: width, height: height)
    }

    /// Safe `EdgeInsets` for SwiftUI `.padding(...)`.
    public var contentPadding: EdgeInsets {
        EdgeInsets(
            top: topPadding,
            leading: leadingPadding,
            bottom: bottomPadding,
            trailing: trailingPadding
        )
    }
}

/// Authoritative size matrix and dynamic hardware-notch layout calculator for AuraIsland.
public enum IslandLayout {
    // MARK: - Hardware Notch Geometry Constants

    /// Bottom corner radius matching the physical MacBook Air/Pro hardware notch curvature.
    public static let hardwareNotchBottomRadius: CGFloat = 10.5
    /// Concave top ear radius in collapsed hardware-notch mode.
    public static let hardwareNotchTopEarRadius: CGFloat = 10.0
    /// Horizontal outer margin inside each split-wing header side in Expanded mode.
    public static let splitHeaderWingPadding: CGFloat = 14.0
    /// Vertical breathing gap between the hardware notch bottom and below-notch content.
    public static let belowNotchContentGap: CGFloat = 5.0
    /// Vertical breathing gap between the Expanded split-wing header and main tab body.
    public static let expandedHeaderBottomGap: CGFloat = 8.5

    // MARK: - Dynamic Hardware-Notch Layout Calculator

    /// Computes exact notch-aware dimensions for any `NotchMetricsProviding` (including `HardwareNotchMetrics`).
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

    /// Computes exact notch-aware dimensions from raw screen hardware notch measurements.
    /// Automatically falls back to refined non-notch pill geometry when `hasNotch == false`.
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
                bottomCornerRadius: 34,
                topEarRadius: ear,
                topPadding: hNotch + expandedHeaderBottomGap,
                leadingPadding: ear + 16,
                bottomPadding: 18,
                trailingPadding: ear + 16,
                topSafeInset: hNotch,
                cameraSafeWidth: safeCamera
            )

        case .transientHUD:
            // Pure horizontal notch-height expansion (33.5pt flush with physical MacBook Air M5 notch):
            // Expands symmetrically left & right of the 205pt camera void with ZERO downward drop over app windows!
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
        case .collapsedActive:
            return collapsed
        case .peek:
            return peek
        case .expanded:
            return expanded
        case .transientHUD:
            return transientHUD
        case .dragHover:
            return dragHover
        }
    }

    // MARK: - Non-Notch Baseline Presets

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
        bottomCornerRadius: 34,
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

    /// Recommended hosting NSPanel canvas size (leaves generous margin for 604×266 hardware-notch
    /// expanded mode + 360° directional liquid pull + floating HUD below + ambient glow and shadows).
    public static let panelCanvasSize = CGSize(width: 740, height: 396)

    /// Center safe gap reference in non-notch collapsed mode.
    public static let collapsedNotchCenterGap: CGFloat = 112

    /// Standard component sizes for crisp cross-view consistency.
    public static let collapsedArtworkSize: CGFloat = 22
    public static let peekArtworkSize: CGFloat = 40
    public static let expandedArtworkSize: CGFloat = 84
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
    /// Razor-thin obsidian rim highlight width.
    public static let rimWidth: CGFloat = 0.75
    /// Standard inner glass card hairline width.
    public static let hairlineWidth: CGFloat = 0.75
    /// Active emphasis ring / progress track thickness.
    public static let progressRingWidth: CGFloat = 6.0
    /// Compact metric ring (battery) thickness.
    public static let miniRingWidth: CGFloat = 5.0
    /// Dashed drop-zone stroke style.
    public static var dropZoneStyle: StrokeStyle {
        StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [5, 4])
    }
}

public enum IslandShadow {
    public static let contactColor = Color.black.opacity(0.48)
    public static let contactRadius: CGFloat = 10
    public static let contactY: CGFloat = 4

    public static let ambientColor = Color.black.opacity(0.36)
    public static let ambientRadius: CGFloat = 28
    public static let ambientY: CGFloat = 12

    public static let haloOpacityRest: Double = 0.14
    public static let haloOpacityActive: Double = 0.24
    public static let haloRadius: CGFloat = 26
}

// MARK: - Typography Helpers

public enum IslandTypography {
    public static var displayTimer: Font {
        .system(size: 30, weight: .semibold, design: .rounded)
    }

    public static var heroTitle: Font {
        .system(size: 15, weight: .semibold, design: .default)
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
        .system(size: 12, weight: .semibold, design: .monospaced)
    }

    public static var monoMicro: Font {
        .system(size: 10, weight: .medium, design: .monospaced)
    }
}

// MARK: - Reusable Design Surface Modifiers

public extension View {
    /// Applies tabular monospaced digits so timers, percentages, and scrubbers never jitter.
    func islandTabularNumbers() -> some View {
        self.monospacedDigit()
    }

    /// Elevated velvet-obsidian glass surface used for internal cards (system metrics, shelf files, controls).
    func islandCardSurface(
        theme: IslandTheme = .midnightRose,
        cornerRadius: CGFloat = IslandRadius.card,
        isHighlighted: Bool = false
    ) -> some View {
        let shape = SquircleCardShape(cornerRadius: cornerRadius)
        return self
            .background(
                ZStack {
                    shape.fill(isHighlighted ? theme.surfaceTint : IslandColors.obsidianElevated)
                    shape.fill(
                        LinearGradient(
                            colors: [
                                IslandColors.champagneBlush.opacity(isHighlighted ? 0.065 : 0.032),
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
                    isHighlighted ? theme.pillBorder : IslandColors.hairlineSubtle,
                    lineWidth: IslandStroke.hairlineWidth
                )
            )
            .clipShape(shape)
    }

    /// Tactile pill / capsule button surface for tabs, timer presets, and action chips.
    func islandPillSurface(
        theme: IslandTheme = .midnightRose,
        isActive: Bool = false
    ) -> some View {
        let shape = CapsulePillShape()
        return self
            .background(
                shape.fill(isActive ? theme.surfaceTint : IslandColors.obsidianElevated)
            )
            .overlay(
                shape.strokeBorder(
                    isActive ? theme.pillBorder : IslandColors.hairlineSubtle,
                    lineWidth: IslandStroke.hairlineWidth
                )
            )
            .clipShape(shape)
    }

    /// Unified velvet-obsidian bar surface for the System tab quick-control strip (volume, Keep Awake, screenshot).
    func islandControlBarSurface(
        isHighlighted: Bool = false,
        cornerRadius: CGFloat = IslandRadius.controlBar
    ) -> some View {
        let shape = SquircleCardShape(cornerRadius: cornerRadius)
        return self
            .background(
                ZStack {
                    shape.fill(isHighlighted ? IslandTheme.midnightRose.surfaceTint : IslandControlTokens.actionCapsuleFill)
                    shape.fill(
                        LinearGradient(
                            colors: [
                                IslandColors.champagneBlush.opacity(0.035),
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
                    isHighlighted ? IslandTheme.midnightRose.pillBorder : IslandColors.hairlineSubtle,
                    lineWidth: IslandStroke.hairlineWidth
                )
            )
            .clipShape(shape)
    }

    /// Refined toggle / action pill surface for Keep Awake and quick-screenshot controls.
    func islandQuickTogglePill(isActive: Bool) -> some View {
        let shape = CapsulePillShape()
        return self
            .background(
                shape.fill(isActive ? IslandControlTokens.keepAwakeActiveFill : IslandControlTokens.actionCapsuleFill)
            )
            .overlay(
                shape.strokeBorder(
                    isActive ? IslandControlTokens.keepAwakeActiveBorder : IslandColors.hairlineSubtle,
                    lineWidth: IslandStroke.hairlineWidth
                )
            )
            .shadow(
                color: isActive ? IslandControlTokens.keepAwakeGlow : .clear,
                radius: isActive ? 8 : 0,
                x: 0,
                y: 0
            )
            .clipShape(shape)
    }

    /// Compact live status pill surface for the Expanded right-wing header (Keep Awake badge / battery / clock).
    func islandStatusPillSurface(isEmphasized: Bool = false) -> some View {
        let shape = CapsulePillShape()
        return self
            .frame(height: IslandControlTokens.statusPillHeight)
            .background(
                shape.fill(isEmphasized ? IslandControlTokens.statusPillEmphasizedFill : IslandControlTokens.statusPillIdleFill)
            )
            .overlay(
                shape.strokeBorder(
                    isEmphasized ? IslandControlTokens.statusPillEmphasizedBorder : IslandControlTokens.statusPillIdleBorder,
                    lineWidth: IslandStroke.hairlineWidth
                )
            )
            .clipShape(shape)
    }

    /// Compact 24×24 tactile squircle surface for inline Shelf file card actions (copy, reveal, remove).
    func islandFileActionButtonSurface(
        isHovered: Bool = false,
        isDestructive: Bool = false
    ) -> some View {
        let shape = SquircleCardShape(cornerRadius: IslandControlTokens.fileActionCornerRadius)
        let fill: Color
        let border: Color
        if isHovered {
            fill = isDestructive ? IslandControlTokens.fileActionDestructiveHoverFill : IslandControlTokens.fileActionHoverFill
            border = isDestructive ? IslandControlTokens.fileActionDestructiveBorder : IslandControlTokens.fileActionHoverBorder
        } else {
            fill = IslandControlTokens.fileActionIdleFill
            border = IslandColors.hairlineSubtle
        }
        return self
            .frame(width: IslandControlTokens.fileActionButtonSize, height: IslandControlTokens.fileActionButtonSize)
            .background(shape.fill(fill))
            .overlay(shape.strokeBorder(border, lineWidth: IslandStroke.hairlineWidth))
            .clipShape(shape)
    }

    /// Applies the dual-layer obsidian physical elevation shadow + restrained Midnight Rose deep-berry ambient glow.
    /// In collapsed hardware-notch resting state, pass `glowIntensity: 0` to stay 100% flush with the hardware bezel.
    func islandElevationShadow(
        theme: IslandTheme = .midnightRose,
        isExpanded: Bool = false,
        glowIntensity: Double = 1.0
    ) -> some View {
        let haloAlpha = (isExpanded ? IslandShadow.haloOpacityActive : IslandShadow.haloOpacityRest) * glowIntensity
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
