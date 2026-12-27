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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tabNamespace
    @Namespace private var themePillNamespace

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
            .modifier(WorkspaceReveal(target: dimensions.size, drag: dragParallax))
        }
        .frame(width: dimensions.width, height: dimensions.height, alignment: .top)
    }

    // MARK: - Inline Live Theme Dock (Instant Visual Comparison Over Active Tab)

    private var liveThemeDockStrip: some View {
        ExpandedLiveThemeDock(
            theme: theme,
            namespace: themePillNamespace,
            onSelectTheme: { store.selectTheme($0, announceHUD: false) },
            onClose: { store.toggleThemePicker() }
        )
    }

    // MARK: - Top Split-Wing Controls

    private var leftTabWing: some View {
        ExpandedLeftTabWing(
            activeTab: store.activeTab,
            theme: theme,
            namespace: tabNamespace,
            onSelectTab: { store.selectTab($0) }
        )
    }

    private var rightUtilityWing: some View {
        ExpandedRightUtilityWing(
            theme: theme,
            isThemePickerOpen: store.isThemePickerOpen,
            isPinned: store.isPinned,
            statusPill: liveStatusPill,
            onToggleThemePicker: { store.toggleThemePicker() },
            onCycleNextTheme: { store.cycleNextTheme(announceHUD: true) },
            onTogglePinned: { store.togglePinned() }
        )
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
                        BatteryGauge(
                            fraction: battery.fraction,
                            accent: battery.isCharging ? IslandColors.statusSuccess
                                : (battery.percentage <= 20 ? IslandColors.statusCritical : theme.secondaryAccent),
                            charging: battery.isCharging
                        )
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
        .help(activeHUD != nil ? "点击关闭提示" : (keepAwake ? "点击关闭保持亮屏" : battery.statusDescription + " · 查看系统监控"))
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
        }
        .padding(dimensions.contentPadding)
        .frame(width: dimensions.width, height: dimensions.height)
        .modifier(WorkspaceReveal(target: dimensions.size, drag: dragParallax))
        .animation(IslandPhysics.tabSwitchSpring, value: store.isThemePickerOpen)
    }

    private var tabContent: some View {
        ZStack {
            Group {
                switch store.activeTab {
                case .media: MediaTabView(store: store)
                case .todo: TodoTabView(store: store)
                case .shelf: ShelfTabView(store: store)
                case .system: SystemTabView(store: store)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .id(store.activeTab)
            .transition(reduceMotion ? .opacity : .asymmetric(
                insertion: .offset(x: 40 * store.tabDirection).combined(with: .opacity),
                removal: .opacity
            ))
        }
        .modifier(SwipeFeedback(swipe: store.tabSwipe, tab: store.activeTab, theme: theme))
        .animation(IslandPhysics.tabSwitchSpring, value: store.activeTab)
    }

    private static func formattedClockNow() -> String {
        let components = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return String(format: "%02d:%02d", components.hour ?? 0, components.minute ?? 0)
    }
}

/// Isolated left tab rail so hovering tab buttons never re-evaluates workspace tab content.
private struct ExpandedLeftTabWing: View {
    let activeTab: IslandTab
    let theme: IslandTheme
    let namespace: Namespace.ID
    let onSelectTab: (IslandTab) -> Void
    @StateObject private var hoverState = LeftTabHoverState()

    var body: some View {
        HStack(spacing: 2) {
            ForEach(IslandTab.allCases) { tab in
                let isSelected = activeTab == tab
                let isHovered = hoverState.hoveredTab == tab
                Button {
                    onSelectTab(tab)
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
                                .matchedGeometryEffect(id: "activeTabPill", in: namespace)
                        } else if isHovered {
                            CapsulePillShape()
                                .fill(theme.cardHoverFill.opacity(0.60))
                        }
                    }
                    .contentShape(CapsulePillShape())
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    let next = hovering ? tab : (hoverState.hoveredTab == tab ? nil : hoverState.hoveredTab)
                    guard hoverState.hoveredTab != next else { return }
                    withAnimation(IslandPhysics.microSpring) {
                        hoverState.hoveredTab = next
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
}

@MainActor
private final class LeftTabHoverState: ObservableObject {
    @Published var hoveredTab: IslandTab? = nil
}

/// Isolated right utility wing so hovering the theme orb or pin button never invalidates tab content.
private struct ExpandedRightUtilityWing<StatusPill: View>: View {
    let theme: IslandTheme
    let isThemePickerOpen: Bool
    let isPinned: Bool
    let statusPill: StatusPill
    let onToggleThemePicker: () -> Void
    let onCycleNextTheme: () -> Void
    let onTogglePinned: () -> Void

    @StateObject private var hoverState = RightUtilityHoverState()

    var body: some View {
        HStack(spacing: 5.5) {
            statusPill
            themeSwatchButton
            pinButton
        }
    }

    private var themeSwatchButton: some View {
        let active = isThemePickerOpen || hoverState.isThemeOrbHovered
        return Button {
            if NSEvent.modifierFlags.contains(.option) {
                onCycleNextTheme()
            } else {
                onToggleThemePicker()
            }
        } label: {
            ZStack {
                Circle()
                    .fill(isThemePickerOpen ? theme.surfaceTint : (hoverState.isThemeOrbHovered ? theme.cardHoverFill : theme.headerTrackFill))
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isThemePickerOpen ? theme.pillBorder : (hoverState.isThemeOrbHovered ? theme.hairlineMedium : Color.clear),
                                lineWidth: 0.7
                            )
                    )

                ThemeSwatch(theme: theme, diameter: active ? 14 : 12)
                    .equatable()
            }
            .frame(width: 24, height: 24)
        }
        .buttonStyle(IslandPressButtonStyle())
        .onHover { hovering in
            guard hoverState.isThemeOrbHovered != hovering else { return }
            withAnimation(IslandPhysics.microSpring) {
                hoverState.isThemeOrbHovered = hovering
            }
        }
        .help("切换主题风格（当前：\(theme.localizedName) · ⌥点击快速轮换）")
    }

    private var pinButton: some View {
        Button(action: onTogglePinned) {
            Image(systemName: isPinned ? "pin.fill" : "pin")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(
                    isPinned
                        ? theme.primaryAccent
                        : (hoverState.isPinHovered ? theme.textPrimary : theme.textSecondary)
                )
                .frame(width: 24, height: 24)
                .background(
                    Circle()
                        .fill(isPinned ? theme.surfaceTint : (hoverState.isPinHovered ? theme.cardHoverFill : theme.headerTrackFill))
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    isPinned ? theme.pillBorder : Color.clear,
                                    lineWidth: 0.7
                                )
                        )
                )
        }
        .buttonStyle(IslandPressButtonStyle())
        .onHover { hovering in
            guard hoverState.isPinHovered != hovering else { return }
            withAnimation(IslandPhysics.microSpring) {
                hoverState.isPinHovered = hovering
            }
        }
        .help(isPinned ? "取消固定" : "固定展开")
    }
}

