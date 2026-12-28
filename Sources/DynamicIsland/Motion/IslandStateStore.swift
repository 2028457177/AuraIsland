import AppKit
import Combine
import Foundation
import ServiceManagement
import SwiftUI

// MARK: - Hardware Notch Metrics

/// Real physical display notch geometry measured from `NSScreen` (or injected deterministically for snapshots).
public struct HardwareNotchMetrics: Equatable, Hashable, Sendable {
    /// Physical notch width in points (e.g. `185.0` on MacBook Air M5 `Mac17,4`).
    public let width: CGFloat
    /// Physical notch height in points from screen top edge (e.g. `33.5` on MacBook Air M5).
    public let height: CGFloat
    /// System menu bar height in points (e.g. `34.0` on MacBook Air M5).
    public let menuBarHeight: CGFloat
    /// Whether the active display has a physical hardware camera notch.
    public let hasNotch: Bool
    /// Safe horizontal dead-zone width centered on the camera (`width + 20pt` when notched, `0` otherwise).
    public let cameraSafeWidth: CGFloat

    public init(
        width: CGFloat,
        height: CGFloat,
        menuBarHeight: CGFloat,
        hasNotch: Bool,
        cameraSafeWidth: CGFloat? = nil
    ) {
        self.width = max(0, width)
        self.height = max(0, height)
        self.menuBarHeight = max(24, menuBarHeight)
        self.hasNotch = hasNotch
        if let cameraSafeWidth {
            self.cameraSafeWidth = max(0, cameraSafeWidth)
        } else {
            self.cameraSafeWidth = hasNotch ? (max(0, width) + 20.0) : 0
        }
    }

    /// Measured physical geometry of MacBook Air M5 (`Mac17,4`, 1710×1107 @2x Retina).
    public static let macBookAirM5 = HardwareNotchMetrics(
        width: 185.0,
        height: 33.5,
        menuBarHeight: 34.0,
        hasNotch: true,
        cameraSafeWidth: 205.0
    )

    /// Graceful fallback for external / non-notched displays.
    public static let nonNotched = HardwareNotchMetrics(
        width: 0,
        height: 0,
        menuBarHeight: 28.0,
        hasNotch: false,
        cameraSafeWidth: 0
    )

    /// Vertical safe top offset to clear the physical notch cleanly (`height` when notched, `0` otherwise).
    public var topContentSafeOffset: CGFloat {
        hasNotch ? height : 0
    }
}

// MARK: - Native Launch At Login Service (SMAppService)

public enum LaunchAtLoginService {
    public static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    @discardableResult
    public static func setEnabled(_ enabled: Bool) -> Bool {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return true
        } catch {
            return false
        }
    }
}

// MARK: - Core Island State Types

public enum IslandMode: String, Sendable, Equatable, CaseIterable {
    case collapsed
    case peek
    case expanded
}

public enum IslandDropZone: Equatable, Sendable {
    case dragBannerShelf
    case dragBannerAirDrop
    case expandedAirDrop
    case expandedShelf
}

public enum IslandTab: String, CaseIterable, Identifiable, Sendable, Equatable {
    case media
    case todo
    case shelf
    case system

    public var id: String { rawValue }

    public var title: String { localizedTitle }

    public var localizedTitle: String {
        switch self {
        case .media: return "音乐"
        case .todo: return "待办"
        case .shelf: return "暂存"
        case .system: return "系统"
        }
    }

    public var iconName: String {
        switch self {
        case .media: return "music.note"
        case .todo: return "checklist"
        case .shelf: return "tray.and.arrow.down.fill"
        case .system: return "cpu"
        }
    }
}

public enum TransientHUDKind: String, Sendable, Equatable {
    case charging
    case lowBattery
    case todoCompleted
    case fileStashed
    case fileCopied
    case airDrop
    case keepAwake
    case screenshot
    case volume
    case info
}

