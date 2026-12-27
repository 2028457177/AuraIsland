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
    private var globalClickMonitor: Any?
    private var localClickMonitor: Any?
    private var localMouseUpMonitor: Any?
    private var globalMouseMoveMonitor: Any?
    private var localMouseMoveMonitor: Any?
    private var dragWakeMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private var spaceObserver: NSObjectProtocol?
    private var collapsedIdleCleanupTask: Task<Void, Never>?
    private var lastTrackedHoverInside: Bool = false
    private var isLocalDragActive: Bool = false

    // Baseline & cached drag pasteboard changeCounts:
    // macOS never clears `NSPasteboard(name: .drag)` after a file drop; comparing against
    // `baselineDragChangeCount` guarantees normal window drags / text selections NEVER falsely wake the file tray.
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

        let size = store.mode == .collapsed && store.transientHUD == nil && !store.isDraggingFile
            ? Self.restingCanvas(notch: store.notchMetrics, limit: resolvedCanvas) : resolvedCanvas
        let initialRect = NSRect(origin: .zero, size: size)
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
        self.baselineDragChangeCount = NSPasteboard(name: .drag).changeCount

        positionPanelOnActiveScreen()
        bindStoreGeometry()
        installEventMonitors()
        installDisplayObservers()
        installGlobalHotKey()
        updateMousePassthrough()
    }

    deinit {
        collapsedIdleCleanupTask?.cancel()
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
        }
        if let localClickMonitor {
            NSEvent.removeMonitor(localClickMonitor)
        }
        if let localMouseUpMonitor {
            NSEvent.removeMonitor(localMouseUpMonitor)
        }
        if let globalMouseMoveMonitor {
            NSEvent.removeMonitor(globalMouseMoveMonitor)
        }
        if let localMouseMoveMonitor {
            NSEvent.removeMonitor(localMouseMoveMonitor)
        }
        if let dragWakeMonitor {
            NSEvent.removeMonitor(dragWakeMonitor)
        }
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        if let spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver)
        }
    }

    // MARK: - Visibility & Positioning

    public func show() {
        positionPanelOnActiveScreen()
        panel.orderFrontRegardless()
        updateMousePassthrough()
    }

    public func hide() {
        panel.ignoresMouseEvents = true
        panel.orderOut(nil)
    }

    public func reposition() {
        positionPanelOnActiveScreen()
        updateMousePassthrough()
    }

    public func updateInteractiveSize(_ size: CGSize) {
        hostingView.interactiveSize = size
        updateMousePassthrough()
    }

    public func teardown() {
        panel.ignoresMouseEvents = true
        collapsedIdleCleanupTask?.cancel()
        collapsedIdleCleanupTask = nil
        hotKeyRegistrar?.unregister()
        hotKeyRegistrar = nil

        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
            globalClickMonitor = nil
        }
        if let monitor = localClickMonitor {
            NSEvent.removeMonitor(monitor)
            localClickMonitor = nil
        }
        if let monitor = localMouseUpMonitor {
            NSEvent.removeMonitor(monitor)
            localMouseUpMonitor = nil
        }
        if let monitor = globalMouseMoveMonitor {
            NSEvent.removeMonitor(monitor)
            globalMouseMoveMonitor = nil
        }
        if let monitor = localMouseMoveMonitor {
            NSEvent.removeMonitor(monitor)
            localMouseMoveMonitor = nil
        }
        if let monitor = dragWakeMonitor {
            NSEvent.removeMonitor(monitor)
            dragWakeMonitor = nil
        }
        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
            screenObserver = nil
        }
        if let observer = spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            spaceObserver = nil
        }
        panel.orderOut(nil)
    }

    // MARK: - WindowServer Click-Through Management

    /// Strictly visible obsidian island bounds in screen coordinates (no hysteresis padding).
    private func strictVisibleIslandRect() -> NSRect {
        let localRect = hostingView.strictVisibleRect
        return NSRect(
            x: panel.frame.origin.x + localRect.origin.x,
            y: panel.frame.origin.y + localRect.origin.y,
            width: localRect.width,
            height: localRect.height
        )
    }

    /// Toggles `panel.ignoresMouseEvents` instantaneously at the WindowServer level:
    /// `false` ONLY when the pointer is strictly inside the visible island silhouette or dragging a file,
    /// `true` immediately the instant the pointer leaves by 1px (never waiting for collapse debounce).
    private func updateMousePassthrough(for mouseLocation: NSPoint = NSEvent.mouseLocation) {
        let visibleRect = strictVisibleIslandRect()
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

        let resting = store.mode == .collapsed && store.transientHUD == nil && !store.isDraggingFile
        setCanvas(resting: resting, notch: measured, on: screen)
    }

    // Fit either collapsed layout plus the maximum elastic drag displacement.
    // Even widths keep the same center pixel as the full animation canvas.
    private static func restingCanvas(notch: HardwareNotchMetrics, limit: CGSize) -> CGSize {
        let active = IslandLayout.dimensions(for: .collapsedActive, notch: notch)
        return CGSize(width: min(limit.width, ceil(active.width / 2) * 2 + 72),
                      height: min(limit.height, ceil(active.height) + 32))
    }

    private func setCanvas(resting: Bool, notch: HardwareNotchMetrics, on screen: NSScreen? = nil) {
        let size = resting ? Self.restingCanvas(notch: notch, limit: canvasSize) : canvasSize
        let anchor = screen?.frame ?? panel.frame
        let frame = NSRect(x: round(anchor.midX - size.width / 2), y: anchor.maxY - size.height,
                           width: size.width, height: size.height)
        if frame != panel.frame {
            panel.setFrame(frame, display: false, animate: false)
        }
    }

    private func preferredScreen() -> NSScreen? {
        if let main = NSScreen.main {
            return main
        }
        if let notched = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) {
            return notched
        }
        return NSScreen.screens.first
    }

    private func activeIslandScreenRect() -> NSRect {
        let localRect = hostingView.activeHitRect
        return NSRect(
            x: panel.frame.origin.x + localRect.origin.x,
            y: panel.frame.origin.y + localRect.origin.y,
            width: localRect.width,
            height: localRect.height
        )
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

    private func bindStoreGeometry() {
        store.$mode
            .combineLatest(store.$transientHUD, store.$isDraggingFile, store.$notchMetrics)
            .sink { [weak self] mode, hud, isDragging, metrics in
                guard let self else { return }
                if !isDragging {
                    self.baselineDragChangeCount = NSPasteboard(name: .drag).changeCount
                    self.lastDragPasteboardChangeCount = nil
                    self.lastDragContainsFiles = false
                }
                // Synchronously lock interactiveSize to target mode dimensions using emitted willSet values
                // so mid-animation hover tracking never drops out or lags behind by one transition.
                if (mode != .collapsed || hud != nil || isDragging), self.panel.frame.size != self.canvasSize {
                    // Published values arrive in willSet. Resizing there forces a
                    // synchronous AppKit layout of the *previous* SwiftUI mode.
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.store.mode != .collapsed || self.store.transientHUD != nil || self.store.isDraggingFile else { return }
                        self.setCanvas(resting: false, notch: self.store.notchMetrics)
                        self.updateMousePassthrough()
                    }
                }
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
                self.updateMousePassthrough()
                self.scheduleCollapsedIdleCleanupIfNeeded(mode: mode, hud: hud, isDragging: isDragging)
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
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Self.runOnMainActor {
                self?.handleOutsideClickIfNeeded()
            }
        }

        localClickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            let isLeftDown = event.type == .leftMouseDown
            Self.runOnMainActor {
                if isLeftDown {
                    self?.store.tabSwipe.reset()
                    self?.isLocalDragActive = true
                }
                self?.handleOutsideClickIfNeeded()
            }
            return event
        }

        localMouseUpMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseUp]
        ) { [weak self] event in
            Self.runOnMainActor {
                guard let self else { return }
                self.isLocalDragActive = false
                self.baselineDragChangeCount = NSPasteboard(name: .drag).changeCount
                self.lastDragPasteboardChangeCount = nil
                self.lastDragContainsFiles = false
                self.store.notifyMouseReleased()
                self.updateMousePassthrough()
            }
            return event
        }

        globalMouseMoveMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.mouseMoved]
        ) { [weak self] _ in
            Self.runOnMainActor {
                self?.handlePointerHoverTracking()
            }
        }

        localMouseMoveMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.mouseMoved]
        ) { [weak self] event in
            Self.runOnMainActor {
                self?.handlePointerHoverTracking()
            }
            return event
        }

        dragWakeMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDragged, .leftMouseUp]
        ) { [weak self] event in
            let isUp = event.type == .leftMouseUp
            Self.runOnMainActor {
                self?.handleGlobalDragEvent(isMouseUp: isUp)
            }
        }
    }

    private func scheduleCollapsedIdleCleanupIfNeeded(
        mode: IslandMode,
        hud: TransientHUDItem?,
        isDragging: Bool
    ) {
        collapsedIdleCleanupTask?.cancel()
        collapsedIdleCleanupTask = nil

        guard mode == .collapsed, hud == nil, !isDragging else { return }

        // Keep the full canvas through the collapse spring and layer teardown.
        guard panel.frame.size != Self.restingCanvas(notch: store.notchMetrics, limit: canvasSize) else { return }
        collapsedIdleCleanupTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled, let self else { return }
            self.collapsedIdleCleanupTask = nil
            guard self.store.mode == .collapsed,
                  self.store.transientHUD == nil,
                  !self.store.isDraggingFile
            else { return }
            self.setCanvas(resting: true, notch: self.store.notchMetrics)
            self.updateMousePassthrough()
        }
    }

    private func handlePointerHoverTracking() {
        let mouse = NSEvent.mouseLocation

        // Fast-path: when settled in collapsed mode with click-through enabled and no active drag/edit,
        // ignore all global pointer movement well below the 33.5pt notch strip (>95% of desktop mouse events).
        if store.mode == .collapsed &&
            !lastTrackedHoverInside &&
            panel.ignoresMouseEvents &&
            !store.isDraggingFile &&
            !isLocalDragActive &&
            !store.isEditingTodo &&
            mouse.y < panel.frame.maxY - 64 {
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
                x: panel.frame.midX - notchW * 0.5,
                y: panel.frame.maxY - notchH,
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

    private func handleOutsideClickIfNeeded() {
        let clickPoint = NSEvent.mouseLocation

        if store.mode == .collapsed &&
            !store.isEditingTodo &&
            panel.ignoresMouseEvents &&
            !store.isDraggingFile &&
            !isLocalDragActive &&
            clickPoint.y < panel.frame.maxY - 64 {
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

    private func handleGlobalDragEvent(isMouseUp: Bool) {
        if isMouseUp {
            if isLocalDragActive {
                isLocalDragActive = false
                store.notifyMouseReleased()
            }
            baselineDragChangeCount = NSPasteboard(name: .drag).changeCount
            lastDragPasteboardChangeCount = nil
            lastDragContainsFiles = false
            if store.isDraggingFile {
                store.handleFileDragChanged(false)
            }
            updateMousePassthrough()
            return
        }

        let mouse = NSEvent.mouseLocation
        // Fast-path coordinate guard BEFORE touching NSPasteboard: zero IPC when dragging anywhere below the top 160pt strip!
        let topStripThresholdY = panel.frame.maxY - 160
        guard mouse.y >= topStripThresholdY else {
            if store.isDraggingFile {
                store.handleFileDragChanged(false)
                updateMousePassthrough(for: mouse)
            }
            return
        }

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

        let wakeWidth = max(510, store.notchMetrics.cameraSafeWidth + 305)
        let wakeHeight = max(148, store.notchMetrics.height + 114)
        let wakeZone = NSRect(
            x: panel.frame.midX - wakeWidth * 0.5,
            y: panel.frame.maxY - wakeHeight,
            width: wakeWidth,
            height: wakeHeight + 4
        )
        let insideWakeZone = wakeZone.contains(mouse)
        if insideWakeZone && !store.isDraggingFile {
            store.handleFileDragChanged(true)
            updateMousePassthrough(for: mouse)
        } else if !insideWakeZone && store.isDraggingFile {
            store.handleFileDragChanged(false)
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
                self?.positionPanelOnActiveScreen()
                self?.panel.orderFrontRegardless()
                self?.updateMousePassthrough()
            }
        }
    }
}
