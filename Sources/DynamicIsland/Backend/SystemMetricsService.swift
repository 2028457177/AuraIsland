import AppKit
import Darwin
import Foundation
import IOKit.ps
import UniformTypeIdentifiers

// MARK: - System Telemetry Models

public enum PowerEvent: Sendable, Equatable {
    case pluggedIn(percentage: Int)
    case unplugged(percentage: Int)
    case fullyCharged
    case lowBattery(percentage: Int)
}

public struct BatteryStatus: Sendable, Equatable {
    public let hasBattery: Bool
    public let percentage: Int
    public let isCharging: Bool
    public let isPluggedIn: Bool
    public let timeRemainingMinutes: Int?

    public init(
        hasBattery: Bool,
        percentage: Int,
        isCharging: Bool,
        isPluggedIn: Bool,
        timeRemainingMinutes: Int? = nil
    ) {
        self.hasBattery = hasBattery
        self.percentage = min(100, max(0, percentage))
        self.isCharging = isCharging
        self.isPluggedIn = isPluggedIn
        self.timeRemainingMinutes = timeRemainingMinutes
    }

    public var fraction: Double {
        Double(percentage) / 100.0
    }

    public var statusDescription: String {
        if !hasBattery {
            return "外接电源"
        }
        if isCharging {
            if let mins = timeRemainingMinutes, mins > 0 {
                return "正在充电 · 约 \(Self.formatMinutes(mins))"
            }
            return "正在充电"
        }
        if isPluggedIn && percentage >= 99 {
            return "电量已充满"
        }
        if isPluggedIn {
            return "已接通电源"
        }
        if let mins = timeRemainingMinutes, mins > 0 {
            return "剩余 \(Self.formatMinutes(mins))"
        }
        return "电池供电"
    }

    private static func formatMinutes(_ minutes: Int) -> String {
        let h = minutes / 60
        let m = minutes % 60
        if h > 0 {
            return "\(h) 小时 \(m) 分钟"
        }
        return "\(m) 分钟"
    }
}

public struct SystemMetricsSnapshot: Sendable, Equatable {
    public let cpuUsage: Double
    public let memoryUsage: Double
    public let memoryUsedGB: Double
    public let memoryTotalGB: Double
    public let battery: BatteryStatus
    public let timestamp: Date

    public init(
        cpuUsage: Double,
        memoryUsage: Double,
        memoryUsedGB: Double,
        memoryTotalGB: Double,
        battery: BatteryStatus,
        timestamp: Date = Date()
    ) {
        self.cpuUsage = min(1.0, max(0.0, cpuUsage))
        self.memoryUsage = min(1.0, max(0.0, memoryUsage))
        self.memoryUsedGB = max(0, memoryUsedGB)
        self.memoryTotalGB = max(1, memoryTotalGB)
        self.battery = battery
        self.timestamp = timestamp
    }

    public var cpuPercent: Int {
        Int((cpuUsage * 100).rounded())
    }

    public var memoryPercent: Int {
        Int((memoryUsage * 100).rounded())
    }

    public var formattedMemorySummary: String {
        String(format: "%.1f / %.0f GB", memoryUsedGB, memoryTotalGB)
    }

    public static let placeholder = SystemMetricsSnapshot(
        cpuUsage: 0.24,
        memoryUsage: 0.56,
        memoryUsedGB: 9.0,
        memoryTotalGB: 16.0,
        battery: BatteryStatus(
            hasBattery: true,
            percentage: 86,
            isCharging: true,
            isPluggedIn: true,
            timeRemainingMinutes: 42
        )
    )
}

// MARK: - Low-Level Mach & IOKit Sampler

