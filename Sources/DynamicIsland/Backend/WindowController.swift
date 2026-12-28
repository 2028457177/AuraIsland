import AppKit
import Carbon
import Combine
import SwiftUI

// MARK: - Dynamic Hardware Notch Measurement

public extension HardwareNotchMetrics {
    /// Dynamically measures the active screen's real physical notch using AppKit's
    /// `safeAreaInsets.top`, `auxiliaryTopLeftArea`, and `auxiliaryTopRightArea`.
    @MainActor
    static func measure(screen: NSScreen) -> HardwareNotchMetrics {
        let safeTop = screen.safeAreaInsets.top
        let menuBarH = max(24, screen.frame.maxY - screen.visibleFrame.maxY)

        guard safeTop > 0 else {
            return HardwareNotchMetrics(
                width: 0,
                height: 0,
                menuBarHeight: menuBarH,
                hasNotch: false,
                cameraSafeWidth: 0
            )
        }

        let measuredWidth: CGFloat
        if let auxLeft = screen.auxiliaryTopLeftArea,
           let auxRight = screen.auxiliaryTopRightArea {
            let rawNotchWidth = screen.frame.width - auxLeft.width - auxRight.width
            // Guard against unexpected scaling edge cases while preserving exact measurements (e.g. 185.0pt on MBA M5)
            measuredWidth = (rawNotchWidth >= 100 && rawNotchWidth <= 360) ? rawNotchWidth : 185.0
        } else {
            measuredWidth = 185.0
        }

        return HardwareNotchMetrics(
            width: measuredWidth,
            height: safeTop,
            menuBarHeight: max(menuBarH, safeTop),
            hasNotch: true,
            cameraSafeWidth: measuredWidth + 20.0
        )
    }
}

// MARK: - Carbon Global Hotkey (⌥ + Space, Zero Accessibility Permission Needed)

private final class GlobalHotKeyRegistrar: @unchecked Sendable {
    private static let hotKeySignature: OSType = 0x41555241 // 'AURA'
    private static let hotKeyID: UInt32 = 1

    private let lock = NSLock()
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private let onTrigger: @MainActor @Sendable () -> Void

    init(onTrigger: @escaping @MainActor @Sendable () -> Void) {
        self.onTrigger = onTrigger
    }

    deinit {
        unregister()
    }

    func registerOptionSpace() {
        lock.lock()
        defer { lock.unlock() }
        guard hotKeyRef == nil else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let handlerStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let event, let userData else {
                    return OSStatus(eventNotHandledErr)
                }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr,
                      hotKeyID.signature == GlobalHotKeyRegistrar.hotKeySignature,
                      hotKeyID.id == GlobalHotKeyRegistrar.hotKeyID
                else {
                    return OSStatus(eventNotHandledErr)
                }

                let registrar = Unmanaged<GlobalHotKeyRegistrar>.fromOpaque(userData).takeUnretainedValue()
                registrar.fire()
                return noErr
            },
            1,
            &eventType,
            selfPtr,
            &eventHandlerRef
        )

        guard handlerStatus == noErr else { return }

        let keyID = EventHotKeyID(signature: Self.hotKeySignature, id: Self.hotKeyID)
        let registerStatus = RegisterEventHotKey(
            UInt32(kVK_Space),
            UInt32(optionKey),
            keyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )

        if registerStatus != noErr {
            if let handler = eventHandlerRef {
                RemoveEventHandler(handler)
                eventHandlerRef = nil
            }
            hotKeyRef = nil
        }
    }

    func unregister() {
        lock.lock()
        defer { lock.unlock() }
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
    }

    private func fire() {
        let callback = onTrigger
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                callback()
            }
        } else {
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    callback()
                }
            }
        }
    }
}

// MARK: - Borderless Floating Island Panel (True WindowServer Click-Through)

public final class AuraIslandPanel: NSPanel {
    var handleScroll: ((NSEvent) -> Bool)?

