import SwiftUI

/// AuraIsland 1.0 Expanded Control Hub in flagship Midnight Rose:
/// - **Split-Wing Hardware Notch Header (`0 ..< 33.5pt`)**:
///   - Left wing: 4 adaptive tabs (active shows icon + Chinese title, inactive shows crisp SF Symbol)
///   - Center (`205pt`): pure `#000000` hardware camera void
///   - Right wing: live micro-status pill (`常亮中` / live battery `%` / clock) + Pin + Collapse
/// - **Below-Notch Workspace (`y >= 42pt`)**: Media / Focus Timer / File Shelf / System Controls.
public struct ExpandedIslandView: View {
    @ObservedObject public var store: IslandStateStore
    public let dimensions: IslandDimensions
    public let dragParallax: CGSize
    @Namespace private var tabNamespace

    public init(
        store: IslandStateStore,
        dimensions: IslandDimensions? = nil,
        dragParallax: CGSize = .zero
    ) {
        self.store = store
        self.dimensions = dimensions ?? store.currentDimensions
        self.dragParallax = dragParallax
    }

    private var theme: IslandTheme { .midnightRose }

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

            // Seamless modular workspace deck floating below the pitch-black #000000 hardware notch header.
            // Receives independent secondary drag inertia while the top notch bar stays bolted to the bezel.
            let deckShape = SquircleCardShape(cornerRadius: 22)
            tabContent
                .id(store.activeTab)
                .transition(
                    .asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.97, anchor: .center)),
                        removal: .opacity
                    )
                )
                .padding(.top, 11)
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    ZStack {
                        deckShape.fill(
                            LinearGradient(
                                colors: [
                                    Color(hex: 0x110A10, opacity: 0.72),
                                    Color(hex: 0x0B060B, opacity: 0.56)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        deckShape.strokeBorder(
                            LinearGradient(
                                colors: [
                                    IslandColors.champagneBlush.opacity(0.11),
                                    IslandColors.roseQuartz.opacity(0.06),
                                    Color.white.opacity(0.03)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.65
                        )
                    }
                )
                .padding(.top, 5)
                .padding(.leading, ear + 11)
                .padding(.trailing, ear + 11)
                .padding(.bottom, 11)
                .offset(x: dragParallax.width * 0.28, y: dragParallax.height * 0.24)
                .scaleEffect(
                    x: 1.0 + abs(dragParallax.width) * 0.00045,
                    y: 1.0 + dragParallax.height * 0.00055,
                    anchor: .top
                )
                .animation(IslandPhysics.tabSwitchSpring, value: store.activeTab)
        }
        .frame(width: dimensions.width, height: dimensions.height, alignment: .top)
    }

    private var leftTabWing: some View {
        HStack(spacing: 2.5) {
            ForEach(IslandTab.allCases) { tab in
                let isSelected = store.activeTab == tab
                Button {
                    store.selectTab(tab)
                } label: {
                    HStack(spacing: 4.5) {
                        Image(systemName: tab.iconName)
                            .font(.system(size: 10.5, weight: .semibold))
                        if isSelected {
                            Text(tab.localizedTitle)
                                .font(.system(size: 10.5, weight: .semibold))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                    .padding(.horizontal, isSelected ? 9 : 7.5)
                    .frame(height: 23)
                    .background {
                        if isSelected {
                            CapsulePillShape()
                                .fill(theme.surfaceTint)
                                .overlay(
                                    CapsulePillShape()
                                        .strokeBorder(theme.pillBorder, lineWidth: 0.75)
                                )
                                .matchedGeometryEffect(id: "activeTabPill", in: tabNamespace)
                        }
                    }
                    .contentShape(CapsulePillShape())
                }
                .buttonStyle(.plain)
                .help(tab.localizedTitle)
            }
        }
        .padding(2.5)
        .background(
            CapsulePillShape()
                .fill(IslandColors.obsidianElevated)
                .overlay(
                    CapsulePillShape()
                        .strokeBorder(IslandColors.hairlineSubtle, lineWidth: 0.75)
                )
        )
    }

    private var rightUtilityWing: some View {
        HStack(spacing: 6) {
            liveStatusPill

            Button {
                store.togglePinned()
            } label: {
                Image(systemName: store.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(store.isPinned ? theme.primaryAccent : theme.textSecondary)
                    .frame(width: 24, height: 24)
                    .background(
                        Circle()
                            .fill(store.isPinned ? theme.surfaceTint : IslandColors.obsidianElevated)
                            .overlay(
                                Circle()
                                    .strokeBorder(
                                        store.isPinned ? theme.pillBorder : IslandColors.hairlineSubtle,
                                        lineWidth: 0.75
                                    )
                            )
                    )
            }
            .buttonStyle(IslandPressButtonStyle())
            .help(store.isPinned ? "取消固定" : "固定展开")
        }
    }

    /// Live right-wing micro-status capsule:
    /// - Shows rose-glowing `常亮中` when Keep Awake is active (tap toggles off)
    /// Top-right live status pill:
    /// - When a transient notification fires while expanded (e.g. "已复制 2 个文件" / "正在快充"),
    ///   morphs inline inside the top-right wing — ZERO downward overflow below the island!
    /// - Otherwise shows Keep Awake badge, real-time battery `%`, or crisp tabular clock.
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
                    HStack(spacing: 4.5) {
                        Image(systemName: "cup.and.saucer.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(theme.secondaryAccent)
                        Text("常亮中")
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
            .islandStatusPillSurface(isEmphasized: activeHUD != nil || keepAwake)
            .animation(IslandPhysics.hudPopSpring, value: activeHUD?.id)
        }
        .buttonStyle(IslandPressButtonStyle())
        .help(activeHUD != nil ? "点击关闭提示" : (keepAwake ? "点击关闭保持亮屏" : "查看系统监控与快捷控制"))
    }

    // MARK: - Classic Non-Notch Layout (`520 × 228 pt`)

    private var nonNotchedExpandedBody: some View {
        VStack(spacing: IslandSpacing.md) {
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
                                Text(tab.localizedTitle)
                                    .font(IslandTypography.caption)
                            }
                            .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                            .padding(.horizontal, 10)
                            .frame(height: 26)
                            .background {
                                if isSelected {
                                    CapsulePillShape()
                                        .fill(theme.surfaceTint)
                                        .overlay(
                                            CapsulePillShape()
                                                .strokeBorder(theme.pillBorder, lineWidth: 0.75)
                                        )
                                        .matchedGeometryEffect(id: "activeTabPill", in: tabNamespace)
                                }
                            }
                            .contentShape(CapsulePillShape())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(
                    CapsulePillShape()
                        .fill(IslandColors.obsidianElevated)
                        .overlay(
                            CapsulePillShape()
                                .strokeBorder(IslandColors.hairlineSubtle, lineWidth: 0.75)
                        )
                )

                Spacer(minLength: 4)
                rightUtilityWing
            }
            .frame(height: 32)

            tabContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(dimensions.contentPadding)
        .frame(width: dimensions.width, height: dimensions.height)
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
