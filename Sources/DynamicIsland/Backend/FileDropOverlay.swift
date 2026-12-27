import AppKit

/// Transparent user-space drop-receiver panel shown ONLY while an external file drag is active.
///
/// Why this exists:
/// `AuraIslandPanel` lives in `IslandOverlaySpace` (a private SkyLight space) so it stays
/// welded to the physical notch across macOS Space-swipe animations. However, macOS CoreDrag
/// (`NSDraggingDestination` / SwiftUI `.onDrop`) only hit-tests windows inside normal user Spaces.
/// By ordering this invisible drop receiver into the active user Space exclusively during a file
/// drag (and ordering it out at rest), we get BOTH rock-solid Space pinning AND 100% native
/// Finder drag-and-drop for Shelf & AirDrop with zero flicker.
@MainActor
final class FileDropOverlay {
    private final class DropPanel: NSPanel {
        override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
            frameRect
        }
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }

    private final class DropTargetView: NSView {
        var zoneResolver: ((NSPoint, CGRect) -> IslandDropZone?)?
        var onZoneChanged: ((IslandDropZone?) -> Void)?
        var onDropFiles: (([URL], IslandDropZone) -> Bool)?
        private var lastZone: IslandDropZone?

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            registerForDraggedTypes([.fileURL])
        }

        required init?(coder: NSCoder) {
            nil
        }

        override var isOpaque: Bool { false }

        override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
            updateZone(for: sender)
        }

        override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
            updateZone(for: sender)
        }

        override func draggingExited(_ sender: NSDraggingInfo?) {
            setZone(nil)
        }

        override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
            hasFileURLs(in: sender.draggingPasteboard)
        }

        override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
            let urls = readFileURLs(from: sender.draggingPasteboard)
            let localPoint = convert(sender.draggingLocation, from: nil)
            let zone = zoneResolver?(localPoint, bounds) ?? lastZone
            setZone(nil)
            guard !urls.isEmpty, let zone else { return false }
            return onDropFiles?(urls, zone) ?? false
        }

        override func concludeDragOperation(_ sender: NSDraggingInfo?) {
            setZone(nil)
        }

        private func updateZone(for sender: NSDraggingInfo) -> NSDragOperation {
            guard hasFileURLs(in: sender.draggingPasteboard) else {
                setZone(nil)
                return []
            }
            let localPoint = convert(sender.draggingLocation, from: nil)
            let zone = zoneResolver?(localPoint, bounds)
            setZone(zone)
            return zone != nil ? .copy : []
        }

        private func setZone(_ next: IslandDropZone?) {
            guard lastZone != next else { return }
            lastZone = next
            onZoneChanged?(next)
        }

        private func hasFileURLs(in pasteboard: NSPasteboard) -> Bool {
            pasteboard.canReadObject(
                forClasses: [NSURL.self],
                options: [.urlReadingFileURLsOnly: true]
            )
        }

        private func readFileURLs(from pasteboard: NSPasteboard) -> [URL] {
            (pasteboard.readObjects(
                forClasses: [NSURL.self],
                options: [.urlReadingFileURLsOnly: true]
            ) as? [URL])?.filter(\.isFileURL) ?? []
        }
    }

    private let panel: DropPanel
    private let dropView: DropTargetView

    var onZoneChanged: ((IslandDropZone?) -> Void)? {
        didSet { dropView.onZoneChanged = onZoneChanged }
    }

    var onDropFiles: (([URL], IslandDropZone) -> Bool)? {
        didSet { dropView.onDropFiles = onDropFiles }
    }

    init() {
        let panel = DropPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 6)
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = false
        panel.animationBehavior = .none

        let view = DropTargetView(frame: .zero)
        view.autoresizingMask = [.width, .height]
        panel.contentView = view

        self.panel = panel
        self.dropView = view
    }

    func show(
        panelFrame: NSRect,
        notch: HardwareNotchMetrics,
        isExpanded: Bool
    ) {
        let style: IslandPresentationStyle = isExpanded ? .expanded : .dragHover
        let dim = IslandLayout.dimensions(for: style, notch: notch)
        let targetRect = NSRect(
            x: round(panelFrame.midX - dim.width * 0.5),
            y: panelFrame.maxY - dim.height,
            width: dim.width,
            height: dim.height
        )

        dropView.zoneResolver = { point, bounds in
            guard bounds.contains(point) else { return nil }
            if isExpanded {
                // Expanded ShelfTabView: left AirDrop card, right stashed files area.
                let leadingPad = notch.hasNotch ? (dim.topEarRadius + 18) : dim.leadingPadding
                let airDropWidth: CGFloat = notch.hasNotch ? 152 : 134
                let splitX = leadingPad + airDropWidth + 6
                return point.x < splitX ? .expandedAirDrop : .expandedShelf
            } else {
                // Collapsed dragHoverBanner: left Shelf card, right AirDrop card.
                return point.x < bounds.midX ? .dragBannerShelf : .dragBannerAirDrop
            }
        }

        if panel.frame != targetRect {
            panel.setFrame(targetRect, display: false, animate: false)
        }
        if !panel.isVisible {
            panel.orderFrontRegardless()
        }
    }

    func hide() {
        onZoneChanged?(nil)
        if panel.isVisible {
            panel.orderOut(nil)
        }
    }
}
