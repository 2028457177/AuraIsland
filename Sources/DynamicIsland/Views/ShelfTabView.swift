import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// AuraIsland File Shelf & Batch AirDrop Hub with clean, uncluttered visual hierarchy:
/// - Left sculpted AirDrop card (clean solid surface at rest; dashed halo activates only while dragging over it)
/// - Right file list with frameless-at-rest inline actions (zero nested box noise!) and flush bottom batch dock.
public struct ShelfTabView: View {
    @ObservedObject public var store: IslandStateStore
    @StateObject private var uiState = ShelfTabUIState()

    public init(store: IslandStateStore) {
        self.store = store
    }

    private var theme: IslandTheme { store.currentTheme }
    private var shelf: ShelfStore { store.shelf }
    private var isNotched: Bool { store.notchMetrics.hasNotch }

    private var activeBatchItems: [ShelfFileItem] {
        let validSelected = shelf.items.filter { uiState.selectedIDs.contains($0.id) }
        return validSelected.isEmpty ? shelf.items : validSelected
    }

    private var hasSelection: Bool {
        shelf.items.contains { uiState.selectedIDs.contains($0.id) }
    }

    private var activeBatchURLs: [URL] {
        activeBatchItems.map(\.url)
    }

    public var body: some View {
        HStack(spacing: isNotched ? 12 : IslandSpacing.md) {
            airDropHeroZone
            stashedFilesDirectDropArea
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: shelf.items) { _, newItems in
            let validSet = Set(newItems.map(\.id))
            uiState.selectedIDs = uiState.selectedIDs.intersection(validSet)
        }
    }

    // MARK: - Left Sculpted AirDrop Card

    private var airDropHeroZone: some View {
        let radius = IslandRadius.dropZone * theme.cardRadiusScale
        let shape = SquircleCardShape(cornerRadius: radius)
        let targeted = uiState.isAirDropTargeted
        let highlighted = targeted || uiState.isAirDropHovered
        let batchCount = activeBatchItems.count

        return Button {
            handleAirDropHeroTap()
        } label: {
            VStack(spacing: store.isThemePickerOpen ? 6 : 10) {
                ZStack {
                    if !store.isThemePickerOpen {
                        Circle()
                            .strokeBorder(
                                theme.primaryAccent.opacity(highlighted ? 0.26 : 0.14),
                                lineWidth: 0.65
                            )
                            .frame(width: 72, height: 72)
                    }

                    Circle()
                        .strokeBorder(
                            theme.primaryAccent.opacity(highlighted ? 0.46 : 0.29),
                            lineWidth: 0.75
                        )
                        .frame(width: store.isThemePickerOpen ? 46 : 56, height: store.isThemePickerOpen ? 46 : 56)

                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    theme.primaryAccent.opacity(highlighted ? 0.32 : 0.16),
                                    theme.secondaryAccent.opacity(highlighted ? 0.18 : 0.08)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: store.isThemePickerOpen ? 34 : 40, height: store.isThemePickerOpen ? 34 : 40)
                        .overlay(
                            Circle()
                                .strokeBorder(theme.pillBorder.opacity(highlighted ? 0.95 : 0.55), lineWidth: 0.75)
                        )

                    ForEach([32.0, 207.0], id: \.self) { angle in
                        Circle()
                            .fill(angle < 180 ? theme.secondaryAccent : theme.primaryAccent)
                            .frame(width: 3.5, height: 3.5)
                            .shadow(color: theme.primaryAccent.opacity(0.7), radius: 3)
                            .offset(y: store.isThemePickerOpen ? -22.5 : -27.5)
                            .rotationEffect(.degrees(angle))
                    }

                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: store.isThemePickerOpen ? 14 : 16, weight: .semibold))
                        .foregroundStyle(highlighted ? theme.textPrimary : theme.primaryAccent)
                }

                VStack(spacing: 2.5) {
                    Text(targeted ? "松手立即投送" : "隔空投送")
                        .font(IslandTypography.sectionTitle)
                        .foregroundStyle(theme.textPrimary)

                    Text(airDropSubtitle(batchCount: batchCount))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(highlighted ? theme.textPrimary.opacity(0.85) : theme.textSecondary)
                        .lineLimit(1)
                }

