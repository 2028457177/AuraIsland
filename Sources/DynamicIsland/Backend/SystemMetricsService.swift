import AppKit
import CoreGraphics
import Darwin
import Foundation
import ImageIO
import IOKit.ps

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
    var isDaylight: Bool {
        (6..<18).contains(Calendar.current.component(.hour, from: timestamp))
    }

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
    // Reuse the host send right across samples and release it with the collector.
    private let host = mach_host_self()
    private var previousCPUInfo: processor_info_array_t?
    private var previousCPUInfoCount: mach_msg_type_number_t = 0

    deinit {
        mach_port_deallocate(mach_task_self_, host)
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

    func sampleBatteryAsync() async -> BatteryStatus {
        await withCheckedContinuation { continuation in
            queue.async { [weak self] in
                guard let self else {
                    continuation.resume(returning: BatteryStatus(hasBattery: false, percentage: 100, isCharging: false, isPluggedIn: true))
                    return
                }
                continuation.resume(returning: self.sampleBatteryStatus())
            }
        }
    }

    private func sampleCPUUsage() -> Double {
        var numCPUsU: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0

        let result = host_processor_info(
            host,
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
                host_statistics64(host, HOST_VM_INFO64, rebound, &count)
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
        autoreleasepool {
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
}

// MARK: - Event-Driven IOKit Power Source Observer (Zero Idle Polling Wakeups)

private final class PowerSourceNotificationObserver: @unchecked Sendable {
    private let lock = NSLock()
    private var runLoopSource: CFRunLoopSource?
    private var onChange: (@Sendable () -> Void)?

    var isActive: Bool {
        lock.lock()
        defer { lock.unlock() }
        return runLoopSource != nil
    }

    init(onChange: @escaping @Sendable () -> Void) {
        self.onChange = onChange
        let context = Unmanaged.passUnretained(self).toOpaque()
        let callback: IOPowerSourceCallbackType = { context in
            guard let context else { return }
            let observer = Unmanaged<PowerSourceNotificationObserver>.fromOpaque(context).takeUnretainedValue()
            observer.fire()
        }
        if let unmanagedSource = IOPSNotificationCreateRunLoopSource(callback, context) {
            let source = unmanagedSource.takeRetainedValue()
            lock.lock()
            self.runLoopSource = source
            lock.unlock()
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
    }

    deinit {
        invalidate()
    }

    func invalidate() {
        lock.lock()
        let source = runLoopSource
        runLoopSource = nil
        onChange = nil
        lock.unlock()

        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            CFRunLoopSourceInvalidate(source)
        }
    }

    private func fire() {
        lock.lock()
        let handler = onChange
        lock.unlock()
        handler?()
    }
}

// MARK: - SystemMetricsService

@MainActor
public final class SystemMetricsService: ObservableObject {
    public static let maxHistoryPoints = 20

    public enum SamplingVisibility: Equatable, Sendable {
        case collapsed
        case expandedOther
        case expandedSystem
    }

    @Published public private(set) var current: SystemMetricsSnapshot
    @Published public private(set) var cpuHistory: [Double]
    @Published public private(set) var memoryHistory: [Double]

    public var onPowerEvent: ((PowerEvent, BatteryStatus) -> Void)?

    private let collector = HardwareMetricsCollector()
    private var monitorTask: Task<Void, Never>?
    private var powerNotificationTask: Task<Void, Never>?
    private var powerObserver: PowerSourceNotificationObserver?
    private var previousBattery: BatteryStatus?
    private var didAlertLowBattery: Bool = false
    private var isMonitoring: Bool = false
    private var fullSamplingInterval: TimeInterval = 1.5
    private var expandedBatteryInterval: TimeInterval = 6.0
    private var collapsedBatteryInterval: TimeInterval = 15.0
    private var visibility: SamplingVisibility = .collapsed
    private var hasExplicitVisibility: Bool = false
    private var activeTaskMode: SamplingVisibility? = nil
    private var activeTaskInterval: TimeInterval? = nil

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
        powerNotificationTask?.cancel()
        powerObserver?.invalidate()
    }

    public func setActiveVisibility(isExpanded: Bool, isSystemTab: Bool) {
        setVisibility(isExpanded: isExpanded, isSystemTab: isSystemTab)
    }

    public func setVisibility(isExpanded: Bool, isSystemTab: Bool) {
        hasExplicitVisibility = true
        let nextVisibility: SamplingVisibility = isExpanded
            ? (isSystemTab ? .expandedSystem : .expandedOther)
            : .collapsed
        guard nextVisibility != visibility else { return }
        visibility = nextVisibility

        if isMonitoring {
            restartSamplingTaskIfNeeded(suppressInitialPowerAlerts: previousBattery == nil)
        }
    }

    public func startMonitoring(interval: TimeInterval = 1.5) {
        let clamped = max(0.5, interval)
        let targetVisibility: SamplingVisibility
        if clamped >= 10.0 {
            hasExplicitVisibility = false
            collapsedBatteryInterval = clamped
            targetVisibility = .collapsed
        } else if clamped >= 4.0 {
            hasExplicitVisibility = false
            expandedBatteryInterval = clamped
            targetVisibility = .expandedOther
        } else {
            fullSamplingInterval = clamped
            targetVisibility = hasExplicitVisibility ? visibility : .expandedSystem
        }

        let wasMonitoring = isMonitoring
        isMonitoring = true
        visibility = targetVisibility

        // Register IOKit power source notifications once for instant plug/unplug/charge/low-battery events with zero polling.
        if powerObserver == nil {
            powerObserver = PowerSourceNotificationObserver { [weak self] in
                Task { @MainActor [weak self] in
                    self?.schedulePowerNotificationSample()
                }
            }
        }

        let suppressAlerts = !wasMonitoring && previousBattery == nil
        restartSamplingTaskIfNeeded(suppressInitialPowerAlerts: suppressAlerts, force: !wasMonitoring)
    }

    public func stopMonitoring() {
        isMonitoring = false
        activeTaskMode = nil
        activeTaskInterval = nil
        monitorTask?.cancel()
        monitorTask = nil
        powerNotificationTask?.cancel()
        powerNotificationTask = nil
        powerObserver?.invalidate()
        powerObserver = nil
    }

    public func sampleNow() {
        Task { [weak self] in
            await self?.performFullSample(suppressPowerAlerts: false)
        }
    }

    public func applySnapshotPreviewData(hour: Int = 21) {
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
            ),
            timestamp: Calendar.current.date(bySettingHour: hour, minute: 41, second: 0, of: Date()) ?? Date()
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

    private func effectiveInterval(for mode: SamplingVisibility) -> TimeInterval {
        switch mode {
        case .collapsed:
            return collapsedBatteryInterval
        case .expandedOther:
            return expandedBatteryInterval
        case .expandedSystem:
            return fullSamplingInterval
        }
    }

    private func restartSamplingTaskIfNeeded(suppressInitialPowerAlerts: Bool, force: Bool = false) {
        let mode = visibility
        let targetInterval = effectiveInterval(for: mode)
        if !force,
           monitorTask != nil,
           activeTaskMode == mode,
           activeTaskInterval == targetInterval {
            return
        }

        monitorTask?.cancel()
        monitorTask = nil
        activeTaskMode = mode
        activeTaskInterval = targetInterval

        let hasPowerObserver = powerObserver?.isActive ?? false

        monitorTask = Task { [weak self] in
            guard let self else { return }

            switch mode {
            case .collapsed:
                // Seed battery state once on startup without polling CPU/memory.
                if suppressInitialPowerAlerts || self.previousBattery == nil {
                    await self.performBatterySample(suppressPowerAlerts: true, includeHourChange: false)
                }
                // IOKit observer delivers instant power events with zero idle wakeups; only fall back to 15s poll if unavailable.
                guard !hasPowerObserver else { return }
                let collapsedNs = UInt64(targetInterval * 1_000_000_000)
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: collapsedNs)
                    guard !Task.isCancelled else { break }
                    await self.performBatterySample(suppressPowerAlerts: false, includeHourChange: false)
                }

            case .expandedOther:
                // Refresh battery & clock hour on expand, then 6s battery-only check (deduplicated).
                await self.performBatterySample(suppressPowerAlerts: suppressInitialPowerAlerts, includeHourChange: true)
                let expandedNs = UInt64(targetInterval * 1_000_000_000)
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: expandedNs)
                    guard !Task.isCancelled else { break }
                    await self.performBatterySample(suppressPowerAlerts: false, includeHourChange: true)
                }

            case .expandedSystem:
                // Immediate full telemetry sample on entering System tab + 1.5s live cadence while visible.
                await self.performFullSample(suppressPowerAlerts: suppressInitialPowerAlerts)
                let intervalNs = UInt64(targetInterval * 1_000_000_000)
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: intervalNs)
                    guard !Task.isCancelled else { break }
                    await self.performFullSample(suppressPowerAlerts: false)
                }
            }
        }
    }

    private func schedulePowerNotificationSample() {
        guard isMonitoring else { return }
        powerNotificationTask?.cancel()
        powerNotificationTask = Task { [weak self] in
            // Coalesce burst IOKit power notifications (e.g. MagSafe attach/detach).
            try? await Task.sleep(nanoseconds: 50_000_000)
            guard !Task.isCancelled, let self else { return }
            await self.performBatterySample(
                suppressPowerAlerts: self.previousBattery == nil,
                includeHourChange: self.visibility != .collapsed
            )
        }
    }

    private func performBatterySample(suppressPowerAlerts: Bool, includeHourChange: Bool) async {
        let battery = await collector.sampleBatteryAsync()
        guard !Task.isCancelled else { return }
        let now = Date()
        let prev = previousBattery
        previousBattery = battery

        let hourChanged: Bool
        if includeHourChange {
            let currentHour = Calendar.current.component(.hour, from: current.timestamp)
            let newHour = Calendar.current.component(.hour, from: now)
            hourChanged = (currentHour != newHour)
        } else {
            hourChanged = false
        }

        if current.battery != battery || hourChanged {
            current = SystemMetricsSnapshot(
                cpuUsage: current.cpuUsage,
                memoryUsage: current.memoryUsage,
                memoryUsedGB: current.memoryUsedGB,
                memoryTotalGB: current.memoryTotalGB,
                battery: battery,
                timestamp: now
            )
        }

        evaluatePowerEvents(previous: prev, current: battery, suppressAlerts: suppressPowerAlerts)
    }

    private func performFullSample(suppressPowerAlerts: Bool) async {
        let snapshot = await collector.sampleAsync()
        guard !Task.isCancelled else { return }
        let prev = previousBattery
        previousBattery = snapshot.battery

        let currentHour = Calendar.current.component(.hour, from: current.timestamp)
        let newHour = Calendar.current.component(.hour, from: snapshot.timestamp)
        let snapshotChanged = current.cpuPercent != snapshot.cpuPercent
            || current.memoryPercent != snapshot.memoryPercent
            || abs(current.memoryUsedGB - snapshot.memoryUsedGB) >= 0.05
            || abs(current.memoryTotalGB - snapshot.memoryTotalGB) >= 0.1
            || current.battery != snapshot.battery
            || currentHour != newHour
        if snapshotChanged {
            current = snapshot
        }

        var nextCPU = cpuHistory
        appendHistory(&nextCPU, value: snapshot.cpuUsage)
        if nextCPU != cpuHistory {
            cpuHistory = nextCPU
        }

        var nextMem = memoryHistory
        appendHistory(&nextMem, value: snapshot.memoryUsage)
        if nextMem != memoryHistory {
            memoryHistory = nextMem
        }

        evaluatePowerEvents(previous: prev, current: snapshot.battery, suppressAlerts: suppressPowerAlerts)
    }

    private func evaluatePowerEvents(previous prev: BatteryStatus?, current bat: BatteryStatus, suppressAlerts: Bool) {
        if bat.isPluggedIn || bat.percentage > 22 {
            didAlertLowBattery = false
        }

        guard !suppressAlerts, let prev, bat.hasBattery else { return }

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

/// Serialize ImageIO work away from the main actor. Skipped rows can cancel
/// while waiting here, before opening a file or allocating a decode buffer.
private actor ShelfThumbnailLoader {
    static let shared = ShelfThumbnailLoader()

    func load(_ url: URL) -> CGImage? {
        guard !Task.isCancelled else { return nil }
        return autoreleasepool {
            let options = [kCGImageSourceShouldCache: false] as CFDictionary
            guard let source = CGImageSourceCreateWithURL(url as CFURL, options) else { return nil }
            let thumbnailOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: 64
            ]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary)
        }
    }
}