private final class HardwareMetricsCollector: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.auraisland.metrics.collector", qos: .utility)
    private var previousCPUInfo: processor_info_array_t?
    private var previousCPUInfoCount: mach_msg_type_number_t = 0

    deinit {
        if let prev = previousCPUInfo {
            let size = vm_size_t(previousCPUInfoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: prev), size)
        }
    }

    func sampleAsync() async -> SystemMetricsSnapshot {
        await withCheckedContinuation { continuation in
            queue.async { [weak self] in
                guard let self else {
                    continuation.resume(returning: .placeholder)
                    return
                }
                let cpu = self.sampleCPUUsage()
                let memory = self.sampleMemoryUsage()
                let battery = self.sampleBatteryStatus()
                let snapshot = SystemMetricsSnapshot(
                    cpuUsage: cpu,
                    memoryUsage: memory.ratio,
                    memoryUsedGB: memory.usedGB,
                    memoryTotalGB: memory.totalGB,
                    battery: battery,
                    timestamp: Date()
                )
                continuation.resume(returning: snapshot)
            }
        }
    }

    private func sampleCPUUsage() -> Double {
        var numCPUsU: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0

        let result = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &numCPUsU,
            &cpuInfo,
            &numCPUInfo
        )

        guard result == KERN_SUCCESS, let currentInfo = cpuInfo else {
            return 0.16
        }

        let cpuCount = Int(numCPUsU)
        var totalInUse: Double = 0
        var totalTicks: Double = 0

        for core in 0..<cpuCount {
            let offset = Int(CPU_STATE_MAX) * core
            let user = Double(currentInfo[offset + Int(CPU_STATE_USER)])
            let system = Double(currentInfo[offset + Int(CPU_STATE_SYSTEM)])
            let nice = Double(currentInfo[offset + Int(CPU_STATE_NICE)])
            let idle = Double(currentInfo[offset + Int(CPU_STATE_IDLE)])

            if let prevInfo = previousCPUInfo, Int(previousCPUInfoCount) >= offset + Int(CPU_STATE_MAX) {
                let prevUser = Double(prevInfo[offset + Int(CPU_STATE_USER)])
                let prevSystem = Double(prevInfo[offset + Int(CPU_STATE_SYSTEM)])
                let prevNice = Double(prevInfo[offset + Int(CPU_STATE_NICE)])
                let prevIdle = Double(prevInfo[offset + Int(CPU_STATE_IDLE)])

                let deltaInUse = max(0, (user - prevUser) + (system - prevSystem) + (nice - prevNice))
                let deltaTotal = max(0, deltaInUse + max(0, idle - prevIdle))
                totalInUse += deltaInUse
                totalTicks += deltaTotal
            } else {
                let inUse = user + system + nice
                let all = inUse + idle
                totalInUse += inUse
                totalTicks += all
            }
        }

        if let prevInfo = previousCPUInfo {
            let prevSize = vm_size_t(previousCPUInfoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: prevInfo), prevSize)
        }

        previousCPUInfo = currentInfo
        previousCPUInfoCount = numCPUInfo

        guard totalTicks > 0 else { return 0.12 }
        return min(1.0, max(0.0, totalInUse / totalTicks))
    }

    private func sampleMemoryUsage() -> (ratio: Double, usedGB: Double, totalGB: Double) {
        let totalBytes = Double(ProcessInfo.processInfo.physicalMemory)
        let totalGB = max(1.0, totalBytes / 1_073_741_824.0)

        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )

        let kr: kern_return_t = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &count)
            }
        }

        guard kr == KERN_SUCCESS else {
            return (0.52, totalGB * 0.52, totalGB)
        }

        let pageSize = Double(UInt64(getpagesize()))
        let activeBytes = Double(stats.active_count) * pageSize
        let wiredBytes = Double(stats.wire_count) * pageSize
        let compressedBytes = Double(stats.compressor_page_count) * pageSize
        let usedBytes = activeBytes + wiredBytes + compressedBytes
        let usedGB = min(totalGB, max(0, usedBytes / 1_073_741_824.0))
        let ratio = min(1.0, max(0.0, usedBytes / max(1.0, totalBytes)))
        return (ratio, usedGB, totalGB)
    }

    private func sampleBatteryStatus() -> BatteryStatus {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef],
              !sources.isEmpty
        else {
            return BatteryStatus(hasBattery: false, percentage: 100, isCharging: false, isPluggedIn: true)
        }

        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any] else {
                continue
            }

            let type = description[kIOPSTypeKey as String] as? String
            if type == kIOPSInternalBatteryType as String || description[kIOPSCurrentCapacityKey as String] != nil {
                let current = description[kIOPSCurrentCapacityKey as String] as? Int ?? 100
                let maxCap = max(1, description[kIOPSMaxCapacityKey as String] as? Int ?? 100)
                let percent = Int((Double(current) / Double(maxCap) * 100.0).rounded())
                let isCharging = description[kIOPSIsChargingKey as String] as? Bool ?? false
                let powerState = description[kIOPSPowerSourceStateKey as String] as? String
                let isPluggedIn = (powerState == kIOPSACPowerValue as String) || isCharging

                let rawTime: Int?
                if isCharging {
                    let t = description[kIOPSTimeToFullChargeKey as String] as? Int
                    rawTime = (t != nil && t! > 0) ? t : nil
                } else {
                    let t = description[kIOPSTimeToEmptyKey as String] as? Int
                    rawTime = (t != nil && t! > 0) ? t : nil
                }

                return BatteryStatus(
                    hasBattery: true,
                    percentage: percent,
                    isCharging: isCharging,
                    isPluggedIn: isPluggedIn,
                    timeRemainingMinutes: rawTime
                )
            }
        }

        return BatteryStatus(hasBattery: false, percentage: 100, isCharging: false, isPluggedIn: true)
    }
}

