import AppKit
import SwiftUI

// MARK: - Executable Entry Point

@main
struct AuraIslandMain {
    @MainActor
    static func main() {
        if let snapshotDir = parseSnapshotDirectory(from: CommandLine.arguments) {
            let app = NSApplication.shared
            app.setActivationPolicy(.prohibited)
            let success = SnapshotExporter.exportAll(to: snapshotDir)
            exit(success ? 0 : 1)
        }

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = AuraIslandAppDelegate()
        app.delegate = delegate
        app.run()
    }

    private static func parseSnapshotDirectory(from arguments: [String]) -> String? {
        for index in arguments.indices {
            let arg = arguments[index]
            if arg == "--snapshot-dir", index + 1 < arguments.count {
                return arguments[index + 1]
            }
            if arg.hasPrefix("--snapshot-dir=") {
                let value = String(arg.dropFirst("--snapshot-dir=".count))
                return value.isEmpty ? nil : value
            }
        }
        return nil
    }
}

// MARK: - Commercial 1.0 Menu Bar & Island Delegate

@MainActor
final class AuraIslandAppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var store: IslandStateStore?
    private var windowController: IslandWindowController?
    private var statusItem: NSStatusItem?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []
    private var isScreenAsleep: Bool = false
    private var isScreenLocked: Bool = false

    private let menu = NSMenu()
    private var toggleExpandItem = NSMenuItem()
    private var pinItem = NSMenuItem()
    private var themeMenuItems: [IslandTheme: NSMenuItem] = [:]
    private var keepAwakeItem = NSMenuItem()
    private var hoverPeekOnlyItem = NSMenuItem()
    private var launchAtLoginItem = NSMenuItem()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let store = IslandStateStore(isSnapshotMode: false)
        self.store = store

        let controller = IslandWindowController(store: store) {
            DynamicIslandRootView(store: store, usePanelCanvasFrame: true)
        }
        self.windowController = controller

        setupStatusBarItem()
        installDisplayLifecycleObservers()
        store.startServices()
        controller.show()
    }

    func applicationWillTerminate(_ notification: Notification) {
        removeDisplayLifecycleObservers()
        store?.stopServices()
        windowController?.teardown()
    }

    // MARK: - Display Sleep & Screen Lock Lifecycle

    private func installDisplayLifecycleObservers() {
        removeDisplayLifecycleObservers()
        let wsCenter = NSWorkspace.shared.notificationCenter
        let sleepNames: [NSNotification.Name] = [
            NSWorkspace.screensDidSleepNotification,
            NSWorkspace.willSleepNotification
        ]
        let wakeNames: [NSNotification.Name] = [
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.didWakeNotification
        ]
        for name in sleepNames {
            workspaceObservers.append(wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.isScreenAsleep = true
                    self?.syncDisplayActiveState()
                }
            })
        }
        for name in wakeNames {
            workspaceObservers.append(wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.isScreenAsleep = false
                    self?.syncDisplayActiveState()
                }
            })
        }

        let distCenter = DistributedNotificationCenter.default()
        distributedObservers.append(distCenter.addObserver(
            forName: NSNotification.Name("com.apple.screenIsLocked"),
            object: nil,
            queue: nil
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.isScreenLocked = true
                self?.syncDisplayActiveState()
            }
        })
        distributedObservers.append(distCenter.addObserver(
            forName: NSNotification.Name("com.apple.screenIsUnlocked"),
            object: nil,
            queue: nil
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.isScreenLocked = false
                self?.syncDisplayActiveState()
            }
        })
    }

    private func removeDisplayLifecycleObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            wsCenter.removeObserver(observer)
        }
        workspaceObservers.removeAll()

        let distCenter = DistributedNotificationCenter.default()
        for observer in distributedObservers {
            distCenter.removeObserver(observer)
        }
        distributedObservers.removeAll()
    }

    private func syncDisplayActiveState() {
        let active = !isScreenAsleep && !isScreenLocked
        store?.setDisplayActive(active)
        windowController?.setDisplayActive(active)
    }

    // MARK: - Status Bar Setup

    private func setupStatusBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            let activeTheme = store?.currentTheme ?? .defaultTheme
            let image = NSImage(systemSymbolName: activeTheme.iconName, accessibilityDescription: "AuraIsland")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "AuraIsland — \(activeTheme.localizedName) (⌥Space)"
        }

        menu.delegate = self
        menu.autoenablesItems = false

        let headerItem = NSMenuItem(title: "AuraIsland 1.0", action: nil, keyEquivalent: "")
        headerItem.isEnabled = false
        menu.addItem(headerItem)
        menu.addItem(.separator())

        toggleExpandItem = NSMenuItem(
            title: "展开灵动岛 (⌥Space)",
            action: #selector(handleToggleExpand),
            keyEquivalent: ""
        )
        toggleExpandItem.target = self
        menu.addItem(toggleExpandItem)

        pinItem = NSMenuItem(
            title: "固定显示",
            action: #selector(handleTogglePin),
            keyEquivalent: ""
        )
        pinItem.target = self
        menu.addItem(pinItem)

        // Theme Style Submenu
        let themeRootItem = NSMenuItem(title: "外观主题风格", action: nil, keyEquivalent: "")
        let themeSubmenu = NSMenu(title: "外观主题风格")
        themeSubmenu.autoenablesItems = false
        for theme in IslandTheme.allCases {
            let item = NSMenuItem(
                title: "\(theme.localizedName)  ·  \(theme.tagline)",
                action: #selector(handleSelectTheme(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = theme.rawValue
            themeSubmenu.addItem(item)
            themeMenuItems[theme] = item
        }
        themeRootItem.submenu = themeSubmenu
        menu.addItem(themeRootItem)

        menu.addItem(.separator())

        keepAwakeItem = NSMenuItem(
            title: "保持亮屏（防休眠）",
            action: #selector(handleToggleKeepAwake),
            keyEquivalent: ""
        )
        keepAwakeItem.target = self
        menu.addItem(keepAwakeItem)

        let screenshotItem = NSMenuItem(
            title: "快捷区域截屏",
            action: #selector(handleQuickScreenshot),
            keyEquivalent: ""
        )
        screenshotItem.target = self
        menu.addItem(screenshotItem)

        menu.addItem(.separator())

        hoverPeekOnlyItem = NSMenuItem(
            title: "悬停仅轻预览",
            action: #selector(handleToggleHoverPeekOnly),
            keyEquivalent: ""
        )
        hoverPeekOnlyItem.target = self
        menu.addItem(hoverPeekOnlyItem)

        launchAtLoginItem = NSMenuItem(
            title: "开机自动启动",
            action: #selector(handleToggleLaunchAtLogin),
            keyEquivalent: ""
        )
        launchAtLoginItem.target = self
        menu.addItem(launchAtLoginItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "退出 AuraIsland",
            action: #selector(handleQuit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        item.menu = menu
        statusItem = item
    }

    // MARK: - NSMenuDelegate

    func menuWillOpen(_ menu: NSMenu) {
        guard let store else { return }
        store.refreshLaunchAtLoginStatus()
        toggleExpandItem.title = store.mode == .expanded ? "收起灵动岛 (⌥Space)" : "展开灵动岛 (⌥Space)"
        pinItem.state = store.isPinned ? .on : .off
        for (theme, item) in themeMenuItems {
            item.state = (store.currentTheme == theme) ? .on : .off
        }
        keepAwakeItem.state = store.systemControl.isKeepAwakeEnabled ? .on : .off
        hoverPeekOnlyItem.state = store.hoverOpensPeekOnly ? .on : .off
        launchAtLoginItem.state = store.launchAtLoginEnabled ? .on : .off
    }

    // MARK: - Menu Actions

    @objc private func handleToggleExpand() {
        store?.toggleExpanded()
    }

    @objc private func handleTogglePin() {
        store?.togglePinned()
    }

    @objc private func handleSelectTheme(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let theme = IslandTheme(rawValue: raw) else { return }
        store?.selectTheme(theme, announceHUD: true)
        if let button = statusItem?.button {
            let image = NSImage(systemSymbolName: theme.iconName, accessibilityDescription: "AuraIsland")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "AuraIsland — \(theme.localizedName) (⌥Space)"
        }
    }

    @objc private func handleToggleKeepAwake() {
        store?.systemControl.toggleKeepAwake()
    }

    @objc private func handleQuickScreenshot() {
        store?.systemControl.captureAreaToClipboard()
    }

    @objc private func handleToggleHoverPeekOnly() {
        store?.toggleHoverOpensPeekOnly()
    }

    @objc private func handleToggleLaunchAtLogin() {
        store?.toggleLaunchAtLogin()
    }

    @objc private func handleQuit() {
        NSApplication.shared.terminate(nil)
    }
}

