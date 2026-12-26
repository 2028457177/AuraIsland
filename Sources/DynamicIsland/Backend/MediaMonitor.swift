import AppKit
import CoreGraphics
import Foundation
import SwiftUI

// MARK: - Supported Native Media Players

public enum MediaSource: String, Sendable, Equatable, CaseIterable, Identifiable {
    case appleMusic = "Apple Music"
    case spotify = "Spotify"
    case neteaseMusic = "网易云音乐"
    case qqMusic = "QQ 音乐"

    public var id: String { rawValue }

    public var bundleIdentifier: String {
        switch self {
        case .appleMusic: return "com.apple.Music"
        case .spotify: return "com.spotify.client"
        case .neteaseMusic: return "com.netease.163music"
        case .qqMusic: return "com.tencent.QQMusicMac"
        }
    }

    public var symbolName: String {
        switch self {
        case .appleMusic: return "music.note"
        case .spotify: return "dot.radiowaves.left.and.right"
        case .neteaseMusic: return "opticaldisc.fill"
        case .qqMusic: return "music.quarternote.3"
        }
    }

    public var supportsAppleScriptMetadata: Bool {
        switch self {
        case .appleMusic, .spotify: return true
        case .neteaseMusic, .qqMusic: return false
        }
    }
}

public struct InstalledMusicApp: Identifiable, Sendable, Equatable {
    public let id: String
    public let source: MediaSource
    public let displayName: String
    public let symbolName: String
    public let appURL: URL

    public init(source: MediaSource, appURL: URL) {
        self.id = source.bundleIdentifier
        self.source = source
        self.displayName = source.rawValue
        self.symbolName = source.symbolName
        self.appURL = appURL
    }
}

// MARK: - Procedural Fallback Artwork Palette (Midnight Rose Harmonized)

public enum ArtworkPatternStyle: String, Sendable, CaseIterable, Equatable {
    case auroraWaves
    case orbitalRings
    case prismMesh
    case nebulaBloom
}

public struct ArtworkPalette: Sendable, Equatable {
    public let primaryHex: String
    public let secondaryHex: String
    public let tertiaryHex: String
    public let accentHex: String
    public let pattern: ArtworkPatternStyle
    public let seed: Int

    public init(
        primaryHex: String,
        secondaryHex: String,
        tertiaryHex: String,
        accentHex: String,
        pattern: ArtworkPatternStyle,
        seed: Int
    ) {
        self.primaryHex = primaryHex
        self.secondaryHex = secondaryHex
        self.tertiaryHex = tertiaryHex
        self.accentHex = accentHex
        self.pattern = pattern
        self.seed = seed
    }

    public var primaryColor: Color { Self.color(fromHex: primaryHex) }
    public var secondaryColor: Color { Self.color(fromHex: secondaryHex) }
    public var tertiaryColor: Color { Self.color(fromHex: tertiaryHex) }
    public var accentColor: Color { Self.color(fromHex: accentHex) }

    public var gradientColors: [Color] {
        [primaryColor, secondaryColor, tertiaryColor]
    }

    public var visualizerColors: [Color] {
        [accentColor, secondaryColor, primaryColor]
    }

    public static let midnightRoseDefault = ArtworkPalette(
        primaryHex: "#FF5E99",
        secondaryHex: "#FF94BE",
        tertiaryHex: "#6A1E44",
        accentHex: "#FFD6E7",
        pattern: .orbitalRings,
        seed: 29
    )

    public static func color(fromHex hex: String) -> Color {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r: Double
        let g: Double
        let b: Double
        switch cleaned.count {
        case 6:
            r = Double((value >> 16) & 0xFF) / 255.0
            g = Double((value >> 8) & 0xFF) / 255.0
            b = Double(value & 0xFF) / 255.0
        default:
            r = 1.0
            g = 0.37
            b = 0.60
        }
        return Color(red: r, green: g, blue: b)
    }

