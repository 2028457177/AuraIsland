import AppKit
import AudioToolbox
import CoreAudio
import Foundation
import IOKit.pwr_mgt

// MARK: - Thread-Safe IOKit Keep-Awake Power Assertion Holder

private final class KeepAwakeAssertionHolder: @unchecked Sendable {
    private let lock = NSLock()
    private var assertionID: IOPMAssertionID = 0
    private var isActive: Bool = false

    deinit {
        release()
    }

    @discardableResult
    func acquire(reason: String = "AuraIsland 保持屏幕常亮") -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if isActive { return true }

        var newID: IOPMAssertionID = 0
        let status = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason as CFString,
            &newID
        )
        if status == kIOReturnSuccess {
            assertionID = newID
            isActive = true
            return true
        }
        return false
    }

    func release() {
        lock.lock()
        defer { lock.unlock() }
        guard isActive else { return }
        IOPMAssertionRelease(assertionID)
        assertionID = 0
        isActive = false
    }
}

// MARK: - Pure Native CoreAudio System Volume Bridge (Zero AppleScript, Zero IPC Stalls)

private struct SystemVolumeReading: Sendable, Equatable {
    let volume: Int
    let isMuted: Bool
}

private final class CoreAudioVolumeBridge: @unchecked Sendable {
    // Utility QoS keeps CoreAudio volume listeners on Apple Silicon efficiency (E) cores.
    private let queue = DispatchQueue(label: "com.auraisland.system.coreaudio", qos: .utility)
    private var isListening: Bool = false
    private var onStateChanged: (@Sendable (SystemVolumeReading) -> Void)?
    private var systemListenerBlock: AudioObjectPropertyListenerBlock?
    private var deviceListenerBlock: AudioObjectPropertyListenerBlock?
    private var monitoredDeviceID: AudioDeviceID = AudioDeviceID(kAudioObjectUnknown)
    private var registeredDeviceAddresses: [AudioObjectPropertyAddress] = []
    private var fallbackPollTimer: DispatchSourceTimer?
    private var lastReportedReading: SystemVolumeReading?

    func startListening(onChange: @escaping @Sendable (SystemVolumeReading) -> Void) {
        queue.async { [weak self] in
            guard let self else { return }
            self.removeAllListenersOnQueue()
            self.onStateChanged = onChange
            self.isListening = true
            self.lastReportedReading = nil
            self.installSystemDeviceListenerOnQueue()
            if let deviceID = Self.defaultOutputDeviceID() {
                self.installDeviceListenersOnQueue(for: deviceID)
            } else {
                self.updateFallbackPollTimerOnQueue(needed: true)
            }
            if let reading = Self.readCurrentOutputState() {
                self.emitReadingOnQueue(reading)
            }
        }
    }

    func stopListening() {
        queue.async {
            self.removeAllListenersOnQueue()
            self.onStateChanged = nil
            self.lastReportedReading = nil
            self.isListening = false
        }
    }