// MARK: - Offscreen Retina Snapshot Exporter (`--snapshot-dir`, AuraIsland 1.0)

@MainActor
enum SnapshotExporter {
    struct SnapshotSpec {
        let filename: String
        let makeStore: () -> IslandStateStore
    }

    static let canvasSize = CGSize(width: 1220, height: 480)
    static let retinaScale: CGFloat = 2.0

    static func exportAll(to directoryPath: String) -> Bool {
        let dirURL = URL(fileURLWithPath: directoryPath, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
        } catch {
            fputs("Error: Unable to create snapshot directory at \(directoryPath): \(error)\n", stderr)
            return false
        }

        let specs: [SnapshotSpec] = [
            SnapshotSpec(filename: "01_theme_titanium_media_dock.png") {
                IslandStateStore.makeSnapshotStore(
                    mode: .expanded,
                    tab: .media,
                    theme: .titaniumGlass,
                    hasActiveMedia: true,
                    isPlaying: true,
                    isThemePickerOpen: true
                )
            },
            SnapshotSpec(filename: "02_theme_braun_system.png") {
                IslandStateStore.makeSnapshotStore(
                    mode: .expanded,
                    tab: .system,
                    theme: .braunHardware,
                    hasActiveMedia: false,
                    isPlaying: false,
                    keepAwakeEnabled: true
                )
            },
            SnapshotSpec(filename: "03_theme_glacier_media.png") {
                IslandStateStore.makeSnapshotStore(
                    mode: .expanded,
                    tab: .media,
                    theme: .glacierAurora,
                    hasActiveMedia: true,
                    isPlaying: true
                )
            },
            SnapshotSpec(filename: "04_theme_kyoto_todo.png") {
                IslandStateStore.makeSnapshotStore(
                    mode: .expanded,
                    tab: .todo,
                    theme: .kyotoMatcha,
                    preloadSampleTodos: true,
                    hasActiveMedia: false,
                    isPlaying: false
                )
            },
            SnapshotSpec(filename: "05_theme_cobalt_shelf.png") {
                IslandStateStore.makeSnapshotStore(
                    mode: .expanded,
                    tab: .shelf,
                    theme: .cyberCobalt,
                    preloadSampleShelf: true,
                    hasActiveMedia: false,
                    isPlaying: false
                )
            },
            SnapshotSpec(filename: "06_theme_rose_media.png") {
                IslandStateStore.makeSnapshotStore(
                    mode: .expanded,
                    tab: .media,
                    theme: .midnightRose,
                    hasActiveMedia: true,
                    isPlaying: true
                )
            },
            SnapshotSpec(filename: "07_titanium_system.png") {
                IslandStateStore.makeSnapshotStore(
                    mode: .expanded,
                    tab: .system,
                    theme: .titaniumGlass,
                    hasActiveMedia: false,
                    isPlaying: false,
                    keepAwakeEnabled: true
                )
            },
            SnapshotSpec(filename: "08_titanium_shelf.png") {
                IslandStateStore.makeSnapshotStore(
                    mode: .expanded,
                    tab: .shelf,
                    theme: .titaniumGlass,
                    preloadSampleShelf: true,
                    hasActiveMedia: false,
                    isPlaying: false
                )
            },
            SnapshotSpec(filename: "09_collapsed_titanium.png") {
                IslandStateStore.makeSnapshotStore(
                    mode: .collapsed,
                    tab: .media,
                    theme: .titaniumGlass,
                    hasActiveMedia: true,
                    isPlaying: true
                )
            },
            SnapshotSpec(filename: "10_titanium_idle.png") {
                IslandStateStore.makeSnapshotStore(mode: .expanded, hasActiveMedia: false)
            },
            SnapshotSpec(filename: "11_glacier_external.png") {
                IslandStateStore.makeSnapshotStore(
                    mode: .expanded, theme: .glacierAurora, notchMetrics: .nonNotched, isThemePickerOpen: true
                )
            },
            SnapshotSpec(filename: "12_glacier_peek.png") {
                IslandStateStore.makeSnapshotStore(mode: .peek, theme: .glacierAurora)
            },
            SnapshotSpec(filename: "13_kyoto_peek.png") {
                IslandStateStore.makeSnapshotStore(
                    mode: .peek, theme: .kyotoMatcha, preloadSampleShelf: true, preloadSampleTodos: true,
                    hasActiveMedia: false
                )
            },
            SnapshotSpec(filename: "14_external_playing.png") {
                IslandStateStore.makeSnapshotStore(mode: .collapsed, theme: .midnightRose, notchMetrics: .nonNotched)
            },
            SnapshotSpec(filename: "15_charging.png") {
                IslandStateStore.makeSnapshotStore(
                    mode: .collapsed, hud: .power(
                        .pluggedIn(percentage: 88),
                        battery: BatteryStatus(hasBattery: true, percentage: 88, isCharging: true,
                                               isPluggedIn: true, timeRemainingMinutes: 36)
                    ), hasActiveMedia: false
                )
            },
            SnapshotSpec(filename: "16_low_battery.png") {
                IslandStateStore.makeSnapshotStore(
                    mode: .collapsed, hud: .power(
                        .lowBattery(percentage: 12),
                        battery: BatteryStatus(hasBattery: true, percentage: 12, isCharging: false,
                                               isPluggedIn: false, timeRemainingMinutes: nil)
                    ), hasActiveMedia: false
                )
            },
            SnapshotSpec(filename: "17_rose_idle.png") {
                IslandStateStore.makeSnapshotStore(mode: .expanded, theme: .midnightRose, hasActiveMedia: false)
            },
            SnapshotSpec(filename: "18_braun_idle.png") {
                IslandStateStore.makeSnapshotStore(
                    mode: .expanded, theme: .braunHardware, notchMetrics: .nonNotched,
                    hasActiveMedia: false, isThemePickerOpen: true
                )
            },
            SnapshotSpec(filename: "19_kyoto_idle.png") {
                IslandStateStore.makeSnapshotStore(mode: .expanded, theme: .kyotoMatcha, hasActiveMedia: false)
            },
            SnapshotSpec(filename: "20_glacier_idle.png") {
                IslandStateStore.makeSnapshotStore(mode: .expanded, theme: .glacierAurora, hasActiveMedia: false)
            },
            SnapshotSpec(filename: "21_cobalt_idle.png") {
                IslandStateStore.makeSnapshotStore(mode: .expanded, theme: .cyberCobalt, hasActiveMedia: false)
            },
            SnapshotSpec(filename: "22_shelf_peek.png") {
                IslandStateStore.makeSnapshotStore(mode: .peek, theme: .cyberCobalt, preloadSampleShelf: true, hasActiveMedia: false)
            },
            SnapshotSpec(filename: "23_todo_empty.png") {
                IslandStateStore.makeSnapshotStore(mode: .expanded, tab: .todo, theme: .kyotoMatcha, hasActiveMedia: false)
            },
            SnapshotSpec(filename: "24_shelf_empty.png") {
                IslandStateStore.makeSnapshotStore(mode: .expanded, tab: .shelf, theme: .cyberCobalt, hasActiveMedia: false)
            },
            SnapshotSpec(filename: "25_shelf_collapsed.png") {
                IslandStateStore.makeSnapshotStore(mode: .collapsed, theme: .cyberCobalt, preloadSampleShelf: true, hasActiveMedia: false)
            },
            SnapshotSpec(filename: "26_idle_peek.png") {
                IslandStateStore.makeSnapshotStore(mode: .peek, theme: .titaniumGlass, hasActiveMedia: false)
            },
            SnapshotSpec(filename: "27_glacier_day.png") {
                let store = IslandStateStore.makeSnapshotStore(mode: .expanded, theme: .glacierAurora, hasActiveMedia: false)
                store.metrics.applySnapshotPreviewData(hour: 10)
                return store
            }
        ]

        var allSucceeded = true
        for spec in specs {
            let store = spec.makeStore()
            let view = SnapshotGalleryView(store: store, canvasSize: canvasSize)
            let outputURL = dirURL.appendingPathComponent(spec.filename)
            if render(view: view, to: outputURL) {
                print("Rendered snapshot: \(outputURL.path)")
            } else {
                fputs("Error: Failed to render \(spec.filename)\n", stderr)
                allSucceeded = false
            }
        }
        return allSucceeded
    }

    private static func render<V: View>(view: V, to url: URL) -> Bool {
        let renderer = ImageRenderer(content: view)
        renderer.scale = retinaScale
        renderer.proposedSize = ProposedViewSize(canvasSize)

        guard let cgImage = renderer.cgImage else {
            return false
        }

        let rep = NSBitmapImageRep(cgImage: cgImage)
        rep.size = canvasSize
        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            return false
        }

        do {
            try pngData.write(to: url, options: .atomic)
            return true
        } catch {
            fputs("Error writing \(url.path): \(error)\n", stderr)
            return false
        }
    }
}
