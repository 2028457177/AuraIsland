import AppKit
import SwiftUI

/// AuraIsland Expanded Control Hub with zero nested-box clutter and an inline Live Theme Dock:
/// - **Split-Wing Hardware Notch Header (`0 ..< 33.5pt`)**:
///   - Left wing: clean borderless tab rail (active shows icon + Chinese title, inactive shows quiet SF Symbol)
///   - Center (`205pt`): pure `#000000` hardware camera void
///   - Right wing: quiet live status pill + Theme Swatch Orb (opens Live Theme Dock; ⌥-click cycles) + Pin
/// - **Below-Notch Open Workspace (`y >= 42pt`)**: sits directly inside the sculpted island shell
///   with no redundant outer deck border, separated by a whisper-soft optical top hairline.
public struct ExpandedIslandView: View {
    @ObservedObject public var store: IslandStateStore
    public let dimensions: IslandDimensions
    public let dragParallax: CGSize
    @Namespace private var tabNamespace
    @Namespace private var themePillNamespace
    @StateObject private var hoverState = ExpandedHeaderHoverState()

    public init(
        store: IslandStateStore,
        dimensions: IslandDimensions? = nil,
        dragParallax: CGSize = .zero
    ) {
        self.store = store
        self.dimensions = dimensions ?? store.currentDimensions
        self.dragParallax = dragParallax
    }

    private var theme: IslandTheme { store.currentTheme }

    public var body: some View {
        if store.notchMetrics.hasNotch {
            notchedExpandedBody
        } else {
            nonNotchedExpandedBody
        }
    }

    // MARK: - Split-Wing Hardware Notch Layout (`604 × 266 pt` on MBA M5)