    func readVolume() async -> SystemVolumeReading? {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: Self.readCurrentOutputState())
            }
        }
    }

    func writeVolume(_ value: Int) {
        let clamped = min(100, max(0, value))
        let scalar = Float32(clamped) / 100.0
        queue.async { [weak self] in
            self?.lastReportedReading = nil
            guard let deviceID = Self.defaultOutputDeviceID() else { return }
            _ = Self.setOutputVolumeScalar(scalar, on: deviceID)
            if clamped > 0 {
                _ = Self.setOutputMuted(false, on: deviceID)
            }
        }
    }

    func writeMuted(_ muted: Bool) {
        queue.async { [weak self] in
            self?.lastReportedReading = nil
            guard let deviceID = Self.defaultOutputDeviceID() else { return }
            _ = Self.setOutputMuted(muted, on: deviceID)
        }
    }

    // MARK: - CoreAudio Property Listeners (Executed Strictly on `queue`)

    private func installSystemDeviceListenerOnQueue() {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self, self.isListening else { return }
            self.handleDefaultOutputDeviceChangedOnQueue()
        }
        let status = AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            queue,
            block
        )
        if status == noErr {
            systemListenerBlock = block
        }
    }

    private func emitReadingOnQueue(_ reading: SystemVolumeReading) {
        guard lastReportedReading != reading else { return }
        lastReportedReading = reading
        onStateChanged?(reading)
    }

    private func installDeviceListenersOnQueue(for deviceID: AudioDeviceID) {
        removeDeviceListenersOnQueue()
        guard deviceID != kAudioObjectUnknown else {
            updateFallbackPollTimerOnQueue(needed: true)
            return
        }

        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self, self.isListening else { return }
            if let reading = Self.readCurrentOutputState() {
                self.emitReadingOnQueue(reading)
            }
        }

        let candidateAddresses: [AudioObjectPropertyAddress] = [
            AudioObjectPropertyAddress(
                mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            ),
            AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            ),
            AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: 1
            ),
            AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: 2
            ),
            AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            ),
            AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: 1
            ),
            AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: 2
            )
        ]

        var installed: [AudioObjectPropertyAddress] = []
        for var address in candidateAddresses {
            guard AudioObjectHasProperty(deviceID, &address) else { continue }
            if AudioObjectAddPropertyListenerBlock(deviceID, &address, queue, block) == noErr {
                installed.append(address)
            }
        }

        if !installed.isEmpty {
            monitoredDeviceID = deviceID
            deviceListenerBlock = block
            registeredDeviceAddresses = installed
            updateFallbackPollTimerOnQueue(needed: false)
        } else {
            updateFallbackPollTimerOnQueue(needed: true)
        }
    }

    private func handleDefaultOutputDeviceChangedOnQueue() {
        lastReportedReading = nil
        let nextDevice = Self.defaultOutputDeviceID() ?? AudioDeviceID(kAudioObjectUnknown)
        if nextDevice != monitoredDeviceID {
            installDeviceListenersOnQueue(for: nextDevice)
        }
        if let reading = Self.readCurrentOutputState() {
            emitReadingOnQueue(reading)
        }
    }

    private func updateFallbackPollTimerOnQueue(needed: Bool) {
        if !needed {
            fallbackPollTimer?.cancel()
            fallbackPollTimer = nil
            return
        }
        guard fallbackPollTimer == nil, isListening else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + .seconds(15), repeating: .seconds(15), leeway: .seconds(2))
        timer.setEventHandler { [weak self] in
            guard let self, self.isListening else { return }
            if let reading = Self.readCurrentOutputState() {
                self.emitReadingOnQueue(reading)
            }
        }
        fallbackPollTimer = timer
        timer.resume()
    }

    private func removeDeviceListenersOnQueue() {
        if let block = deviceListenerBlock, monitoredDeviceID != kAudioObjectUnknown {
            for var address in registeredDeviceAddresses {
                _ = AudioObjectRemovePropertyListenerBlock(monitoredDeviceID, &address, queue, block)
            }
        }
        registeredDeviceAddresses.removeAll()
        deviceListenerBlock = nil
        monitoredDeviceID = AudioDeviceID(kAudioObjectUnknown)
    }

    private func removeAllListenersOnQueue() {
        updateFallbackPollTimerOnQueue(needed: false)
        removeDeviceListenersOnQueue()
        if let block = systemListenerBlock {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            _ = AudioObjectRemovePropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject),
                &address,
                queue,
                block
            )
            systemListenerBlock = nil
        }
    }

    // MARK: - Low-Level CoreAudio Helpers

    private static func defaultOutputDeviceID() -> AudioDeviceID? {
        var deviceID = AudioDeviceID(kAudioObjectUnknown)
        var dataSize = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize,
            &deviceID
        )
        guard status == noErr, deviceID != kAudioObjectUnknown else {
            return nil
        }
        return deviceID
    }

    private static func readCurrentOutputState() -> SystemVolumeReading? {
        guard let deviceID = defaultOutputDeviceID() else { return nil }
        let scalar = getOutputVolumeScalar(on: deviceID) ?? 0.5
        let muted = getOutputMuted(on: deviceID) ?? false
        let percent = min(100, max(0, Int((scalar * 100.0).rounded())))
        return SystemVolumeReading(volume: percent, isMuted: muted)
    }

    private static func getOutputVolumeScalar(on deviceID: AudioDeviceID) -> Float32? {
        // 1. Primary: VirtualMainVolume (matches macOS Control Center master slider)
        if let virtualMain = getFloatProperty(
            selector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            element: kAudioObjectPropertyElementMain,
            on: deviceID
        ) {
            return virtualMain
        }

        // 2. Fallback: Main element direct VolumeScalar
        if let mainScalar = getFloatProperty(
            selector: kAudioDevicePropertyVolumeScalar,
            element: kAudioObjectPropertyElementMain,
            on: deviceID
        ) {
            return mainScalar
        }

        // 3. Fallback: Stereo channels 1 & 2 average
        let ch1 = getFloatProperty(selector: kAudioDevicePropertyVolumeScalar, element: 1, on: deviceID)
        let ch2 = getFloatProperty(selector: kAudioDevicePropertyVolumeScalar, element: 2, on: deviceID)
        switch (ch1, ch2) {
        case let (a?, b?): return (a + b) * 0.5
        case let (a?, nil): return a
        case let (nil, b?): return b
        case (nil, nil): return nil
        }
    }

    private static func setOutputVolumeScalar(_ scalar: Float32, on deviceID: AudioDeviceID) -> Bool {
        let clamped = min(1.0, max(0.0, scalar))

        // 1. Primary: VirtualMainVolume
        if setFloatProperty(
            clamped,
            selector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            element: kAudioObjectPropertyElementMain,
            on: deviceID
        ) {
            return true
        }

        // 2. Fallback: Main element VolumeScalar
        if setFloatProperty(
            clamped,
            selector: kAudioDevicePropertyVolumeScalar,
            element: kAudioObjectPropertyElementMain,
            on: deviceID
        ) {
            return true
        }

        // 3. Fallback: Channels 1 & 2
        let ok1 = setFloatProperty(clamped, selector: kAudioDevicePropertyVolumeScalar, element: 1, on: deviceID)
        let ok2 = setFloatProperty(clamped, selector: kAudioDevicePropertyVolumeScalar, element: 2, on: deviceID)
        return ok1 || ok2
    }

    private static func getOutputMuted(on deviceID: AudioDeviceID) -> Bool? {
        if let mainMute = getUInt32Property(
            selector: kAudioDevicePropertyMute,
            element: kAudioObjectPropertyElementMain,
            on: deviceID
        ) {
            return mainMute != 0
        }
        if let ch1Mute = getUInt32Property(
            selector: kAudioDevicePropertyMute,
            element: 1,
            on: deviceID
        ) {
            return ch1Mute != 0
        }
        if let ch2Mute = getUInt32Property(
            selector: kAudioDevicePropertyMute,
            element: 2,
            on: deviceID
        ) {
            return ch2Mute != 0
        }
        return nil
    }

    private static func setOutputMuted(_ muted: Bool, on deviceID: AudioDeviceID) -> Bool {
        let value: UInt32 = muted ? 1 : 0
        if setUInt32Property(
            value,
            selector: kAudioDevicePropertyMute,
            element: kAudioObjectPropertyElementMain,
            on: deviceID
        ) {
            return true
        }
        let ok1 = setUInt32Property(value, selector: kAudioDevicePropertyMute, element: 1, on: deviceID)
        let ok2 = setUInt32Property(value, selector: kAudioDevicePropertyMute, element: 2, on: deviceID)
        return ok1 || ok2
    }

    private static func getFloatProperty(
        selector: AudioObjectPropertySelector,
        element: AudioObjectPropertyElement,
        on deviceID: AudioDeviceID
    ) -> Float32? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: element
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return nil }
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &value)
        return status == noErr ? value : nil
    }

    private static func setFloatProperty(
        _ newValue: Float32,
        selector: AudioObjectPropertySelector,
        element: AudioObjectPropertyElement,
        on deviceID: AudioDeviceID
    ) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: element
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return false }
        var isSettable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(deviceID, &address, &isSettable) == noErr,
              isSettable.boolValue
        else {
            return false
        }
        var value = newValue
        let size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &value) == noErr
    }

    private static func getUInt32Property(
        selector: AudioObjectPropertySelector,
        element: AudioObjectPropertyElement,
        on deviceID: AudioDeviceID
    ) -> UInt32? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: element
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return nil }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &value)
        return status == noErr ? value : nil
    }

    private static func setUInt32Property(
        _ newValue: UInt32,
        selector: AudioObjectPropertySelector,
        element: AudioObjectPropertyElement,
        on deviceID: AudioDeviceID
    ) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: element
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return false }
        var isSettable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(deviceID, &address, &isSettable) == noErr,
              isSettable.boolValue
        else {
            return false
        }
        var value = newValue
        let size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &value) == noErr
    }
}

