import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// AuraIsland 1.0 persistent File Shelf + native AirDrop hub in flagship Midnight Rose:
/// - Left dual action rail: **暂存文件** (drag-in or pick) + **隔空投送** (drag-in to AirDrop directly or click to send)
/// - Real drag-out (`.onDrag`) directly to WeChat, Mail, or Finder
/// - Real macOS Finder file icons & async image thumbnails
/// - Inline 24×24 tactile buttons for AirDrop, Copy (`⌘V`), Reveal in Finder, and Remove.
public struct ShelfTabView: View {
    @ObservedObject public var store: IslandStateStore
    @StateObject private var hoverState = ShelfActionRailHoverState()

    public init(store: IslandStateStore) {
        self.store = store
    }

    private var theme: IslandTheme { .midnightRose }
    private var shelf: ShelfStore { store.shelf }
    private var isNotched: Bool { store.notchMetrics.hasNotch }

    public var body: some View {
        HStack(spacing: isNotched ? 12 : IslandSpacing.md) {
            dualDropRail
            stashedFilesColumn
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Left Dual Action Rail (暂存文件 + 隔空投送)

    private var dualDropRail: some View {
        VStack(spacing: 8) {
            stashDropCard
            airDropCard
        }
        .frame(width: isNotched ? 152 : 134)
        .frame(maxHeight: .infinity)
    }

    private var stashDropCard: some View {
        let shape = SquircleCardShape(cornerRadius: 15)
        let targeted = hoverState.isStashDropTargeted
        let highlighted = targeted || hoverState.isStashHovered

        return Button {
            presentStashPicker()
        } label: {
            HStack(spacing: 9) {
                ZStack {
                    Circle()
                        .fill(theme.primaryAccent.opacity(highlighted ? 0.26 : 0.14))
                        .frame(width: 32, height: 32)
                        .overlay(
                            Circle()
                                .strokeBorder(theme.secondaryAccent.opacity(highlighted ? 0.60 : 0.30), lineWidth: 0.75)
                        )

                    Image(systemName: targeted ? "arrow.down.doc.fill" : "tray.and.arrow.down.fill")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(highlighted ? theme.tertiaryAccent : theme.secondaryAccent)
                        .shadow(color: theme.primaryAccent.opacity(0.45), radius: 4, x: 0, y: 0)
                }

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(targeted ? "松手暂存" : "暂存文件")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)

                    Text("拖入或点击选取")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                ZStack {
                    shape.fill(highlighted ? theme.surfaceTint : IslandColors.obsidianElevated)
                    RadialGradient(
                        colors: [
                            IslandColors.roseQuartz.opacity(highlighted ? 0.20 : 0.06),
                            Color.clear
                        ],
                        center: .leading,
                        startRadius: 2,
                        endRadius: 84
                    )
                    .clipShape(shape)
                }
            )
            .overlay(
                shape.stroke(
                    highlighted ? theme.secondaryAccent.opacity(0.78) : IslandColors.hairlineMedium,
                    style: IslandStroke.dropZoneStyle
                )
            )
            .scaleEffect(targeted ? 1.025 : 1.0)
            .contentShape(shape)
        }
        .buttonStyle(IslandPressButtonStyle(pressScaleIntensity: 0.025))
        .onHover { hovering in
            withAnimation(IslandPhysics.microSpring) {
                hoverState.isStashHovered = hovering
            }
        }
        .modifier(
            ShelfZoneDropModifier(
                isEnabled: !store.isSnapshotMode,
                isTargeted: $hoverState.isStashDropTargeted,
                onDropURLs: { urls in
                    _ = store.handleFileDrop(urls: urls)
                }
            )
        )
        .animation(IslandPhysics.microSpring, value: targeted)
    }

    private var airDropCard: some View {
        let shape = SquircleCardShape(cornerRadius: 15)
        let targeted = hoverState.isAirDropTargeted
        let highlighted = targeted || hoverState.isAirDropHovered

        return Button {
            handleAirDropButtonTap()
        } label: {
            HStack(spacing: 9) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    IslandColors.roseQuartz.opacity(highlighted ? 0.32 : 0.18),
                                    IslandColors.champagneBlush.opacity(highlighted ? 0.24 : 0.10)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 32, height: 32)
                        .overlay(
                            Circle()
                                .strokeBorder(IslandColors.champagneBlush.opacity(highlighted ? 0.65 : 0.34), lineWidth: 0.75)
                        )

                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(highlighted ? IslandColors.textPrimary : IslandColors.champagneBlush)
                        .shadow(color: IslandColors.roseQuartz.opacity(0.55), radius: 5, x: 0, y: 0)
                }

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(targeted ? "松手投送" : "隔空投送")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)

