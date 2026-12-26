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

    private let menu = NSMenu()
    private var toggleExpandItem = NSMenuItem()
    private var pinItem = NSMenuItem()
    private var keepAwakeItem = NSMenuItem()
    private var timerSoundItem = NSMenuItem()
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
        store.startServices()
        controller.show()
    }

    func applicationWillTerminate(_ notification: Notification) {
        store?.stopServices()
        windowController?.teardown()
    }

    // MARK: - Status Bar Setup

    private func setupStatusBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: IslandTheme.midnightRose.iconName, accessibilityDescription: "AuraIsland")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "AuraIsland 1.0 — 暗夜玫瑰灵动岛 (⌥Space)"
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

        timerSoundItem = NSMenuItem(
            title: "专注结束提示音",
            action: #selector(handleToggleTimerSound),
            keyEquivalent: ""
        )
        timerSoundItem.target = self
        menu.addItem(timerSoundItem)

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
        keepAwakeItem.state = store.systemControl.isKeepAwakeEnabled ? .on : .off
        timerSoundItem.state = store.timer.soundEnabled ? .on : .off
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

    @objc private func handleToggleKeepAwake() {
        store?.systemControl.toggleKeepAwake()
    }

    @objc private func handleQuickScreenshot() {
        store?.systemControl.captureAreaToClipboard()
    }

    @objc private func handleToggleTimerSound() {
        store?.timer.toggleSoundEnabled()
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

// MARK: - Offscreen Retina Snapshot Exporter (`--snapshot-dir`, Midnight Rose 1.0)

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
            SnapshotSpec(filename: "01_collapsed.png") {
                IslandStateStore.makeSnapshotStore(
                    mode: .collapsed,
                    tab: .media,
                    hasActiveMedia: true,
                    isPlaying: true,
                    timerRunning: false
                )
            },
            SnapshotSpec(filename: "02_peek.png") {
                let store = IslandStateStore.makeSnapshotStore(
                    mode: .peek,
                    tab: .media,
                    hasActiveMedia: true,
                    isPlaying: true,
                    timerRunning: false
                )
                store.isHovering = true
                return store
            },
            SnapshotSpec(filename: "03_expanded_media.png") {
                IslandStateStore.makeSnapshotStore(
                    mode: .expanded,
                    tab: .media,
                    hasActiveMedia: true,
                    isPlaying: true,
                    timerRunning: false
                )
            },
            SnapshotSpec(filename: "04_expanded_timer.png") {
                IslandStateStore.makeSnapshotStore(
                    mode: .expanded,
                    tab: .timer,
                    hasActiveMedia: false,
                    isPlaying: false,
                    timerRunning: true
                )
            },
            SnapshotSpec(filename: "05_expanded_shelf.png") {
                IslandStateStore.makeSnapshotStore(
                    mode: .expanded,
                    tab: .shelf,
                    preloadSampleShelf: true,
                    hasActiveMedia: false,
                    isPlaying: false,
                    timerRunning: false
                )
            },
            SnapshotSpec(filename: "06_expanded_system_controls.png") {
                let chargingHUD = TransientHUDItem(
                    kind: .charging,
                    title: "正在快充",
                    subtitle: "电量 88% · 预计 36 分钟充满",
                    symbolName: "bolt.fill",
                    accentHex: "#4ADE80",
                    progress: 0.88,
                    duration: 3.0
                )
                return IslandStateStore.makeSnapshotStore(
                    mode: .expanded,
                    tab: .system,
                    hud: chargingHUD,
                    hasActiveMedia: false,
                    isPlaying: false,
                    timerRunning: false,
                    keepAwakeEnabled: true
                )
            },
            SnapshotSpec(filename: "07_silent_idle.png") {
                IslandStateStore.makeSnapshotStore(
                    mode: .expanded,
                    tab: .media,
                    hasActiveMedia: false,
                    isPlaying: false,
                    timerRunning: false
                )
            },
            SnapshotSpec(filename: "08_drag_airdrop.png") {
                let store = IslandStateStore.makeSnapshotStore(
                    mode: .collapsed,
                    tab: .shelf,
                    hasActiveMedia: false,
                    isPlaying: false,
                    timerRunning: false
                )
                store.isDraggingFile = true
                return store
            },
            SnapshotSpec(filename: "09_horizontal_airdrop_hud.png") {
                let airDropHUD = TransientHUDItem(
                    kind: .airDrop,
                    title: "已唤起隔空投送",
                    subtitle: "Go语言学习手册.pdf",
                    symbolName: "dot.radiowaves.left.and.right",
                    accentHex: "#FF94BE",
                    duration: 1.8
                )
                return IslandStateStore.makeSnapshotStore(
                    mode: .collapsed,
                    tab: .shelf,
                    hud: airDropHUD,
                    hasActiveMedia: false,
                    isPlaying: false,
                    timerRunning: false
                )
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