    public override func sendEvent(_ event: NSEvent) {
        if event.type == .scrollWheel, handleScroll?(event) == true { return }
        super.sendEvent(event)
    }

    public init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        // Sit reliably above the macOS menu bar and hardware notch boundary without covering system screen savers.
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 5)
        collectionBehavior = [
            .canJoinAllSpaces,
            .canJoinAllApplications,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        // Default to true: WindowServer passes 100% of clicks through the transparent 680x372 canvas
        // to underlying apps until the pointer enters the strictly visible island silhouette.
        ignoresMouseEvents = true
        acceptsMouseMovedEvents = true
        animationBehavior = .none
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
    }

    /// Critical AppKit override: prevents macOS from pushing the panel down below the menu bar (`visibleFrame.maxY`),
    /// allowing the island's top edge to sit 100% flush with `screen.frame.maxY` and fuse seamlessly into the hardware notch.
    public override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    /// Allow keyboard focus ONLY while actively typing inside the To-Do quick-add field;
    /// stays `false` otherwise so AuraIsland never steals focus from active apps.
    public var allowKeyFocus: Bool = false

    public override var canBecomeKey: Bool { allowKeyFocus }
    public override var canBecomeMain: Bool { false }
}

// MARK: - Precision Click-Through Hosting View

public final class IslandHitTestHostingView<Content: View>: NSHostingView<Content> {
    /// Active interactive silhouette size anchored at top-center of the hosting canvas.
    public var interactiveSize: CGSize = IslandLayout.collapsed.size
    /// Minimum notch footprint so hovering the physical camera notch always wakes the island.
    public var minimumNotchSize: CGSize = .zero
    /// Tight resting hit slop around the pill/notch for accurate hover entry without snagging nearby menu items.
    public var hitSlop: CGFloat = 6

    /// Strictly visible island rect in view coordinates (zero extra slop).
    public var strictVisibleRect: NSRect {
        let width = min(bounds.width, max(interactiveSize.width, minimumNotchSize.width))
        let height = min(bounds.height, max(interactiveSize.height, minimumNotchSize.height))
        let originX = (bounds.width - width) * 0.5
        let originY = bounds.maxY - height
        return NSRect(x: originX, y: originY, width: width, height: height)
    }

    public var activeHitRect: NSRect {
        let targetW = max(interactiveSize.width, minimumNotchSize.width)
        let targetH = max(interactiveSize.height, minimumNotchSize.height)
        let width = min(bounds.width, targetW + hitSlop * 2)
        let height = min(bounds.height, targetH + hitSlop)
        let originX = (bounds.width - width) * 0.5
        // AppKit coordinates are bottom-up, so the physical screen top edge is at bounds.maxY.
        let originY = bounds.maxY - height
        return NSRect(x: originX, y: originY, width: width, height: height)
    }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        guard strictVisibleRect.insetBy(dx: -2, dy: -2).contains(point) else {
            return nil
        }
        return super.hitTest(point)
    }

    public override var isOpaque: Bool { false }
}

// MARK: - IslandWindowController

@MainActor
public final class IslandWindowController {
    /// Default generous canvas size ensuring wider notch-adapted expanded island + floating HUD + drop shadow never clip.
    public static let minimumNotchCanvasSize = IslandLayout.panelCanvasSize

    public let panel: AuraIslandPanel
    public let store: IslandStateStore
    public let canvasSize: CGSize

    private let hostingView: IslandHitTestHostingView<AnyView>
    private var hotKeyRegistrar: GlobalHotKeyRegistrar?
    private var cancellables: Set<AnyCancellable> = []
    private var globalEventMonitor: Any?
    private var localEventMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private var overlay: IslandOverlaySpace?
    private let fileDropOverlay = FileDropOverlay()
    private var spaceObserver: NSObjectProtocol?
    private var dragFinishTask: Task<Void, Never>?
    private var lastTrackedHoverInside: Bool = false
    private var isLocalDragActive: Bool = false
    private var didObserveGlobalDrag: Bool = false
    private var isDisplayActive: Bool = true
    private var lastDragPasteboardCheckUptime: TimeInterval = 0