@MainActor
public final class ShelfStore: ObservableObject {
    private static let persistedPathsKey = "com.auraisland.shelfFilePaths"

    @Published public private(set) var items: [ShelfFileItem] = []

    private let persistToDefaults: Bool
    private let thumbnails = NSCache<NSUUID, NSImage>()

    public init(persistToDefaults: Bool = true) {
        thumbnails.countLimit = 24
        thumbnails.totalCostLimit = 512 * 1024
        self.persistToDefaults = persistToDefaults
        if persistToDefaults {
            restorePersistedFiles()
        }
    }

    public var isEmpty: Bool { items.isEmpty }
    public var count: Int { items.count }

    /// Only visible image rows request thumbnails. Keep the downsampled
    /// pixels directly, without a PNG encode and a second decode on the UI thread.
    func thumbnail(for item: ShelfFileItem) async -> NSImage? {
        guard item.category == .image, !Task.isCancelled else { return nil }
        let key = item.id as NSUUID
        if let cached = thumbnails.object(forKey: key) { return cached }
        guard let cg = await ShelfThumbnailLoader.shared.load(item.url),
              !Task.isCancelled, items.contains(where: { $0.id == item.id }) else { return nil }
        let image = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        thumbnails.setObject(image, forKey: key, cost: cg.bytesPerRow * cg.height)
        return image
    }

