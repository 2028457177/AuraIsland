import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// AuraIsland 1.0 File Shelf & Batch AirDrop Hub in flagship Midnight Rose:
/// - **Left Full-Height Hero Zone**: Dedicated **隔空投送 (AirDrop)** — drag 1 or multiple files here
///   to launch native macOS AirDrop immediately, or click to batch-send selected/all stashed files.
/// - **Right Direct-Drop Shelf**: The **文件暂存台** itself IS the drag-in drop zone (no redundant box!),
///   supporting multi-file drop-in, multi-select checkboxes, batch AirDrop, batch Copy (`⌘V`),
///   and true native multi-file Drag-Out (`NSDraggingSession`) straight into WeChat, Mail, or Finder.
public struct ShelfTabView: View {
    @ObservedObject public var store: IslandStateStore
    @StateObject private var uiState = ShelfTabUIState()

    public init(store: IslandStateStore) {
        self.store = store
    }

    private var theme: IslandTheme { .midnightRose }
    private var shelf: ShelfStore { store.shelf }
    private var isNotched: Bool { store.notchMetrics.hasNotch }

    /// Selected items if user checked a subset; otherwise ALL stashed items for effortless batch transfer.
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

    // MARK: - Left Full-Height Dedicated AirDrop Zone

    private var airDropHeroZone: some View {
        let shape = SquircleCardShape(cornerRadius: IslandRadius.dropZone)
        let targeted = uiState.isAirDropTargeted
        let highlighted = targeted || uiState.isAirDropHovered
        let batchCount = activeBatchItems.count

        return Button {
            handleAirDropHeroTap()
        } label: {
            VStack(spacing: 10) {
                ZStack {
                    // Subtle radar halo rings
                    Circle()
                        .strokeBorder(
                            IslandColors.roseQuartz.opacity(highlighted ? 0.28 : 0.14),
                            lineWidth: 0.75
                        )
                        .frame(width: 60, height: 60)

                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    IslandColors.roseQuartz.opacity(highlighted ? 0.34 : 0.18),
                                    IslandColors.champagneBlush.opacity(highlighted ? 0.22 : 0.10)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 44, height: 44)
                        .overlay(
                            Circle()
                                .strokeBorder(IslandColors.champagneBlush.opacity(highlighted ? 0.70 : 0.36), lineWidth: 0.8)
                        )

                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(highlighted ? IslandColors.textPrimary : IslandColors.champagneBlush)
                        .shadow(color: IslandColors.roseQuartz.opacity(0.60), radius: 6, x: 0, y: 0)
                }

                VStack(spacing: 3) {
                    Text(targeted ? "松手立即投送" : "隔空投送")
                        .font(IslandTypography.sectionTitle)
                        .foregroundStyle(theme.textPrimary)

                    Text(airDropSubtitle(batchCount: batchCount))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(highlighted ? IslandColors.champagneBlush : theme.textSecondary)
                        .lineLimit(1)
                }

                if batchCount > 0 && !targeted {
                    HStack(spacing: 4) {
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 8.5, weight: .semibold))
                        Text(hasSelection ? "发送已选 \(batchCount) 项" : "批量发送 \(batchCount) 项")
                            .font(.system(size: 9.5, weight: .semibold))
                            .islandTabularNumbers()
                    }
                    .foregroundStyle(Color(hex: 0x0A0509))
                    .padding(.horizontal, 10)
                    .frame(height: 22)
                    .background(
                        CapsulePillShape()
                            .fill(
                                LinearGradient(
                                    colors: [IslandColors.roseQuartz, IslandColors.sakuraVelvet],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                    )
                    .shadow(color: IslandColors.roseQuartz.opacity(0.35), radius: 6, x: 0, y: 2)
                }
            }
            .padding(.horizontal, 10)
            .frame(width: isNotched ? 150 : 134)
            .frame(maxHeight: .infinity)
            .background(
                ZStack {
                    shape.fill(
                        highlighted
                            ? Color(hex: 0xFF5E99, opacity: 0.16)
                            : Color(hex: 0xFFF5F8, opacity: 0.048)
                    )
                    RadialGradient(
                        colors: [
                            IslandColors.roseQuartz.opacity(highlighted ? 0.24 : 0.09),
                            IslandColors.champagneBlush.opacity(highlighted ? 0.10 : 0.03),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 4,
                        endRadius: 96
                    )
                    .clipShape(shape)
                }
            )
            .overlay(
                shape.stroke(
                    highlighted ? IslandColors.champagneBlush.opacity(0.82) : IslandColors.roseQuartz.opacity(0.34),
                    style: IslandStroke.dropZoneStyle
                )
            )
            .scaleEffect(targeted ? 1.025 : 1.0)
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

    // MARK: - Right Direct-Drop File Shelf & Batch Transfer Bar

    private var stashedFilesDirectDropArea: some View {
        let rowHeight: CGFloat = isNotched ? 42 : 36
        let rowSpacing: CGFloat = isNotched ? 6 : 5
        let isDropActive = uiState.isShelfDropTargeted
        let trayShape = SquircleCardShape(cornerRadius: 15)

        return VStack(alignment: .leading, spacing: 7) {
            // Top Header + Batch Multi-File Toolbar
            HStack(spacing: 5) {
                Text("文件暂存台")
                    .font(IslandTypography.caption)
                    .foregroundStyle(theme.textSecondary)

                Text("\(shelf.count)")
                    .font(IslandTypography.monoMicro)
                    .foregroundStyle(theme.secondaryAccent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(
                        CapsulePillShape()
                            .fill(theme.surfaceTint)
                            .overlay(
                                CapsulePillShape()
                                    .strokeBorder(theme.pillBorder, lineWidth: 0.6)
                            )
                    )
                    .islandTabularNumbers()

                // Quick "+" pick multiple files
                Button {
                    presentStashPicker()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(theme.secondaryAccent)
                        .frame(width: 20, height: 20)
                        .background(
                            Circle()
                                .fill(IslandColors.obsidianElevated)
                                .overlay(
                                    Circle()
                                        .strokeBorder(IslandColors.hairlineSubtle, lineWidth: 0.7)
                                )
                        )
                }
                .buttonStyle(IslandPressButtonStyle())
                .help("选取多个文件添加到暂存台")

                Spacer(minLength: 4)

                if !shelf.isEmpty {
                    let count = activeBatchItems.count

                    // Multi-file Drag-Out Handle (native AppKit NSDraggingSession for ALL selected/stashed files at once!)
                    MultiFileDragOutPill(
                        urls: activeBatchURLs,
                        label: hasSelection ? "拖出已选(\(count))" : "批量拖出(\(count))",
                        isSnapshotMode: store.isSnapshotMode
                    )
                    .help("按住直接将这 \(count) 个文件一次性拖入微信、邮件或访达")

                    // Batch Copy (all selected/stashed files in one ⌘V)
                    Button {
                        store.copyShelfItems(urls: activeBatchURLs)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 8.5, weight: .semibold))
                            Text("复制")
                                .font(.system(size: 9.5, weight: .medium))
                        }
                        .foregroundStyle(theme.textSecondary)
                        .padding(.horizontal, 7.5)
                        .frame(height: 21)
                        .background(
                            CapsulePillShape()
                                .fill(IslandColors.obsidianElevated)
                                .overlay(
                                    CapsulePillShape()
                                        .strokeBorder(IslandColors.hairlineSubtle, lineWidth: 0.7)
                                )
                        )
                    }
                    .buttonStyle(IslandPressButtonStyle())
                    .help("一次性复制这 \(count) 个文件（⌘V 批量粘贴）")

                    // Clear all
                    Button {
                        withAnimation(IslandPhysics.microSpring) {
                            uiState.selectedIDs.removeAll()
                            shelf.clearAll()
                        }
                    } label: {
                        Text("清空")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                            .padding(.horizontal, 7.5)
                            .frame(height: 21)
                            .background(
                                CapsulePillShape()
                                    .fill(IslandColors.obsidianElevated)
                                    .overlay(
                                        CapsulePillShape()
                                            .strokeBorder(IslandColors.hairlineSubtle, lineWidth: 0.7)
                                    )
                            )
                    }
                    .buttonStyle(IslandPressButtonStyle())
                }
            }
            .frame(height: 22)

            // Direct-drop file list or empty drop canvas
            ZStack {
                if shelf.isEmpty {
                    emptyDirectDropShelf(isDropActive: isDropActive)
                } else if store.isSnapshotMode || shelf.items.count <= 3 {
                    VStack(spacing: rowSpacing) {
                        ForEach(shelf.items.prefix(3)) { item in
                            shelfRow(item: item, rowHeight: rowHeight)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: rowSpacing) {
                            ForEach(shelf.items) { item in
                                shelfRow(item: item, rowHeight: rowHeight)
                            }
                        }
                        .padding(.bottom, 2)
                    }
                }

                // Live visual feedback overlay when dragging files directly over a non-empty shelf
                if isDropActive && !shelf.isEmpty {
                    ZStack {
                        trayShape.fill(Color(hex: 0x0A0509, opacity: 0.78))
                        VStack(spacing: 5) {
                            Image(systemName: "arrow.down.doc.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(theme.secondaryAccent)
                            Text("松手加入文件暂存台")
                                .font(IslandTypography.sectionTitle)
                                .foregroundStyle(theme.textPrimary)
                            Text("支持一次拖入多个文件")
                                .font(IslandTypography.micro)
                                .foregroundStyle(theme.textSecondary)
                        }
                    }
                    .overlay(
                        trayShape.stroke(theme.secondaryAccent.opacity(0.85), style: IslandStroke.dropZoneStyle)
                    )
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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
        let shape = SquircleCardShape(cornerRadius: 15)
        return Button {
            presentStashPicker()
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(theme.primaryAccent.opacity(isDropActive ? 0.28 : 0.13))
                        .frame(width: 36, height: 36)
                        .overlay(
                            Circle()
                                .strokeBorder(theme.secondaryAccent.opacity(isDropActive ? 0.65 : 0.28), lineWidth: 0.75)
                        )
                    Image(systemName: isDropActive ? "arrow.down.doc.fill" : "tray.and.arrow.down.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isDropActive ? theme.tertiaryAccent : theme.secondaryAccent)
                }

                Text(isDropActive ? "松手存入暂存台" : "直接将文件拖到这里暂存")
                    .font(IslandTypography.sectionTitle)
                    .foregroundStyle(theme.textPrimary)

                Text("支持一次拖入多个文件 · 或点击选取")
                    .font(IslandTypography.micro)
                    .foregroundStyle(theme.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                shape.fill(isDropActive ? theme.surfaceTint : IslandColors.obsidianElevated)
            )
            .overlay(
                shape.stroke(
                    isDropActive ? theme.secondaryAccent.opacity(0.82) : IslandColors.hairlineMedium,
                    style: IslandStroke.dropZoneStyle
                )
            )
            .contentShape(shape)
        }
        .buttonStyle(IslandPressButtonStyle(pressScaleIntensity: 0.015))
    }

    private func shelfRow(item: ShelfFileItem, rowHeight: CGFloat) -> some View {
        let isSelected = uiState.selectedIDs.contains(item.id)
        return ShelfFileRowView(
            item: item,
            store: store,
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

// MARK: - Native AppKit Multi-File Drag-Out Pill (`NSDraggingSession`)

/// Genuine macOS multi-file drag-out handle: dragging this pill initiates an AppKit `NSDraggingSession`
/// carrying ALL selected or stashed file URLs simultaneously, allowing instant batch drag-out to WeChat, Mail, or Finder.
private struct MultiFileDragOutPill: View {
    let urls: [URL]
    let label: String
    let isSnapshotMode: Bool

    @StateObject private var hoverState = SimpleHoverState()

    private var theme: IslandTheme { .midnightRose }

    var body: some View {
        let pill = HStack(spacing: 4) {
            Image(systemName: "square.stack.3d.up.fill")
                .font(.system(size: 8.5, weight: .semibold))
            Text(label)
                .font(.system(size: 9.5, weight: .semibold))
                .islandTabularNumbers()
        }
        .foregroundStyle(hoverState.isHovered ? theme.textPrimary : theme.secondaryAccent)
        .padding(.horizontal, 8)
        .frame(height: 21)
        .background(
            CapsulePillShape()
                .fill(hoverState.isHovered ? Color(hex: 0xFF5E99, opacity: 0.22) : theme.surfaceTint)
                .overlay(
                    CapsulePillShape()
                        .strokeBorder(theme.pillBorder, lineWidth: 0.7)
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
        return pill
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

// MARK: - Shelf File Row (With Multi-Select Checkbox + Single Drag-Out)

private struct ShelfFileRowView: View {
    let item: ShelfFileItem
    @ObservedObject var store: IslandStateStore
    let rowHeight: CGFloat
    let isSelected: Bool
    let enableDragOut: Bool
    let onToggleSelect: () -> Void
    let onOpen: () -> Void
    let onAirDrop: () -> Void
    let onReveal: () -> Void
    let onRemove: () -> Void

    @StateObject private var hoverState = ShelfRowHoverState()

    private var theme: IslandTheme { .midnightRose }

    private var categoryTint: Color {
        switch item.category {
        case .document: return IslandColors.sakuraVelvet
        case .image: return IslandColors.roseQuartz
        case .code: return IslandColors.champagneBlush
        case .archive: return IslandColors.statusWarning
        case .media: return Color(hex: 0xF472B6)
        case .folder: return IslandColors.sakuraVelvet
        case .other: return IslandColors.roseQuartz
        }
    }

    var body: some View {
        let rowContent = HStack(spacing: 8.5) {
            // Compact multi-select checkbox
            Button(action: onToggleSelect) {
                ZStack {
                    Circle()
                        .fill(
                            isSelected
                                ? AnyShapeStyle(LinearGradient(colors: [IslandColors.roseQuartz, IslandColors.sakuraVelvet], startPoint: .topLeading, endPoint: .bottomTrailing))
                                : AnyShapeStyle(Color.clear)
                        )
                        .frame(width: 15, height: 15)
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    isSelected ? Color.clear : (hoverState.isRowHovered ? IslandColors.roseQuartz.opacity(0.70) : IslandColors.hairlineBright),
                                    lineWidth: 1.1
                                )
                        )
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(Color(hex: 0x0A0509))
                    }
                }
                .contentShape(Circle().inset(by: -4))
            }
            .buttonStyle(IslandPressButtonStyle(pressScaleIntensity: 0.08))
            .help(isSelected ? "取消勾选" : "勾选用于批量发送/复制")

            fileThumbnailView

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

            // Inline 24×24 tactile actions: AirDrop, Reveal in Finder, Remove
            HStack(spacing: 4) {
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
        .padding(.horizontal, 9)
        .frame(height: rowHeight)
        .islandCardSurface(cornerRadius: 12, isHighlighted: isSelected || hoverState.isRowHovered)
        .contentShape(SquircleCardShape(cornerRadius: 12))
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

    @ViewBuilder
    private var fileThumbnailView: some View {
        let hasThumb = store.shelf.hasRealThumbnail(for: item)
        let realExists = !store.isSnapshotMode && FileManager.default.fileExists(atPath: item.url.path)

        if hasThumb {
            Image(nsImage: store.shelf.iconImage(for: item))
                .resizable()
                .scaledToFill()
                .frame(width: 26, height: 26)
                .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                        .strokeBorder(IslandColors.hairlineMedium, lineWidth: 0.7)
                )
        } else if realExists {
            ZStack {
                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                    .fill(IslandColors.obsidianElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                            .strokeBorder(IslandColors.hairlineSubtle, lineWidth: 0.7)
                    )
                Image(nsImage: store.shelf.iconImage(for: item))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 19, height: 19)
            }
            .frame(width: 26, height: 26)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                    .fill(categoryTint.opacity(0.15))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                            .strokeBorder(categoryTint.opacity(0.32), lineWidth: 0.7)
                    )
                Image(systemName: item.symbolName)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(categoryTint)
            }
            .frame(width: 26, height: 26)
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
                        : theme.textSecondary.opacity(0.85)
                )
                .islandFileActionButtonSurface(isHovered: isHovered, isDestructive: isDestructive)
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
    @Published var isAirDropHovered: Bool = false
    @Published var isAirDropTargeted: Bool = false
    @Published var isShelfDropTargeted: Bool = false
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