public struct TransientHUDItem: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let kind: TransientHUDKind
    public let title: String
    public let subtitle: String?
    public let symbolName: String
    public let accentHex: String?
    public let progress: Double?
    public let duration: TimeInterval

    public init(
        id: UUID = UUID(),
        kind: TransientHUDKind,
        title: String,
        subtitle: String? = nil,
        symbolName: String,
        accentHex: String? = nil,
        progress: Double? = nil,
        duration: TimeInterval = 2.8
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.symbolName = symbolName
        self.accentHex = accentHex
        self.progress = progress.map { min(1.0, max(0.0, $0)) }
        self.duration = max(0.8, duration)
    }

    // The gauge owns the percentage, leaving space for a short time estimate.
    static func power(_ event: PowerEvent, battery: BatteryStatus) -> Self {
        switch event {
        case .pluggedIn:
            let minutes = battery.timeRemainingMinutes ?? 0
            let estimate: String? = battery.isCharging && minutes > 0 ? "约 \(minutes) 分钟" : nil
            return Self(kind: .charging, title: battery.isCharging ? "正在充电" : "已连接电源",
                        subtitle: estimate, symbolName: "bolt.fill", accentHex: "#4ADE80",
                        progress: battery.fraction, duration: 3)
        case .unplugged:
            return Self(kind: .charging, title: "已切换电池供电", symbolName: "powerplug",
                        accentHex: "#FBBF24", progress: battery.fraction, duration: 2.6)
        case .fullyCharged:
            return Self(kind: .charging, title: "电量已充满", symbolName: "checkmark",
                        accentHex: "#4ADE80", progress: 1, duration: 3.2)
        case .lowBattery:
            return Self(kind: .lowBattery, title: "低电量提醒", subtitle: "请及时充电",
                        symbolName: "exclamationmark", accentHex: "#FB7185",
                        progress: battery.fraction, duration: 4)
        }
    }

    public var accentColor: Color? {
        guard let accentHex else { return nil }
        return ArtworkPalette.color(fromHex: accentHex)
    }
}

// MARK: - IslandStateStore

@MainActor
public final class IslandStateStore: ObservableObject {
    private static let hoverPeekOnlyDefaultsKey = "com.auraisland.hoverOpensPeekOnly"
    private static let selectedThemeDefaultsKey = "com.auraisland.selectedTheme"

    let tabSwipe = TabSwipe()
    private(set) var tabDirection: CGFloat = 1
    @Published public var mode: IslandMode = .collapsed {
        didSet {
            if mode != .expanded { tabSwipe.reset() }
            guard mode != oldValue else { return }
            if mode == .expanded {
                lastForwardedBattery = ForwardedBatterySummary(from: metrics.current.battery)
            }
            updateProgressVisibility()
            updateMetricsSamplingCadence()
        }
    }
    @Published public var activeTab: IslandTab = .media {
        didSet {
            guard activeTab != oldValue else { return }
            tabDirection = activeTab.order > oldValue.order ? 1 : -1
            tabSwipe.reset()
            updateProgressVisibility()
            updateMetricsSamplingCadence()
        }
    }
    @Published public var transientHUD: TransientHUDItem? = nil
    @Published public var isHovering: Bool = false
    @Published public var isPinned: Bool = false
    @Published public var isDraggingFile: Bool = false {
        didSet {
            if isDraggingFile != oldValue {
                if !isDraggingFile && activeDropZone != nil {
                    activeDropZone = nil
                }
                updateProgressVisibility()
            }
        }
    }
    @Published public var activeDropZone: IslandDropZone? = nil
    @Published public var isEditingTodo: Bool = false
    @Published public var isThemePickerOpen: Bool = false
    @Published public var currentTheme: IslandTheme {
        didSet {
            if !isSnapshotMode {
                UserDefaults.standard.set(currentTheme.rawValue, forKey: Self.selectedThemeDefaultsKey)
            }
        }
    }
    /// When `false` (default), hovering the notch smoothly opens directly into `.expanded`.
    /// When `true`, hovering opens `.peek` first (two-stage hover).
    @Published public var hoverOpensPeekOnly: Bool {
        didSet {
            if !isSnapshotMode {
                UserDefaults.standard.set(hoverOpensPeekOnly, forKey: Self.hoverPeekOnlyDefaultsKey)
            }
        }
    }
    @Published public private(set) var launchAtLoginEnabled: Bool
    @Published public var notchMetrics: HardwareNotchMetrics
    @Published public var isSnapshotMode: Bool = false

    public let media: MediaMonitor
    public let metrics: SystemMetricsService
    public let todo: TodoStore
    public let shelf: ShelfStore
    public let systemControl: SystemControlService

    private struct ForwardedBatterySummary: Equatable {
        var hasBattery: Bool
        var percentage: Int
        var isCharging: Bool

        init(from battery: BatteryStatus) {
            self.hasBattery = battery.hasBattery
            self.percentage = battery.percentage
            self.isCharging = battery.isCharging
        }
    }

    private struct ForwardedSystemControlSummary: Equatable {
        var isKeepAwakeEnabled: Bool
        var isCapturingScreenshot: Bool