    private static let roseHarmonicPresets: [ArtworkPalette] = [
        midnightRoseDefault,
        ArtworkPalette(
            primaryHex: "#F45D8B",
            secondaryHex: "#FF9EBB",
            tertiaryHex: "#4E1B3B",
            accentHex: "#FFE0EC",
            pattern: .auroraWaves,
            seed: 42
        ),
        ArtworkPalette(
            primaryHex: "#E84A7F",
            secondaryHex: "#C06C9C",
            tertiaryHex: "#36142A",
            accentHex: "#FFC2D9",
            pattern: .nebulaBloom,
            seed: 73
        ),
        ArtworkPalette(
            primaryHex: "#FF6B9D",
            secondaryHex: "#D972A8",
            tertiaryHex: "#461938",
            accentHex: "#FFDCE8",
            pattern: .prismMesh,
            seed: 91
        )
    ]

    public static func procedural(forKey key: String) -> ArtworkPalette {
        var hash: UInt64 = 14695981039346656037
        for byte in key.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1099511628211
        }
        let index = Int(hash % UInt64(max(1, roseHarmonicPresets.count)))
        let base = roseHarmonicPresets[index]
        return ArtworkPalette(
            primaryHex: base.primaryHex,
            secondaryHex: base.secondaryHex,
            tertiaryHex: base.tertiaryHex,
            accentHex: base.accentHex,
            pattern: ArtworkPatternStyle.allCases[index % ArtworkPatternStyle.allCases.count],
            seed: Int(hash % 997) + 1
        )
    }
}

// MARK: - MediaTrack

public struct MediaTrack: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let artist: String
    public let album: String
    public let duration: TimeInterval
    public let source: MediaSource
    public let palette: ArtworkPalette
    public let artworkData: Data?
    public let bpmHint: Double

    public init(
        id: String,
        title: String,
        artist: String,
        album: String,
        duration: TimeInterval,
        source: MediaSource,
        palette: ArtworkPalette = .midnightRoseDefault,
        artworkData: Data? = nil,
        bpmHint: Double = 104
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = max(1, duration)
        self.source = source
        self.palette = palette
        self.artworkData = artworkData
        self.bpmHint = bpmHint
    }

    public var nsImage: NSImage? {
        guard let artworkData else { return nil }
        return NSImage(data: artworkData)
    }

    public static let empty = MediaTrack(
        id: "idle-empty",
        title: "",
        artist: "",
        album: "",
        duration: 1,
        source: .appleMusic,
        palette: .midnightRoseDefault,
        artworkData: nil,
        bpmHint: 100
    )
}

// MARK: - System Media Key Fallback (NX_KEYTYPE_PLAY / NEXT / PREVIOUS)

private enum SystemMediaKeyCode: Int32, Sendable {
    case playPause = 16  // NX_KEYTYPE_PLAY
    case next = 17       // NX_KEYTYPE_NEXT
    case previous = 18   // NX_KEYTYPE_PREVIOUS
}

private enum SystemMediaKeySender {
    static func send(_ key: SystemMediaKeyCode) {
        post(key: key, isKeyDown: true)
        post(key: key, isKeyDown: false)
    }

    private static func post(key: SystemMediaKeyCode, isKeyDown: Bool) {
        let stateFlag = isKeyDown ? 0xa : 0xb
        let flags = NSEvent.ModifierFlags(rawValue: UInt(stateFlag << 8))
        let data1 = (Int(key.rawValue) << 16) | (stateFlag << 8)
        let event = NSEvent.otherEvent(
            with: .systemDefined,
            location: .zero,
            modifierFlags: flags,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            subtype: 8,
            data1: data1,
            data2: -1
        )
        event?.cgEvent?.post(tap: .cghidEventTap)
    }
}

// MARK: - Live Query Payload & Off-Main-Thread AppleScript + Artwork Bridge

private struct LivePlayerQueryResult: Sendable {
    let source: MediaSource
    let isPlaying: Bool
    let title: String
    let artist: String
    let album: String
    let duration: TimeInterval
    let elapsed: TimeInterval
    let artworkURLString: String?
}

private enum MediaPlayerCommand: Sendable {
    case playPause
    case nextTrack
    case previousTrack
    case seek(TimeInterval)
}

private final class AppleScriptMediaBridge: @unchecked Sendable {
    private static let maxArtworkBytes = 4 * 1024 * 1024
    private static let maxCachedArtworks = 16