// MARK: - SystemControlService

@MainActor
public final class SystemControlService: ObservableObject {
    @Published public private(set) var volume: Int = 64
    @Published public private(set) var isMuted: Bool = false
    @Published public private(set) var isKeepAwakeEnabled: Bool = false
    @Published public private(set) var isCapturingScreenshot: Bool = false

    public var onKeepAwakeChanged: ((Bool) -> Void)?
    public var onMuteChanged: ((Bool, Int) -> Void)?
    public var onScreenshotCompleted: (() -> Void)?
    public var onRequestCollapseBeforeCapture: (() -> Void)?

    private let volumeBridge = CoreAudioVolumeBridge()
    private let assertionHolder = KeepAwakeAssertionHolder()
    private var volumeDebounceTask: Task<Void, Never>?
    private var isMonitoring: Bool = false
    private var isDisplayActive: Bool = true
    private var isSystemTabVisible: Bool = false
    private var isBridgeListening: Bool = false

    public init() {}

    deinit {
        volumeDebounceTask?.cancel()
        volumeBridge.stopListening()
    }

    // MARK: - Lifecycle

    public func startMonitoring() {
        isMonitoring = true
        syncVolumeListenerState()
    }

    public func stopMonitoring() {
        isMonitoring = false
        volumeDebounceTask?.cancel()
        volumeDebounceTask = nil
        if isBridgeListening {
            isBridgeListening = false
            volumeBridge.stopListening()
        }
    }