                if batchCount > 0 && !targeted {
                    HStack(spacing: 4.5) {
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 8.5, weight: .semibold))
                        Text(hasSelection ? "发送已选 \(batchCount) 项" : "批量发送 \(batchCount) 项")
                            .font(.system(size: 9.5, weight: .semibold))
                            .islandTabularNumbers()
                    }
                    .foregroundStyle(theme.primaryButtonForeground)
                    .padding(.horizontal, 11)
                    .frame(height: 23)
                    .background(
                        CapsulePillShape()
                            .fill(theme.primaryButtonGradient)
                    )
                    .shadow(color: theme.glowColor.opacity(0.26 * theme.haloOpacityScale), radius: 6, x: 0, y: 2)
                }
            }
            .padding(.horizontal, 10)
            .frame(width: isNotched ? 152 : 134)
            .frame(maxHeight: .infinity)
            .background(
                ZStack {
                    shape.fill(highlighted ? theme.surfaceTint : theme.cardFill)
                    shape.fill(
                        LinearGradient(
                            colors: [theme.topSpecularHighlight, Color.clear],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
                }
            )
            .overlay {
                if targeted {
                    shape.stroke(theme.primaryAccent.opacity(0.85), style: IslandStroke.dropZoneStyle)
                } else {
                    shape.strokeBorder(
                        highlighted ? theme.pillBorder : theme.hairlineSubtle,
                        lineWidth: IslandStroke.hairlineWidth
                    )
                }
            }
            .scaleEffect(targeted ? 1.02 : 1.0)
            .contentShape(shape)
        }
        .buttonStyle(IslandPressButtonStyle(pressScaleIntensity: 0.025))
        .onHover { hovering in
            withAnimation(IslandPhysics.microSpring) {
                uiState.isAirDropHovered = hovering
            }
        }
        .modifier(
            ShelfZoneDropModifier(
                isEnabled: !store.isSnapshotMode,
                isTargeted: $uiState.isAirDropTargeted,
                onDropURLs: { urls in
                    _ = store.handleAirDropFiles(urls: urls)
                }
            )
        )
        .animation(IslandPhysics.microSpring, value: targeted)
    }

    private func airDropSubtitle(batchCount: Int) -> String {
        if uiState.isAirDropTargeted {
            return "支持一次拖入多文件"
        }
        if batchCount > 0 {
            return "拖入或点击批量发"
        }
        return "拖入文件即刻发送"
    }

    // MARK: - Right Direct-Drop File Shelf & Batch Transfer Area

    private var stashedFilesDirectDropArea: some View {
        let maxVisible = store.isThemePickerOpen ? 2 : 3
        let rowHeight: CGFloat = store.isThemePickerOpen ? (isNotched ? 48 : 39) : (isNotched ? 53 : 38)
        let rowSpacing: CGFloat = 3
        let isDropActive = uiState.isShelfDropTargeted
        let trayShape = SquircleCardShape(cornerRadius: IslandRadius.dropZone * theme.cardRadiusScale)

        return ZStack {
            if shelf.isEmpty {
                emptyDirectDropShelf(isDropActive: isDropActive)
            } else {
                VStack(spacing: 8) {
                    if store.isSnapshotMode || shelf.items.count <= maxVisible {
                        VStack(spacing: rowSpacing) {
                            ForEach(shelf.items.prefix(maxVisible)) { item in
                                shelfRow(item: item, rowHeight: rowHeight)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    } else {
                        ScrollView(.vertical, showsIndicators: false) {
                            LazyVStack(spacing: rowSpacing) {
                                ForEach(shelf.items) { item in
                                    shelfRow(item: item, rowHeight: rowHeight)
                                }
                            }
                            .padding(.bottom, 2)
                        }
                    }

                    // Clean bottom batch toolbar aligned flush with left AirDrop card
                    let count = activeBatchItems.count
                    HStack(spacing: 6) {
                        MultiFileDragOutPill(
                            urls: activeBatchURLs,
                            label: hasSelection ? "拖出已选 (\(count))" : "批量拖出 (\(count))",
                            theme: theme,
                            isSnapshotMode: store.isSnapshotMode
                        )
                        .help("按住直接将这 \(count) 个文件一次性拖入微信、邮件或访达")

                        Button {
                            store.copyShelfItems(urls: activeBatchURLs)
                        } label: {
                            HStack(spacing: 3.5) {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 8.5, weight: .semibold))
                                Text(hasSelection ? "复制已选" : "全部复制")
                                    .font(.system(size: 9.5, weight: .medium))
                            }
                            .foregroundStyle(theme.textSecondary)
                            .padding(.horizontal, 9)
                            .frame(height: 22)
                            .islandPillSurface(theme: theme, isActive: false)
                        }
                        .buttonStyle(IslandPressButtonStyle())
                        .help("一次性复制这 \(count) 个文件（⌘V 批量粘贴）")

                        Spacer(minLength: 4)

                        Button {
                            withAnimation(IslandPhysics.microSpring) {
                                uiState.selectedIDs.removeAll()
                                shelf.clearAll()
                            }
                        } label: {
                            Text("清空")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(uiState.isClearHovered ? IslandColors.statusCritical : theme.textTertiary)
                                .padding(.horizontal, 9)
                                .frame(height: 22)
                                .background(
                                    CapsulePillShape()
                                        .fill(uiState.isClearHovered ? IslandColors.statusCritical.opacity(0.14) : Color.clear)
                                )
                        }
                        .buttonStyle(IslandPressButtonStyle())
                        .onHover { hovering in
                            withAnimation(IslandPhysics.microSpring) {
                                uiState.isClearHovered = hovering
                            }
                        }
                    }
                    .frame(height: 22)
                }
            }

            if isDropActive && !shelf.isEmpty {
                ZStack {
                    trayShape.fill(Color.black.opacity(0.76))
                    VStack(spacing: 5) {
                        Image(systemName: "arrow.down.doc.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(theme.primaryAccent)
                        Text("松手加入暂存")
                            .font(IslandTypography.sectionTitle)
                            .foregroundStyle(theme.textPrimary)
                        Text("支持一次拖入多个文件")
                            .font(IslandTypography.micro)
                            .foregroundStyle(theme.textSecondary)
                    }
                }
                .overlay(
                    trayShape.stroke(theme.primaryAccent.opacity(0.85), style: IslandStroke.dropZoneStyle)
                )
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .modifier(
            ShelfZoneDropModifier(
                isEnabled: !store.isSnapshotMode,
                isTargeted: $uiState.isShelfDropTargeted,
                onDropURLs: { urls in
                    _ = store.handleFileDrop(urls: urls)
                }
            )
        )
        .animation(IslandPhysics.microSpring, value: isDropActive)
    }

    private func emptyDirectDropShelf(isDropActive: Bool) -> some View {
        let shape = SquircleCardShape(cornerRadius: IslandRadius.dropZone * theme.cardRadiusScale)
        return Button {
            presentStashPicker()
        } label: {
            VStack(spacing: 8) {
                EmptyStateIllustration(subject: .files, theme: theme,
                                       highlighted: isDropActive || uiState.emptyHovered)

                VStack(spacing: 3) {
                    Text(isDropActive ? "松手即可暂存" : "拖入文件或点此选取")
                        .font(IslandTypography.sectionTitle)
                        .foregroundStyle(theme.textPrimary)

                    Text("支持批量暂存和拖出")
                        .font(IslandTypography.micro)
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                shape.fill(isDropActive ? theme.surfaceTint : theme.cardFill)
            )
            .overlay {
                if isDropActive {
                    shape.stroke(theme.primaryAccent.opacity(0.85), style: IslandStroke.dropZoneStyle)
                } else {
                    shape.strokeBorder(theme.hairlineSubtle, lineWidth: IslandStroke.hairlineWidth)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(IslandPressButtonStyle(pressScaleIntensity: 0.015))
        .onHover { uiState.emptyHovered = $0 }
    }

    private func shelfRow(item: ShelfFileItem, rowHeight: CGFloat) -> some View {
        let isSelected = uiState.selectedIDs.contains(item.id)
        return ShelfFileRowView(
            item: item,
            store: store,
            theme: theme,
            rowHeight: rowHeight,
            isSelected: isSelected,
            enableDragOut: !store.isSnapshotMode,
            onToggleSelect: {
                withAnimation(IslandPhysics.microSpring) {
                    if uiState.selectedIDs.contains(item.id) {
                        uiState.selectedIDs.remove(item.id)
                    } else {
                        uiState.selectedIDs.insert(item.id)
                    }
                }
            },
            onOpen: { shelf.openItem(id: item.id) },
            onAirDrop: { store.sendShelfItemViaAirDrop(id: item.id) },
            onReveal: { shelf.revealInFinder(id: item.id) },
            onRemove: {
                withAnimation(IslandPhysics.microSpring) {
                    uiState.selectedIDs.remove(item.id)
                    shelf.removeItem(id: item.id)
                }
            }
        )
    }

    // MARK: - Actions

    private func presentStashPicker() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.prompt = "加入暂存台"
        if panel.runModal() == .OK, !panel.urls.isEmpty {
            _ = store.handleFileDrop(urls: panel.urls)
        }
    }

    private func handleAirDropHeroTap() {
        if !activeBatchURLs.isEmpty {
            _ = store.handleAirDropFiles(urls: activeBatchURLs)
            return
        }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.prompt = "隔空投送"
        if panel.runModal() == .OK, !panel.urls.isEmpty {
            _ = store.handleAirDropFiles(urls: panel.urls)
        }
    }
}

// MARK: - Native AppKit Multi-File Drag-Out Pill

private struct MultiFileDragOutPill: View {
    let urls: [URL]
    let label: String
    let theme: IslandTheme
    let isSnapshotMode: Bool

    @StateObject private var hoverState = SimpleHoverState()

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "square.stack.3d.up.fill")
                .font(.system(size: 8.5, weight: .semibold))
            Text(label)
                .font(.system(size: 9.5, weight: .semibold))
                .islandTabularNumbers()
        }
        .foregroundStyle(hoverState.isHovered ? theme.textPrimary : theme.primaryAccent)
        .padding(.horizontal, 9)
        .frame(height: 22)
        .background(
            CapsulePillShape()
                .fill(hoverState.isHovered ? theme.surfaceTint.opacity(1.35) : theme.surfaceTint)
                .overlay(
                    CapsulePillShape()
                        .strokeBorder(theme.pillBorder, lineWidth: 0.65)
                )
        )
        .overlay {
            if !isSnapshotMode && !urls.isEmpty {
                MultiFileDragSourceOverlay(urls: urls)
            }
        }
        .onHover { hovering in
            withAnimation(IslandPhysics.microSpring) {
                hoverState.isHovered = hovering
            }
        }
    }
}

private struct MultiFileDragSourceOverlay: NSViewRepresentable {
    let urls: [URL]

    func makeNSView(context: Context) -> MultiFileDragSourceNSView {
        let view = MultiFileDragSourceNSView()
        view.urls = urls
        return view
    }

    func updateNSView(_ nsView: MultiFileDragSourceNSView, context: Context) {
        nsView.urls = urls
    }
}

private final class MultiFileDragSourceNSView: NSView, NSDraggingSource {
    var urls: [URL] = []
    private var mouseDownEvent: NSEvent?

    override func mouseDown(with event: NSEvent) {
        mouseDownEvent = event
    }

    override func mouseDragged(with event: NSEvent) {
        guard let downEvent = mouseDownEvent else { return }
        let start = downEvent.locationInWindow
        let current = event.locationInWindow
        guard hypot(current.x - start.x, current.y - start.y) >= 4 else { return }

        let validURLs = urls
            .map(\.standardizedFileURL)
            .filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !validURLs.isEmpty else { return }

        mouseDownEvent = nil

        let draggingItems: [NSDraggingItem] = validURLs.enumerated().map { idx, url in
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            icon.size = NSSize(width: 32, height: 32)
            let offset = CGFloat(min(idx, 5)) * 4.0
            let frame = NSRect(x: offset, y: offset, width: 32, height: 32)
            item.setDraggingFrame(frame, contents: icon)
            return item
        }

        beginDraggingSession(with: draggingItems, event: downEvent, source: self)
    }

    func draggingSession(
        _ session: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .move, .link] : [.copy]
    }
}

// MARK: - Shelf File Row (Clean, Uncluttered, Frameless Actions at Rest)

private struct ShelfThumbnail: View {
    let item: ShelfFileItem
    let shelf: ShelfStore
    let theme: IslandTheme
    let categoryTint: Color
    let isSnapshot: Bool
    @StateObject private var state = ThumbnailState()

    var body: some View {
        // Anchor the task to a stable container, independent of which
        // placeholder, Finder icon or thumbnail is currently presented.
        ZStack { content }
            .task(id: item.id) {
                guard !isSnapshot, !Task.isCancelled else { return }
                let thumbnail = await shelf.thumbnail(for: item)
                guard !Task.isCancelled else { return }
                if let thumbnail {
                    state.thumbnail = thumbnail
                } else if FileManager.default.fileExists(atPath: item.url.path) {
                    let icon = NSWorkspace.shared.icon(forFile: item.url.path)
                    icon.size = NSSize(width: 32, height: 32)
                    state.icon = icon
                }
            }
            .onDisappear {
                state.thumbnail = nil
                state.icon = nil
            }
    }

    @ViewBuilder
    private var content: some View {
        let r = 6.5 * theme.cardRadiusScale

        if let image = state.thumbnail {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 26, height: 26)
                .clipShape(RoundedRectangle(cornerRadius: r, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: r, style: .continuous)
                        .strokeBorder(theme.hairlineMedium, lineWidth: 0.6)
                )
        } else if let image = state.icon {
            ZStack {
                RoundedRectangle(cornerRadius: r, style: .continuous)
                    .fill(theme.cardFill)
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 19, height: 19)
            }
            .frame(width: 26, height: 26)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: r, style: .continuous)
                    .fill(categoryTint.opacity(0.14))
                Image(systemName: item.symbolName)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(categoryTint)
            }
            .frame(width: 26, height: 26)
        }
    }
}

