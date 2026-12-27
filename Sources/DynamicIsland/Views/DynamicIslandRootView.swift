import SwiftUI
import UniformTypeIdentifiers

/// Top-level AuraIsland 1.0 container engineered for 120fps liquid morphing:
/// - **Single persistent geometry shell**: `NotchIslandShape`, `NotchIslandRimShape`,
///   internal Midnight Rose velvet atmosphere, shimmer, and aurora rim are NEVER destroyed across states.
/// - **Locked intrinsic child layouts**: Expanded, Peek, Collapsed, HUD, and Drag views always
///   lay out at their target intrinsic sizes in a top-aligned overlay clipped by `NotchIslandShape`.
/// - **Single-source hover**: When hosted inside `IslandWindowController` (`usePanelCanvasFrame == true`),
///   SwiftUI `.onHover` is disabled so `WindowController`'s hysteresis engine is sole authority.
public struct DynamicIslandRootView: View {
    @ObservedObject public var store: IslandStateStore
    public let usePanelCanvasFrame: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var interaction = RootInteractionState()

    public init(
        store: IslandStateStore,
        usePanelCanvasFrame: Bool = true
    ) {
        self.store = store
        self.usePanelCanvasFrame = usePanelCanvasFrame
    }

    private var theme: IslandTheme { store.currentTheme }
    private var dimensions: IslandDimensions { store.currentDimensions }
    private var isExpanded: Bool { store.mode == .expanded }
    private var showsDragBanner: Bool { store.isDraggingFile && !isExpanded }
    private var showsNotchHUD: Bool { store.transientHUD != nil && store.mode == .collapsed && !showsDragBanner }
    private var showsPeek: Bool { store.mode == .peek && !showsDragBanner }
    private var showsCollapsed: Bool { store.mode == .collapsed && !showsDragBanner && !showsNotchHUD }
    private var isSilentNotchIdle: Bool { showsCollapsed && store.notchMetrics.hasNotch && !store.hasCollapsedActivity }
    private var showActiveCollapsed: Bool { showsCollapsed && !isSilentNotchIdle }
    private var isHorizontalNotchHUD: Bool { showsNotchHUD && store.notchMetrics.hasNotch }
    private var isFlushNotchBar: Bool { showsCollapsed || isHorizontalNotchHUD }

