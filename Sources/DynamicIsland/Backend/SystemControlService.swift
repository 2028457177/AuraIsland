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

private struct SystemVolumeReading: Sendable {
    let volume: Int
    let isMuted: Bool
}

private final class CoreAudioVolumeBridge: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.auraisland.system.coreaudio", qos: .userInitiated)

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
        queue.async {
            guard let deviceID = Self.defaultOutputDeviceID() else { return }
            _ = Self.setOutputVolumeScalar(scalar, on: deviceID)
            if clamped > 0 {
                _ = Self.setOutputMuted(false, on: deviceID)
            }
        }
    }

    func writeMuted(_ muted: Bool) {
        queue.async {
            guard let deviceID = Self.defaultOutputDeviceID() else { return }
            _ = Self.setOutputMuted(muted, on: deviceID)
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
    private var volumeSyncTask: Task<Void, Never>?

    public init() {}

    deinit {
        volumeDebounceTask?.cancel()
        volumeSyncTask?.cancel()
    }

    // MARK: - Lifecycle

    public func startMonitoring() {
        stopMonitoring()
        refreshVolume()
        volumeSyncTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 3_500_000_000)
                guard !Task.isCancelled, let self else { break }
                if self.volumeDebounceTask == nil {
                    await self.pullVolume()
                }
            }
        }
    }

    public func stopMonitoring() {
        volumeSyncTask?.cancel()
        volumeSyncTask = nil
        volumeDebounceTask?.cancel()
        volumeDebounceTask = nil
    }

    /// Always call on app exit to release any active IOKit Keep Awake power assertion cleanly.
    public func cleanup() {
        stopMonitoring()
        assertionHolder.release()
        isKeepAwakeEnabled = false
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
        volume = clamped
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
            isKeepAwakeEnabled = ok
            if ok && notify {
                onKeepAwakeChanged?(true)
            }
        } else {
            assertionHolder.release()
            let wasEnabled = isKeepAwakeEnabled
            isKeepAwakeEnabled = false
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
        volume = reading.volume
        isMuted = reading.isMuted
    }
}
