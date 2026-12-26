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

    public var body: some View {
        let islandStack = islandBody
            .transaction { transaction in
                if reduceMotion {
                    transaction.animation = nil
                    transaction.disablesAnimations = true
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

        if usePanelCanvasFrame {
            let canvasW = max(IslandLayout.panelCanvasSize.width, IslandWindowController.minimumNotchCanvasSize.width)
            let canvasH = max(IslandLayout.panelCanvasSize.height, IslandWindowController.minimumNotchCanvasSize.height)
            islandStack
                .frame(width: canvasW, height: canvasH, alignment: .top)
        } else {
            islandStack
        }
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

        let isHorizontalNotchHUD = showsNotchHUD && store.notchMetrics.hasNotch
        let isFlushNotchBar = showsCollapsed || isHorizontalNotchHUD

        let activeSurfaceOpacity: Double = isFlushNotchBar ? 0.0 : 1.0
        let collapsedRimOpacity: Double = ((showsCollapsed && !isSilentNotchIdle) || isHorizontalNotchHUD) ? 0.72 : 0.0
        let activeRimOpacity: Double = isFlushNotchBar ? 0.0 : (store.isHovering || isExpanded ? 0.96 : 0.76)
        let auroraOpacity: Double = isFlushNotchBar
            ? 0.0
            : ((store.isDraggingFile ? 0.75 : (isExpanded ? 0.44 : (store.isHovering ? 0.48 : 0.30))) * theme.auroraOpacityScale)
        let shimmerOpacity: Double = isFlushNotchBar ? 0.0 : ((isExpanded ? 0.036 : 0.048) * theme.shimmerOpacityScale)
        let haloOpacity: Double = isFlushNotchBar
            ? 0.0
            : ((isExpanded ? 0.20 : (store.isDraggingFile ? 0.26 : 0.12)) * theme.haloOpacityScale)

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

            // 2. Permanent theme-tuned obsidian/material depth layer (strictly masked below hardware top band)
            shape
                .fill(theme.bodyGradient)
                .mask(belowNotchMask)
                .opacity(activeSurfaceOpacity)

            // 3. Permanent theme-tuned internal light pool + subtle bottom optical caustic bounce
            internalAtmosphereOverlay(dimensions: dim, pullX: pullX, pullY: pullY)
                .mask(belowNotchMask)
                .opacity(activeSurfaceOpacity)
                .clipShape(shape)

            // 3b. Razor-tight bottom-edge optical caustic bounce (subtle blown-glass depth without fogging the floor)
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
            .mask(belowNotchMask)
            .opacity(activeSurfaceOpacity * (isExpanded ? 0.80 : 0.40))
            .clipShape(shape)
            .allowsHitTesting(false)

            // 4. Permanent champagne-rose specular shimmer (strictly masked below hardware top band)
            Color.clear
                .islandSpecularShimmer(
                    isActive: !reduceMotion && !store.isSnapshotMode && !showsCollapsed && (isExpanded || store.isHovering || store.isDraggingFile),
                    tint: theme.tertiaryAccent,
                    opacity: shimmerOpacity,
                    duration: 6.4,
                    staticProgress: store.isSnapshotMode ? (showsCollapsed ? nil : 0.36) : nil
                )
                .mask(belowNotchMask)
                .opacity(activeSurfaceOpacity)
                .clipShape(shape)

            // 5. Dedicated mathematical #000000 hardware-bezel top cap guaranteeing the physical notch vanishes
            if hardwareTopBandHeight > 0 {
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
        // Permanent open specular rim for Peek / Expanded / HUD states
        .overlay {
            rimShape
                .stroke(
                    theme.specularBorderGradient,
                    style: StrokeStyle(lineWidth: IslandStroke.rimWidth, lineCap: .round, lineJoin: .round)
                )
                .opacity(activeRimOpacity)
                .allowsHitTesting(false)
        }
        // Permanent subtle bottom-wing sheen for active collapsed state
        .overlay {
            rimShape
                .stroke(
                    theme.collapsedRimGradient,
                    style: StrokeStyle(lineWidth: IslandStroke.rimWidth, lineCap: .round, lineJoin: .round)
                )
                .opacity(collapsedRimOpacity)
                .allowsHitTesting(false)
        }
        // Permanent rotating rose aurora rim (zero-idle-burn when hidden; top bezel masked cleanly)
        .overlay {
            Color.clear
                .islandAuroraBorder(
                    shape: rimShape,
                    colors: store.effectiveGlowColors,
                    lineWidth: store.isDraggingFile ? 1.15 : 0.85,
                    opacity: auroraOpacity,
                    speed: store.isDraggingFile ? 42 : 20,
                    isActive: !reduceMotion && !store.isSnapshotMode && !showsCollapsed,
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
                .allowsHitTesting(false)
        }
        // Permanent Midnight Rose ambient halo + crisp contact shadow
        // Strictly zero shadow/halo when flush with the notch (collapsed or horizontal notch HUD); full lush floating depth when expanded.
        .islandAmbientHalo(
            colors: store.effectiveGlowColors,
            radius: isExpanded ? 26 : 16,
            opacity: haloOpacity,
            yOffset: isExpanded ? 10 : 5
        )
        .shadow(
            color: IslandShadow.contactColor.opacity(isFlushNotchBar ? 0.0 : 1.0),
            radius: isFlushNotchBar ? 0 : IslandShadow.contactRadius,
            x: 0,
            y: isFlushNotchBar ? 0 : IslandShadow.contactY
        )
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
        .animation(modeAnim, value: store.mode)
        .animation(IslandPhysics.hudPopSpring, value: store.transientHUD)
        .animation(IslandPhysics.peekSpring, value: store.isDraggingFile)
        .animation(IslandPhysics.collapseSpring, value: store.hasCollapsedActivity)
        .animation(.easeInOut(duration: 0.28), value: store.currentTheme)
    }

    // MARK: - Locked-Intrinsic-Size Child Content Layers

    @ViewBuilder
    private func lockedStateContentLayers(dragParallax: CGSize) -> some View {
        let notch = store.notchMetrics
        let expandedDim = IslandLayout.dimensions(for: .expanded, notch: notch)
        let peekDim = IslandLayout.dimensions(for: .peek, notch: notch)
        let collapsedDim = IslandLayout.dimensions(
            for: store.hasCollapsedActivity ? .collapsedActive : .collapsedIdle,
            notch: notch
        )
        let hudDim = IslandLayout.dimensions(for: .transientHUD, notch: notch)
        let dragDim = IslandLayout.dimensions(for: .dragHover, notch: notch)

        ZStack(alignment: .top) {
            ExpandedIslandView(store: store, dimensions: expandedDim, dragParallax: dragParallax)
                .compositingGroup()
                .scaleEffect(isExpanded ? 1.0 : 0.90, anchor: .top)
                .blur(radius: isExpanded ? 0 : 7)
                .opacity(isExpanded ? 1 : 0)
                .allowsHitTesting(isExpanded)
                .animation(
                    isExpanded ? IslandPhysics.contentAppearAnimation : IslandPhysics.contentDisappearAnimation,
                    value: isExpanded
                )

            PeekIslandView(store: store, dimensions: peekDim)
                .offset(x: dragParallax.width * 0.22, y: dragParallax.height * 0.18)
                .compositingGroup()
                .scaleEffect(showsPeek ? 1.0 : 0.92, anchor: .top)
                .blur(radius: showsPeek ? 0 : 5)
                .opacity(showsPeek ? 1 : 0)
                .allowsHitTesting(showsPeek)
                .animation(
                    showsPeek ? IslandPhysics.contentAppearAnimation : IslandPhysics.contentDisappearAnimation,
                    value: showsPeek
                )

            CollapsedIslandView(store: store, dimensions: collapsedDim)
                .compositingGroup()
                .opacity(showsCollapsed ? 1 : 0)
                .allowsHitTesting(showsCollapsed)
                .animation(
                    showsCollapsed ? IslandPhysics.contentAppearAnimation : IslandPhysics.contentDisappearAnimation,
                    value: showsCollapsed
                )

            dragHoverBanner(dimensions: dragDim)
                .compositingGroup()
                .scaleEffect(showsDragBanner ? 1.0 : 0.92, anchor: .top)
                .blur(radius: showsDragBanner ? 0 : 5)
                .opacity(showsDragBanner ? 1 : 0)
                .allowsHitTesting(showsDragBanner)
                .animation(
                    showsDragBanner ? IslandPhysics.contentAppearAnimation : IslandPhysics.contentDisappearAnimation,
                    value: showsDragBanner
                )

            if let hud = store.transientHUD {
                TransientHUDView(
                    item: hud,
                    theme: theme,
                    dimensions: hudDim,
                    isFloatingPill: false,
                    onDismiss: { store.dismissHUD() }
                )
                .compositingGroup()
                .scaleEffect(showsNotchHUD ? 1.0 : 0.95, anchor: .center)
                .blur(radius: showsNotchHUD ? 0 : 4)
                .opacity(showsNotchHUD ? 1 : 0)
                .allowsHitTesting(showsNotchHUD)
                .animation(
                    showsNotchHUD ? IslandPhysics.contentAppearAnimation : IslandPhysics.contentDisappearAnimation,
                    value: showsNotchHUD
                )
            }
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
                    isEnabled: !store.isSnapshotMode,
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
                    isEnabled: !store.isSnapshotMode,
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

@MainActor
private final class RootInteractionState: ObservableObject {
    @Published var dragTranslation: CGSize = .zero
    @Published var isStashZoneTargeted: Bool = false
    @Published var isAirDropZoneTargeted: Bool = false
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