        @MainActor
        init(from control: SystemControlService) {
            self.isKeepAwakeEnabled = control.isKeepAwakeEnabled
            self.isCapturingScreenshot = control.isCapturingScreenshot
        }
    }

    private var cancellables: Set<AnyCancellable> = []
    private var areServicesRunning: Bool = false
    private var lastForwardedBattery: ForwardedBatterySummary
    private var lastForwardedSystemControl: ForwardedSystemControlSummary
    private var hoverEnterTask: Task<Void, Never>?
    private var hoverExitTask: Task<Void, Never>?
    private var hudDismissTask: Task<Void, Never>?
    private var requiresPointerExitBeforeHoverExpand: Bool = false
    private var hoverExpandBlockedUntil: Date = .distantPast

    public init(
        isSnapshotMode: Bool = false,
        notchMetrics: HardwareNotchMetrics? = nil
    ) {
        self.isSnapshotMode = isSnapshotMode

        if let notchMetrics {
            self.notchMetrics = notchMetrics
        } else if isSnapshotMode {
            self.notchMetrics = .macBookAirM5
        } else if let screen = NSScreen.main ?? NSScreen.screens.first {
            self.notchMetrics = HardwareNotchMetrics.measure(screen: screen)
        } else {
            self.notchMetrics = .nonNotched
        }

        self.hoverOpensPeekOnly = isSnapshotMode
            ? false
            : UserDefaults.standard.bool(forKey: Self.hoverPeekOnlyDefaultsKey)

        if isSnapshotMode {
            self.currentTheme = .defaultTheme
        } else if let raw = UserDefaults.standard.string(forKey: Self.selectedThemeDefaultsKey),
                  let saved = IslandTheme(rawValue: raw) {
            self.currentTheme = saved
        } else {
            self.currentTheme = .defaultTheme
        }

        self.launchAtLoginEnabled = isSnapshotMode ? false : LaunchAtLoginService.isEnabled

        self.media = MediaMonitor(detectInstalledApps: !isSnapshotMode)
        self.metrics = SystemMetricsService()
        self.todo = TodoStore(persistToDefaults: !isSnapshotMode)
        self.shelf = ShelfStore(persistToDefaults: !isSnapshotMode)
        self.systemControl = SystemControlService()

        self.lastForwardedBattery = ForwardedBatterySummary(from: self.metrics.current.battery)
        self.lastForwardedSystemControl = ForwardedSystemControlSummary(from: self.systemControl)

        updateProgressVisibility()
        bindChildObservables()
        wireServiceCallbacks()
    }

    deinit {
        hoverEnterTask?.cancel()
        hoverExitTask?.cancel()
        hudDismissTask?.cancel()
    }

    /// Broadcasts immediate mouse-up release events from `WindowController` so interactive drags
    /// snap back instantaneously even if the pointer leaves the island bounds before release.
    public let dragReleaseSignal = PassthroughSubject<Void, Never>()

    public func notifyMouseReleased() {
        dragReleaseSignal.send()
    }

    // MARK: - Computed Properties

    public var screenHasNotch: Bool {
        notchMetrics.hasNotch
    }

    public var menuBarHeight: CGFloat {
        notchMetrics.menuBarHeight
    }

    /// Switches theme smoothly with an optional subtle HUD confirmation.
    public func selectTheme(_ theme: IslandTheme, announceHUD: Bool = false) {
        guard currentTheme != theme else { return }
        withAnimation(.easeInOut(duration: 0.28)) {
            currentTheme = theme
        }
        if announceHUD {
            showHUD(
                TransientHUDItem(
                    kind: .info,
                    title: "主题 · \(theme.localizedName)",
                    subtitle: theme.tagline,
                    symbolName: theme.iconName,
                    duration: 1.8
                )
            )
        }
    }

    /// Cycles immediately to the next visual theme.
    public func cycleNextTheme(announceHUD: Bool = true) {
        selectTheme(currentTheme.nextTheme, announceHUD: announceHUD)
    }

    public func toggleThemePicker() {
        withAnimation(IslandPhysics.tabSwitchSpring) {
            isThemePickerOpen.toggle()
        }
    }

    /// Indicates whether collapsed mode has live activity (real playing media or real stashed files)
    /// that extends symmetrical wings around the physical camera notch.
    /// When `false`, the collapsed island stays silently tucked flush with the physical notch.
    public var hasCollapsedActivity: Bool {
        (media.hasActiveTrack && media.isPlaying)
            || !shelf.items.isEmpty
    }