    private let queue = DispatchQueue(label: "com.auraisland.media.bridge", qos: .utility)
    private let cacheLock = NSLock()
    private var artworkCache: [String: Data] = [:]
    private var artworkCacheOrder: [String] = []
    private var inFlightArtworkKeys: Set<String> = []

    func queryActivePlayer(runningBundleIDs: Set<String>) async -> LivePlayerQueryResult? {
        let shouldCheckMusic = runningBundleIDs.contains(MediaSource.appleMusic.bundleIdentifier)
        let shouldCheckSpotify = runningBundleIDs.contains(MediaSource.spotify.bundleIdentifier)

        guard shouldCheckMusic || shouldCheckSpotify else {
            return nil
        }

        return await withCheckedContinuation { continuation in
            queue.async {
                if shouldCheckSpotify, let spotifyResult = Self.querySpotify() {
                    if spotifyResult.isPlaying || !shouldCheckMusic {
                        continuation.resume(returning: spotifyResult)
                        return
                    }
                    if let musicResult = Self.queryAppleMusic(), musicResult.isPlaying {
                        continuation.resume(returning: musicResult)
                        return
                    }
                    continuation.resume(returning: spotifyResult)
                    return
                }

                if shouldCheckMusic, let musicResult = Self.queryAppleMusic() {
                    continuation.resume(returning: musicResult)
                    return
                }

                continuation.resume(returning: nil)
            }
        }
    }