    // Cached screen-space geometry updated on panel resize / interactive size change
    // to avoid repeated AppKit ObjC bounds/frame queries on every 120Hz global mouse move.
    private var cachedPanelFrame: NSRect = .zero
    private var cachedStrictVisibleRect: NSRect = .zero
    private var cachedActiveHitRect: NSRect = .zero

    // Only mouse-up consumes the drag pasteboard. Leaving the wake zone hides
    // the targets, but re-entering with the button held uses the same changeCount.
    private var baselineDragChangeCount: Int = NSPasteboard(name: .drag).changeCount
    private var lastDragPasteboardChangeCount: Int?
    private var lastDragContainsFiles: Bool = false

    public init<Content: View>(
        store: IslandStateStore,
        canvasSize: CGSize? = nil,
        @ViewBuilder rootView: () -> Content
    ) {
        self.store = store
        let resolvedCanvas = canvasSize ?? CGSize(
            width: max(IslandLayout.panelCanvasSize.width, Self.minimumNotchCanvasSize.width),
            height: max(IslandLayout.panelCanvasSize.height, Self.minimumNotchCanvasSize.height)
        )
        self.canvasSize = resolvedCanvas

        let initialRect = NSRect(origin: .zero, size: resolvedCanvas)
        self.panel = AuraIslandPanel(contentRect: initialRect)
        self.hostingView = IslandHitTestHostingView(rootView: AnyView(rootView()))
        self.hostingView.sizingOptions = []
        self.hostingView.frame = initialRect
        self.hostingView.autoresizingMask = [.width, .height]
        self.hostingView.interactiveSize = computeInteractiveSize()
        self.hostingView.minimumNotchSize = CGSize(
            width: store.notchMetrics.width,
            height: store.notchMetrics.height
        )

        self.panel.contentView = self.hostingView
        self.panel.handleScroll = { [weak self] event in
            guard let self else { return false }
            let store = self.store
            guard store.mode == .expanded, !store.isEditingTodo, !store.isDraggingFile,
                  !self.isLocalDragActive, event.hasPreciseScrollingDeltas,
                  event.modifierFlags.intersection([.shift, .control, .option, .command]).isEmpty,
                  self.hostingView.strictVisibleRect.contains(event.locationInWindow)
            else {
                store.tabSwipe.reset()
                return false
            }
            return store.tabSwipe.handle(
                phase: event.phase, momentum: event.momentumPhase,
                dx: event.scrollingDeltaX, dy: event.scrollingDeltaY, tab: store.activeTab,
                select: store.selectTab
            )
        }
        positionPanelOnActiveScreen()
        wireFileDropOverlay()
        bindStoreGeometry()
        installEventMonitors()
        installDisplayObservers()
        installGlobalHotKey()
        updateMousePassthrough()
    }