                    Text(shelf.isEmpty ? "拖入或选文件" : "拖入或传已暂存")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(highlighted ? IslandColors.champagneBlush.opacity(0.88) : theme.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                ZStack {
                    shape.fill(
                        highlighted
                            ? Color(hex: 0xFF5E99, opacity: 0.16)
                            : Color(hex: 0xFFF5F8, opacity: 0.045)
                    )
                    RadialGradient(
                        colors: [
                            IslandColors.champagneBlush.opacity(highlighted ? 0.18 : 0.06),
                            IslandColors.roseQuartz.opacity(highlighted ? 0.14 : 0.04),
                            Color.clear
                        ],
                        center: .leading,
                        startRadius: 2,
                        endRadius: 90
                    )
                    .clipShape(shape)
                }
            )
            .overlay(
                shape.stroke(
                    highlighted ? IslandColors.champagneBlush.opacity(0.76) : IslandColors.roseQuartz.opacity(0.32),
                    style: IslandStroke.dropZoneStyle
                )
            )
            .scaleEffect(targeted ? 1.025 : 1.0)
            .contentShape(shape)
        }
        .buttonStyle(IslandPressButtonStyle(pressScaleIntensity: 0.025))
        .onHover { hovering in
            withAnimation(IslandPhysics.microSpring) {
                hoverState.isAirDropHovered = hovering
            }
        }
        .modifier(
            ShelfZoneDropModifier(
                isEnabled: !store.isSnapshotMode,
                isTargeted: $hoverState.isAirDropTargeted,
                onDropURLs: { urls in
                    _ = store.handleAirDropFiles(urls: urls)
                }
            )
        )
        .animation(IslandPhysics.microSpring, value: targeted)
    }

    private var stashedFilesColumn: some View {
        let rowHeight: CGFloat = isNotched ? 44 : 36
        let rowSpacing: CGFloat = isNotched ? 7 : 5

        return VStack(alignment: .leading, spacing: isNotched ? 8 : 6) {
            HStack(spacing: 6) {
                Text("文件暂存台")
                    .font(IslandTypography.caption)
                    .foregroundStyle(theme.textSecondary)

                Text("\(shelf.count)")
                    .font(IslandTypography.monoMicro)
                    .foregroundStyle(theme.secondaryAccent)
                    .padding(.horizontal, 6.5)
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

                Spacer()

                if !shelf.isEmpty {
                    Button {
                        withAnimation(IslandPhysics.microSpring) {
                            shelf.clearAll()
                        }
                    } label: {
                        Text("清空")
                            .font(IslandTypography.micro)
                            .foregroundStyle(theme.textSecondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 2.5)
                            .background(
                                CapsulePillShape()
                                    .fill(IslandColors.obsidianElevated)
                                    .overlay(
                                        CapsulePillShape()
                                            .strokeBorder(IslandColors.hairlineSubtle, lineWidth: 0.75)
                                    )
                            )
                    }
                    .buttonStyle(IslandPressButtonStyle())
                }
            }
            .frame(height: 22)

            if shelf.isEmpty {
                emptyShelfPlaceholder
            } else if store.isSnapshotMode || shelf.items.count <= 3 {
                VStack(spacing: rowSpacing) {
                    ForEach(shelf.items.prefix(3)) { item in
                        shelfRow(item: item, rowHeight: rowHeight)
                    }
                }
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: rowSpacing) {
                        ForEach(shelf.items) { item in
                            shelfRow(item: item, rowHeight: rowHeight)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func shelfRow(item: ShelfFileItem, rowHeight: CGFloat) -> some View {
        ShelfFileRowView(
            item: item,
            store: store,
            rowHeight: rowHeight,
            enableDragOut: !store.isSnapshotMode,
            onOpen: { shelf.openItem(id: item.id) },
            onAirDrop: { store.sendShelfItemViaAirDrop(id: item.id) },
            onCopy: { store.copyShelfItem(id: item.id) },
            onReveal: { shelf.revealInFinder(id: item.id) },
            onRemove: {
                withAnimation(IslandPhysics.microSpring) {
                    shelf.removeItem(id: item.id)
                }
            }
        )
    }

    private var emptyShelfPlaceholder: some View {
        VStack(spacing: 5) {
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(theme.secondaryAccent.opacity(0.65))
            Text("暂存台为空")
                .font(IslandTypography.body)
                .foregroundStyle(theme.textSecondary)
            Text("拖文件至顶部刘海，可自由选择暂存或隔空投送")
                .font(IslandTypography.micro)
                .foregroundStyle(theme.textTertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .islandCardSurface(cornerRadius: 14, isHighlighted: false)
    }

    private func presentStashPicker() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.prompt = "暂存到 AuraIsland"
        if panel.runModal() == .OK, !panel.urls.isEmpty {
            _ = store.handleFileDrop(urls: panel.urls)
        }
    }

    private func handleAirDropButtonTap() {
        if !shelf.items.isEmpty {
            let urls = shelf.items.map(\.url)
            _ = store.handleAirDropFiles(urls: urls)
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

private struct ShelfFileRowView: View {
    let item: ShelfFileItem
    @ObservedObject var store: IslandStateStore
    let rowHeight: CGFloat
    let enableDragOut: Bool
    let onOpen: () -> Void
    let onAirDrop: () -> Void
    let onCopy: () -> Void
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
        let rowContent = HStack(spacing: 10) {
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

            // Inline 24×24 tactile actions: AirDrop, Copy, Reveal in Finder, Remove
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
                    symbol: "doc.on.doc",
                    helpText: "复制文件 (⌘V 粘贴)",
                    isHovered: hoverState.hoveredAction == .copy,
                    isDestructive: false,
                    action: onCopy
                ) { hovering in
                    hoverState.hoveredAction = hovering ? .copy : (hoverState.hoveredAction == .copy ? nil : hoverState.hoveredAction)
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
        .islandCardSurface(cornerRadius: 12, isHighlighted: hoverState.isRowHovered)
        .contentShape(SquircleCardShape(cornerRadius: 12))
        .onTapGesture(perform: onOpen)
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
                .frame(width: 28, height: 28)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(IslandColors.hairlineMedium, lineWidth: 0.7)
                )
        } else if realExists {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(IslandColors.obsidianElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(IslandColors.hairlineSubtle, lineWidth: 0.7)
                    )
                Image(nsImage: store.shelf.iconImage(for: item))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
            }
            .frame(width: 28, height: 28)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(categoryTint.opacity(0.15))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(categoryTint.opacity(0.32), lineWidth: 0.7)
                    )
                Image(systemName: item.symbolName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(categoryTint)
            }
            .frame(width: 28, height: 28)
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
    case copy
    case reveal
    case remove
}

@MainActor
private final class ShelfActionRailHoverState: ObservableObject {
    @Published var isStashHovered: Bool = false
    @Published var isAirDropHovered: Bool = false
    @Published var isStashDropTargeted: Bool = false
    @Published var isAirDropTargeted: Bool = false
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