    @discardableResult
    public func addFiles(urls: [URL]) -> [ShelfFileItem] {
        var known = Set(items.map { $0.url.standardizedFileURL })
        var added: [ShelfFileItem] = []
        for url in urls {
            let standardized = url.standardizedFileURL
            guard known.insert(standardized).inserted,
                  FileManager.default.fileExists(atPath: standardized.path) else { continue }
            added.append(ShelfFileItem.from(url: standardized))
        }
        if !added.isEmpty {
            // Keep the existing newest-first ordering with a single publication.
            items.insert(contentsOf: added.reversed(), at: 0)
            savePersistedFiles()
        }
        return added
    }

    public func removeItem(id: UUID) {
        items.removeAll { $0.id == id }
        thumbnails.removeObject(forKey: id as NSUUID)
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

    /// Writes multiple file URLs into the general pasteboard simultaneously so a single `⌘V` pastes all files.
    @discardableResult
    public func copyItemsToPasteboard(urls: [URL]) -> [URL] {
        let validURLs = urls
            .map(\.standardizedFileURL)
            .filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !validURLs.isEmpty else { return [] }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects(validURLs.map { $0 as NSURL })
        return validURLs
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
        thumbnails.removeAllObjects()
        savePersistedFiles()
    }

    /// Internal QA snapshot loader (never persisted or exposed to production UI).
    internal func loadSnapshotItems(_ previewItems: [ShelfFileItem]) {
        thumbnails.removeAllObjects()
        items = previewItems
    }

    // MARK: - Persistence & Thumbnail Generation

    private func restorePersistedFiles() {
        guard let savedPaths = UserDefaults.standard.stringArray(forKey: Self.persistedPathsKey) else {
            return
        }
        var restored: [ShelfFileItem] = []
        var validPaths: [String] = []
        var seen = Set<URL>()
        for path in savedPaths {
            guard FileManager.default.fileExists(atPath: path) else { continue }
            let url = URL(fileURLWithPath: path).standardizedFileURL
            guard seen.insert(url).inserted else { continue }
            let item = ShelfFileItem.from(url: url)
            restored.append(item)
            validPaths.append(url.path)
        }
        items = restored
        if validPaths.count != savedPaths.count {
            UserDefaults.standard.set(validPaths, forKey: Self.persistedPathsKey)
        }
    }

    private func savePersistedFiles() {
        guard persistToDefaults else { return }
        let paths = items.map { $0.url.standardizedFileURL.path }
        UserDefaults.standard.set(paths, forKey: Self.persistedPathsKey)
    }
}

// MARK: - Persistent To-Do Store (待办清单)

public enum TodoPriority: String, Codable, CaseIterable, Sendable, Equatable {
    case normal
    case high