    /// Resolves the active presentation style combining mode, drag, HUD, and collapsed activity state.
    public var presentationStyle: IslandPresentationStyle {
        if mode == .expanded {
            return .expanded
        }
        if isDraggingFile {
            return .dragHover
        }
        if transientHUD != nil && mode == .collapsed {
            return .transientHUD
        }
        switch mode {
        case .collapsed:
            return hasCollapsedActivity ? .collapsedActive : .collapsedIdle
        case .peek:
            return .peek
        case .expanded:
            return .expanded
        }
    }

    public var currentDimensions: IslandDimensions {
        IslandLayout.dimensions(for: presentationStyle, notch: notchMetrics)
    }

    public var effectiveGlowColors: [Color] {
        currentTheme.accentColors
    }

    // MARK: - Lifecycle

    public func startServices() {
        guard !isSnapshotMode else { return }
        areServicesRunning = true
        media.startMonitoring()
        let isSystemVisible = mode == .expanded && activeTab == .system
        metrics.setVisibility(isExpanded: mode == .expanded, isSystemTab: isSystemVisible)
        metrics.startMonitoring()
        systemControl.setSystemTabVisible(isSystemVisible)
        systemControl.startMonitoring()
        refreshLaunchAtLoginStatus()
    }

    public func stopServices() {
        areServicesRunning = false
        media.stopMonitoring()
        metrics.stopMonitoring()
        systemControl.cleanup()
    }

    /// Suspends background audio taps, media polling, telemetry, and CoreAudio listeners while the display is asleep or locked.
    public func setDisplayActive(_ active: Bool) {
        guard !isSnapshotMode else { return }
        AudioSpectrumEngine.shared.setPaused(!active)
        media.setDisplayActive(active)
        metrics.setDisplayActive(active)
        systemControl.setDisplayActive(active)
    }

    // Only the music scrubber and Peek transport display elapsed time.
    private func updateProgressVisibility() {
        media.setProgressVisible(
            (mode == .expanded && activeTab == .media) || (mode == .peek && !isDraggingFile)
        )
    }

    private func updateMetricsSamplingCadence() {
        guard !isSnapshotMode, areServicesRunning else { return }
        let isSystemVisible = mode == .expanded && activeTab == .system
        metrics.setVisibility(isExpanded: mode == .expanded, isSystemTab: isSystemVisible)
        systemControl.setSystemTabVisible(isSystemVisible)
    }

    // MARK: - Navigation & Mode Actions

    public func expand(to tab: IslandTab? = nil) {
        cancelHoverTasks()
        let previous = mode
        if let tab {
            activeTab = tab
        }
        withAnimation(IslandPhysics.transitionAnimation(from: previous, to: .expanded)) {
            mode = .expanded
        }
    }

    public func peek() {
        guard mode == .collapsed else { return }
        withAnimation(IslandPhysics.peekSpring) {
            mode = .peek
        }
    }

    /// Suppresses hover-triggered auto-expansion until the pointer genuinely exits the notch/HUD zone
    /// and a short cooldown elapses (prevents accidental expand right after AirDrop, file drop, or manual collapse).
    public func suppressHoverUntilReentry(cooldown: TimeInterval = 0.6) {
        cancelHoverTasks()
        requiresPointerExitBeforeHoverExpand = true
        let deadline = Date().addingTimeInterval(cooldown)
        if deadline > hoverExpandBlockedUntil {
            hoverExpandBlockedUntil = deadline
        }
    }

    public func collapse(force: Bool = false) {
        if (isPinned || isEditingTodo) && !force {
            return
        }
        cancelHoverTasks()
        if isEditingTodo {
            isEditingTodo = false
        }
        if isThemePickerOpen {
            isThemePickerOpen = false
        }
        if force {
            suppressHoverUntilReentry(cooldown: 0.45)
        }
        let previous = mode
        guard previous != .collapsed else { return }
        withAnimation(IslandPhysics.transitionAnimation(from: previous, to: .collapsed)) {
            mode = .collapsed
        }
    }

    public func setEditingTodo(_ editing: Bool) {
        guard isEditingTodo != editing else { return }
        isEditingTodo = editing
        if editing {
            cancelHoverTasks()
            if mode != .expanded {
                expand(to: .todo)
            }
        }
    }

    public func toggleExpanded() {
        if mode == .expanded {
            collapse(force: true)
        } else {
            expand()
        }
    }