@MainActor
private final class RightUtilityHoverState: ObservableObject {
    @Published var isThemeOrbHovered: Bool = false
    @Published var isPinHovered: Bool = false
}

/// Isolated Live Theme Dock so hovering theme pills never re-renders the active tab below.
private struct ExpandedLiveThemeDock: View {
    let theme: IslandTheme
    let namespace: Namespace.ID
    let onSelectTheme: (IslandTheme) -> Void
    let onClose: () -> Void

    @StateObject private var hoverState = ThemeDockHoverState()

    var body: some View {
        let shape = CapsulePillShape()
        return HStack(spacing: 3) {
            ForEach(IslandTheme.allCases) { item in
                let isSelected = (item == theme)
                let isHovered = (hoverState.hoveredTheme == item)
                Button {
                    onSelectTheme(item)
                } label: {
                    HStack(spacing: 5) {
                        ThemeSwatch(theme: item, diameter: 12, isSelected: isSelected)
                            .equatable()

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
                                .matchedGeometryEffect(id: "activeThemePill", in: namespace)
                        } else if isHovered {
                            CapsulePillShape()
                                .fill(theme.cardHoverFill.opacity(0.65))
                        }
                    }
                    .contentShape(CapsulePillShape())
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    let next = hovering ? item : (hoverState.hoveredTheme == item ? nil : hoverState.hoveredTheme)
                    guard hoverState.hoveredTheme != next else { return }
                    withAnimation(IslandPhysics.microSpring) {
                        hoverState.hoveredTheme = next
                    }
                }
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .help("\(item.localizedName) — \(item.tagline)")
            }

            Button(action: onClose) {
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
                guard hoverState.isCloseDockHovered != hovering else { return }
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
}

@MainActor
private final class ThemeDockHoverState: ObservableObject {
    @Published var hoveredTheme: IslandTheme? = nil
    @Published var isCloseDockHovered: Bool = false
}

private struct ThemeSwatch: View, Equatable {
    let theme: IslandTheme
    let diameter: CGFloat
    var isSelected = false

    var body: some View {
        Circle()
            .fill(LinearGradient(colors: theme.swatchColors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                Circle().fill(RadialGradient(
                    colors: [.white.opacity(0.78), .white.opacity(0.08), .clear],
                    center: UnitPoint(x: 0.32, y: 0.22), startRadius: 0, endRadius: diameter * 0.53
                ))
                Circle().strokeBorder(.white.opacity(0.36), lineWidth: 0.5)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 7.5, weight: .heavy))
                        .foregroundStyle(theme.primaryButtonForeground)
                }
            }
            .frame(width: diameter, height: diameter)
            .shadow(color: theme.primaryAccent.opacity(isSelected ? 0.50 : 0.22), radius: 3)
            .accessibilityHidden(true)
    }
}

enum IslandShellSpace: Hashable { case bounds }

/// Read only the animated shell bounds for the visual transform. The controls
/// and artwork retain their intrinsic layout throughout the reveal.
private struct WorkspaceReveal: ViewModifier {
    let target: CGSize
    let drag: CGSize

    func body(content: Content) -> some View {
        let target = target
        let followsShell = drag == .zero
        content
            .visualEffect { effect, proxy in
                let bounds = followsShell ? (proxy.bounds(of: .named(IslandShellSpace.bounds))?.size ?? target) : target
                return effect
                    .scaleEffect(min(1, bounds.width / target.width))
                    .offset(y: min(0, (bounds.height - target.height) / 2))
            }
            .clipped()
    }
}