    public var label: String {
        switch self {
        case .normal: return "普通"
        case .high: return "重要"
        }
    }
}

public struct TodoItem: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var isCompleted: Bool
    public var priority: TodoPriority
    public let createdAt: Date
    public var completedAt: Date?

    public init(
        id: UUID = UUID(),
        title: String,
        isCompleted: Bool = false,
        priority: TodoPriority = .normal,
        createdAt: Date = Date(),
        completedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.isCompleted = isCompleted
        self.priority = priority
        self.createdAt = createdAt
        self.completedAt = completedAt
    }
}

@MainActor
public final class TodoStore: ObservableObject {
    private static let persistedItemsKey = "com.auraisland.todo.items.v1"

    @Published public private(set) var items: [TodoItem] = []

    public var onAllTasksCompleted: ((Int) -> Void)?

    private let persistToDefaults: Bool

    public init(persistToDefaults: Bool = true) {
        self.persistToDefaults = persistToDefaults
        if persistToDefaults {
            loadPersistedItems()
        }
    }

    public var totalCount: Int { items.count }
    public var pendingCount: Int { items.filter { !$0.isCompleted }.count }
    public var completedCount: Int { items.filter(\.isCompleted).count }
    public var highPriorityPendingCount: Int { items.filter { !$0.isCompleted && $0.priority == .high }.count }
    public var isEmpty: Bool { items.isEmpty }