    public func selectTab(_ tab: IslandTab) {
        if tab != .todo && isEditingTodo {
            isEditingTodo = false
        }
        withAnimation(IslandPhysics.tabSwitchSpring) {
            activeTab = tab
            if mode != .expanded {
                mode = .expanded
            }
        }
    }

    public func togglePinned() {
        withAnimation(IslandPhysics.microSpring) {
            isPinned.toggle()
            if isPinned && mode == .collapsed {
                mode = .expanded
            }
        }
    }

    public func toggleHoverOpensPeekOnly() {
        hoverOpensPeekOnly.toggle()
    }

    // MARK: - Launch At Login

    public func refreshLaunchAtLoginStatus() {
        guard !isSnapshotMode else { return }
        launchAtLoginEnabled = LaunchAtLoginService.isEnabled
    }

    public func toggleLaunchAtLogin() {
        let target = !launchAtLoginEnabled
        let succeeded = LaunchAtLoginService.setEnabled(target)
        refreshLaunchAtLoginStatus()
        if succeeded {
            showHUD(
                TransientHUDItem(
                    kind: .info,
                    title: launchAtLoginEnabled ? "已开启开机自启" : "已关闭开机自启",
                    subtitle: launchAtLoginEnabled ? "登录 macOS 时将自动运行 AuraIsland" : "下次开机不再自动启动",
                    symbolName: launchAtLoginEnabled ? "checkmark.circle.fill" : "minus.circle.fill",
                    duration: 2.2
                )
            )
        } else {
            showHUD(
                TransientHUDItem(
                    kind: .info,
                    title: "请在系统设置中授权",
                    subtitle: "前往「通用 → 登录项」开启开机自启",
                    symbolName: "gearshape.fill",
                    duration: 2.8
                )
            )
        }
    }

    // MARK: - File Shelf Convenience Actions with Chinese HUDs

    @discardableResult
    public func handleFileDrop(urls: [URL]) -> Bool {
        let wasCollapsed = (mode == .collapsed)
        let added = shelf.addFiles(urls: urls)
        activeDropZone = nil
        withAnimation(IslandPhysics.collapseSpring) {
            isDraggingFile = false
        }
        if wasCollapsed {
            suppressHoverUntilReentry(cooldown: 0.85)
        }
        guard !added.isEmpty else { return false }

        let title = added.count == 1 ? "已暂存文件" : "已暂存 \(added.count) 项"
        let subtitle = added.count == 1
            ? added[0].name
            : "已入暂存台"
        showHUD(
            TransientHUDItem(
                kind: .fileStashed,
                title: title,
                subtitle: subtitle,
                symbolName: "tray.and.arrow.down.fill",
                duration: 1.8
            )
        )
        return true
    }

    public func copyShelfItem(id: UUID) {
        guard let copied = shelf.copyItemToPasteboard(id: id) else { return }
        showHUD(
            TransientHUDItem(
                kind: .fileCopied,
                title: "已复制文件",
                subtitle: copied.name,
                symbolName: "doc.on.doc.fill",
                duration: 1.8
            )
        )
    }

    public func copyShelfItems(urls: [URL]) {
        let copied = shelf.copyItemsToPasteboard(urls: urls)
        guard !copied.isEmpty else { return }
        let title = copied.count == 1 ? "已复制文件" : "已复制 \(copied.count) 个文件"
        let subtitle = copied.count == 1 ? copied[0].lastPathComponent : "可直接 ⌘V 批量粘贴"
        showHUD(
            TransientHUDItem(
                kind: .fileCopied,
                title: title,
                subtitle: subtitle,
                symbolName: "doc.on.doc.fill",
                duration: 1.8
            )
        )
    }

    @discardableResult
    public func handleAirDropFiles(urls: [URL]) -> Bool {
        // Prevent the island from auto-expanding when the user moves their pointer away
        // from the notch/notification toward the native macOS AirDrop sheet.
        suppressHoverUntilReentry(cooldown: 1.0)
        activeDropZone = nil
        withAnimation(IslandPhysics.collapseSpring) {
            isDraggingFile = false
            if mode != .collapsed && !isPinned {
                mode = .collapsed
            }
        }
        let validURLs = urls
            .map(\.standardizedFileURL)
            .filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !validURLs.isEmpty else { return false }

        let launched = shelf.sendViaAirDrop(urls: validURLs)
        let title = launched ? "已唤起隔空投送" : "无法使用隔空投送"
        let subtitle: String
        if launched {
            subtitle = validURLs.count == 1
                ? validURLs[0].lastPathComponent
                : "共 \(validURLs.count) 个文件"
        } else {
            subtitle = "请开启 Wi-Fi 与蓝牙"
        }
        showHUD(
            TransientHUDItem(
                kind: .airDrop,
                title: title,
                subtitle: subtitle,
                symbolName: "dot.radiowaves.left.and.right",
                accentHex: launched ? nil : "#FBBF24",
                duration: 1.8
            )
        )
        return launched
    }

