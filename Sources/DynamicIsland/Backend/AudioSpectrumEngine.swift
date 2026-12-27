import CoreAudio
import Foundation
import os

/// A single player tap shared by the collapsed, peek and expanded views.
@MainActor
final class AudioSpectrumEngine {
    static let shared = AudioSpectrumEngine()
    private let queue = DispatchQueue(label: "com.auraisland.spectrum", qos: .userInitiated)
    private var consumers: [UUID: ([CGFloat]) -> Void] = [:]
    private var activePlayer: String?
    private var desiredPlayer: String?
    private var isPaused: Bool = false
    private var generation = 0
    private var stopCapture: (() -> Void)?
    private var pendingStop: DispatchWorkItem?
    private let deliveryState = OSAllocatedUnfairLock(initialState: (levels: [CGFloat]?.none, scheduled: false))

    func subscribe(player: String, update: @escaping ([CGFloat]) -> Void) -> UUID {
        pendingStop?.cancel()
        pendingStop = nil
        let key = UUID()
        consumers[key] = update
        desiredPlayer = player
        guard !isPaused else { return key }
        guard activePlayer != player else { return key }
        startCapture(for: player)
        return key
    }

    func unsubscribe(_ key: UUID) {
        consumers[key] = nil
        guard consumers.isEmpty else { return }
        desiredPlayer = nil
        // Bridge the brief gap between two SwiftUI presentations.
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.consumers.isEmpty else { return }
            self.stop()
        }
        pendingStop = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    /// Pauses the CoreAudio process tap while the display is asleep or locked
    /// without dropping active view subscriptions.
    func setPaused(_ paused: Bool) {
        guard isPaused != paused else { return }
        isPaused = paused
        if paused {
            pendingStop?.cancel()
            pendingStop = nil
            stop()
        } else if !consumers.isEmpty, let player = desiredPlayer {
            startCapture(for: player)
        }
    }

    private func startCapture(for player: String) {
        stop()
        activePlayer = player
        let current = generation
        if #available(macOS 14.2, *) {
            let deliveryState = self.deliveryState
            let capture = PlayerTap(queue: queue) { [weak self] levels in
                let shouldSchedule = deliveryState.withLock { state -> Bool in
                    state.levels = levels
                    if state.scheduled { return false }
                    state.scheduled = true
                    return true
                }
                guard shouldSchedule else { return }
                DispatchQueue.main.async {
                    let latest = deliveryState.withLock { state -> [CGFloat]? in
                        let value = state.levels
                        state.levels = nil
                        state.scheduled = false
                        return value
                    }
                    guard let self, self.generation == current, let latest else { return }
                    for update in self.consumers.values { update(latest) }
                }
            }
            queue.async { capture.start(player: player) }
            stopCapture = { [queue] in queue.async { capture.stop() } }
        }
    }

    private func stop() {
        generation += 1
        deliveryState.withLock { state in
            state.levels = nil
            state.scheduled = false
        }
        stopCapture?()
        stopCapture = nil
        activePlayer = nil
    }
}

private struct StereoBlock {
    var mid: [Float]
    var side: [Float]
    var count = 0

    init(capacity: Int) {
        mid = Array(repeating: 0, count: capacity)
        side = Array(repeating: 0, count: capacity)
    }

    mutating func append(_ input: UnsafePointer<AudioBufferList>) {
        let list = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        guard let first = list.first, let left = first.mData?.assumingMemoryBound(to: Float.self) else { return }
        let stride = Int(first.mNumberChannels)
        guard stride > 0 else { return }
        let right: UnsafePointer<Float>
        var frames = Int(first.mDataByteSize) / (4 * stride)
        if stride > 1 {
            right = UnsafePointer(left + 1)
        } else if list.count > 1, let data = list[1].mData {
            right = UnsafePointer(data.assumingMemoryBound(to: Float.self))
            frames = min(frames, Int(list[1].mDataByteSize) / 4)
        } else {
            right = UnsafePointer(left)
        }
        for i in 0..<min(frames, mid.count - count) {
            let l = left[i * stride], r = right[i * stride]
            mid[count] = (l + r) * 0.5
            side[count] = (l - r) * 0.5
            count += 1
        }
    }
}