    public var completionRatio: Double {
        guard !items.isEmpty else { return 0 }
        return Double(completedCount) / Double(items.count)
    }

    public var topPendingItem: TodoItem? {
        sortedItems.first(where: { !$0.isCompleted })
    }

    /// Smart ordering: incomplete high-priority → incomplete normal → completed (most recent first).
    public var sortedItems: [TodoItem] {
        items.sorted { lhs, rhs in
            if lhs.isCompleted != rhs.isCompleted {
                return !lhs.isCompleted
            }
            if !lhs.isCompleted && lhs.priority != rhs.priority {
                return lhs.priority == .high
            }
            return lhs.createdAt > rhs.createdAt
        }
    }

    @discardableResult
    public func addItem(title: String, priority: TodoPriority = .normal) -> TodoItem? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let newItem = TodoItem(title: trimmed, isCompleted: false, priority: priority)
        items.insert(newItem, at: 0)
        savePersistedItems()
        return newItem
    }

    public func toggleCompleted(id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        let wasAllDone = !items.isEmpty && pendingCount == 0
        items[idx].isCompleted.toggle()
        items[idx].completedAt = items[idx].isCompleted ? Date() : nil
        savePersistedItems()

        if !wasAllDone && !items.isEmpty && pendingCount == 0 {
            onAllTasksCompleted?(completedCount)
        }
    }

    public func togglePriority(id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].priority = (items[idx].priority == .high) ? .normal : .high
        savePersistedItems()
    }

    public func removeItem(id: UUID) {
        items.removeAll { $0.id == id }
        savePersistedItems()
    }

    public func clearCompleted() {
        items.removeAll { $0.isCompleted }
        savePersistedItems()
    }

    /// Internal QA snapshot loader (never persisted or exposed to production UI).
    internal func loadSnapshotItems(_ previewItems: [TodoItem]) {
        items = previewItems
    }

    private func loadPersistedItems() {
        guard let data = UserDefaults.standard.data(forKey: Self.persistedItemsKey) else {
            return
        }
        if let decoded = try? JSONDecoder().decode([TodoItem].self, from: data) {
            items = decoded
        }
    }

    private func savePersistedItems() {
        guard persistToDefaults else { return }
        if let encoded = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(encoded, forKey: Self.persistedItemsKey)
        }
    }
}