    /// Activates CoreAudio property listeners (and any unsupported-device fallback poll)
    /// ONLY while the System tab is actually visible and the display is awake.
    public func setSystemTabVisible(_ visible: Bool) {
        guard isSystemTabVisible != visible else { return }
        isSystemTabVisible = visible
        syncVolumeListenerState()
    }

    public func setDisplayActive(_ active: Bool) {
        guard isDisplayActive != active else { return }
        isDisplayActive = active
        syncVolumeListenerState()
    }

    private func syncVolumeListenerState() {
        let shouldListen = isMonitoring && isDisplayActive && isSystemTabVisible
        guard shouldListen != isBridgeListening else { return }
        isBridgeListening = shouldListen
        if shouldListen {
            volumeBridge.startListening { [weak self] reading in
                Task { @MainActor [weak self] in
                    self?.applyVolumeReading(reading)
                }
            }
        } else {
            volumeBridge.stopListening()
        }
    }

    /// Always call on app exit to release any active IOKit Keep Awake power assertion cleanly.
    public func cleanup() {
        stopMonitoring()
        assertionHolder.release()
        if isKeepAwakeEnabled {
            isKeepAwakeEnabled = false
        }
    }

    // MARK: - Volume Control

    public var volumeFraction: Double {
        Double(volume) / 100.0
    }