// MARK: - SystemMetricsService

@MainActor
public final class SystemMetricsService: ObservableObject {
    public static let maxHistoryPoints = 20

    @Published public private(set) var current: SystemMetricsSnapshot
    @Published public private(set) var cpuHistory: [Double]
    @Published public private(set) var memoryHistory: [Double]

    public var onPowerEvent: ((PowerEvent, BatteryStatus) -> Void)?

    private let collector = HardwareMetricsCollector()
    private var monitorTask: Task<Void, Never>?
    private var previousBattery: BatteryStatus?
    private var didAlertLowBattery: Bool = false

    public init() {
        self.current = .placeholder
        self.cpuHistory = [
            0.16, 0.19, 0.23, 0.20, 0.25, 0.29, 0.26, 0.22, 0.27, 0.32,
            0.29, 0.24, 0.22, 0.28, 0.34, 0.30, 0.26, 0.23, 0.27, 0.24
        ]
        self.memoryHistory = [
            0.49, 0.50, 0.51, 0.51, 0.52, 0.53, 0.54, 0.53, 0.54, 0.55,
            0.55, 0.56, 0.55, 0.56, 0.57, 0.56, 0.56, 0.57, 0.56, 0.56
        ]
    }

    deinit {
        monitorTask?.cancel()
    }