    public func sendShelfItemViaAirDrop(id: UUID) {
        guard let item = shelf.items.first(where: { $0.id == id }) else { return }
        _ = handleAirDropFiles(urls: [item.url])
    }

    // MARK: - Hover & Drag Debounce Logic

    public func handleHoverChanged(_ hovering: Bool) {
        isHovering = hovering
        cancelHoverTasks()

        if hovering {
            guard mode == .collapsed else { return }
            // Never auto-expand when hovering over a passive transient HUD toast (e.g. AirDrop / Charging),
            // or before the pointer exits after an AirDrop / file-drop / manual collapse action.
            guard transientHUD == nil,
                  !requiresPointerExitBeforeHoverExpand,
                  Date() >= hoverExpandBlockedUntil
            else {
                return
            }

            let targetMode: IslandMode = hoverOpensPeekOnly ? .peek : .expanded
            hoverEnterTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 35_000_000)
                guard !Task.isCancelled, let self, self.isHovering else { return }
                guard self.transientHUD == nil,
                      !self.requiresPointerExitBeforeHoverExpand,
                      Date() >= self.hoverExpandBlockedUntil
                else {
                    return
                }
                if self.mode == .collapsed {
                    withAnimation(IslandPhysics.modeAnimation(for: targetMode)) {
                        self.mode = targetMode
                    }
                }
            }
        } else {
            // Pointer genuinely left the island area — lift the post-action re-entry latch.
            requiresPointerExitBeforeHoverExpand = false

            guard !isPinned && !isDraggingFile && !isEditingTodo else { return }
            hoverExitTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 220_000_000)
                guard !Task.isCancelled, let self else { return }
                guard !self.isHovering && !self.isPinned && !self.isDraggingFile && !self.isEditingTodo else { return }
                if self.mode != .collapsed {
                    withAnimation(IslandPhysics.collapseAnimation) {
                        self.mode = .collapsed
                    }
                }
            }
        }
    }

    public func handleFileDragChanged(_ dragging: Bool) {
        guard isDraggingFile != dragging else { return }
        cancelHoverTasks()
        withAnimation(dragging ? IslandPhysics.peekSpring : IslandPhysics.collapseSpring) {
            isDraggingFile = dragging
            if dragging && mode == .expanded && activeTab != .shelf {
                activeTab = .shelf
            }
        }
    }

    // MARK: - Transient HUD Management

    public func showHUD(_ item: TransientHUDItem, autoDismiss: Bool = true) {
        hudDismissTask?.cancel()
        hudDismissTask = nil

        withAnimation(IslandPhysics.hudPopSpring) {
            transientHUD = item
        }

        guard autoDismiss && !isSnapshotMode else { return }
        let dismissID = item.id
        let sleepNs = UInt64(item.duration * 1_000_000_000)

        hudDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: sleepNs)
            guard !Task.isCancelled, let self else { return }
            if self.transientHUD?.id == dismissID {
                withAnimation(IslandPhysics.collapseSpring) {
                    self.transientHUD = nil
                }
            }
        }
    }

    public func dismissHUD() {
        hudDismissTask?.cancel()
        hudDismissTask = nil
        withAnimation(IslandPhysics.collapseSpring) {
            transientHUD = nil
        }
    }

    // MARK: - Internal QA Snapshot Factory (For `--snapshot-dir` Only)

    public static func makeSnapshotStore(
        mode: IslandMode,
        tab: IslandTab = .media,
        theme: IslandTheme = .defaultTheme,
        hud: TransientHUDItem? = nil,
        preloadSampleShelf: Bool = false,
        preloadSampleTodos: Bool = false,
        notchMetrics: HardwareNotchMetrics = .macBookAirM5,
        hasActiveMedia: Bool = true,
        isPlaying: Bool = true,
        keepAwakeEnabled: Bool = false,
        isThemePickerOpen: Bool = false
    ) -> IslandStateStore {
        let store = IslandStateStore(
            isSnapshotMode: true,
            notchMetrics: notchMetrics
        )
        store.currentTheme = theme
        store.mode = mode
        store.activeTab = tab
        store.transientHUD = hud
        store.isThemePickerOpen = isThemePickerOpen

        let detectedApps = MediaMonitor.detectInstalledMusicApps()
        let fallbackApps: [InstalledMusicApp] = detectedApps.isEmpty
            ? [
                InstalledMusicApp(source: .appleMusic, appURL: URL(fileURLWithPath: "/System/Applications/Music.app")),
                InstalledMusicApp(source: .spotify, appURL: URL(fileURLWithPath: "/Applications/Spotify.app"))
            ]
            : detectedApps

        if hasActiveMedia {
            let previewTrack = MediaTrack(
                id: "snapshot-apple-music",
                title: "夜色玫瑰",
                artist: "陈婧霏",
                album: "猩红",
                duration: 246,
                source: .appleMusic,
                palette: .midnightRoseDefault,
                artworkData: nil,
                bpmHint: 102
            )
            store.media.applySnapshotTrack(
                previewTrack,
                elapsed: 98,
                isPlaying: isPlaying,
                installedApps: fallbackApps
            )
        } else {
            store.media.applySnapshotTrack(
                nil,
                elapsed: 0,
                isPlaying: false,
                installedApps: fallbackApps
            )
        }

        store.metrics.applySnapshotPreviewData()
        if preloadSampleTodos {
            let now = Date()
            store.todo.loadSnapshotItems([
                TodoItem(title: "整理季度产品复盘演示文稿", isCompleted: false, priority: .high, createdAt: now.addingTimeInterval(-3600)),
                TodoItem(title: "确认 MacBook 刘海交互细节", isCompleted: false, priority: .normal, createdAt: now.addingTimeInterval(-2400)),
                TodoItem(title: "回复设计师视觉评审反馈", isCompleted: false, priority: .normal, createdAt: now.addingTimeInterval(-1800)),
                TodoItem(title: "推送 AuraIsland 1.0 至 GitHub", isCompleted: true, priority: .high, createdAt: now.addingTimeInterval(-7200), completedAt: now.addingTimeInterval(-600)),
                TodoItem(title: "整理本周工作周报", isCompleted: true, priority: .normal, createdAt: now.addingTimeInterval(-9000), completedAt: now.addingTimeInterval(-1200))
            ])
        }
        store.systemControl.applySnapshotState(
            volume: 72,
            isMuted: false,
            isKeepAwakeEnabled: keepAwakeEnabled
        )

        if preloadSampleShelf {
            let now = Date()
            store.shelf.loadSnapshotItems([
                ShelfFileItem(
                    url: URL(fileURLWithPath: "/Users/Shared/产品方案_v1.0.pdf"),
                    name: "产品方案_v1.0.pdf",
                    fileExtension: "pdf",
                    byteSize: 2_480_120,
                    symbolName: "doc.richtext.fill",
                    category: .document,
                    addedAt: now.addingTimeInterval(-120)
                ),
                ShelfFileItem(
                    url: URL(fileURLWithPath: "/Users/Shared/视觉稿_4K.png"),
                    name: "视觉稿_4K.png",
                    fileExtension: "png",
                    byteSize: 6_842_000,
                    symbolName: "photo.fill",
                    category: .image,
                    addedAt: now.addingTimeInterval(-420)
                ),
                ShelfFileItem(
                    url: URL(fileURLWithPath: "/Users/Shared/季度复盘.key"),
                    name: "季度复盘.key",
                    fileExtension: "key",
                    byteSize: 14_320_000,
                    symbolName: "doc.text.fill",
                    category: .document,
                    addedAt: now.addingTimeInterval(-900)
                )
            ])
        }

        return store
    }

    // MARK: - Internal Wiring

    private func bindChildObservables() {
        // Keep metadata, transport and launcher changes in the shared view tree.
        // Elapsed time is observed by the two transport views only.
        media.$currentTrack.dropFirst().map { _ in () }
            .merge(with: media.$isPlaying.dropFirst().map { _ in () },
                   media.$hasActiveTrack.dropFirst().map { _ in () },
                   media.$installedMusicApps.dropFirst().map { _ in () })
            .sink { [weak self] in self?.objectWillChange.send() }
            .store(in: &cancellables)

        // The system page observes telemetry directly. Only battery changes
        // affect the header. Keep the idle coast in sync across dawn and dusk.
        metrics.$current
            .dropFirst()
            .sink { [weak self] snapshot in
                guard let self, self.mode == .expanded else { return }
                let summary = ForwardedBatterySummary(from: snapshot.battery)
                let batteryChanged = summary != self.lastForwardedBattery
                self.lastForwardedBattery = summary
                let coastVisible = self.activeTab == .media && !self.media.hasActiveTrack
                if batteryChanged || (coastVisible && snapshot.isDaylight != self.metrics.current.isDaylight) {
                    self.objectWillChange.send()
                }
            }
            .store(in: &cancellables)

        // Todo: pending count badge in Peek and full task list in Expanded Todo tab.
        todo.objectWillChange
            .sink { [weak self] _ in
                guard let self else { return }
                if self.mode == .peek || (self.mode == .expanded && self.activeTab == .todo) {
                    self.objectWillChange.send()
                }
            }
            .store(in: &cancellables)

        // Shelf: full updates (including async image thumbnail hydration) on Expanded Shelf tab;
        // item list changes (`items`) forwarded in all other states for collapsed wings, `hasCollapsedActivity`, and Peek badge.
        shelf.objectWillChange
            .sink { [weak self] _ in
                guard let self else { return }
                if self.mode == .expanded && self.activeTab == .shelf {
                    self.objectWillChange.send()
                }
            }
            .store(in: &cancellables)

        shelf.$items
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] _ in
                guard let self else { return }
                guard !(self.mode == .expanded && self.activeTab == .shelf) else { return }
                self.objectWillChange.send()
            }
            .store(in: &cancellables)

        // Volume and mute are local to the system tab.
        systemControl.$isKeepAwakeEnabled
            .dropFirst()
            .sink { [weak self] enabled in
                guard let self else { return }
                var next = self.lastForwardedSystemControl
                next.isKeepAwakeEnabled = enabled
                self.forwardSystemControlSummaryIfNeeded(next)
            }
            .store(in: &cancellables)

        systemControl.$isCapturingScreenshot
            .dropFirst()
            .sink { [weak self] capturing in
                guard let self else { return }
                var next = self.lastForwardedSystemControl
                next.isCapturingScreenshot = capturing
                self.forwardSystemControlSummaryIfNeeded(next)
            }
            .store(in: &cancellables)
    }

    private func forwardSystemControlSummaryIfNeeded(_ next: ForwardedSystemControlSummary) {
        guard next != lastForwardedSystemControl else { return }
        lastForwardedSystemControl = next
        objectWillChange.send()
    }

    private func wireServiceCallbacks() {
        todo.onAllTasksCompleted = { [weak self] count in
            guard let self else { return }
            self.showHUD(
                TransientHUDItem(
                    kind: .todoCompleted,
                    title: "待办全部完成",
                    subtitle: "已完成 \(count) 项",
                    symbolName: "checkmark.seal.fill",
                    accentHex: "#4ADE80",
                    progress: 1.0,
                    duration: 2.2
                )
            )
        }

        metrics.onPowerEvent = { [weak self] event, battery in
            guard let self else { return }
            self.showHUD(.power(event, battery: battery))
        }

        systemControl.onKeepAwakeChanged = { [weak self] enabled in
            guard let self else { return }
            self.showHUD(
                TransientHUDItem(
                    kind: .keepAwake,
                    title: enabled ? "已开启保持亮屏" : "已关闭保持亮屏",
                    subtitle: enabled ? "系统将阻止自动休眠熄屏" : "已恢复系统默认睡眠策略",
                    symbolName: enabled ? "cup.and.saucer.fill" : "moon.zzz.fill",
                    duration: 2.4
                )
            )
        }

        systemControl.onMuteChanged = { [weak self] muted, volume in
            guard let self else { return }
            self.showHUD(
                TransientHUDItem(
                    kind: .volume,
                    title: muted ? "系统已静音" : "已恢复音量",
                    symbolName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                    progress: muted ? 0 : Double(volume) / 100.0,
                    duration: 1.8
                )
            )
        }

        systemControl.onRequestCollapseBeforeCapture = { [weak self] in
            self?.collapse(force: true)
        }

        systemControl.onScreenshotCompleted = { [weak self] in
            guard let self else { return }
            self.showHUD(
                TransientHUDItem(
                    kind: .screenshot,
                    title: "截屏已复制",
                    subtitle: "区域截图已保存到剪贴板",
                    symbolName: "camera.viewfinder",
                    duration: 2.6
                )
            )
        }
    }

    private func cancelHoverTasks() {
        hoverEnterTask?.cancel()
        hoverEnterTask = nil
        hoverExitTask?.cancel()
        hoverExitTask = nil
    }
}