@MainActor
private final class ThumbnailState: ObservableObject {
    @Published var thumbnail: NSImage?
    @Published var icon: NSImage?
}

private struct ShelfFileRowView: View {
    let item: ShelfFileItem
    @ObservedObject var store: IslandStateStore
    let theme: IslandTheme
    let rowHeight: CGFloat
    let isSelected: Bool
    let enableDragOut: Bool
    let onToggleSelect: () -> Void
    let onOpen: () -> Void
    let onAirDrop: () -> Void
    let onReveal: () -> Void
    let onRemove: () -> Void

    @StateObject private var hoverState = ShelfRowHoverState()

    private var categoryTint: Color {
        switch item.category {
        case .document: return theme.primaryAccent
        case .image: return theme.secondaryAccent
        case .code: return theme.tertiaryAccent
        case .archive: return IslandColors.statusWarning
        case .media: return theme.secondaryAccent
        case .folder: return theme.primaryAccent
        case .other: return theme.textSecondary
        }
    }

    var body: some View {
        let rowContent = HStack(spacing: 9) {
            Button(action: onToggleSelect) {
                ZStack {
                    Circle()
                        .fill(
                            isSelected
                                ? AnyShapeStyle(theme.primaryButtonGradient)
                                : AnyShapeStyle(Color.clear)
                        )
                        .frame(width: 15, height: 15)
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    isSelected ? Color.clear : (hoverState.isRowHovered ? theme.primaryAccent.opacity(0.75) : theme.hairlineBright),
                                    lineWidth: 1.1
                                )
                        )
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(theme.primaryButtonForeground)
                    }
                }
                .contentShape(Circle().inset(by: -4))
            }
            .buttonStyle(IslandPressButtonStyle(pressScaleIntensity: 0.08))
            .help(isSelected ? "取消勾选" : "勾选用于批量发送/复制")

            ShelfThumbnail(item: item, shelf: store.shelf, theme: theme,
                           categoryTint: categoryTint, isSnapshot: store.isSnapshotMode)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(item.name)
                    .font(IslandTypography.body)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                HStack(spacing: 4) {
                    Text(item.formattedSize)
                    Text("·")
                    Text(item.relativeTimeText)
                }
                .font(IslandTypography.micro)
                .foregroundStyle(theme.textTertiary)
                .islandTabularNumbers()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(count: 2, perform: onOpen)
            .onTapGesture(count: 1, perform: onToggleSelect)

            // Frameless-at-rest inline actions (zero tiny box noise!)
            HStack(spacing: 2) {
                actionButton(
                    symbol: "dot.radiowaves.left.and.right",
                    helpText: "隔空投送此文件",
                    isHovered: hoverState.hoveredAction == .airDrop,
                    isDestructive: false,
                    action: onAirDrop
                ) { hovering in
                    hoverState.hoveredAction = hovering ? .airDrop : (hoverState.hoveredAction == .airDrop ? nil : hoverState.hoveredAction)
                }

                actionButton(
                    symbol: "folder",
                    helpText: "在访达中显示",
                    isHovered: hoverState.hoveredAction == .reveal,
                    isDestructive: false,
                    action: onReveal
                ) { hovering in
                    hoverState.hoveredAction = hovering ? .reveal : (hoverState.hoveredAction == .reveal ? nil : hoverState.hoveredAction)
                }

                actionButton(
                    symbol: "xmark",
                    helpText: "从暂存台移除",
                    isHovered: hoverState.hoveredAction == .remove,
                    isDestructive: true,
                    action: onRemove
                ) { hovering in
                    hoverState.hoveredAction = hovering ? .remove : (hoverState.hoveredAction == .remove ? nil : hoverState.hoveredAction)
                }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: rowHeight)
        .islandListRowSurface(theme: theme, isHovered: hoverState.isRowHovered, isSelected: isSelected)
        .onHover { hovering in
            withAnimation(IslandPhysics.microSpring) {
                hoverState.isRowHovered = hovering
            }
        }

        if enableDragOut {
            rowContent.onDrag {
                NSItemProvider(contentsOf: item.url) ?? NSItemProvider(object: item.url as NSURL)
            }
        } else {
            rowContent
        }
    }

    private func actionButton(
        symbol: String,
        helpText: String,
        isHovered: Bool,
        isDestructive: Bool,
        action: @escaping () -> Void,
        onHover: @escaping (Bool) -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: isDestructive ? 9.5 : 10.5, weight: .semibold))
                .foregroundStyle(
                    isHovered
                        ? (isDestructive ? IslandColors.statusCritical : theme.textPrimary)
                        : theme.textSecondary.opacity(hoverState.isRowHovered ? 0.90 : 0.58)
                )
                .islandFileActionButtonSurface(theme: theme, isHovered: isHovered, isDestructive: isDestructive)
        }
        .buttonStyle(IslandPressButtonStyle(pressScaleIntensity: 0.06))
        .help(helpText)
        .onHover(perform: onHover)
    }
}

private enum ShelfActionKind {
    case airDrop
    case reveal
    case remove
}

@MainActor
private final class ShelfTabUIState: ObservableObject {
    @Published var emptyHovered = false
    @Published var isAirDropHovered: Bool = false
    @Published var isAirDropTargeted: Bool = false
    @Published var isShelfDropTargeted: Bool = false
    @Published var isClearHovered: Bool = false
    @Published var selectedIDs: Set<UUID> = []
}

@MainActor
private final class SimpleHoverState: ObservableObject {
    @Published var isHovered: Bool = false
}

@MainActor
private final class ShelfRowHoverState: ObservableObject {
    @Published var isRowHovered: Bool = false
    @Published var hoveredAction: ShelfActionKind? = nil
}

private struct ShelfZoneDropModifier: ViewModifier {
    let isEnabled: Bool
    @Binding var isTargeted: Bool
    let onDropURLs: ([URL]) -> Void

    func body(content: Content) -> some View {
        if isEnabled {
            content.onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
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
                    guard !resolvedURLs.isEmpty else { return }
                    onDropURLs(resolvedURLs)
                }
                return true
            }
        } else {
            content
        }
    }
}