    public func startMonitoring(interval: TimeInterval = 1.5) {
        stopMonitoring()
        let clampedInterval = max(0.5, interval)

        monitorTask = Task { [weak self] in
            guard let self else { return }
            await self.performSample(suppressPowerAlerts: true)

            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(clampedInterval * 1_000_000_000))
                guard !Task.isCancelled else { break }
                await self.performSample(suppressPowerAlerts: false)
            }
        }
    }

    public func stopMonitoring() {
        monitorTask?.cancel()
        monitorTask = nil
    }

    public func sampleNow() {
        Task { [weak self] in
            await self?.performSample(suppressPowerAlerts: false)
        }
    }

    public func applySnapshotPreviewData() {
        let preview = SystemMetricsSnapshot(
            cpuUsage: 0.32,
            memoryUsage: 0.61,
            memoryUsedGB: 14.6,
            memoryTotalGB: 24.0,
            battery: BatteryStatus(
                hasBattery: true,
                percentage: 88,
                isCharging: true,
                isPluggedIn: true,
                timeRemainingMinutes: 36
            )
        )
        current = preview
        cpuHistory = [
            0.16, 0.19, 0.24, 0.22, 0.28, 0.36, 0.31, 0.26, 0.33, 0.44,
            0.40, 0.31, 0.29, 0.35, 0.46, 0.41, 0.36, 0.30, 0.38, 0.32
        ]
        memoryHistory = [
            0.52, 0.53, 0.54, 0.54, 0.55, 0.56, 0.57, 0.58, 0.57, 0.58,
            0.59, 0.60, 0.60, 0.61, 0.62, 0.61, 0.61, 0.62, 0.63, 0.61
        ]
    }

    private func performSample(suppressPowerAlerts: Bool) async {
        let snapshot = await collector.sampleAsync()
        let prev = previousBattery
        previousBattery = snapshot.battery

        current = snapshot
        appendHistory(&cpuHistory, value: snapshot.cpuUsage)
        appendHistory(&memoryHistory, value: snapshot.memoryUsage)

        let bat = snapshot.battery
        if bat.isPluggedIn || bat.percentage > 22 {
            didAlertLowBattery = false
        }

        guard !suppressPowerAlerts, let prev, bat.hasBattery else { return }

        if !prev.isPluggedIn && bat.isPluggedIn {
            onPowerEvent?(.pluggedIn(percentage: bat.percentage), bat)
        } else if prev.isPluggedIn && !bat.isPluggedIn {
            onPowerEvent?(.unplugged(percentage: bat.percentage), bat)
        } else if prev.percentage < 100 && bat.percentage >= 100 && bat.isPluggedIn {
            onPowerEvent?(.fullyCharged, bat)
        } else if !bat.isPluggedIn && bat.percentage <= 20 && !didAlertLowBattery {
            didAlertLowBattery = true
            onPowerEvent?(.lowBattery(percentage: bat.percentage), bat)
        }
    }

    private func appendHistory(_ array: inout [Double], value: Double) {
        array.append(min(1.0, max(0.0, value)))
        if array.count > Self.maxHistoryPoints {
            array.removeFirst(array.count - Self.maxHistoryPoints)
        }
    }
}

// MARK: - Persistent Real File Shelf Models & Store

public enum ShelfFileCategory: String, Sendable, Codable, Equatable {
    case document
    case image
    case code
    case archive
    case media
    case folder
    case other
}

public struct ShelfFileItem: Identifiable, Sendable, Equatable, Codable {
    public let id: UUID
    public let url: URL
    public let name: String
    public let fileExtension: String
    public let byteSize: Int64
    public let symbolName: String
    public let category: ShelfFileCategory
    public let addedAt: Date

    public init(
        id: UUID = UUID(),
        url: URL,
        name: String,
        fileExtension: String,
        byteSize: Int64,
        symbolName: String,
        category: ShelfFileCategory,
        addedAt: Date = Date()
    ) {
        self.id = id
        self.url = url
        self.name = name
        self.fileExtension = fileExtension
        self.byteSize = max(0, byteSize)
        self.symbolName = symbolName
        self.category = category
        self.addedAt = addedAt
    }

    public var formattedSize: String {
        if category == .folder && byteSize == 0 {
            return "文件夹"
        }
        return ByteCountFormatter.string(fromByteCount: byteSize, countStyle: .file)
    }

    public var relativeTimeText: String {
        let elapsed = max(0, Int(Date().timeIntervalSince(addedAt)))
        if elapsed < 60 { return "刚刚" }
        if elapsed < 3600 { return "\(elapsed / 60) 分钟前" }
        return "\(elapsed / 3600) 小时前"
    }

