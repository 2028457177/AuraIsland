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

    @StateObject private var interaction = RootInteractionState()

    public init(
        store: IslandStateStore,
        usePanelCanvasFrame: Bool = true
    ) {
        self.store = store
        self.usePanelCanvasFrame = usePanelCanvasFrame
    }

    private var theme: IslandTheme { .midnightRose }
    private var dimensions: IslandDimensions { store.currentDimensions }
    private var isExpanded: Bool { store.mode == .expanded }
    private var showsDragBanner: Bool { store.isDraggingFile && !isExpanded }
    private var showsNotchHUD: Bool { store.transientHUD != nil && store.mode == .collapsed && !showsDragBanner }
    private var showsPeek: Bool { store.mode == .peek && !showsDragBanner }
    private var showsCollapsed: Bool { store.mode == .collapsed && !showsDragBanner && !showsNotchHUD }
    private var showsFloatingHUD: Bool { store.transientHUD != nil && isExpanded }
    private var isSilentNotchIdle: Bool { showsCollapsed && store.notchMetrics.hasNotch && !store.hasCollapsedActivity }

    public var body: some View {
        let islandStack = VStack(spacing: 10) {
            islandBody
            if showsFloatingHUD, let hud = store.transientHUD {
                TransientHUDView(
                    item: hud,
                    theme: theme,
                    isFloatingPill: true,
                    onDismiss: { store.dismissHUD() }
                )
                .transition(.islandHUDPop)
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
        let drag = interaction.dragTranslation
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

        let shape = NotchIslandShape(dimensions: dim, liquidSkewX: liquidSkewX)
        let rimShape = NotchIslandRimShape(dimensions: dim, inset: 0.5, liquidSkewX: liquidSkewX)

        let activeSurfaceOpacity: Double = showsCollapsed ? 0.0 : 1.0
        let collapsedRimOpacity: Double = (showsCollapsed && !isSilentNotchIdle) ? 0.72 : 0.0
        let activeRimOpacity: Double = showsCollapsed ? 0.0 : (store.isHovering || isExpanded ? 0.94 : 0.76)
        let auroraOpacity: Double = showsCollapsed
            ? 0.0
            : (store.isDraggingFile ? 0.80 : (isExpanded ? 0.50 : (store.isHovering ? 0.56 : 0.36)))
        let shimmerOpacity: Double = showsCollapsed ? 0.0 : (isExpanded ? 0.042 : 0.055)
        let haloOpacity: Double = showsCollapsed
            ? 0.0
            : (isExpanded ? 0.22 : (store.isDraggingFile ? 0.28 : 0.14))

        let modeAnim = IslandPhysics.modeAnimation(for: store.mode)

        return ZStack(alignment: .top) {
            // 1. Permanent pure-black hardware base shell
            shape
                .fill(IslandColors.hardwareBlack)

            // 2. Permanent velvet Midnight Rose obsidian depth layer
            shape
                .fill(IslandColors.obsidianBodyGradient)
                .opacity(activeSurfaceOpacity)

            // 3. Permanent subtle lower rose-berry internal atmosphere
            internalAtmosphereOverlay(dimensions: dim)
                .opacity(activeSurfaceOpacity)
                .clipShape(shape)

            // 4. Permanent champagne-rose specular shimmer (zero-idle-burn when hidden/inactive)
            Color.clear
                .islandSpecularShimmer(
                    isActive: !store.isSnapshotMode && !showsCollapsed && (isExpanded || store.isHovering || store.isDraggingFile),
                    tint: theme.tertiaryAccent,
                    opacity: shimmerOpacity,
                    duration: 6.4,
                    staticProgress: store.isSnapshotMode ? (showsCollapsed ? nil : 0.36) : nil
                )
                .opacity(activeSurfaceOpacity)
                .clipShape(shape)
        }
        .frame(width: effectiveWidth, height: effectiveHeight, alignment: .top)
        // 5. Locked-intrinsic-size child content layers mounted in an overlay so they never deform the shell.
        // Counter-offset keeps top split-wing header safely clear of the physical camera while subtly following the pull.
        .overlay(alignment: .top) {
            lockedStateContentLayers
                .offset(x: -shellOffsetX + pullX * 0.18, y: pullY * 0.14)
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
                    isActive: !store.isSnapshotMode && !showsCollapsed,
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
        // Strictly zero shadow/halo when collapsed/closed; full lush floating depth when expanded.
        .islandAmbientHalo(
            colors: store.effectiveGlowColors,
            radius: isExpanded ? 26 : 16,
            opacity: haloOpacity,
            yOffset: isExpanded ? 10 : 5
        )
        .shadow(
            color: IslandShadow.contactColor.opacity(showsCollapsed ? 0.0 : 1.0),
            radius: showsCollapsed ? 0 : IslandShadow.contactRadius,
            x: 0,
            y: showsCollapsed ? 0 : IslandShadow.contactY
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
        .modifier(
            ConditionalFileDropModifier(
                isEnabled: !store.isSnapshotMode,
                isTargeted: $interaction.isDropTargeted,
                onDropProviders: handleDroppedProviders
            )
        )
        .onChange(of: interaction.isDropTargeted) { _, targeted in
            store.handleFileDragChanged(targeted)
        }
        .animation(modeAnim, value: store.mode)
        .animation(IslandPhysics.hudPopSpring, value: store.transientHUD)
        .animation(IslandPhysics.peekSpring, value: store.isDraggingFile)
        .animation(IslandPhysics.collapseSpring, value: store.hasCollapsedActivity)
    }

    // MARK: - Locked-Intrinsic-Size Child Content Layers

    @ViewBuilder
    private var lockedStateContentLayers: some View {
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
            ExpandedIslandView(store: store, dimensions: expandedDim)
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
                .scaleEffect(showsNotchHUD ? 1.0 : 0.90, anchor: .top)
                .blur(radius: showsNotchHUD ? 0 : 5)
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
    private func internalAtmosphereOverlay(dimensions dim: IslandDimensions) -> some View {
        ZStack {
            // Subtle velvet-rose ambient wash along lower belly; top 33.5pt hardware notch remains pure #000000
            RadialGradient(
                colors: [
                    IslandColors.deepBerryGlow.opacity(isExpanded ? 0.16 : 0.10),
                    IslandColors.roseQuartz.opacity(isExpanded ? 0.06 : 0.03),
                    Color.clear
                ],
                center: UnitPoint(x: 0.5, y: 1.12),
                startRadius: 8,
                endRadius: dim.width * 0.50
            )

            RadialGradient(
                colors: [
                    IslandColors.roseQuartz.opacity(0.22),
                    IslandColors.sakuraVelvet.opacity(0.08),
                    Color.clear
                ],
                center: UnitPoint(x: 0.5, y: 0.72),
                startRadius: 4,
                endRadius: dim.width * 0.42
            )
            .opacity(store.isDraggingFile ? 1 : 0)
        }
        .allowsHitTesting(false)
    }

    private func dragHoverBanner(dimensions dim: IslandDimensions) -> some View {
        HStack(spacing: IslandSpacing.md) {
            ZStack {
                Circle()
                    .fill(theme.primaryAccent.opacity(0.22))
                    .frame(width: 36, height: 36)
                    .overlay(
                        Circle()
                            .strokeBorder(theme.secondaryAccent.opacity(0.50), lineWidth: 1)
                    )

                Image(systemName: "tray.and.arrow.down.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.secondaryAccent)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("松手暂存到文件台")
                    .font(IslandTypography.sectionTitle)
                    .foregroundStyle(theme.textPrimary)
                Text("支持随时拖拽到微信、邮件或访达")
                    .font(IslandTypography.micro)
                    .foregroundStyle(theme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(dim.contentPadding)
        .frame(width: dim.width, height: dim.height, alignment: .bottom)
    }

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
                    } else if vertical < -26 && store.mode == .expanded {
                        store.collapse(force: true)
                    }
                }
            }
    }

    private func handleDroppedProviders(_ providers: [NSItemProvider]) -> Bool {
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
            _ = store.handleFileDrop(urls: resolvedURLs)
            if store.mode == .expanded {
                store.selectTab(.shelf)
            }
        }

        return true
    }
}

@MainActor
private final class RootInteractionState: ObservableObject {
    @Published var dragTranslation: CGSize = .zero
    @Published var isDropTargeted: Bool = false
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
