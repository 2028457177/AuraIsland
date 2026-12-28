import Darwin
import Foundation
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
    private var isAttached: Bool = false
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
            self.isAttached = true
            lock.unlock()
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
    }

    deinit {
        invalidate()
    }

    /// Detaches the CFRunLoopSource while the display is asleep or locked so battery
    /// fluctuations do not wake the main RunLoop.
    func setSuspended(_ suspended: Bool) {
        lock.lock()
        let source = runLoopSource
        let currentlyAttached = isAttached
        if let source {
            if suspended && currentlyAttached {
                isAttached = false
                lock.unlock()
                CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
                return
            } else if !suspended && !currentlyAttached {
                isAttached = true
                lock.unlock()
                CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
                return
            }
        }
        lock.unlock()
    }

    func invalidate() {
        lock.lock()
        let source = runLoopSource
        let wasAttached = isAttached
        runLoopSource = nil
        isAttached = false
        onChange = nil
        lock.unlock()

        if let source {
            if wasAttached {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            }
            CFRunLoopSourceInvalidate(source)
        }
    }

    private func fire() {
        lock.lock()
        let handler = isAttached ? onChange : nil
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
    private var isDisplayActive: Bool = true
    private let fullSamplingInterval: TimeInterval = 1.5
    private let expandedBatteryInterval: TimeInterval = 6.0
    private let collapsedBatteryInterval: TimeInterval = 15.0
    private var visibility: SamplingVisibility = .collapsed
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

    public func setVisibility(isExpanded: Bool, isSystemTab: Bool) {
        let nextVisibility: SamplingVisibility = isExpanded
            ? (isSystemTab ? .expandedSystem : .expandedOther)
            : .collapsed
        guard nextVisibility != visibility else { return }
        visibility = nextVisibility

        if isMonitoring {
            restartSamplingTaskIfNeeded(suppressInitialPowerAlerts: previousBattery == nil)
        }
    }

    public func startMonitoring() {
        let wasMonitoring = isMonitoring
        isMonitoring = true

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

    public func setDisplayActive(_ active: Bool) {
        guard isDisplayActive != active else { return }
        isDisplayActive = active
        powerObserver?.setSuspended(!active)
        guard isMonitoring else { return }
        if active {
            restartSamplingTaskIfNeeded(suppressInitialPowerAlerts: previousBattery == nil, force: true)
        } else {
            activeTaskMode = nil
            activeTaskInterval = nil
            monitorTask?.cancel()
            monitorTask = nil
            powerNotificationTask?.cancel()
            powerNotificationTask = nil
        }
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

        guard isDisplayActive else { return }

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
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(targetInterval), tolerance: .seconds(1))
                    guard !Task.isCancelled else { break }
                    await self.performBatterySample(suppressPowerAlerts: false, includeHourChange: false)
                }

            case .expandedOther:
                // Refresh battery & clock hour on expand.
                await self.performBatterySample(suppressPowerAlerts: suppressInitialPowerAlerts, includeHourChange: true)
                if hasPowerObserver {
                    // IOKit delivers battery changes immediately; only wake at the next hour boundary for CoastalScene day/night transitions.
                    while !Task.isCancelled {
                        let now = Date()
                        let nextHour = Calendar.current.nextDate(
                            after: now,
                            matching: DateComponents(minute: 0, second: 1),
                            matchingPolicy: .nextTime
                        ) ?? now.addingTimeInterval(3600)
                        let delay = max(5.0, nextHour.timeIntervalSince(now))
                        try? await Task.sleep(for: .seconds(delay), tolerance: .seconds(2))
                        guard !Task.isCancelled else { break }
                        await self.performBatterySample(suppressPowerAlerts: false, includeHourChange: true)
                    }
                } else {
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(targetInterval), tolerance: .milliseconds(500))
                        guard !Task.isCancelled else { break }
                        await self.performBatterySample(suppressPowerAlerts: false, includeHourChange: true)
                    }
                }

            case .expandedSystem:
                // Immediate full telemetry sample on entering System tab + 1.5s live cadence while visible.
                await self.performFullSample(suppressPowerAlerts: suppressInitialPowerAlerts)
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(targetInterval), tolerance: .milliseconds(150))
                    guard !Task.isCancelled else { break }
                    await self.performFullSample(suppressPowerAlerts: false)
                }
            }
        }
    }

    private func schedulePowerNotificationSample() {
        guard isMonitoring, isDisplayActive else { return }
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