    public static func from(url: URL) -> ShelfFileItem {
        let standardized = url.standardizedFileURL
        let fileName = standardized.lastPathComponent
        let ext = standardized.pathExtension.lowercased()
        let values = try? standardized.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey])
        let isDirectory = values?.isDirectory ?? false
        let size = Int64(values?.fileSize ?? 0)
        let classification = Self.classify(extension: ext, isDirectory: isDirectory)

        return ShelfFileItem(
            url: standardized,
            name: fileName.isEmpty ? standardized.path : fileName,
            fileExtension: ext,
            byteSize: size,
            symbolName: classification.symbol,
            category: classification.category,
            addedAt: Date()
        )
    }

    private static func classify(extension ext: String, isDirectory: Bool) -> (symbol: String, category: ShelfFileCategory) {
        if isDirectory {
            return ("folder.fill", .folder)
        }
        switch ext {
        case "png", "jpg", "jpeg", "heic", "webp", "gif", "svg", "tiff", "psd", "fig":
            return ("photo.fill", .image)
        case "pdf":
            return ("doc.richtext.fill", .document)
        case "md", "txt", "rtf", "doc", "docx", "pages", "key", "numbers", "csv":
            return ("doc.text.fill", .document)
        case "swift", "ts", "tsx", "js", "py", "rs", "go", "json", "yaml", "yml", "html", "css", "sh":
            return ("chevron.left.forwardslash.chevron.right", .code)
        case "zip", "tar", "gz", "dmg", "pkg", "7z", "rar":
            return ("archivebox.fill", .archive)
        case "mp3", "wav", "m4a", "flac", "aac", "mp4", "mov", "mkv", "webm":
            return ("waveform.circle.fill", .media)
        default:
            return ("doc.fill", .other)
        }
    }
}

private enum ShelfThumbnailLoader {
    static func loadImageThumbnail(url: URL, maxPixelSize: CGFloat = 96) async -> Data? {
        await Task.detached(priority: .utility) {
            guard FileManager.default.fileExists(atPath: url.path),
                  let sourceImage = NSImage(contentsOf: url)
            else {
                return nil
            }

            let srcSize = sourceImage.size
            guard srcSize.width > 0, srcSize.height > 0 else { return nil }
            let scale = min(maxPixelSize / srcSize.width, maxPixelSize / srcSize.height, 1.0)
            let targetSize = NSSize(
                width: max(16, (srcSize.width * scale).rounded()),
                height: max(16, (srcSize.height * scale).rounded())
            )

            let resized = NSImage(size: targetSize)
            resized.lockFocus()
            NSGraphicsContext.current?.imageInterpolation = .high
            sourceImage.draw(
                in: NSRect(origin: .zero, size: targetSize),
                from: NSRect(origin: .zero, size: srcSize),
                operation: .copy,
                fraction: 1.0
            )
            resized.unlockFocus()
            return resized.tiffRepresentation
        }.value
    }
}

@MainActor
public final class ShelfStore: ObservableObject {
    private static let persistedPathsKey = "com.auraisland.shelfFilePaths"

    @Published public private(set) var items: [ShelfFileItem] = []
    @Published public private(set) var thumbnailDataByID: [UUID: Data] = [:]

    private let persistToDefaults: Bool

    public init(persistToDefaults: Bool = true) {
        self.persistToDefaults = persistToDefaults
        if persistToDefaults {
            restorePersistedFiles()
        }
    }

    public var isEmpty: Bool { items.isEmpty }
    public var count: Int { items.count }

    /// Returns a real image thumbnail if loaded, or the native macOS Finder file icon (`NSWorkspace.icon(forFile:)`).
    public func iconImage(for item: ShelfFileItem) -> NSImage {
        if let thumbData = thumbnailDataByID[item.id], let img = NSImage(data: thumbData) {
            return img
        }
        if FileManager.default.fileExists(atPath: item.url.path) {
            let icon = NSWorkspace.shared.icon(forFile: item.url.path)
            icon.size = NSSize(width: 32, height: 32)
            return icon
        }
        let fallback = NSImage(systemSymbolName: item.symbolName, accessibilityDescription: item.name)
            ?? NSImage()
        return fallback
    }