    public var volumeSymbolName: String {
        if isMuted || volume == 0 {
            return "speaker.slash.fill"
        } else if volume < 34 {
            return "speaker.wave.1.fill"
        } else if volume < 68 {
            return "speaker.wave.2.fill"
        } else {
            return "speaker.wave.3.fill"
        }
    }

    public func refreshVolume() {
        Task { [weak self] in
            await self?.pullVolume()
        }
    }

    public func setVolume(_ value: Int) {
        let clamped = min(100, max(0, value))
        if volume != clamped {
            volume = clamped
        }
        if clamped > 0 && isMuted {
            isMuted = false
        }

        volumeDebounceTask?.cancel()
        volumeDebounceTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 25_000_000)
            guard !Task.isCancelled, let self else { return }
            self.volumeBridge.writeVolume(clamped)
            self.volumeDebounceTask = nil
        }
    }

    public func setVolumeFraction(_ fraction: Double) {
        let clamped = min(1.0, max(0.0, fraction))
        setVolume(Int((clamped * 100.0).rounded()))
    }

    public func toggleMute() {
        let nextMuted = !isMuted
        isMuted = nextMuted
        volumeBridge.writeMuted(nextMuted)
        onMuteChanged?(nextMuted, volume)
    }

    // MARK: - Keep Awake (Prevent Display Sleep)

    public func setKeepAwake(_ enabled: Bool, notify: Bool = true) {
        if enabled {
            let ok = assertionHolder.acquire()
            if isKeepAwakeEnabled != ok {
                isKeepAwakeEnabled = ok
            }
            if ok && notify {
                onKeepAwakeChanged?(true)
            }
        } else {
            assertionHolder.release()
            let wasEnabled = isKeepAwakeEnabled
            if isKeepAwakeEnabled {
                isKeepAwakeEnabled = false
            }
            if wasEnabled && notify {
                onKeepAwakeChanged?(false)
            }
        }
    }

    public func toggleKeepAwake() {
        setKeepAwake(!isKeepAwakeEnabled, notify: true)
    }

    // MARK: - Interactive Area Screenshot to Clipboard

    public func captureAreaToClipboard() {
        guard !isCapturingScreenshot else { return }
        isCapturingScreenshot = true
        onRequestCollapseBeforeCapture?()

        let initialChangeCount = NSPasteboard.general.changeCount

        Task { [weak self] in
            // Wait briefly for the island to retract cleanly out of the captured screen area
            try? await Task.sleep(nanoseconds: 260_000_000)

            let succeeded = await Task.detached(priority: .userInitiated) { () -> Bool in
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                process.arguments = ["-i", "-c"]
                do {
                    try process.run()
                    process.waitUntilExit()
                    return process.terminationStatus == 0
                } catch {
                    return false
                }
            }.value

            guard let self else { return }
            self.isCapturingScreenshot = false

            if succeeded && NSPasteboard.general.changeCount != initialChangeCount {
                self.onScreenshotCompleted?()
            }
        }
    }

    // MARK: - Snapshot Preview State

    internal func applySnapshotState(volume: Int = 72, isMuted: Bool = false, isKeepAwakeEnabled: Bool = true) {
        self.volume = min(100, max(0, volume))
        self.isMuted = isMuted
        self.isKeepAwakeEnabled = isKeepAwakeEnabled
    }

    private func pullVolume() async {
        guard let reading = await volumeBridge.readVolume() else { return }
        applyVolumeReading(reading)
    }

    private func applyVolumeReading(_ reading: SystemVolumeReading) {
        guard volumeDebounceTask == nil else { return }
        guard volume != reading.volume || isMuted != reading.isMuted else { return }
        if volume != reading.volume {
            volume = reading.volume
        }
        if isMuted != reading.isMuted {
            isMuted = reading.isMuted
        }
    }
}