    func cachedArtwork(for key: String) -> Data? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return artworkCache[key]
    }

    func fetchArtworkIfNeeded(
        trackKey: String,
        source: MediaSource,
        artworkURLString: String?
    ) async -> Data? {
        if let cached = cachedArtwork(for: trackKey) {
            return cached
        }

        let shouldStart: Bool = cacheLock.withLock {
            if inFlightArtworkKeys.contains(trackKey) {
                return false
            }
            inFlightArtworkKeys.insert(trackKey)
            return true
        }
        guard shouldStart else { return nil }

        defer {
            cacheLock.withLock {
                _ = inFlightArtworkKeys.remove(trackKey)
            }
        }

        let fetchedData: Data?
        switch source {
        case .spotify:
            fetchedData = await fetchSpotifyArtwork(urlString: artworkURLString)
        case .appleMusic:
            fetchedData = await fetchAppleMusicArtwork()
        case .neteaseMusic, .qqMusic:
            fetchedData = nil
        }

        guard let data = fetchedData,
              !data.isEmpty,
              data.count <= Self.maxArtworkBytes,
              NSImage(data: data) != nil
        else {
            return nil
        }

        storeArtwork(data, for: trackKey)
        return data
    }

    func sendCommand(_ command: MediaPlayerCommand, to source: MediaSource?) {
        guard let source else {
            sendSystemMediaKey(for: command)
            return
        }

        switch source {
        case .appleMusic, .spotify:
            let appName = source == .appleMusic ? "Music" : "Spotify"
            let scriptSource: String
            switch command {
            case .playPause:
                scriptSource = "tell application \"\(appName)\" to playpause"
            case .nextTrack:
                scriptSource = "tell application \"\(appName)\" to next track"
            case .previousTrack:
                scriptSource = "tell application \"\(appName)\" to previous track"
            case .seek(let seconds):
                let clamped = max(0, seconds)
                scriptSource = "tell application \"\(appName)\" to set player position to \(clamped)"
            }
            queue.async {
                _ = Self.executeScriptString(scriptSource)
            }
        case .neteaseMusic, .qqMusic:
            sendSystemMediaKey(for: command)
        }
    }

    private func sendSystemMediaKey(for command: MediaPlayerCommand) {
        let keyCode: SystemMediaKeyCode?
        switch command {
        case .playPause: keyCode = .playPause
        case .nextTrack: keyCode = .next
        case .previousTrack: keyCode = .previous
        case .seek: keyCode = nil
        }
        guard let keyCode else { return }
        queue.async {
            SystemMediaKeySender.send(keyCode)
        }
    }

    private func storeArtwork(_ data: Data, for key: String) {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        artworkCache[key] = data
        artworkCacheOrder.removeAll { $0 == key }
        artworkCacheOrder.append(key)
        while artworkCacheOrder.count > Self.maxCachedArtworks {
            let evicted = artworkCacheOrder.removeFirst()
            artworkCache.removeValue(forKey: evicted)
        }
    }

    private func fetchSpotifyArtwork(urlString: String?) async -> Data? {
        guard let urlString,
              let url = URL(string: urlString),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http"
        else {
            return nil
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 5.0
        request.cachePolicy = .returnCacheDataElseLoad

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              data.count <= Self.maxArtworkBytes
        else {
            return nil
        }
        return data
    }

    private func fetchAppleMusicArtwork() async -> Data? {
        await withCheckedContinuation { continuation in
            queue.async {
                let script = """
                tell application "Music"
                    if it is running and (count of artworks of current track) > 0 then
                        return raw data of artwork 1 of current track
                    end if
                end tell
                """
                guard let appleScript = NSAppleScript(source: script) else {
                    continuation.resume(returning: nil)
                    return
                }
                var errorDict: NSDictionary?
                let descriptor = appleScript.executeAndReturnError(&errorDict)
                guard errorDict == nil else {
                    continuation.resume(returning: nil)
                    return
                }
                let rawData = descriptor.data
                guard !rawData.isEmpty, rawData.count <= Self.maxArtworkBytes else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: rawData)
            }
        }
    }

    private static func queryAppleMusic() -> LivePlayerQueryResult? {
        let script = """
        tell application "Music"
            if it is running then
                set pState to player state as string
                if pState is "playing" or pState is "paused" then
                    set tName to name of current track
                    set tArtist to artist of current track
                    set tAlbum to album of current track
                    set tDuration to duration of current track
                    set tPos to player position
                    return pState & "|||" & tName & "|||" & tArtist & "|||" & tAlbum & "|||" & (tDuration as string) & "|||" & (tPos as string) & "|||"
                end if
            end if
        end tell
        return ""
        """
        guard let output = executeScriptString(script), !output.isEmpty else { return nil }
        return parseResult(output, source: .appleMusic, durationInMilliseconds: false)
    }

    private static func querySpotify() -> LivePlayerQueryResult? {
        let script = """
        tell application "Spotify"
            if it is running then
                set pState to player state as string
                if pState is "playing" or pState is "paused" then
                    set tName to name of current track
                    set tArtist to artist of current track
                    set tAlbum to album of current track
                    set tDuration to duration of current track
                    set tPos to player position
                    set tArt to ""
                    try
                        set tArt to artwork url of current track
                    end try
                    return pState & "|||" & tName & "|||" & tArtist & "|||" & tAlbum & "|||" & (tDuration as string) & "|||" & (tPos as string) & "|||" & tArt
                end if
            end if
        end tell
        return ""
        """
        guard let output = executeScriptString(script), !output.isEmpty else { return nil }
        return parseResult(output, source: .spotify, durationInMilliseconds: true)
    }

    private static func executeScriptString(_ source: String) -> String? {
        guard let appleScript = NSAppleScript(source: source) else { return nil }
        var errorDict: NSDictionary?
        let descriptor = appleScript.executeAndReturnError(&errorDict)
        if errorDict != nil {
            return nil
        }
        return descriptor.stringValue
    }

    private static func parseResult(
        _ raw: String,
        source: MediaSource,
        durationInMilliseconds: Bool
    ) -> LivePlayerQueryResult? {
        let parts = raw.components(separatedBy: "|||")
        guard parts.count >= 6 else { return nil }

        let stateString = parts[0].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let title = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = parts[2].trimmingCharacters(in: .whitespacesAndNewlines)
        let album = parts[3].trimmingCharacters(in: .whitespacesAndNewlines)
        let rawDuration = Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 180
        let elapsed = Double(parts[5].replacingOccurrences(of: ",", with: ".")) ?? 0
        let artworkURL = parts.count >= 7
            ? parts[6].trimmingCharacters(in: .whitespacesAndNewlines)
            : nil

        guard !title.isEmpty else { return nil }

        let duration = durationInMilliseconds ? (rawDuration / 1000.0) : rawDuration
        return LivePlayerQueryResult(
            source: source,
            isPlaying: stateString == "playing",
            title: title,
            artist: artist.isEmpty ? "未知艺术家" : artist,
            album: album,
            duration: max(1, duration),
            elapsed: max(0, elapsed),
            artworkURLString: (artworkURL?.isEmpty == false) ? artworkURL : nil
        )
    }
}