    public func hasRealThumbnail(for item: ShelfFileItem) -> Bool {
        thumbnailDataByID[item.id] != nil
    }

    @discardableResult
    public func addFiles(urls: [URL]) -> [ShelfFileItem] {
        var added: [ShelfFileItem] = []
        for url in urls {
            let standardized = url.standardizedFileURL
            guard FileManager.default.fileExists(atPath: standardized.path) else { continue }
            if items.contains(where: { $0.url.standardizedFileURL == standardized }) {
                continue
            }
            let item = ShelfFileItem.from(url: standardized)
            items.insert(item, at: 0)
            added.append(item)
            scheduleThumbnailIfImage(item)
        }
        if !added.isEmpty {
            savePersistedFiles()
        }
        return added
    }

    public func removeItem(id: UUID) {
        items.removeAll { $0.id == id }
        thumbnailDataByID.removeValue(forKey: id)
        savePersistedFiles()
    }

    public func openItem(id: UUID) {
        guard let item = items.first(where: { $0.id == id }) else { return }
        guard FileManager.default.fileExists(atPath: item.url.path) else {
            removeItem(id: id)
            return
        }
        NSWorkspace.shared.open(item.url)
    }

    public func revealInFinder(id: UUID) {
        guard let item = items.first(where: { $0.id == id }) else { return }
        guard FileManager.default.fileExists(atPath: item.url.path) else {
            removeItem(id: id)
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    @discardableResult
    public func copyItemToPasteboard(id: UUID) -> ShelfFileItem? {
        guard let item = items.first(where: { $0.id == id }) else { return nil }
        guard FileManager.default.fileExists(atPath: item.url.path) else {
            removeItem(id: id)
            return nil
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([item.url as NSURL])
        return item
    }

    /// Invokes native macOS AirDrop (`NSSharingService.Name.sendViaAirDrop`) for the given file URLs.
    @discardableResult
    public func sendViaAirDrop(urls: [URL]) -> Bool {
        let validURLs = urls
            .map(\.standardizedFileURL)
            .filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !validURLs.isEmpty else { return false }

        if let airDropService = NSSharingService(named: .sendViaAirDrop),
           airDropService.canPerform(withItems: validURLs) {
            NSApp.activate(ignoringOtherApps: true)
            airDropService.perform(withItems: validURLs)
            return true
        }
        return false
    }

    /// Invokes native macOS AirDrop for a single stashed item by ID.
    @discardableResult
    public func sendItemViaAirDrop(id: UUID) -> ShelfFileItem? {
        guard let item = items.first(where: { $0.id == id }) else { return nil }
        guard FileManager.default.fileExists(atPath: item.url.path) else {
            removeItem(id: id)
            return nil
        }
        return sendViaAirDrop(urls: [item.url]) ? item : nil
    }

    public func clearAll() {
        items.removeAll()
        thumbnailDataByID.removeAll()
        savePersistedFiles()
    }

    /// Internal QA snapshot loader (never persisted or exposed to production UI).
    internal func loadSnapshotItems(_ previewItems: [ShelfFileItem]) {
        items = previewItems
    }

    // MARK: - Persistence & Thumbnail Generation

    private func restorePersistedFiles() {
        guard let savedPaths = UserDefaults.standard.stringArray(forKey: Self.persistedPathsKey) else {
            return
        }
        var restored: [ShelfFileItem] = []
        var validPaths: [String] = []
        for path in savedPaths {
            guard FileManager.default.fileExists(atPath: path) else { continue }
            let url = URL(fileURLWithPath: path).standardizedFileURL
            guard !restored.contains(where: { $0.url == url }) else { continue }
            let item = ShelfFileItem.from(url: url)
            restored.append(item)
            validPaths.append(url.path)
        }
        items = restored
        if validPaths.count != savedPaths.count {
            UserDefaults.standard.set(validPaths, forKey: Self.persistedPathsKey)
        }
        for item in restored {
            scheduleThumbnailIfImage(item)
        }
    }

    private func savePersistedFiles() {
        guard persistToDefaults else { return }
        let paths = items.map { $0.url.standardizedFileURL.path }
        UserDefaults.standard.set(paths, forKey: Self.persistedPathsKey)
    }

    private func scheduleThumbnailIfImage(_ item: ShelfFileItem) {
        guard item.category == .image else { return }
        let itemID = item.id
        let url = item.url
        Task { [weak self] in
            guard let data = await ShelfThumbnailLoader.loadImageThumbnail(url: url) else { return }
            guard let self, self.items.contains(where: { $0.id == itemID }) else { return }
            self.thumbnailDataByID[itemID] = data
        }
    }
}

// MARK: - Focus Pomodoro Timer Engine (5 / 15 / 25 / 45m + Daily Stats + Native Sound)

public enum FocusTimerPreset: Int, CaseIterable, Identifiable, Sendable {
    case short = 5
    case medium = 15
    case deep = 25
    case ultra = 45

    public var id: Int { rawValue }
    public var minutes: Int { rawValue }
    public var duration: TimeInterval { TimeInterval(rawValue * 60) }
    public var label: String { "\(rawValue) 分钟" }
    public var compactLabel: String { "\(rawValue)m" }

    public var title: String {
        switch self {
        case .short: return "快速专注"
        case .medium: return "轻度心流"
        case .deep: return "标准番茄"
        case .ultra: return "深度沉浸"
        }
    }
}

public enum FocusTimerState: String, Sendable, Equatable {
    case idle
    case running
    case paused
    case completed
}

@MainActor
public final class FocusTimerEngine: ObservableObject {
    private static let statsDateKey = "com.auraisland.focus.statsDate"
    private static let statsSessionsKey = "com.auraisland.focus.todaySessions"
    private static let statsMinutesKey = "com.auraisland.focus.todayMinutes"
    private static let soundEnabledKey = "com.auraisland.focus.soundEnabled"

    @Published public private(set) var selectedPreset: FocusTimerPreset = .deep
    @Published public private(set) var totalDuration: TimeInterval = FocusTimerPreset.deep.duration
    @Published public private(set) var remainingTime: TimeInterval = FocusTimerPreset.deep.duration
    @Published public private(set) var state: FocusTimerState = .idle
    @Published public private(set) var todayCompletedSessions: Int = 0
    @Published public private(set) var todayFocusedMinutes: Int = 0
    @Published public var soundEnabled: Bool {
        didSet {
            if persistStats {
                UserDefaults.standard.set(soundEnabled, forKey: Self.soundEnabledKey)
            }
        }
    }

    public var onTimerCompleted: ((FocusTimerPreset) -> Void)?

    private let persistStats: Bool
    private var timerTask: Task<Void, Never>?

    public init(persistStats: Bool = true) {
        self.persistStats = persistStats
        if persistStats {
            if UserDefaults.standard.object(forKey: Self.soundEnabledKey) != nil {
                self.soundEnabled = UserDefaults.standard.bool(forKey: Self.soundEnabledKey)
            } else {
                self.soundEnabled = true
            }
            loadTodayStats()
        } else {
            self.soundEnabled = true
        }
    }

    deinit {
        timerTask?.cancel()
    }

    public var completedSessions: Int { todayCompletedSessions }

    public var progress: Double {
        guard totalDuration > 0 else { return 0 }
        return min(1.0, max(0.0, 1.0 - (remainingTime / totalDuration)))
    }

    public var remainingFraction: Double {
        1.0 - progress
    }

    public var isRunning: Bool {
        state == .running
    }

    public var isActive: Bool {
        state == .running || state == .paused
    }

    public var formattedRemaining: String {
        let total = max(0, Int(remainingTime.rounded(.up)))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    public var todaySummaryText: String {
        refreshDateRolloverIfNeeded()
        if todayCompletedSessions <= 0 {
            return "今日尚未完成专注"
        }
        return "今日 \(todayCompletedSessions) 次 · \(todayFocusedMinutes) 分钟"
    }

    public func toggleSoundEnabled() {
        soundEnabled.toggle()
    }

    public func selectPreset(_ preset: FocusTimerPreset, autoStart: Bool = false) {
        stopTicker()
        selectedPreset = preset
        totalDuration = preset.duration
        remainingTime = preset.duration
        state = .idle
        if autoStart {
            start()
        }
    }

    public func start() {
        refreshDateRolloverIfNeeded()
        if state == .completed || remainingTime <= 0 {
            remainingTime = totalDuration
        }
        state = .running
        startTicker()
    }

    public func pause() {
        guard state == .running else { return }
        stopTicker()
        state = .paused
    }

    public func toggleStartPause() {
        if state == .running {
            pause()
        } else {
            start()
        }
    }

    public func reset() {
        stopTicker()
        remainingTime = totalDuration
        state = .idle
    }

    internal func applySnapshotState(
        preset: FocusTimerPreset = .deep,
        remaining: TimeInterval = 18 * 60 + 24,
        state: FocusTimerState = .running,
        todaySessions: Int = 2,
        todayMinutes: Int = 50
    ) {
        stopTicker()
        self.selectedPreset = preset
        self.totalDuration = preset.duration
        self.remainingTime = min(preset.duration, max(0, remaining))
        self.state = state
        self.todayCompletedSessions = todaySessions
        self.todayFocusedMinutes = todayMinutes
    }

    private func startTicker() {
        stopTicker()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard !Task.isCancelled, let self else { break }
                guard self.state == .running else { break }

                let next = max(0, self.remainingTime - 0.25)
                self.remainingTime = next

                if next <= 0 {
                    self.state = .completed
                    self.recordCompletedSession(minutes: self.selectedPreset.minutes)
                    self.stopTicker()
                    if self.soundEnabled {
                        NSSound(named: NSSound.Name("Glass"))?.play()
                    }
                    self.onTimerCompleted?(self.selectedPreset)
                    break
                }
            }
        }
    }

    private func stopTicker() {
        timerTask?.cancel()
        timerTask = nil
    }

    private func recordCompletedSession(minutes: Int) {
        refreshDateRolloverIfNeeded()
        todayCompletedSessions += 1
        todayFocusedMinutes += max(1, minutes)
        saveTodayStats()
    }

    private func loadTodayStats() {
        let today = Self.currentDateKey()
        let savedDate = UserDefaults.standard.string(forKey: Self.statsDateKey)
        if savedDate == today {
            todayCompletedSessions = max(0, UserDefaults.standard.integer(forKey: Self.statsSessionsKey))
            todayFocusedMinutes = max(0, UserDefaults.standard.integer(forKey: Self.statsMinutesKey))
        } else {
            todayCompletedSessions = 0
            todayFocusedMinutes = 0
            saveTodayStats()
        }
    }

    private func refreshDateRolloverIfNeeded() {
        guard persistStats else { return }
        let today = Self.currentDateKey()
        if UserDefaults.standard.string(forKey: Self.statsDateKey) != today {
            todayCompletedSessions = 0
            todayFocusedMinutes = 0
            saveTodayStats()
        }
    }

    private func saveTodayStats() {
        guard persistStats else { return }
        UserDefaults.standard.set(Self.currentDateKey(), forKey: Self.statsDateKey)
        UserDefaults.standard.set(todayCompletedSessions, forKey: Self.statsSessionsKey)
        UserDefaults.standard.set(todayFocusedMinutes, forKey: Self.statsMinutesKey)
    }

    private static func currentDateKey() -> String {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        let y = components.year ?? 2026
        let m = components.month ?? 1
        let d = components.day ?? 1
        return String(format: "%04d-%02d-%02d", y, m, d)
    }
}