@available(macOS 14.2, *)
// All mutable capture state is confined to the serial analysis queue.
private final class PlayerTap: @unchecked Sendable {
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var io: AudioDeviceIOProcID?
    private let queue: DispatchQueue
    private let ready: DispatchSourceUserDataAdd
    private let publish: ([CGFloat]) -> Void

    init(queue: DispatchQueue, publish: @escaping ([CGFloat]) -> Void) {
        self.queue = queue
        self.publish = publish
        ready = DispatchSource.makeUserDataAddSource(queue: queue)
        ready.resume()
    }

    func start(player: String, retries: Int = 3) {
        guard !ready.isCancelled else { return }
        // A playback notification can precede registration of the audio process.
        let processes = Self.processIDs(for: player)
        guard !processes.isEmpty else {
            if retries > 0 {
                queue.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    self?.start(player: player, retries: retries - 1)
                }
            }
            return
        }
        let description = CATapDescription(stereoMixdownOfProcesses: processes)
        description.name = "AuraIsland"
        description.isPrivate = true
        description.muteBehavior = .unmuted
        guard AudioHardwareCreateProcessTap(description, &tap) == noErr else { return }
        var started = false
        defer { if !started { stop() } }

        var format = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout.size(ofValue: format))
        var address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(tap, &address, 0, nil, &size, &format) == noErr,
              format.mFormatID == kAudioFormatLinearPCM, format.mBitsPerChannel == 32,
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              let meter = PlaybackMeter(sampleRate: format.mSampleRate) else { return }

        let config: [String: Any] = [
            kAudioAggregateDeviceNameKey: "AuraIsland",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString]]
        ]
        guard AudioHardwareCreateAggregateDevice(config as CFDictionary, &device) == noErr else { return }

        // The audio callback only copies samples into preallocated storage.
        // Swap buffers without waiting on spectral analysis or the main thread.
        // 24 Hz analysis keeps spectrum animation fluid while cutting FFT & CA wakeups by ~33%.
        let threshold = Int(format.mSampleRate / 24)
        let input = OSAllocatedUnfairLock(initialState: StereoBlock(capacity: threshold * 3))
        var block = StereoBlock(capacity: threshold * 3)
        var resting = true
        ready.setEventHandler { [publish] in
            block.count = 0
            input.withLockUnchecked { swap(&$0, &block) }
            guard block.count > 0 else { return }
            let levels = meter.levels(mid: block.mid, side: block.side, count: block.count)
            let silent = levels?.contains(where: { $0 > 0 }) != true
            if !silent || !resting { publish(levels ?? []) }
            resting = silent
        }
        guard AudioDeviceCreateIOProcIDWithBlock(&io, device, nil, { [ready] _, buffers, _, _, _ in
            _ = input.withLockIfAvailableUnchecked { samples in
                let previous = samples.count
                samples.append(buffers)
                if previous < threshold && samples.count >= threshold { ready.add(data: 1) }
            }
        }) == noErr, let io else { return }
        started = AudioDeviceStart(device, io) == noErr
    }

    func stop() {
        guard !ready.isCancelled else { return }
        ready.cancel()
        if let io {
            AudioDeviceStop(device, io)
            AudioDeviceDestroyIOProcID(device, io)
            self.io = nil
        }
        if device != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(device)
            device = kAudioObjectUnknown
        }
        if tap != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tap)
            tap = kAudioObjectUnknown
        }
    }

    // Include player helpers (e.g. Spotify), excluding alerts and other apps.
    private static func processIDs(for bundle: String) -> [AudioObjectID] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var bytes: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &bytes) == noErr, bytes > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(bytes) / MemoryLayout<AudioObjectID>.stride)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &bytes, &ids) == noErr else { return [] }
        address.mSelector = kAudioProcessPropertyBundleID
        return ids.filter { id in
            var value: Unmanaged<CFString>?
            var size = UInt32(MemoryLayout.size(ofValue: value))
            guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr,
                  let name = value?.takeRetainedValue() as String? else { return false }
            return name == bundle || name.hasPrefix(bundle + ".")
        }
    }
}