    public var body: some View {
        let islandStack = islandBody
            .transaction { transaction in
                if reduceMotion {
                    transaction.animation = nil
                    transaction.disablesAnimations = true
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

        // The hosting panel provides the available size and shrinks after collapse.
        islandStack
    }

    private var islandBody: some View {
        let dim = dimensions

        // True 360° directional liquid-mercury deformation:
        // - Top bezel (y = 0) stays 100% welded to the screen top edge (offset.y == 0 always).
        // - Dragging down stretches the bottom belly; dragging up compresses with outward side bulge.
        // - Dragging left/right asymmetrically extends the pulled wall outward (keeping the opposite wall pinned)
        //   AND applies smooth liquid S-curve bottom skew (`liquidSkewX`) toward the exact cursor vector!
        let drag = reduceMotion ? CGSize.zero : interaction.dragTranslation
        let pullX = IslandPhysics.rubberBandOffset(drag.width, limit: 30, resistance: 0.50)
        let pullDown = IslandPhysics.rubberBandOffset(max(0, drag.height), limit: 26, resistance: 0.48)
        let pullUp = IslandPhysics.rubberBandOffset(min(0, drag.height), limit: 12, resistance: 0.38)
        let pullY = pullDown + pullUp

        let minSafeHeight: CGFloat = store.notchMetrics.hasNotch ? store.notchMetrics.height : 32
        let minSafeWidth: CGFloat = store.notchMetrics.hasNotch
            ? (store.notchMetrics.width + dim.topEarRadius * 2)
            : (dim.width * 0.92)

        let horizontalExtend = abs(pullX) * 0.80
        let effectiveHeight = max(minSafeHeight, dim.height + pullY)
        let effectiveWidth = max(
            minSafeWidth,
            dim.width + horizontalExtend - pullDown * 0.16 + abs(pullUp) * 0.28
        )
        // Half of `horizontalExtend` pins the opposite wall while the dragged side stretches out seamlessly.
        let shellOffsetX = pullX * 0.40
        let liquidSkewX = pullX * 0.48
        let dynamicBottomRadius = dim.bottomCornerRadius + min(6.0, abs(pullX) * 0.12 + pullDown * 0.14)

        let shape = NotchIslandShape(
            bottomCornerRadius: dynamicBottomRadius,
            topEarRadius: dim.topEarRadius,
            liquidSkewX: liquidSkewX
        )
        let rimShape = NotchIslandRimShape(
            bottomCornerRadius: dynamicBottomRadius,
            topEarRadius: dim.topEarRadius,
            inset: 0.5,
            liquidSkewX: liquidSkewX
        )

        let isFlush = isFlushNotchBar
        // A resting pointer should not leave two full-width render loops running.
        let highlight = !reduceMotion && !store.isSnapshotMode && !isFlush
            ? HighlightTrigger(mode: store.mode, tab: store.activeTab,
                               hovered: store.isHovering, dragging: store.isDraggingFile) : nil
        let animateSurface = highlight != nil && interaction.highlightStart != nil
        let shouldMountSurface = !isFlush || (!store.isSnapshotMode && interaction.keepSurfaceMounted)
        let surfaceVisibility: Double = isFlush ? 0.0 : 1.0

        let hasCollapsedRim = showActiveCollapsed || isHorizontalNotchHUD
        let shouldMountCollapsedRim = hasCollapsedRim
            || (!store.isSnapshotMode && (interaction.keepCollapsedMounted || (interaction.keepHUDMounted && store.notchMetrics.hasNotch)))
        let collapsedRimOpacity: Double = hasCollapsedRim ? 0.72 : 0.0

        let baseActiveRimOpacity: Double = store.isHovering || isExpanded ? 0.96 : 0.76
        let activeRimOpacity: Double = baseActiveRimOpacity * surfaceVisibility
        let baseAuroraOpacity: Double = (store.isDraggingFile ? 0.75 : (isExpanded ? 0.44 : (store.isHovering ? 0.48 : 0.30))) * theme.auroraOpacityScale
        let baseShimmerOpacity: Double = (isExpanded ? 0.036 : 0.048) * theme.shimmerOpacityScale
        let baseHaloOpacity: Double = (isExpanded ? 0.20 : (store.isDraggingFile ? 0.26 : 0.12)) * theme.haloOpacityScale
        let haloOpacity: Double = baseHaloOpacity * surfaceVisibility

        // Exact pure #000000 hardware top band height so ZERO shimmer, gradient, or rose bloom ever leaks
        // into the physical MacBook Air M5 notch zone above the workspace deck.
        let hardwareTopBandHeight: CGFloat = dim.hasHardwareNotch ? (store.notchMetrics.height + 5.0) : 0
        let topBandRatio = effectiveHeight > 1 ? min(0.45, hardwareTopBandHeight / effectiveHeight) : 0
        let belowNotchMask = LinearGradient(
            stops: [
                .init(color: .clear, location: 0.0),
                .init(color: .clear, location: topBandRatio),
                .init(color: .white, location: min(1.0, topBandRatio + 0.06)),
                .init(color: .white, location: 1.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )

        let modeAnim = IslandPhysics.modeAnimation(for: store.mode)

        return ZStack(alignment: .top) {
            // 1. Permanent pure-black #000000 hardware base shell (100% seamless with physical MacBook notch)
            shape
                .fill(IslandColors.hardwareBlack)

            // 2-4. Active theme depth, atmosphere, caustic bounce, and specular shimmer:
            // Combined under ONE belowNotchMask, smoothly faded during the 0.38s collapse settle window,
            // and completely unmounted once settled flush with the notch (zero idle GPU buffers).
            if shouldMountSurface {
                ZStack(alignment: .top) {
                    shape
                        .fill(theme.bodyGradient)

                    internalAtmosphereOverlay(dimensions: dim, pullX: pullX, pullY: pullY)

                    // Razor-tight bottom-edge optical caustic bounce (subtle blown-glass depth without fogging the floor)
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .clear, location: 0.89),
                            .init(color: theme.bottomCausticColor.opacity(0.45), location: 0.965),
                            .init(color: theme.bottomCausticColor.opacity(0.80), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .opacity(isExpanded ? 0.80 : 0.40)
                    .allowsHitTesting(false)

                    if baseShimmerOpacity > 0.001 {
                        Color.clear
                            .islandSpecularShimmer(
                                isActive: animateSurface,
                                tint: theme.tertiaryAccent,
                                opacity: baseShimmerOpacity,
                                duration: IslandHighlight.duration,
                                staticProgress: store.isSnapshotMode ? (showsCollapsed ? nil : 0.36) : nil
                            )
                    }
                }
                .mask(belowNotchMask)
                .opacity(surfaceVisibility)
                .allowsHitTesting(false)
                .transition(.opacity)
            }

            // 5. Dedicated mathematical #000000 hardware-bezel top cap guaranteeing the physical notch vanishes
            if hardwareTopBandHeight > 0 && shouldMountSurface {
                Rectangle()
                    .fill(Color.black)
                    .frame(height: hardwareTopBandHeight)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: effectiveWidth, height: effectiveHeight, alignment: .top)
        // 6. Locked-intrinsic-size child content layers mounted in an overlay.
        // Counter-offset keeps the top hardware split-wing header 100% locked to the physical camera notch,
        // while `dragParallax` gives the lower workspace independent cushioned liquid inertia!
        .overlay(alignment: .top) {
            lockedStateContentLayers(dragParallax: CGSize(width: pullX, height: pullY))
                .offset(x: -shellOffsetX, y: 0)
        }
        .overlay(alignment: .bottom) {
            let movement = interaction.dragTranslation
            if isExpanded && movement.height < -8 && -movement.height > abs(movement.width) * 1.15 {
                let ready = movement.height < -Self.collapseDistance
                Capsule()
                    .fill(ready ? theme.primaryAccent : theme.textSecondary)
                    .frame(width: ready && !reduceMotion ? 44 : 28, height: 3)
                    .shadow(color: theme.primaryAccent.opacity(ready ? 0.65 : 0), radius: 3)
                    .padding(.bottom, 5)
                    .animation(IslandPhysics.microSpring, value: ready)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
        }
        .clipShape(shape)
        // Open specular rim for Peek / Expanded / non-notched HUD states (unmounted once settled flush with notch)
        .overlay {
            if shouldMountSurface && baseActiveRimOpacity > 0.001 {
                rimShape
                    .stroke(
                        theme.specularBorderGradient,
                        style: StrokeStyle(lineWidth: IslandStroke.rimWidth, lineCap: .round, lineJoin: .round)
                    )
                    .opacity(activeRimOpacity)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        // Subtle bottom-wing sheen for active collapsed state (unmounted when settled silent idle)
        .overlay {
            if shouldMountCollapsedRim {
                rimShape
                    .stroke(
                        theme.collapsedRimGradient,
                        style: StrokeStyle(lineWidth: IslandStroke.rimWidth, lineCap: .round, lineJoin: .round)
                    )
                    .opacity(collapsedRimOpacity)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        // Rotating aurora rim (fades during collapse and unmounts completely at idle so zero masked GPU buffer persists)
        .overlay {
            if shouldMountSurface && baseAuroraOpacity > 0.001 {
                Color.clear
                    .islandAuroraBorder(
                        shape: rimShape,
                        colors: store.effectiveGlowColors,
                        lineWidth: store.isDraggingFile ? 1.15 : 0.85,
                        opacity: baseAuroraOpacity,
                        speed: store.isDraggingFile ? 42 : 20,
                        isActive: animateSurface,
                        staticAngleDegrees: store.isSnapshotMode ? 42 : nil
                    )
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .clear, location: dim.hasHardwareNotch ? 0.12 : 0.04),
                                .init(color: .white, location: dim.hasHardwareNotch ? 0.34 : 0.20),
                                .init(color: .white, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .opacity(surfaceVisibility)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        // Ambient halo + crisp vector contact shadow:
        // Mounted ONLY behind the silhouette vector (never rasterizing ExpandedIslandView into an offscreen shadow group)
        // and completely unmounted once settled flush with the notch so zero blur/shadow buffers persist at idle.
        .background {
            if shouldMountSurface {
                ZStack {
                    if baseHaloOpacity > 0.001 {
                        Color.clear
                            .islandAmbientHalo(
                                colors: store.effectiveGlowColors,
                                radius: isExpanded ? 26 : 16,
                                opacity: haloOpacity,
                                yOffset: isExpanded ? 10 : 5
                            )
                    }

                    shape
                        .fill(Color.black)
                        .shadow(
                            color: IslandShadow.contactColor,
                            radius: IslandShadow.contactRadius,
                            x: 0,
                            y: IslandShadow.contactY
                        )
                        .opacity(surfaceVisibility)
                }
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        .environment(\.islandHighlightStart, interaction.highlightStart)
        .task(id: highlight) {
            guard let highlight else {
                if interaction.highlightStart != nil { interaction.highlightStart = nil }
                return
            }
            if highlight.hovered || highlight.dragging {
                interaction.highlightStart = Date()
                try? await Task.sleep(for: .seconds(IslandHighlight.duration))
                guard !Task.isCancelled else { return }
            }
            interaction.highlightStart = nil
        }
        .offset(x: shellOffsetX, y: 0)
        .contentShape(shape)
        .modifier(
            ConditionalHoverModifier(
                isEnabled: !usePanelCanvasFrame && !store.isSnapshotMode,
                onHoverChanged: { store.handleHoverChanged($0) }
            )
        )
        .onTapGesture {
            guard !store.isSnapshotMode else { return }
            if store.mode != .expanded {
                store.expand()
            }
        }
        .gesture(islandDragGesture)
        .onAppear {
            guard !store.isSnapshotMode else { return }
            interaction.syncMountState(
                isExpanded: isExpanded,
                showsPeek: showsPeek,
                showsCollapsed: showActiveCollapsed,
                showsDrag: showsDragBanner,
                showsHUD: showsNotchHUD,
                hudItem: store.transientHUD,
                showsSurface: !isFlushNotchBar
            )
        }
        .onDisappear {
            interaction.cancelAllUnmountTasks()
        }
        .onReceive(store.dragReleaseSignal) { _ in
            guard interaction.dragTranslation != .zero else { return }
            withAnimation(IslandPhysics.dragReleaseSpring) {
                interaction.dragTranslation = .zero
            }
        }
        .onChange(of: store.mode) { _, _ in
            if interaction.dragTranslation != .zero {
                withAnimation(IslandPhysics.dragReleaseSpring) {
                    interaction.dragTranslation = .zero
                }
            }
        }
        .onChange(of: isExpanded) { _, active in
            guard !store.isSnapshotMode else { return }
            interaction.setExpandedActive(active)
        }
        .onChange(of: showsPeek) { _, active in
            guard !store.isSnapshotMode else { return }
            interaction.setPeekActive(active)
        }
        .onChange(of: showActiveCollapsed) { _, active in
            guard !store.isSnapshotMode else { return }
            interaction.setCollapsedActive(active)
        }
        .onChange(of: showsDragBanner) { _, showing in
            if !showing {
                if interaction.isStashZoneTargeted { interaction.isStashZoneTargeted = false }
                if interaction.isAirDropZoneTargeted { interaction.isAirDropZoneTargeted = false }
            }
            guard !store.isSnapshotMode else { return }
            interaction.setDragActive(showing)
        }
        .onChange(of: showsNotchHUD) { _, active in
            guard !store.isSnapshotMode else { return }
            interaction.setHUDActive(active, item: store.transientHUD)
        }
        .onChange(of: store.transientHUD) { _, newHUD in
            guard !store.isSnapshotMode else { return }
            if let newHUD {
                interaction.retainedHUDItem = newHUD
            }
        }
        .onChange(of: isFlushNotchBar) { _, flush in
            guard !store.isSnapshotMode else { return }
            interaction.setSurfaceActive(!flush)
        }
        .animation(modeAnim, value: store.mode)
        .animation(IslandPhysics.hudPopSpring, value: store.transientHUD)
        .animation(IslandPhysics.peekSpring, value: store.isDraggingFile)
        .animation(IslandPhysics.collapseSpring, value: store.hasCollapsedActivity)
        .animation(.easeInOut(duration: 0.28), value: store.currentTheme)
    }

    // MARK: - Lifecycle-Managed Locked-Intrinsic-Size Child Content Layers

    @ViewBuilder
    private func lockedStateContentLayers(dragParallax: CGSize) -> some View {
        let notch = store.notchMetrics
        let activeCollapsed = showActiveCollapsed
        let shouldMountExpanded = isExpanded || (!store.isSnapshotMode && interaction.keepExpandedMounted)
        let shouldMountPeek = showsPeek || (!store.isSnapshotMode && interaction.keepPeekMounted)
        let shouldMountCollapsed = activeCollapsed || (!store.isSnapshotMode && interaction.keepCollapsedMounted)
        let shouldMountDrag = showsDragBanner || (!store.isSnapshotMode && interaction.keepDragMounted)
        let shouldMountHUD = showsNotchHUD || (!store.isSnapshotMode && interaction.keepHUDMounted)
        let activeHUD = store.transientHUD ?? (store.isSnapshotMode ? nil : interaction.retainedHUDItem)

        ZStack(alignment: .top) {
            ZStack(alignment: .top) {
                if shouldMountExpanded {
                    let expandedDim = IslandLayout.dimensions(for: .expanded, notch: notch)
                    ExpandedIslandView(store: store, dimensions: expandedDim, dragParallax: dragParallax)
                        .scaleEffect(isExpanded ? 1.0 : 0.90, anchor: .top)
                        .opacity(isExpanded ? 1.0 : 0.0)
                        .allowsHitTesting(isExpanded)
                        .transition(
                            reduceMotion
                                ? .opacity
                                : .scale(scale: 0.90, anchor: .top).combined(with: .opacity)
                        )
                }
            }
            .animation(
                isExpanded ? IslandPhysics.contentAppearAnimation : IslandPhysics.contentDisappearAnimation,
                value: isExpanded
            )

            ZStack(alignment: .top) {
                if shouldMountPeek {
                    let peekDim = IslandLayout.dimensions(for: .peek, notch: notch)
                    PeekIslandView(store: store, dimensions: peekDim)
                        .offset(x: dragParallax.width * 0.22, y: dragParallax.height * 0.18)
                        .scaleEffect(showsPeek ? 1.0 : 0.92, anchor: .top)
                        .opacity(showsPeek ? 1.0 : 0.0)
                        .allowsHitTesting(showsPeek)
                        .transition(
                            reduceMotion
                                ? .opacity
                                : .scale(scale: 0.92, anchor: .top).combined(with: .opacity)
                        )
                }
            }
            .animation(
                showsPeek ? IslandPhysics.contentAppearAnimation : IslandPhysics.contentDisappearAnimation,
                value: showsPeek
            )

            ZStack(alignment: .top) {
                if shouldMountCollapsed {
                    let collapsedDim = IslandLayout.dimensions(
                        for: store.hasCollapsedActivity ? .collapsedActive : .collapsedIdle,
                        notch: notch
                    )
                    CollapsedIslandView(store: store, dimensions: collapsedDim)
                        .opacity(activeCollapsed ? 1.0 : 0.0)
                        .allowsHitTesting(activeCollapsed)
                        .transition(.opacity)
                }
            }
            .animation(
                activeCollapsed ? IslandPhysics.contentAppearAnimation : IslandPhysics.contentDisappearAnimation,
                value: activeCollapsed
            )

            ZStack(alignment: .top) {
                if shouldMountDrag {
                    let dragDim = IslandLayout.dimensions(for: .dragHover, notch: notch)
                    dragHoverBanner(dimensions: dragDim)
                        .scaleEffect(showsDragBanner ? 1.0 : 0.92, anchor: .top)
                        .opacity(showsDragBanner ? 1.0 : 0.0)
                        .allowsHitTesting(showsDragBanner)
                        .transition(
                            reduceMotion
                                ? .opacity
                                : .scale(scale: 0.92, anchor: .top).combined(with: .opacity)
                        )
                }
            }
            .animation(
                showsDragBanner ? IslandPhysics.contentAppearAnimation : IslandPhysics.contentDisappearAnimation,
                value: showsDragBanner
            )

            ZStack(alignment: .top) {
                if shouldMountHUD, let hud = activeHUD {
                    let hudDim = IslandLayout.dimensions(for: .transientHUD, notch: notch)
                    TransientHUDView(
                        item: hud,
                        theme: theme,
                        dimensions: hudDim,
                        isFloatingPill: false,
                        onDismiss: { store.dismissHUD() }
                    )
                    .scaleEffect(showsNotchHUD ? 1.0 : 0.95, anchor: .center)
                    .opacity(showsNotchHUD ? 1.0 : 0.0)
                    .allowsHitTesting(showsNotchHUD)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .scale(scale: 0.95, anchor: .center).combined(with: .opacity)
                    )
                }
            }
            .animation(
                showsNotchHUD ? IslandPhysics.contentAppearAnimation : IslandPhysics.contentDisappearAnimation,
                value: showsNotchHUD
            )
        }
    }

    @ViewBuilder
    private func internalAtmosphereOverlay(dimensions dim: IslandDimensions, pullX: CGFloat, pullY: CGFloat) -> some View {
        let flowX = 0.5 + (dim.width > 1 ? (pullX / dim.width) * 1.45 : 0)
        let flowY = 1.15 + (dim.height > 1 ? (pullY / dim.height) * 0.75 : 0)
        let intensity = theme.atmosphereIntensity

        ZStack {
            RadialGradient(
                colors: [
                    theme.deepAccent.opacity((isExpanded ? 0.17 : 0.10) * intensity),
                    theme.primaryAccent.opacity((isExpanded ? 0.065 : 0.03) * intensity),
                    Color.clear
                ],
                center: UnitPoint(x: flowX, y: flowY),
                startRadius: 8,
                endRadius: dim.width * 0.48
            )

            // Soft reflected light beneath the sleeve, clipped by the existing bezel mask.
            if isExpanded && store.activeTab == .media {
                RadialGradient(
                    colors: [theme.secondaryAccent.opacity(0.19 * intensity), .clear],
                    center: UnitPoint(x: store.media.hasActiveTrack ? 0.15 : 0.29,
                                      y: store.isThemePickerOpen ? 0.57 : 0.48),
                    startRadius: 12, endRadius: dim.width * 0.34
                )
            }

            if store.isDraggingFile || (!store.isSnapshotMode && interaction.keepDragMounted) {
                RadialGradient(
                    colors: [
                        theme.primaryAccent.opacity(0.22),
                        theme.secondaryAccent.opacity(0.08),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.5, y: 0.78),
                    startRadius: 4,
                    endRadius: dim.width * 0.44
                )
                .opacity(store.isDraggingFile ? 1 : 0)
            }
        }
        .allowsHitTesting(false)
    }

    private func dragHoverBanner(dimensions dim: IslandDimensions) -> some View {
        HStack(spacing: 10) {
            dualDropTargetCard(
                title: interaction.isStashZoneTargeted ? "松手存入暂存台" : "暂存台",
                subtitle: "随时拖出或 ⌘V 复制",
                symbol: interaction.isStashZoneTargeted ? "arrow.down.doc.fill" : "tray.and.arrow.down.fill",
                isTargeted: interaction.isStashZoneTargeted,
                accent: theme.primaryAccent,
                highlightAccent: theme.secondaryAccent
            )
            .modifier(
                ConditionalFileDropModifier(
                    isEnabled: !store.isSnapshotMode && showsDragBanner,
                    isTargeted: $interaction.isStashZoneTargeted,
                    onDropProviders: { providers in
                        handleDroppedProviders(providers, destination: .shelf)
                    }
                )
            )

            dualDropTargetCard(
                title: interaction.isAirDropZoneTargeted ? "松手立即隔空投送" : "隔空投送",
                subtitle: "直接发送至附近设备",
                symbol: "dot.radiowaves.left.and.right",
                isTargeted: interaction.isAirDropZoneTargeted,
                accent: theme.secondaryAccent,
                highlightAccent: theme.tertiaryAccent
            )
            .modifier(
                ConditionalFileDropModifier(
                    isEnabled: !store.isSnapshotMode && showsDragBanner,
                    isTargeted: $interaction.isAirDropZoneTargeted,
                    onDropProviders: { providers in
                        handleDroppedProviders(providers, destination: .airDrop)
                    }
                )
            )
        }
        .padding(dim.contentPadding)
        .frame(width: dim.width, height: dim.height, alignment: .bottom)
    }

    private func dualDropTargetCard(
        title: String,
        subtitle: String,
        symbol: String,
        isTargeted: Bool,
        accent: Color,
        highlightAccent: Color
    ) -> some View {
        let cardShape = SquircleCardShape(cornerRadius: 15 * theme.cardRadiusScale)
        return HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(accent.opacity(isTargeted ? 0.26 : 0.14))
                    .frame(width: 34, height: 34)
                    .overlay(
                        Circle()
                            .strokeBorder(accent.opacity(isTargeted ? 0.65 : 0.30), lineWidth: 0.75)
                    )

                Image(systemName: symbol)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(isTargeted ? theme.textPrimary : accent)
                    .shadow(color: highlightAccent.opacity(0.45), radius: 4, x: 0, y: 0)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(isTargeted ? theme.tertiaryAccent : theme.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            ZStack {
                cardShape.fill(isTargeted ? accent.opacity(0.16) : theme.cardFill)
                RadialGradient(
                    colors: [
                        accent.opacity(isTargeted ? 0.20 : 0.06),
                        Color.clear
                    ],
                    center: .leading,
                    startRadius: 2,
                    endRadius: 96
                )
                .clipShape(cardShape)
            }
        )
        .overlay(
            cardShape.stroke(
                isTargeted ? accent.opacity(0.82) : theme.hairlineMedium,
                style: IslandStroke.dropZoneStyle
            )
        )
        .scaleEffect(isTargeted ? 1.025 : 1.0)
        .animation(IslandPhysics.microSpring, value: isTargeted)
    }

    private static let collapseDistance: CGFloat = 26

    private var islandDragGesture: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                guard !store.isSnapshotMode else { return }
                interaction.dragTranslation = value.translation
            }
            .onEnded { value in
                guard !store.isSnapshotMode else { return }
                let dx = abs(value.translation.width)
                let dy = abs(value.translation.height)
                let vertical = value.translation.height
                withAnimation(IslandPhysics.dragReleaseSpring) {
                    interaction.dragTranslation = .zero
                }
                if dy > dx * 1.15 {
                    if vertical > 28 && store.mode != .expanded {
                        store.expand()
                    } else if vertical < -Self.collapseDistance && store.mode == .expanded {
                        store.collapse(force: true)
                    }
                }
            }
    }

    private enum DropDestination {
        case shelf
        case airDrop
    }

    private func handleDroppedProviders(_ providers: [NSItemProvider], destination: DropDestination) -> Bool {
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !fileProviders.isEmpty else { return false }

        let group = DispatchGroup()
        let lock = NSLock()
        var resolvedURLs: [URL] = []

        for provider in fileProviders {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                var url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else if let directURL = item as? URL {
                    url = directURL
                } else if let nsURL = item as? NSURL {
                    url = nsURL as URL
                }
                if let validURL = url, validURL.isFileURL {
                    lock.lock()
                    resolvedURLs.append(validURL)
                    lock.unlock()
                }
            }
        }

        group.notify(queue: .main) {
            guard !resolvedURLs.isEmpty else {
                store.handleFileDragChanged(false)
                return
            }
            switch destination {
            case .shelf:
                _ = store.handleFileDrop(urls: resolvedURLs)
                if store.mode == .expanded {
                    store.selectTab(.shelf)
                }
            case .airDrop:
                _ = store.handleAirDropFiles(urls: resolvedURLs)
            }
        }

        return true
    }
}

private struct HighlightTrigger: Equatable {
    let mode: IslandMode
    let tab: IslandTab
    let hovered: Bool
    let dragging: Bool
}

@MainActor
private final class RootInteractionState: ObservableObject {
    private static let unmountSettleNanoseconds: UInt64 = 380_000_000

    @Published var highlightStart: Date?
    @Published var dragTranslation: CGSize = .zero
    @Published var isStashZoneTargeted: Bool = false
    @Published var isAirDropZoneTargeted: Bool = false

    @Published var keepExpandedMounted: Bool = false
    @Published var keepPeekMounted: Bool = false
    @Published var keepCollapsedMounted: Bool = false
    @Published var keepDragMounted: Bool = false
    @Published var keepHUDMounted: Bool = false
    @Published var keepSurfaceMounted: Bool = false
    @Published var retainedHUDItem: TransientHUDItem? = nil

    private var expandedUnmountTask: Task<Void, Never>?
    private var peekUnmountTask: Task<Void, Never>?
    private var collapsedUnmountTask: Task<Void, Never>?
    private var dragUnmountTask: Task<Void, Never>?
    private var hudUnmountTask: Task<Void, Never>?
    private var surfaceUnmountTask: Task<Void, Never>?

    deinit {
        expandedUnmountTask?.cancel()
        peekUnmountTask?.cancel()
        collapsedUnmountTask?.cancel()
        dragUnmountTask?.cancel()
        hudUnmountTask?.cancel()
        surfaceUnmountTask?.cancel()
    }

    func syncMountState(
        isExpanded: Bool,
        showsPeek: Bool,
        showsCollapsed: Bool,
        showsDrag: Bool,
        showsHUD: Bool,
        hudItem: TransientHUDItem?,
        showsSurface: Bool
    ) {
        if isExpanded {
            expandedUnmountTask?.cancel()
            expandedUnmountTask = nil
            if !keepExpandedMounted { keepExpandedMounted = true }
        }
        if showsPeek {
            peekUnmountTask?.cancel()
            peekUnmountTask = nil
            if !keepPeekMounted { keepPeekMounted = true }
        }
        if showsCollapsed {
            collapsedUnmountTask?.cancel()
            collapsedUnmountTask = nil
            if !keepCollapsedMounted { keepCollapsedMounted = true }
        }
        if showsDrag {
            dragUnmountTask?.cancel()
            dragUnmountTask = nil
            if !keepDragMounted { keepDragMounted = true }
        }
        if let hudItem {
            retainedHUDItem = hudItem
        }
        if showsHUD {
            hudUnmountTask?.cancel()
            hudUnmountTask = nil
            if !keepHUDMounted { keepHUDMounted = true }
        }
        if showsSurface {
            surfaceUnmountTask?.cancel()
            surfaceUnmountTask = nil
            if !keepSurfaceMounted { keepSurfaceMounted = true }
        }
    }

    func setExpandedActive(_ active: Bool) {
        expandedUnmountTask?.cancel()
        expandedUnmountTask = nil
        if active {
            if !keepExpandedMounted { keepExpandedMounted = true }
        } else if keepExpandedMounted {
            expandedUnmountTask = scheduleUnmount { state in
                state.expandedUnmountTask = nil
                if state.keepExpandedMounted { state.keepExpandedMounted = false }
            }
        }
    }

    func setPeekActive(_ active: Bool) {
        peekUnmountTask?.cancel()
        peekUnmountTask = nil
        if active {
            if !keepPeekMounted { keepPeekMounted = true }
        } else if keepPeekMounted {
            peekUnmountTask = scheduleUnmount { state in
                state.peekUnmountTask = nil
                if state.keepPeekMounted { state.keepPeekMounted = false }
            }
        }
    }

    func setCollapsedActive(_ active: Bool) {
        collapsedUnmountTask?.cancel()
        collapsedUnmountTask = nil
        if active {
            if !keepCollapsedMounted { keepCollapsedMounted = true }
        } else if keepCollapsedMounted {
            collapsedUnmountTask = scheduleUnmount { state in
                state.collapsedUnmountTask = nil
                if state.keepCollapsedMounted { state.keepCollapsedMounted = false }
            }
        }
    }

    func setDragActive(_ active: Bool) {
        dragUnmountTask?.cancel()
        dragUnmountTask = nil
        if active {
            if !keepDragMounted { keepDragMounted = true }
        } else if keepDragMounted {
            dragUnmountTask = scheduleUnmount { state in
                state.dragUnmountTask = nil
                if state.keepDragMounted { state.keepDragMounted = false }
            }
        }
    }

    func setHUDActive(_ active: Bool, item: TransientHUDItem?) {
        hudUnmountTask?.cancel()
        hudUnmountTask = nil
        if let item {
            retainedHUDItem = item
        }
        if active {
            if !keepHUDMounted { keepHUDMounted = true }
        } else if keepHUDMounted {
            hudUnmountTask = scheduleUnmount { state in
                state.hudUnmountTask = nil
                if state.keepHUDMounted { state.keepHUDMounted = false }
                state.retainedHUDItem = nil
            }
        } else {
            retainedHUDItem = nil
        }
    }

    func setSurfaceActive(_ active: Bool) {
        surfaceUnmountTask?.cancel()
        surfaceUnmountTask = nil
        if active {
            if !keepSurfaceMounted { keepSurfaceMounted = true }
        } else if keepSurfaceMounted {
            surfaceUnmountTask = scheduleUnmount { state in
                state.surfaceUnmountTask = nil
                if state.keepSurfaceMounted { state.keepSurfaceMounted = false }
            }
        }
    }

    func cancelAllUnmountTasks() {
        expandedUnmountTask?.cancel()
        expandedUnmountTask = nil
        peekUnmountTask?.cancel()
        peekUnmountTask = nil
        collapsedUnmountTask?.cancel()
        collapsedUnmountTask = nil
        dragUnmountTask?.cancel()
        dragUnmountTask = nil
        hudUnmountTask?.cancel()
        hudUnmountTask = nil
        surfaceUnmountTask?.cancel()
        surfaceUnmountTask = nil
    }

    private func scheduleUnmount(_ apply: @escaping @MainActor (RootInteractionState) -> Void) -> Task<Void, Never> {
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: Self.unmountSettleNanoseconds)
            guard !Task.isCancelled, let self else { return }
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                apply(self)
            }
        }
    }
}

private struct ConditionalFileDropModifier: ViewModifier {
    let isEnabled: Bool
    @Binding var isTargeted: Bool
    let onDropProviders: ([NSItemProvider]) -> Bool

    func body(content: Content) -> some View {
        if isEnabled {
            content.onDrop(of: [.fileURL], isTargeted: $isTargeted, perform: onDropProviders)
        } else {
            content
        }
    }
}

private struct ConditionalHoverModifier: ViewModifier {
    let isEnabled: Bool
    let onHoverChanged: (Bool) -> Void

    func body(content: Content) -> some View {
        if isEnabled {
            content.onHover(perform: onHoverChanged)
        } else {
            content
        }
    }
}