    private var notchedExpandedBody: some View {
        let notchH = store.notchMetrics.height
        let safeCameraW = max(store.notchMetrics.cameraSafeWidth, dimensions.cameraSafeWidth)
        let ear = dimensions.topEarRadius
        let wingW = max(140, (dimensions.width - ear * 2 - safeCameraW) * 0.5)

        return VStack(spacing: 0) {
            // Top hardware-fused header row
            HStack(spacing: 0) {
                leftTabWing
                    .padding(.leading, 12)
                    .padding(.trailing, 4)
                    .frame(width: wingW, height: notchH, alignment: .leading)

                Color.clear
                    .frame(width: safeCameraW, height: notchH)

                rightUtilityWing
                    .padding(.leading, 4)
                    .padding(.trailing, 12)
                    .frame(width: wingW, height: notchH, alignment: .trailing)
            }
            .padding(.horizontal, ear)
            .frame(height: notchH)

            // Whisper-thin optical horizon line below the pitch-black hardware notch band
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: theme.hairlineSubtle.opacity(1.15), location: 0.22),
                    .init(color: theme.hairlineSubtle.opacity(1.15), location: 0.78),
                    .init(color: .clear, location: 1.0)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(height: 0.5)
            .padding(.top, 5)
            .padding(.horizontal, ear + 18)

            // Open, breathable workspace (NO nested deck box!)
            VStack(spacing: store.isThemePickerOpen ? 9 : 0) {
                if store.isThemePickerOpen {
                    liveThemeDockStrip
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                tabContent
                    .id(store.activeTab)
                    .transition(
                        .asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: 0.975, anchor: .center)),
                            removal: .opacity
                        )
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.top, 10)
            .padding(.horizontal, ear + 18)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .offset(x: dragParallax.width * 0.28, y: dragParallax.height * 0.24)
            .scaleEffect(
                x: 1.0 + abs(dragParallax.width) * 0.00045,
                y: 1.0 + dragParallax.height * 0.00055,
                anchor: .top
            )
            .animation(IslandPhysics.tabSwitchSpring, value: store.activeTab)
            .animation(IslandPhysics.tabSwitchSpring, value: store.isThemePickerOpen)
        }
        .frame(width: dimensions.width, height: dimensions.height, alignment: .top)
    }

    // MARK: - Inline Live Theme Dock (Instant Visual Comparison Over Active Tab)

    private var liveThemeDockStrip: some View {
        let shape = CapsulePillShape()
        return HStack(spacing: 3) {
            ForEach(IslandTheme.allCases) { item in
                let isSelected = (item == theme)
                let isHovered = (hoverState.hoveredTheme == item)
                Button {
                    store.selectTheme(item, announceHUD: false)
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: item.swatchColors,
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 9, height: 9)
                            .overlay(
                                Circle()
                                    .strokeBorder(Color.white.opacity(isSelected ? 0.72 : 0.25), lineWidth: 0.6)
                            )
                            .shadow(
                                color: isSelected ? item.primaryAccent.opacity(0.55) : .clear,
                                radius: 3,
                                x: 0,
                                y: 0
                            )

                        Text(item.shortName)
                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(
                                isSelected
                                    ? theme.textPrimary
                                    : (isHovered ? theme.textPrimary.opacity(0.90) : theme.textSecondary)
                            )
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 24)
                    .background {
                        if isSelected {
                            CapsulePillShape()
                                .fill(theme.surfaceTint)
                                .overlay(
                                    CapsulePillShape()
                                        .strokeBorder(theme.pillBorder, lineWidth: 0.7)
                                )
                                .matchedGeometryEffect(id: "activeThemePill", in: themePillNamespace)
                        } else if isHovered {
                            CapsulePillShape()
                                .fill(theme.cardHoverFill.opacity(0.65))
                        }
                    }
                    .contentShape(CapsulePillShape())
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    withAnimation(IslandPhysics.microSpring) {
                        hoverState.hoveredTheme = hovering ? item : (hoverState.hoveredTheme == item ? nil : hoverState.hoveredTheme)
                    }
                }
                .help("\(item.localizedName) — \(item.tagline)")
            }

            Button {
                store.toggleThemePicker()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(hoverState.isCloseDockHovered ? theme.textPrimary : theme.textTertiary)
                    .frame(width: 22, height: 22)
                    .background(
                        Circle()
                            .fill(hoverState.isCloseDockHovered ? theme.cardHoverFill : Color.clear)
                    )
                    .contentShape(Circle())
            }
            .buttonStyle(IslandPressButtonStyle())
            .onHover { hovering in
                withAnimation(IslandPhysics.microSpring) {
                    hoverState.isCloseDockHovered = hovering
                }
            }
            .help("收起主题栏")
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 3.5)
        .background(
            ZStack {
                shape.fill(theme.cardFill)
                shape.fill(
                    LinearGradient(
                        colors: [theme.topSpecularHighlight.opacity(0.85), Color.clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
        )
        .overlay(
            shape.strokeBorder(theme.hairlineSubtle, lineWidth: 0.65)
        )
    }

    // MARK: - Top Split-Wing Controls

    private var leftTabWing: some View {
        HStack(spacing: 2) {
            ForEach(IslandTab.allCases) { tab in
                let isSelected = store.activeTab == tab
                let isHovered = hoverState.hoveredTab == tab
                Button {
                    store.selectTab(tab)
                } label: {
                    HStack(spacing: 4.5) {
                        Image(systemName: tab.iconName)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(
                                isSelected
                                    ? theme.primaryAccent
                                    : (isHovered ? theme.textPrimary.opacity(0.90) : theme.textSecondary)
                            )
                        if isSelected {
                            Text(tab.localizedTitle)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(theme.textPrimary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .padding(.horizontal, isSelected ? 9 : 7)
                    .frame(height: 23)
                    .background {
                        if isSelected {
                            CapsulePillShape()
                                .fill(theme.surfaceTint)
                                .overlay(
                                    CapsulePillShape()
                                        .strokeBorder(theme.pillBorder.opacity(0.85), lineWidth: 0.65)
                                )
                                .matchedGeometryEffect(id: "activeTabPill", in: tabNamespace)
                        } else if isHovered {
                            CapsulePillShape()
                                .fill(theme.cardHoverFill.opacity(0.60))
                        }
                    }
                    .contentShape(CapsulePillShape())
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    withAnimation(IslandPhysics.microSpring) {
                        hoverState.hoveredTab = hovering ? tab : (hoverState.hoveredTab == tab ? nil : hoverState.hoveredTab)
                    }
                }
                .help(tab.localizedTitle)
            }
        }
        .padding(2)
        .background(
            CapsulePillShape()
                .fill(theme.headerTrackFill)
        )
    }

    private var rightUtilityWing: some View {
        HStack(spacing: 5.5) {
            liveStatusPill
            themeSwatchButton
            pinButton
        }
    }

    /// Dual-tone jewel orb in the top-right wing:
    /// - Click: opens/closes the inline Live Theme Dock right inside the island.
    /// - Option-click: cycles instantly to the next theme without opening the dock.
    private var themeSwatchButton: some View {
        let active = store.isThemePickerOpen || hoverState.isThemeOrbHovered
        return Button {
            if NSEvent.modifierFlags.contains(.option) {
                store.cycleNextTheme(announceHUD: true)
            } else {
                store.toggleThemePicker()
            }
        } label: {
            ZStack {
                Circle()
                    .fill(store.isThemePickerOpen ? theme.surfaceTint : (hoverState.isThemeOrbHovered ? theme.cardHoverFill : theme.headerTrackFill))
                    .overlay(
                        Circle()
                            .strokeBorder(
                                store.isThemePickerOpen ? theme.pillBorder : (hoverState.isThemeOrbHovered ? theme.hairlineMedium : Color.clear),
                                lineWidth: 0.7
                            )
                    )

                Circle()
                    .fill(
                        LinearGradient(
                            colors: theme.swatchColors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: active ? 10.5 : 9.5, height: active ? 10.5 : 9.5)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(active ? 0.65 : 0.40), lineWidth: 0.6)
                    )
                    .shadow(color: theme.primaryAccent.opacity(active ? 0.60 : 0.35), radius: active ? 4 : 2.5, x: 0, y: 0)
            }
            .frame(width: 24, height: 24)
        }
        .buttonStyle(IslandPressButtonStyle())
        .onHover { hovering in
            withAnimation(IslandPhysics.microSpring) {
                hoverState.isThemeOrbHovered = hovering
            }
        }
        .help("切换主题风格（当前：\(theme.localizedName) · ⌥点击快速轮换）")
    }

    private var pinButton: some View {
        Button {
            store.togglePinned()
        } label: {
            Image(systemName: store.isPinned ? "pin.fill" : "pin")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(
                    store.isPinned
                        ? theme.primaryAccent
                        : (hoverState.isPinHovered ? theme.textPrimary : theme.textSecondary)
                )
                .frame(width: 24, height: 24)
                .background(
                    Circle()
                        .fill(store.isPinned ? theme.surfaceTint : (hoverState.isPinHovered ? theme.cardHoverFill : theme.headerTrackFill))
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    store.isPinned ? theme.pillBorder : Color.clear,
                                    lineWidth: 0.7
                                )
                        )
                )
        }
        .buttonStyle(IslandPressButtonStyle())
        .onHover { hovering in
            withAnimation(IslandPhysics.microSpring) {
                hoverState.isPinHovered = hovering
            }
        }
        .help(store.isPinned ? "取消固定" : "固定展开")
    }

    @ViewBuilder
    private var liveStatusPill: some View {
        let activeHUD = store.transientHUD
        let keepAwake = store.systemControl.isKeepAwakeEnabled
        let battery = store.metrics.current.battery

        Button {
            if activeHUD != nil {
                store.dismissHUD()
            } else if keepAwake {
                store.systemControl.toggleKeepAwake()
            } else {
                store.selectTab(.system)
            }
        } label: {
            Group {
                if let hud = activeHUD {
                    let accent = hud.accentColor ?? theme.secondaryAccent
                    HStack(spacing: 4.5) {
                        Image(systemName: hud.symbolName)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(accent)
                        Text(hud.title)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
                } else if keepAwake {
                    HStack(spacing: 4) {
                        Image(systemName: "cup.and.saucer.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(theme.primaryAccent)
                        Text("常亮")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                } else if battery.hasBattery {
                    HStack(spacing: 4) {
                        Image(systemName: battery.isCharging ? "bolt.fill" : "battery.75")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(battery.isCharging ? IslandColors.statusSuccess : theme.secondaryAccent)
                        Text("\(battery.percentage)%")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(theme.textSecondary)
                            .islandTabularNumbers()
                            .fixedSize(horizontal: true, vertical: false)
                    }
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(theme.secondaryAccent)
                        Text(Self.formattedClockNow())
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(theme.textSecondary)
                            .islandTabularNumbers()
                    }
                }
            }
            .padding(.horizontal, IslandControlTokens.statusPillHorizontalPadding)
            .islandStatusPillSurface(theme: theme, isEmphasized: activeHUD != nil || keepAwake)
            .animation(IslandPhysics.hudPopSpring, value: activeHUD?.id)
        }
        .buttonStyle(IslandPressButtonStyle())
        .help(activeHUD != nil ? "点击关闭提示" : (keepAwake ? "点击关闭保持亮屏" : "查看系统监控与快捷控制"))
    }

    // MARK: - Classic Non-Notch Layout (`520 × 228 pt`)

    private var nonNotchedExpandedBody: some View {
        VStack(spacing: store.isThemePickerOpen ? 8 : IslandSpacing.md) {
            HStack(spacing: IslandSpacing.sm) {
                HStack(spacing: 3) {
                    ForEach(IslandTab.allCases) { tab in
                        let isSelected = store.activeTab == tab
                        Button {
                            store.selectTab(tab)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: tab.iconName)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(isSelected ? theme.primaryAccent : theme.textSecondary)
                                Text(tab.localizedTitle)
                                    .font(IslandTypography.caption)
                                    .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                            }
                            .padding(.horizontal, 10)
                            .frame(height: 25)
                            .background {
                                if isSelected {
                                    CapsulePillShape()
                                        .fill(theme.surfaceTint)
                                        .overlay(
                                            CapsulePillShape()
                                                .strokeBorder(theme.pillBorder, lineWidth: 0.65)
                                        )
                                        .matchedGeometryEffect(id: "activeTabPill", in: tabNamespace)
                                }
                            }
                            .contentShape(CapsulePillShape())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2.5)
                .background(
                    CapsulePillShape()
                        .fill(theme.headerTrackFill)
                )

                Spacer(minLength: 4)
                rightUtilityWing
            }
            .frame(height: 30)

            if store.isThemePickerOpen {
                liveThemeDockStrip
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            tabContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(dimensions.contentPadding)
        .frame(width: dimensions.width, height: dimensions.height)
        .animation(IslandPhysics.tabSwitchSpring, value: store.isThemePickerOpen)
    }

    @ViewBuilder
    private var tabContent: some View {
        ZStack {
            switch store.activeTab {
            case .media:
                MediaTabView(store: store)
                    .transition(.islandContentBlur)
            case .todo:
                TodoTabView(store: store)
                    .transition(.islandContentBlur)
            case .shelf:
                ShelfTabView(store: store)
                    .transition(.islandContentBlur)
            case .system:
                SystemTabView(store: store)
                    .transition(.islandContentBlur)
            }
        }
        .animation(IslandPhysics.tabSwitchSpring, value: store.activeTab)
    }

    private static func formattedClockNow() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: Date())
    }
}

@MainActor
private final class ExpandedHeaderHoverState: ObservableObject {
    @Published var hoveredTab: IslandTab? = nil
    @Published var hoveredTheme: IslandTheme? = nil
    @Published var isThemeOrbHovered: Bool = false
    @Published var isPinHovered: Bool = false
    @Published var isCloseDockHovered: Bool = false
}