    deinit {
        dragFinishTask?.cancel()
        if let globalEventMonitor {
            NSEvent.removeMonitor(globalEventMonitor)
        }
        if let localEventMonitor {
            NSEvent.removeMonitor(localEventMonitor)
        }
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        if let spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver)
        }
    }

    // MARK: - Display Sleep / Lock Lifecycle

    /// Suspends global/local NSEvent monitors while the display is asleep or locked
    /// so external pointer jitter cannot wake the process.
    public func setDisplayActive(_ active: Bool) {
        guard isDisplayActive != active else { return }
        isDisplayActive = active
        if active {
            installEventMonitors()
            syncCachedGeometry()
            updateMousePassthrough()
        } else {
            removeEventMonitors()
            dragFinishTask?.cancel()
            dragFinishTask = nil
            didObserveGlobalDrag = false
            isLocalDragActive = false
            lastDragPasteboardCheckUptime = 0
            fileDropOverlay.hide()
            panel.ignoresMouseEvents = true
        }
    }

    // MARK: - Visibility & Positioning

    public func show() {
        positionPanelOnActiveScreen()
        panel.orderFrontRegardless()
        if overlay == nil { overlay = IslandOverlaySpace(panel: panel) }
        updateMousePassthrough()
    }

    public func hide() {
        dragFinishTask?.cancel()
        dragFinishTask = nil
        fileDropOverlay.hide()
        panel.ignoresMouseEvents = true
        panel.orderOut(nil)
        overlay = nil
    }

    public func reposition() {
        positionPanelOnActiveScreen()
        updateMousePassthrough()
    }

    public func updateInteractiveSize(_ size: CGSize) {
        hostingView.interactiveSize = size
        syncCachedGeometry()
        updateMousePassthrough()
    }

    public func teardown() {
        dragFinishTask?.cancel()
        dragFinishTask = nil
        panel.ignoresMouseEvents = true
        hotKeyRegistrar?.unregister()
        hotKeyRegistrar = nil
        removeEventMonitors()
        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
            screenObserver = nil
        }
        if let observer = spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            spaceObserver = nil
        }
        hide()
    }

    // MARK: - WindowServer Click-Through Management

    private func syncCachedGeometry() {
        let frame = panel.frame
        cachedPanelFrame = frame

        let strictLocal = hostingView.strictVisibleRect
        cachedStrictVisibleRect = NSRect(
            x: frame.origin.x + strictLocal.origin.x,
            y: frame.origin.y + strictLocal.origin.y,
            width: strictLocal.width,
            height: strictLocal.height
        )

        let activeLocal = hostingView.activeHitRect
        cachedActiveHitRect = NSRect(
            x: frame.origin.x + activeLocal.origin.x,
            y: frame.origin.y + activeLocal.origin.y,
            width: activeLocal.width,
            height: activeLocal.height
        )
    }

    /// Strictly visible obsidian island bounds in screen coordinates (no hysteresis padding).
    private func strictVisibleIslandRect() -> NSRect {
        cachedStrictVisibleRect
    }

    /// Toggles `panel.ignoresMouseEvents` instantaneously at the WindowServer level:
    /// `false` ONLY when the pointer is strictly inside the visible island silhouette or dragging a file,
    /// `true` immediately the instant the pointer leaves by 1px (never waiting for collapse debounce).
    private func updateMousePassthrough(for mouseLocation: NSPoint = NSEvent.mouseLocation) {
        let visibleRect = cachedStrictVisibleRect
        let captureRect = NSRect(
            x: visibleRect.origin.x,
            y: visibleRect.origin.y,
            width: visibleRect.width,
            height: visibleRect.height + 2
        )
        let shouldCaptureMouse = store.isDraggingFile || isLocalDragActive || store.isEditingTodo || captureRect.contains(mouseLocation)
        let shouldIgnore = !shouldCaptureMouse
        if panel.ignoresMouseEvents != shouldIgnore {
            panel.ignoresMouseEvents = shouldIgnore
        }
    }

    // MARK: - Active Screen Anchor (Physical Notch & External Display Compatible)

    private func positionPanelOnActiveScreen() {
        guard let screen = preferredScreen() else { return }

        let measured = HardwareNotchMetrics.measure(screen: screen)
        if store.notchMetrics != measured {
            store.notchMetrics = measured
        }
        hostingView.minimumNotchSize = CGSize(width: measured.width, height: measured.height)
        hostingView.interactiveSize = computeInteractiveSize()

        // Keep the transparent hosting panel permanently at `canvasSize` so expanding
        // after resting never triggers a mid-animation AppKit `setFrame` backing-store flash.
        let frame = NSRect(
            x: round(screen.frame.midX - canvasSize.width / 2),
            y: screen.frame.maxY - canvasSize.height,
            width: canvasSize.width,
            height: canvasSize.height
        )
        if frame != panel.frame {
            panel.setFrame(frame, display: false, animate: false)
        }
        syncCachedGeometry()
    }

    private func preferredScreen() -> NSScreen? {
        let screens = NSScreen.screens
        return screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? screens.first
    }

    private func activeIslandScreenRect() -> NSRect {
        cachedActiveHitRect
    }

    // MARK: - Global HotKey (⌥ + Space)

    private func installGlobalHotKey() {
        let registrar = GlobalHotKeyRegistrar { [weak self] in
            guard let self else { return }
            self.store.toggleExpanded()
            self.updateMousePassthrough()
        }
        registrar.registerOptionSpace()
        self.hotKeyRegistrar = registrar
    }

    // MARK: - Store & Event Wiring

    private func computeInteractiveSize(
        mode: IslandMode? = nil,
        hud: TransientHUDItem?? = nil,
        isDragging: Bool? = nil,
        metrics: HardwareNotchMetrics? = nil,
        hasActivity: Bool? = nil
    ) -> CGSize {
        let resolvedMode = mode ?? store.mode
        let resolvedHUD: TransientHUDItem? = hud ?? store.transientHUD
        let resolvedDragging = isDragging ?? store.isDraggingFile
        let resolvedMetrics = metrics ?? store.notchMetrics
        let resolvedActivity = hasActivity ?? store.hasCollapsedActivity

        let style: IslandPresentationStyle
        if resolvedMode == .expanded {
            style = .expanded
        } else if resolvedDragging {
            style = .dragHover
        } else if resolvedHUD != nil && resolvedMode == .collapsed {
            style = .transientHUD
        } else {
            switch resolvedMode {
            case .collapsed:
                style = resolvedActivity ? .collapsedActive : .collapsedIdle
            case .peek:
                style = .peek
            case .expanded:
                style = .expanded
            }
        }

        return IslandLayout.dimensions(for: style, notch: resolvedMetrics).size
    }

    private func wireFileDropOverlay() {
        fileDropOverlay.onZoneChanged = { [weak self] zone in
            guard let self, self.store.activeDropZone != zone else { return }
            withAnimation(IslandPhysics.microSpring) {
                self.store.activeDropZone = zone
            }
        }
        fileDropOverlay.onDropFiles = { [weak self] urls, zone in
            guard let self else { return false }
            self.dragFinishTask?.cancel()
            self.dragFinishTask = nil
            self.didObserveGlobalDrag = false
            self.lastDragPasteboardCheckUptime = 0
            self.baselineDragChangeCount = NSPasteboard(name: .drag).changeCount
            self.lastDragPasteboardChangeCount = nil
            self.lastDragContainsFiles = false
            self.fileDropOverlay.hide()

            let accepted: Bool
            switch zone {
            case .dragBannerShelf, .expandedShelf:
                accepted = self.store.handleFileDrop(urls: urls)
                if accepted && self.store.mode == .expanded {
                    self.store.selectTab(.shelf)
                }
            case .dragBannerAirDrop, .expandedAirDrop:
                accepted = self.store.handleAirDropFiles(urls: urls)
            }
            self.updateMousePassthrough()
            return accepted
        }
    }

    private func syncFileDropOverlay(isDragging: Bool, mode: IslandMode, metrics: HardwareNotchMetrics) {
        guard isDragging, panel.isVisible else {
            fileDropOverlay.hide()
            return
        }
        fileDropOverlay.show(
            panelFrame: cachedPanelFrame,
            notch: metrics,
            isExpanded: mode == .expanded
        )
    }

    private func bindStoreGeometry() {
        store.$mode
            .combineLatest(store.$transientHUD, store.$isDraggingFile, store.$notchMetrics)
            .sink { [weak self] mode, hud, isDragging, metrics in
                guard let self else { return }
                // Synchronously lock interactiveSize to target mode dimensions using emitted willSet values
                // so mid-animation hover tracking never drops out or lags behind by one transition.
                let nextMinSize = CGSize(width: metrics.width, height: metrics.height)
                if self.hostingView.minimumNotchSize != nextMinSize {
                    self.hostingView.minimumNotchSize = nextMinSize
                }
                let nextInteractiveSize = self.computeInteractiveSize(
                    mode: mode,
                    hud: .some(hud),
                    isDragging: isDragging,
                    metrics: metrics
                )
                if self.hostingView.interactiveSize != nextInteractiveSize {
                    self.hostingView.interactiveSize = nextInteractiveSize
                }
                self.syncCachedGeometry()
                self.syncFileDropOverlay(isDragging: isDragging, mode: mode, metrics: metrics)
                self.updateMousePassthrough()
            }
            .store(in: &cancellables)

        store.media.$isPlaying
            .combineLatest(store.media.$hasActiveTrack, store.shelf.$items)
            .sink { [weak self] isPlaying, hasActiveTrack, shelfItems in
                guard let self else { return }
                let hasActivity = (hasActiveTrack && isPlaying)
                    || !shelfItems.isEmpty
                let nextInteractiveSize = self.computeInteractiveSize(hasActivity: hasActivity)
                guard self.hostingView.interactiveSize != nextInteractiveSize else { return }
                self.hostingView.interactiveSize = nextInteractiveSize
                self.syncCachedGeometry()
                self.updateMousePassthrough()
            }
            .store(in: &cancellables)

        store.$isEditingTodo
            .removeDuplicates()
            .sink { [weak self] isEditing in
                guard let self else { return }
                self.panel.allowKeyFocus = isEditing
                if isEditing {
                    self.panel.ignoresMouseEvents = false
                    NSApp.activate(ignoringOtherApps: true)
                    self.panel.makeKeyAndOrderFront(nil)
                } else {
                    self.panel.resignKey()
                    self.updateMousePassthrough()
                }
            }
            .store(in: &cancellables)
    }

    @inline(__always)
    private nonisolated static func runOnMainActor(_ work: @escaping @MainActor @Sendable () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated(work)
        } else {
            DispatchQueue.main.async {
                MainActor.assumeIsolated(work)
            }
        }
    }

    private func installEventMonitors() {
        removeEventMonitors()

        // Consolidate all global event subscriptions into one WindowServer monitor.
        globalEventMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDown, .rightMouseDown, .leftMouseDragged, .leftMouseUp]
        ) { [weak self] event in
            let type = event.type
            let screenLocation = event.window == nil ? event.locationInWindow : NSEvent.mouseLocation
            Self.runOnMainActor {
                guard let self else { return }
                switch type {
                case .mouseMoved:
                    self.handlePointerHoverTracking(at: screenLocation)
                case .leftMouseDown, .rightMouseDown:
                    self.handleOutsideClickIfNeeded(at: screenLocation)
                case .leftMouseDragged:
                    self.handleGlobalDragEvent(at: screenLocation)
                case .leftMouseUp:
                    self.finishDrag()
                default:
                    break
                }
            }
        }

        // Consolidate local monitors into a single hook.
        localEventMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDown, .rightMouseDown, .leftMouseUp]
        ) { [weak self] event in
            let type = event.type
            Self.runOnMainActor {
                guard let self else { return }
                switch type {
                case .mouseMoved:
                    self.handlePointerHoverTracking(at: NSEvent.mouseLocation)
                case .leftMouseDown:
                    self.store.tabSwipe.reset()
                    self.isLocalDragActive = true
                    self.handleOutsideClickIfNeeded(at: NSEvent.mouseLocation)
                case .rightMouseDown:
                    self.handleOutsideClickIfNeeded(at: NSEvent.mouseLocation)
                case .leftMouseUp:
                    self.finishDrag()
                default:
                    break
                }
            }
            return event
        }
    }

    private func removeEventMonitors() {
        if let monitor = globalEventMonitor {
            NSEvent.removeMonitor(monitor)
            globalEventMonitor = nil
        }
        if let monitor = localEventMonitor {
            NSEvent.removeMonitor(monitor)
            localEventMonitor = nil
        }
    }

    private func handlePointerHoverTracking(at mouse: NSPoint) {
        // Fast-path: when settled in collapsed mode with click-through enabled and no active drag/edit,
        // ignore all global pointer movement well below the 33.5pt notch strip (>95% of desktop mouse events).
        if store.mode == .collapsed &&
            !lastTrackedHoverInside &&
            panel.ignoresMouseEvents &&
            !store.isDraggingFile &&
            !isLocalDragActive &&
            !store.isEditingTodo &&
            mouse.y < cachedPanelFrame.maxY - 64 {
            return
        }

        // 1. Instant WindowServer passthrough check against strictly visible island rect (zero hysteresis delay).
        updateMousePassthrough(for: mouse)

        // 2. Smooth hover enter/exit tracking with asymmetric hysteresis to prevent edge chatter.
        // When a passive transient HUD toast is showing in collapsed mode (e.g. AirDrop / Charging),
        // do not treat the expanded toast body as a hover-expand trigger zone.
        let isCollapsedPassiveHUD = (store.mode == .collapsed && store.transientHUD != nil && !store.isDraggingFile)
        let baseRect: NSRect
        if isCollapsedPassiveHUD {
            let notchW = max(store.notchMetrics.width, 185)
            let notchH = max(store.notchMetrics.height, 33.5)
            baseRect = NSRect(
                x: cachedPanelFrame.midX - notchW * 0.5,
                y: cachedPanelFrame.maxY - notchH,
                width: notchW,
                height: notchH
            )
        } else {
            baseRect = activeIslandScreenRect()
        }

        let isOpenOrHovering = lastTrackedHoverInside || store.mode != .collapsed
        let horizontalPad: CGFloat = (isOpenOrHovering && !isCollapsedPassiveHUD) ? 16 : 0
        let bottomPad: CGFloat = (isOpenOrHovering && !isCollapsedPassiveHUD) ? 16 : 0

        let hoverRect = NSRect(
            x: baseRect.origin.x - horizontalPad,
            y: baseRect.origin.y - bottomPad,
            width: baseRect.width + horizontalPad * 2,
            height: baseRect.height + bottomPad + 4
        )
        let inside = hoverRect.contains(mouse)
        if inside != lastTrackedHoverInside {
            if !inside { store.tabSwipe.reset() }
            lastTrackedHoverInside = inside
            store.handleHoverChanged(inside)
        }
    }

    private func handleOutsideClickIfNeeded(at clickPoint: NSPoint) {
        if store.mode == .collapsed &&
            !store.isEditingTodo &&
            panel.ignoresMouseEvents &&
            !store.isDraggingFile &&
            !isLocalDragActive &&
            clickPoint.y < cachedPanelFrame.maxY - 64 {
            return
        }

        let islandRect = strictVisibleIslandRect().insetBy(dx: -4, dy: -4)

        if store.isEditingTodo && !islandRect.contains(clickPoint) {
            store.setEditingTodo(false)
        }

        updateMousePassthrough(for: clickPoint)

        guard store.mode != .collapsed, !store.isPinned else { return }
        if !islandRect.contains(clickPoint) {
            lastTrackedHoverInside = false
            store.collapse()
            updateMousePassthrough(for: clickPoint)
        }
    }

    private func finishDrag() {
        let hadLocalDrag = isLocalDragActive
        let hadGlobalDrag = didObserveGlobalDrag
        let wasDraggingFile = store.isDraggingFile

        if hadLocalDrag {
            isLocalDragActive = false
            store.notifyMouseReleased()
        }
        guard hadLocalDrag || hadGlobalDrag || wasDraggingFile else { return }

        if hadGlobalDrag || wasDraggingFile {
            didObserveGlobalDrag = false
            lastDragPasteboardCheckUptime = 0
            baselineDragChangeCount = NSPasteboard(name: .drag).changeCount
            lastDragPasteboardChangeCount = nil
            lastDragContainsFiles = false
            if wasDraggingFile {
                // Keep the drop target alive briefly after mouse-up so macOS CoreDrag's
                // asynchronous `performDragOperation` IPC can land before the tray retracts.
                dragFinishTask?.cancel()
                dragFinishTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 180_000_000)
                    guard !Task.isCancelled, let self else { return }
                    self.dragFinishTask = nil
                    if self.store.isDraggingFile {
                        self.store.handleFileDragChanged(false)
                    }
                    self.updateMousePassthrough()
                }
                return
            }
        }
        updateMousePassthrough()
    }

    private func handleGlobalDragEvent(at mouse: NSPoint) {
        guard !isLocalDragActive else { return }
        dragFinishTask?.cancel()
        dragFinishTask = nil
        didObserveGlobalDrag = true
        // Reject both horizontal and vertical misses before any pasteboard IPC.
        let wakeWidth = max(510, store.notchMetrics.cameraSafeWidth + 305)
        let wakeHeight = max(148, store.notchMetrics.height + 114)
        var wakeZone = NSRect(
            x: cachedPanelFrame.midX - wakeWidth * 0.5,
            y: cachedPanelFrame.maxY - wakeHeight,
            width: wakeWidth,
            height: wakeHeight + 4
        )
        if store.mode == .expanded {
            wakeZone = wakeZone.union(cachedStrictVisibleRect.insetBy(dx: -20, dy: -20))
        }
        guard wakeZone.contains(mouse) else {
            if store.isDraggingFile {
                store.handleFileDragChanged(false)
                updateMousePassthrough(for: mouse)
            }
            return
        }

        // If we already confirmed this active drag carries files, skip repeated pasteboard XPC
        // while the pointer moves inside `wakeZone`.
        if store.isDraggingFile && lastDragContainsFiles {
            return
        }

        // Throttle `.drag` pasteboard XPC during 120Hz non-file drags (e.g. moving window titlebars
        // or browser tabs near the top bezel) to at most once every 150ms.
        let now = ProcessInfo.processInfo.systemUptime
        if (now - lastDragPasteboardCheckUptime) < 0.15 {
            return
        }
        lastDragPasteboardCheckUptime = now

        // Only wake if `NSPasteboard(name: .drag).changeCount` ACTUALLY incremented since the last completed drag!
        // Normal window moves, text selections, and scrollbar drags never increment `.drag` changeCount,
        // completely preventing stale file URLs from an earlier drag from triggering false popups.
        let pasteboard = NSPasteboard(name: .drag)
        let currentChangeCount = pasteboard.changeCount
        guard currentChangeCount != baselineDragChangeCount else {
            if store.isDraggingFile {
                store.handleFileDragChanged(false)
                updateMousePassthrough(for: mouse)
            }
            return
        }

        let hasFiles: Bool
        if lastDragPasteboardChangeCount == currentChangeCount {
            hasFiles = lastDragContainsFiles
        } else {
            hasFiles = pasteboard.canReadObject(
                forClasses: [NSURL.self],
                options: [.urlReadingFileURLsOnly: true]
            )
            lastDragPasteboardChangeCount = currentChangeCount
            lastDragContainsFiles = hasFiles
        }

        guard hasFiles else {
            if store.isDraggingFile {
                store.handleFileDragChanged(false)
                updateMousePassthrough(for: mouse)
            }
            return
        }

        if !store.isDraggingFile {
            store.handleFileDragChanged(true)
            updateMousePassthrough(for: mouse)
        }
    }

    private func installDisplayObservers() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Self.runOnMainActor { [weak self] in
                self?.positionPanelOnActiveScreen()
                self?.updateMousePassthrough()
            }
        }

        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Self.runOnMainActor { [weak self] in
                guard let self, self.panel.isVisible else { return }
                if self.overlay == nil {
                    self.positionPanelOnActiveScreen()
                    self.panel.orderFrontRegardless()
                }
                self.updateMousePassthrough()
            }
        }
    }
}