// MARK: - MediaMonitor

@MainActor
public final class MediaMonitor: ObservableObject {
    @Published public private(set) var currentTrack: MediaTrack = .empty
    @Published public private(set) var isPlaying: Bool = false
    @Published public private(set) var elapsedTime: TimeInterval = 0
    @Published public private(set) var isUsingLivePlayer: Bool = false
    @Published public private(set) var hasActiveTrack: Bool = false
    @Published public private(set) var installedMusicApps: [InstalledMusicApp] = []
    @Published public private(set) var runningFallbackPlayer: MediaSource? = nil

    private let bridge = AppleScriptMediaBridge()
    private var pollTask: Task<Void, Never>?
    private var tickTask: Task<Void, Never>?
    private var artworkTask: Task<Void, Never>?

    public init(detectInstalledApps: Bool = true) {
        if detectInstalledApps {
            self.installedMusicApps = Self.detectInstalledMusicApps()
        }
    }

    deinit {
        pollTask?.cancel()
        tickTask?.cancel()
        artworkTask?.cancel()
    }

    // MARK: - Installed Music Apps Detection

    public static func detectInstalledMusicApps() -> [InstalledMusicApp] {
        var found: [InstalledMusicApp] = []
        for source in MediaSource.allCases {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: source.bundleIdentifier) {
                found.append(InstalledMusicApp(source: source, appURL: url))
            }
        }
        return found
    }

    public func refreshInstalledMusicApps() {
        installedMusicApps = Self.detectInstalledMusicApps()
    }

    public func openMusicApp(_ app: InstalledMusicApp) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: app.appURL, configuration: config)
    }

    // MARK: - Computed Formatting

    public var progress: Double {
        guard hasActiveTrack, currentTrack.duration > 0 else { return 0 }
        return min(1.0, max(0.0, elapsedTime / currentTrack.duration))
    }

    public var formattedElapsed: String {
        Self.formatTime(elapsedTime)
    }

    public var formattedRemaining: String {
        let remaining = max(0, currentTrack.duration - elapsedTime)
        return "-\(Self.formatTime(remaining))"
    }

    public var formattedDuration: String {
        Self.formatTime(currentTrack.duration)
    }

    // MARK: - Monitoring Lifecycle

    public func startMonitoring() {
        stopMonitoring()

        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard !Task.isCancelled, let self else { break }
                self.advancePlaybackTick(delta: 0.5)
            }
        }

        pollTask = Task { [weak self] in
            // Defer initial AppleEvents probe by 1.2s so cold launch renders instantaneously with zero main-loop contention.
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled, let self else { return }
            self.refreshInstalledMusicApps()

            while !Task.isCancelled {
                await self.pollLiveMediaIfNeeded()
                try? await Task.sleep(nanoseconds: 2_200_000_000)
            }
        }
    }

    public func stopMonitoring() {
        pollTask?.cancel()
        pollTask = nil
        tickTask?.cancel()
        tickTask = nil
        artworkTask?.cancel()
        artworkTask = nil
    }

    // MARK: - Controls

    public func togglePlayPause() {
        if isUsingLivePlayer {
            isPlaying.toggle()
            bridge.sendCommand(.playPause, to: currentTrack.source)
            scheduleQuickRefresh()
        } else if let fallback = runningFallbackPlayer {
            bridge.sendCommand(.playPause, to: fallback)
        } else {
            bridge.sendCommand(.playPause, to: nil)
        }
    }

    public func nextTrack() {
        if isUsingLivePlayer {
            bridge.sendCommand(.nextTrack, to: currentTrack.source)
            scheduleQuickRefresh()
        } else if let fallback = runningFallbackPlayer {
            bridge.sendCommand(.nextTrack, to: fallback)
        } else {
            bridge.sendCommand(.nextTrack, to: nil)
        }
    }

    public func previousTrack() {
        if isUsingLivePlayer {
            bridge.sendCommand(.previousTrack, to: currentTrack.source)
            scheduleQuickRefresh()
        } else if let fallback = runningFallbackPlayer {
            bridge.sendCommand(.previousTrack, to: fallback)
        } else {
            bridge.sendCommand(.previousTrack, to: nil)
        }
    }

    public func seek(toProgress fraction: Double) {
        guard hasActiveTrack, isUsingLivePlayer else { return }
        let clamped = min(1.0, max(0.0, fraction))
        let targetSeconds = currentTrack.duration * clamped
        elapsedTime = targetSeconds
        bridge.sendCommand(.seek(targetSeconds), to: currentTrack.source)
    }

    // MARK: - Internal QA Snapshot Injection

    internal func applySnapshotTrack(
        _ track: MediaTrack?,
        elapsed: TimeInterval,
        isPlaying: Bool,
        installedApps: [InstalledMusicApp]? = nil
    ) {
        if let installedApps {
            self.installedMusicApps = installedApps
        }
        guard let track else {
            self.currentTrack = .empty
            self.hasActiveTrack = false
            self.isUsingLivePlayer = false
            self.isPlaying = false
            self.elapsedTime = 0
            return
        }
        self.currentTrack = track
        self.hasActiveTrack = true
        self.isUsingLivePlayer = true
        self.isPlaying = isPlaying
        self.elapsedTime = min(track.duration, max(0, elapsed))
    }

    // MARK: - Internal Polling & Artwork Hydration

    private func advancePlaybackTick(delta: TimeInterval) {
        guard hasActiveTrack && isPlaying else { return }
        let next = elapsedTime + delta
        elapsedTime = min(currentTrack.duration, next)
    }

    private func pollLiveMediaIfNeeded() async {
        let runningIDs = Set(
            NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)
        )

        if runningIDs.contains(MediaSource.neteaseMusic.bundleIdentifier) {
            runningFallbackPlayer = .neteaseMusic
        } else if runningIDs.contains(MediaSource.qqMusic.bundleIdentifier) {
            runningFallbackPlayer = .qqMusic
        } else {
            runningFallbackPlayer = nil
        }

        guard let live = await bridge.queryActivePlayer(runningBundleIDs: runningIDs) else {
            if isUsingLivePlayer || hasActiveTrack || isPlaying {
                isUsingLivePlayer = false
                hasActiveTrack = false
                isPlaying = false
                elapsedTime = 0
                currentTrack = .empty
            }
            return
        }

        let trackKey = "\(live.source.rawValue)-\(live.title)-\(live.artist)"
        let existingArt = (currentTrack.id == trackKey ? currentTrack.artworkData : nil)
            ?? bridge.cachedArtwork(for: trackKey)

        let liveTrack = MediaTrack(
            id: trackKey,
            title: live.title,
            artist: live.artist,
            album: live.album,
            duration: live.duration,
            source: live.source,
            palette: ArtworkPalette.procedural(forKey: trackKey),
            artworkData: existingArt,
            bpmHint: 108
        )

        let isNewTrack = currentTrack.id != trackKey
        isUsingLivePlayer = true
        hasActiveTrack = true
        currentTrack = liveTrack
        isPlaying = live.isPlaying
        elapsedTime = min(liveTrack.duration, max(0, live.elapsed))

        if existingArt == nil && (isNewTrack || artworkTask == nil) {
            let source = live.source
            let artworkURLString = live.artworkURLString
            artworkTask?.cancel()
            artworkTask = Task { [weak self] in
                guard let self else { return }
                let data = await self.bridge.fetchArtworkIfNeeded(
                    trackKey: trackKey,
                    source: source,
                    artworkURLString: artworkURLString
                )
                guard !Task.isCancelled, let data, self.currentTrack.id == trackKey else { return }
                self.currentTrack = MediaTrack(
                    id: self.currentTrack.id,
                    title: self.currentTrack.title,
                    artist: self.currentTrack.artist,
                    album: self.currentTrack.album,
                    duration: self.currentTrack.duration,
                    source: self.currentTrack.source,
                    palette: self.currentTrack.palette,
                    artworkData: data,
                    bpmHint: self.currentTrack.bpmHint
                )
            }
        }
    }

    private func scheduleQuickRefresh() {
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            await self?.pollLiveMediaIfNeeded()
        }
    }

    private static func formatTime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", mins, secs)
    }
}
