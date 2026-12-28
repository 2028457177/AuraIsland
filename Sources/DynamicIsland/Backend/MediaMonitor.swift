import AppKit
import CoreGraphics
import Foundation
import ImageIO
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

// MARK: - Bounded LRU Artwork Image Cache (Downsampled to <= 256px, Direct NSImage Storage)

private final class MediaArtworkImageCache: @unchecked Sendable {
    static let shared = MediaArtworkImageCache()
    private static let maxCachedImages = 8
    private static let maxPixelDimension: CGFloat = 256

    private let lock = NSLock()
    private var images: [String: NSImage] = [:]
    private var lruOrder: [String] = []

    func hasImage(forTrackID trackID: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return images[trackID] != nil
    }

    func image(forTrackID trackID: String, fallbackData: Data? = nil) -> NSImage? {
        lock.lock()
        if let cached = images[trackID] {
            touchLocked(trackID)
            lock.unlock()
            return cached
        }
        lock.unlock()

        guard let fallbackData, !fallbackData.isEmpty,
              let cgImage = Self.decodeDownsampledCGImage(from: fallbackData, maxPixelDimension: Self.maxPixelDimension)
        else {
            return nil
        }
        let decoded = NSImage(
            cgImage: cgImage,
            size: NSSize(width: cgImage.width, height: cgImage.height)
        )

        lock.lock()
        storeLocked(decoded, for: trackID)
        lock.unlock()
        return decoded
    }

    @discardableResult
    func decodeAndStore(trackID: String, rawData: Data) -> Bool {
        guard !rawData.isEmpty,
              let cgImage = Self.decodeDownsampledCGImage(from: rawData, maxPixelDimension: Self.maxPixelDimension)
        else {
            return false
        }

        let decoded = NSImage(
            cgImage: cgImage,
            size: NSSize(width: cgImage.width, height: cgImage.height)
        )

        lock.lock()
        storeLocked(decoded, for: trackID)
        lock.unlock()
        return true
    }

    private func touchLocked(_ key: String) {
        if lruOrder.last != key {
            lruOrder.removeAll { $0 == key }
            lruOrder.append(key)
        }
    }

    private func storeLocked(_ image: NSImage, for key: String) {
        images[key] = image
        lruOrder.removeAll { $0 == key }
        lruOrder.append(key)
        while lruOrder.count > Self.maxCachedImages {
            let evicted = lruOrder.removeFirst()
            images.removeValue(forKey: evicted)
        }
    }

    private static func decodeDownsampledCGImage(from data: Data, maxPixelDimension: CGFloat) -> CGImage? {
        autoreleasepool {
            let sourceOptions: [CFString: Any] = [
                kCGImageSourceShouldCache: false
            ]
            guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else {
                return nil
            }

            var targetMaxPixel = Int(maxPixelDimension)
            if let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
               let width = properties[kCGImagePropertyPixelWidth] as? Int,
               let height = properties[kCGImagePropertyPixelHeight] as? Int,
               width > 0,
               height > 0 {
                targetMaxPixel = min(targetMaxPixel, max(width, height))
            }

            let thumbOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: max(1, targetMaxPixel)
            ]
            // A failed thumbnail must never cause a full-resolution decode.
            return CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary)
        }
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
    public let artworkRevision: Int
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
        artworkRevision: Int = 0,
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
        self.artworkRevision = artworkRevision
        self.bpmHint = bpmHint
    }

    public var hasArtwork: Bool {
        artworkRevision > 0 || (artworkData?.isEmpty == false)
    }

    public var nsImage: NSImage? {
        guard hasArtwork else { return nil }
        return MediaArtworkImageCache.shared.image(forTrackID: id, fallbackData: artworkData)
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
        artworkRevision: 0,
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

private struct DistributedPlayerPayload: Sendable {
    let source: MediaSource
    let state: String // "playing", "paused", "stopped"
    let title: String?
    let artist: String?
    let album: String?
    let duration: TimeInterval?
    let elapsed: TimeInterval?
}

private final class AppleScriptMediaBridge: @unchecked Sendable {
    private static let maxArtworkBytes = 12 * 1024 * 1024

    private enum PrecompiledScript: Hashable {
        case queryAppleMusic
        case querySpotify
        case fetchAppleMusicArtwork
        case fetchSpotifyArtworkURL
        case appleMusicPlayPause
        case appleMusicNextTrack
        case appleMusicPreviousTrack
        case spotifyPlayPause
        case spotifyNextTrack
        case spotifyPreviousTrack

        var source: String {
            switch self {
            case .queryAppleMusic:
                return """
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
            case .querySpotify:
                return """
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
            case .fetchAppleMusicArtwork:
                return """
                tell application "Music"
                    if it is running and (count of artworks of current track) > 0 then
                        return raw data of artwork 1 of current track
                    end if
                end tell
                """
            case .fetchSpotifyArtworkURL:
                return """
                tell application "Spotify"
                    if it is running then
                        try
                            return artwork url of current track
                        end try
                    end if
                end tell
                return ""
                """
            case .appleMusicPlayPause:
                return "tell application \"Music\" to playpause"
            case .appleMusicNextTrack:
                return "tell application \"Music\" to next track"
            case .appleMusicPreviousTrack:
                return "tell application \"Music\" to previous track"
            case .spotifyPlayPause:
                return "tell application \"Spotify\" to playpause"
            case .spotifyNextTrack:
                return "tell application \"Spotify\" to next track"
            case .spotifyPreviousTrack:
                return "tell application \"Spotify\" to previous track"
            }
        }
    }

    private let queue = DispatchQueue(label: "com.auraisland.media.bridge", qos: .utility)
    private let cacheLock = NSLock()
    private var inFlightArtworkKeys: Set<String> = []
    // Accessed strictly on serial `queue` to reuse compiled OSA scripts without repeated compilation churn.
    private var compiledScripts: [PrecompiledScript: NSAppleScript] = [:]

    func invalidateCompiledScripts(for bundleID: String? = nil) {
        queue.async { [weak self] in
            guard let self else { return }
            if bundleID == MediaSource.appleMusic.bundleIdentifier {
                self.compiledScripts.removeValue(forKey: .queryAppleMusic)
                self.compiledScripts.removeValue(forKey: .fetchAppleMusicArtwork)
                self.compiledScripts.removeValue(forKey: .appleMusicPlayPause)
                self.compiledScripts.removeValue(forKey: .appleMusicNextTrack)
                self.compiledScripts.removeValue(forKey: .appleMusicPreviousTrack)
            } else if bundleID == MediaSource.spotify.bundleIdentifier {
                self.compiledScripts.removeValue(forKey: .querySpotify)
                self.compiledScripts.removeValue(forKey: .fetchSpotifyArtworkURL)
                self.compiledScripts.removeValue(forKey: .spotifyPlayPause)
                self.compiledScripts.removeValue(forKey: .spotifyNextTrack)
                self.compiledScripts.removeValue(forKey: .spotifyPreviousTrack)
            } else {
                self.compiledScripts.removeAll()
            }
        }
    }

    func queryActivePlayer(
        runningBundleIDs: Set<String>,
        preferredSource: MediaSource? = nil
    ) async -> LivePlayerQueryResult? {
        let shouldCheckMusic = runningBundleIDs.contains(MediaSource.appleMusic.bundleIdentifier)
        let shouldCheckSpotify = runningBundleIDs.contains(MediaSource.spotify.bundleIdentifier)

        guard shouldCheckMusic || shouldCheckSpotify else {
            return nil
        }

        return await withCheckedContinuation { continuation in
            queue.async { [weak self] in
                guard let self else {
                    continuation.resume(returning: nil)
                    return
                }
                if preferredSource == .appleMusic, shouldCheckMusic {
                    if let musicResult = self.queryAppleMusicOnQueue() {
                        continuation.resume(returning: musicResult)
                        return
                    }
                    if shouldCheckSpotify, let spotifyResult = self.querySpotifyOnQueue() {
                        continuation.resume(returning: spotifyResult)
                        return
                    }
                    continuation.resume(returning: nil)
                    return
                }

                if shouldCheckSpotify, let spotifyResult = self.querySpotifyOnQueue() {
                    if spotifyResult.isPlaying || !shouldCheckMusic || preferredSource == .spotify {
                        continuation.resume(returning: spotifyResult)
                        return
                    }
                    if let musicResult = self.queryAppleMusicOnQueue(), musicResult.isPlaying {
                        continuation.resume(returning: musicResult)
                        return
                    }
                    continuation.resume(returning: spotifyResult)
                    return
                }

                if shouldCheckMusic, let musicResult = self.queryAppleMusicOnQueue() {
                    continuation.resume(returning: musicResult)
                    return
                }

                continuation.resume(returning: nil)
            }
        }
    }

    func hasCachedArtwork(for key: String) -> Bool {
        MediaArtworkImageCache.shared.hasImage(forTrackID: key)
    }

    func fetchArtworkIfNeeded(
        trackKey: String,
        source: MediaSource,
        artworkURLString: String?
    ) async -> Bool {
        if hasCachedArtwork(for: trackKey) {
            return true
        }

        let shouldStart: Bool = cacheLock.withLock {
            if inFlightArtworkKeys.contains(trackKey) {
                return false
            }
            inFlightArtworkKeys.insert(trackKey)
            return true
        }
        guard shouldStart else { return false }

        defer {
            cacheLock.withLock {
                _ = inFlightArtworkKeys.remove(trackKey)
            }
        }

        let fetchedData: Data?
        switch source {
        case .spotify:
            let resolvedURL: String?
            if let artworkURLString, !artworkURLString.isEmpty {
                resolvedURL = artworkURLString
            } else {
                resolvedURL = await fetchSpotifyArtworkURL()
            }
            fetchedData = await fetchSpotifyArtwork(urlString: resolvedURL)
        case .appleMusic:
            fetchedData = await fetchAppleMusicArtwork()
        case .neteaseMusic, .qqMusic:
            fetchedData = nil
        }

        guard let rawData = fetchedData,
              !rawData.isEmpty,
              rawData.count <= Self.maxArtworkBytes
        else {
            return false
        }

        // Decode & downsample to <= 256px off the main thread directly into the bounded NSImage LRU cache.
        return await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: MediaArtworkImageCache.shared.decodeAndStore(trackID: trackKey, rawData: rawData))
            }
        }
    }

    func sendCommand(_ command: MediaPlayerCommand, to source: MediaSource?) {
        guard let source else {
            sendSystemMediaKey(for: command)
            return
        }

        switch source {
        case .appleMusic:
            switch command {
            case .playPause:
                queue.async { [weak self] in _ = self?.executeStringOnQueue(.appleMusicPlayPause) }
            case .nextTrack:
                queue.async { [weak self] in _ = self?.executeStringOnQueue(.appleMusicNextTrack) }
            case .previousTrack:
                queue.async { [weak self] in _ = self?.executeStringOnQueue(.appleMusicPreviousTrack) }
            case .seek(let seconds):
                let clamped = max(0, seconds)
                let scriptSource = "tell application \"Music\" to set player position to \(clamped)"
                queue.async { _ = Self.executeOneShotScriptString(scriptSource) }
            }
        case .spotify:
            switch command {
            case .playPause:
                queue.async { [weak self] in _ = self?.executeStringOnQueue(.spotifyPlayPause) }
            case .nextTrack:
                queue.async { [weak self] in _ = self?.executeStringOnQueue(.spotifyNextTrack) }
            case .previousTrack:
                queue.async { [weak self] in _ = self?.executeStringOnQueue(.spotifyPreviousTrack) }
            case .seek(let seconds):
                let clamped = max(0, seconds)
                let scriptSource = "tell application \"Spotify\" to set player position to \(clamped)"
                queue.async { _ = Self.executeOneShotScriptString(scriptSource) }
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

    private func fetchSpotifyArtworkURL() async -> String? {
        await withCheckedContinuation { continuation in
            queue.async { [weak self] in
                guard let self else {
                    continuation.resume(returning: nil)
                    return
                }
                let raw = self.executeStringOnQueue(.fetchSpotifyArtworkURL)?.trimmingCharacters(in: .whitespacesAndNewlines)
                continuation.resume(returning: (raw?.isEmpty == false) ? raw : nil)
            }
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
            queue.async { [weak self] in
                guard let self else {
                    continuation.resume(returning: nil)
                    return
                }
                let rawData = self.executeDataOnQueue(.fetchAppleMusicArtwork)
                guard let rawData, !rawData.isEmpty, rawData.count <= Self.maxArtworkBytes else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: rawData)
            }
        }
    }

    private func queryAppleMusicOnQueue() -> LivePlayerQueryResult? {
        guard let output = executeStringOnQueue(.queryAppleMusic), !output.isEmpty else { return nil }
        return Self.parseResult(output, source: .appleMusic, durationInMilliseconds: false)
    }

    private func querySpotifyOnQueue() -> LivePlayerQueryResult? {
        guard let output = executeStringOnQueue(.querySpotify), !output.isEmpty else { return nil }
        return Self.parseResult(output, source: .spotify, durationInMilliseconds: true)
    }

    private func compiledScriptOnQueue(for key: PrecompiledScript) -> NSAppleScript? {
        if let existing = compiledScripts[key] {
            return existing
        }
        guard let appleScript = NSAppleScript(source: key.source) else {
            return nil
        }
        var compileError: NSDictionary?
        appleScript.compileAndReturnError(&compileError)
        guard compileError == nil else {
            return nil
        }
        compiledScripts[key] = appleScript
        return appleScript
    }

    private func executeStringOnQueue(_ key: PrecompiledScript) -> String? {
        autoreleasepool {
            guard let appleScript = compiledScriptOnQueue(for: key) else { return nil }
            var errorDict: NSDictionary?
            let descriptor = appleScript.executeAndReturnError(&errorDict)
            if errorDict != nil {
                compiledScripts.removeValue(forKey: key)
                return nil
            }
            return descriptor.stringValue
        }
    }

    private func executeDataOnQueue(_ key: PrecompiledScript) -> Data? {
        autoreleasepool {
            guard let appleScript = compiledScriptOnQueue(for: key) else { return nil }
            var errorDict: NSDictionary?
            let descriptor = appleScript.executeAndReturnError(&errorDict)
            if errorDict != nil {
                compiledScripts.removeValue(forKey: key)
                return nil
            }
            let rawData = descriptor.data
            return rawData.isEmpty ? nil : rawData
        }
    }

    private static func executeOneShotScriptString(_ source: String) -> String? {
        autoreleasepool {
            guard let appleScript = NSAppleScript(source: source) else { return nil }
            var errorDict: NSDictionary?
            let descriptor = appleScript.executeAndReturnError(&errorDict)
            if errorDict != nil {
                return nil
            }
            return descriptor.stringValue
        }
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

    private static let scriptableBundleIDs: Set<String> = [
        MediaSource.appleMusic.bundleIdentifier,
        MediaSource.spotify.bundleIdentifier
    ]
    private static let trackedBundleIDs: Set<String> = Set(MediaSource.allCases.map(\.bundleIdentifier))

    private let bridge = AppleScriptMediaBridge()
    private var startupTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private var tickTask: Task<Void, Never>?
    private var artworkTask: Task<Void, Never>?
    private var quickRefreshTask: Task<Void, Never>?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []
    private var isMonitoring: Bool = false
    private var isDisplayActive: Bool = true
    private var runningPlayers: Set<String> = []
    private var isProgressVisible: Bool = true
    private var backgroundElapsedTime: TimeInterval = 0
    private var lastElapsedSyncDate: Date = Date()

    public init(detectInstalledApps: Bool = true) {
        if detectInstalledApps {
            self.installedMusicApps = Self.detectInstalledMusicApps()
        }
    }

    deinit {
        startupTask?.cancel()
        pollTask?.cancel()
        tickTask?.cancel()
        artworkTask?.cancel()
        quickRefreshTask?.cancel()
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        for observer in distributedObservers {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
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
        let detected = Self.detectInstalledMusicApps()
        if installedMusicApps != detected {
            installedMusicApps = detected
        }
    }

    public func setProgressVisible(_ visible: Bool) {
        guard isProgressVisible != visible else { return }
        isProgressVisible = visible

        if visible && hasActiveTrack {
            let now = Date()
            let delta = max(0, now.timeIntervalSince(lastElapsedSyncDate))
            let syncedElapsed: TimeInterval
            if isPlaying {
                syncedElapsed = min(currentTrack.duration, backgroundElapsedTime + delta)
            } else {
                syncedElapsed = min(currentTrack.duration, backgroundElapsedTime)
            }
            if abs(elapsedTime - syncedElapsed) >= 0.05 {
                elapsedTime = syncedElapsed
            }
            backgroundElapsedTime = syncedElapsed
            lastElapsedSyncDate = now

            if isMonitoring && isDisplayActive && isPlaying && delta >= 3.0 {
                scheduleQuickRefresh(delayNanoseconds: 40_000_000)
            }
        }

        updatePlaybackTickState()
        updatePollTaskForPlaybackState()
    }

    public func setDisplayActive(_ active: Bool) {
        guard isDisplayActive != active else { return }
        isDisplayActive = active

        guard isMonitoring else { return }
        if active {
            syncMonitoringWithRunningApps(pollImmediately: true)
            updatePlaybackTickState()
        } else {
            pollTask?.cancel()
            pollTask = nil
            tickTask?.cancel()
            tickTask = nil
            quickRefreshTask?.cancel()
            quickRefreshTask = nil
        }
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
        isMonitoring = true
        installWorkspaceObservers()

        startupTask = Task { [weak self] in
            // Defer initial AppleEvents probe by 1.2s so cold launch renders instantaneously with zero main-loop contention.
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled, let self, self.isMonitoring else { return }
            self.refreshInstalledMusicApps()
            self.syncMonitoringWithRunningApps(pollImmediately: true)
        }
    }

    public func stopMonitoring() {
        isMonitoring = false
        runningPlayers.removeAll()
        removeWorkspaceObservers()
        startupTask?.cancel()
        startupTask = nil
        pollTask?.cancel()
        pollTask = nil
        tickTask?.cancel()
        tickTask = nil
        artworkTask?.cancel()
        artworkTask = nil
        quickRefreshTask?.cancel()
        quickRefreshTask = nil
        bridge.invalidateCompiledScripts()
    }

    // MARK: - Controls

    public func togglePlayPause() {
        if isUsingLivePlayer {
            isPlaying.toggle()
            backgroundElapsedTime = elapsedTime
            lastElapsedSyncDate = Date()
            updatePlaybackTickState()
            updatePollTaskForPlaybackState()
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
        backgroundElapsedTime = targetSeconds
        lastElapsedSyncDate = Date()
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
            self.backgroundElapsedTime = 0
            return
        }
        self.currentTrack = track
        self.hasActiveTrack = true
        self.isUsingLivePlayer = true
        self.isPlaying = isPlaying
        let clampedElapsed = min(track.duration, max(0, elapsed))
        self.elapsedTime = clampedElapsed
        self.backgroundElapsedTime = clampedElapsed
    }

    // MARK: - Event-Driven Workspace Observers & Adaptive Polling

    private func installWorkspaceObservers() {
        removeWorkspaceObservers()
        let center = NSWorkspace.shared.notificationCenter

        let launchObserver = center.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let bundleID = (notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            Task { @MainActor [weak self] in
                self?.handleWorkspaceAppEvent(bundleID: bundleID, launched: true)
            }
        }

        let terminateObserver = center.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let bundleID = (notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            Task { @MainActor [weak self] in
                self?.handleWorkspaceAppEvent(bundleID: bundleID, launched: false)
            }
        }

        workspaceObservers = [launchObserver, terminateObserver]

        let distCenter = DistributedNotificationCenter.default()
        let musicObserver = distCenter.addObserver(
            forName: NSNotification.Name("com.apple.Music.playerInfo"),
            object: nil,
            queue: nil
        ) { [weak self] notification in
            let payload = Self.parseDistributedPayload(from: notification.userInfo, source: .appleMusic)
            Task { @MainActor [weak self] in
                self?.handleDistributedPlayerNotification(
                    bundleID: MediaSource.appleMusic.bundleIdentifier,
                    payload: payload
                )
            }
        }
        let spotifyObserver = distCenter.addObserver(
            forName: NSNotification.Name("com.spotify.client.PlaybackStateChanged"),
            object: nil,
            queue: nil
        ) { [weak self] notification in
            let payload = Self.parseDistributedPayload(from: notification.userInfo, source: .spotify)
            Task { @MainActor [weak self] in
                self?.handleDistributedPlayerNotification(
                    bundleID: MediaSource.spotify.bundleIdentifier,
                    payload: payload
                )
            }
        }
        distributedObservers = [musicObserver, spotifyObserver]
    }

    private nonisolated static func parseDistributedPayload(
        from userInfo: [AnyHashable: Any]?,
        source: MediaSource
    ) -> DistributedPlayerPayload? {
        guard let userInfo else { return nil }
        guard let rawState = (userInfo["Player State"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !rawState.isEmpty
        else {
            return nil
        }
        let title = (userInfo["Name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = (userInfo["Artist"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let album = (userInfo["Album"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)

        let duration: TimeInterval?
        if source == .appleMusic, let ms = (userInfo["Total Time"] as? NSNumber)?.doubleValue, ms > 0 {
            duration = ms / 1000.0
        } else if source == .spotify, let secs = (userInfo["Duration"] as? NSNumber)?.doubleValue, secs > 0 {
            duration = secs
        } else {
            duration = nil
        }

        let elapsed = (userInfo["Playback Position"] as? NSNumber)?.doubleValue
        return DistributedPlayerPayload(
            source: source,
            state: rawState,
            title: (title?.isEmpty == false) ? title : nil,
            artist: (artist?.isEmpty == false) ? artist : nil,
            album: album,
            duration: duration,
            elapsed: elapsed
        )
    }

    private func removeWorkspaceObservers() {
        let center = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            center.removeObserver(observer)
        }
        workspaceObservers.removeAll()

        let distCenter = DistributedNotificationCenter.default()
        for observer in distributedObservers {
            distCenter.removeObserver(observer)
        }
        distributedObservers.removeAll()
    }

    private func handleDistributedPlayerNotification(bundleID: String, payload: DistributedPlayerPayload?) {
        guard isMonitoring, isDisplayActive else { return }
        if !runningPlayers.contains(bundleID) {
            runningPlayers.insert(bundleID)
        }

        guard let payload else {
            scheduleQuickRefresh(delayNanoseconds: 60_000_000, preferredSource: bundleID == MediaSource.appleMusic.bundleIdentifier ? .appleMusic : .spotify)
            return
        }

        if payload.state == "stopped" {
            if hasActiveTrack && currentTrack.source == payload.source {
                clearActiveTrackIfNeeded()
            }
            updatePollTaskForPlaybackState()
            return
        }

        let nextPlaying = payload.state == "playing"
        // If another player is currently playing and this notification is only a pause from a secondary player, ignore it.
        if !nextPlaying && hasActiveTrack && isPlaying && currentTrack.source != payload.source {
            return
        }

        guard let title = payload.title else {
            scheduleQuickRefresh(delayNanoseconds: 60_000_000, preferredSource: payload.source)
            return
        }

        let artist = payload.artist ?? "未知艺术家"
        let album = payload.album ?? ""
        let trackKey = "\(payload.source.rawValue)-\(title)-\(artist)"
        let isNewTrack = currentTrack.id != trackKey
        let resolvedDuration = max(1, payload.duration ?? (isNewTrack ? 180 : currentTrack.duration))
        let hasArt = bridge.hasCachedArtwork(for: trackKey)

        if !isUsingLivePlayer { isUsingLivePlayer = true }
        if !hasActiveTrack { hasActiveTrack = true }
        if isNewTrack || currentTrack.album != album || abs(currentTrack.duration - resolvedDuration) >= 0.5
            || currentTrack.title != title || currentTrack.artist != artist
            || (!currentTrack.hasArtwork && hasArt) {
            currentTrack = MediaTrack(
                id: trackKey,
                title: title,
                artist: artist,
                album: album,
                duration: resolvedDuration,
                source: payload.source,
                palette: isNewTrack ? ArtworkPalette.procedural(forKey: trackKey) : currentTrack.palette,
                artworkData: nil,
                artworkRevision: hasArt ? max(1, currentTrack.artworkRevision) : 0,
                bpmHint: 108
            )
        }

        if isPlaying != nextPlaying {
            isPlaying = nextPlaying
        }

        let now = Date()
        if let reportedElapsed = payload.elapsed {
            let clamped = min(currentTrack.duration, max(0, reportedElapsed))
            backgroundElapsedTime = clamped
            lastElapsedSyncDate = now
            if isNewTrack || isProgressVisible {
                elapsedTime = clamped
            }
        } else if isNewTrack {
            backgroundElapsedTime = 0
            lastElapsedSyncDate = now
            elapsedTime = 0
        } else {
            let delta = max(0, now.timeIntervalSince(lastElapsedSyncDate))
            backgroundElapsedTime = min(currentTrack.duration, backgroundElapsedTime + (nextPlaying ? 0 : delta))
            lastElapsedSyncDate = now
            if isProgressVisible {
                elapsedTime = backgroundElapsedTime
            }
        }

        updatePlaybackTickState()
        updatePollTaskForPlaybackState()

        if !hasArt && (isNewTrack || artworkTask == nil) {
            hydrateArtworkIfNeeded(trackKey: trackKey, source: payload.source, artworkURLString: nil)
        }

        // Only query AppleScript for exact position if the scrubber/Peek is currently visible and payload lacked position.
        if isProgressVisible && payload.elapsed == nil && nextPlaying {
            scheduleQuickRefresh(delayNanoseconds: 80_000_000, preferredSource: payload.source)
        }
    }

    private func handleWorkspaceAppEvent(bundleID: String?, launched: Bool) {
        guard isMonitoring else { return }
        if let bundleID, !Self.trackedBundleIDs.contains(bundleID) {
            return
        }
        if launched {
            refreshInstalledMusicApps()
        } else if let bundleID, Self.scriptableBundleIDs.contains(bundleID) {
            bridge.invalidateCompiledScripts(for: bundleID)
        }
        syncMonitoringWithRunningApps(pollImmediately: true)
    }

    private func runningSupportedBundleIDs() -> Set<String> {
        var matched = Set<String>()
        for app in NSWorkspace.shared.runningApplications {
            if let bundleID = app.bundleIdentifier, Self.trackedBundleIDs.contains(bundleID) {
                matched.insert(bundleID)
            }
        }
        return matched
    }

    private func updateFallbackPlayer(runningIDs: Set<String>) {
        let nextFallback: MediaSource?
        if runningIDs.contains(MediaSource.neteaseMusic.bundleIdentifier) {
            nextFallback = .neteaseMusic
        } else if runningIDs.contains(MediaSource.qqMusic.bundleIdentifier) {
            nextFallback = .qqMusic
        } else {
            nextFallback = nil
        }
        if runningFallbackPlayer != nextFallback {
            runningFallbackPlayer = nextFallback
        }
    }

    private func syncMonitoringWithRunningApps(pollImmediately: Bool) {
        guard isMonitoring else { return }
        // Launch and termination notifications refresh this set. Polling
        // playback position should never enumerate unrelated applications.
        runningPlayers = runningSupportedBundleIDs()
        updateFallbackPlayer(runningIDs: runningPlayers)

        let hasScriptablePlayer = !Self.scriptableBundleIDs.isDisjoint(with: runningPlayers)
        guard hasScriptablePlayer else {
            pollTask?.cancel()
            pollTask = nil
            artworkTask?.cancel()
            artworkTask = nil
            quickRefreshTask?.cancel()
            quickRefreshTask = nil
            clearActiveTrackIfNeeded()
            return
        }

        guard isDisplayActive else {
            pollTask?.cancel()
            pollTask = nil
            quickRefreshTask?.cancel()
            quickRefreshTask = nil
            return
        }

        if pollImmediately {
            pollTask?.cancel()
            pollTask = Task { [weak self] in
                guard let self, self.isMonitoring, self.isDisplayActive else { return }
                await self.pollLiveMediaIfNeeded()
                guard !Task.isCancelled, self.isMonitoring, self.isDisplayActive else { return }
                await self.runSparsePlayingPollLoop()
            }
        } else {
            updatePollTaskForPlaybackState()
        }
    }

    private func updatePollTaskForPlaybackState() {
        let hasScriptablePlayer = !Self.scriptableBundleIDs.isDisjoint(with: runningPlayers)
        // When paused or idle, do NOT poll AppleScript periodically so Music / Spotify can enter macOS App Nap;
        // DistributedNotificationCenter wakes us instantly when playback resumes or changes track.
        guard isMonitoring, isDisplayActive, hasScriptablePlayer, isPlaying else {
            pollTask?.cancel()
            pollTask = nil
            return
        }
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            guard let self else { return }
            await self.runSparsePlayingPollLoop()
        }
    }

    private func runSparsePlayingPollLoop() async {
        while !Task.isCancelled && isMonitoring && isDisplayActive && isPlaying {
            let interval: Duration
            let tolerance: Duration
            if isProgressVisible {
                // Local tick already extrapolates elapsed time; sync every 10s for drift correction.
                interval = .seconds(10)
                tolerance = .seconds(1)
            } else {
                // Collapsed playback shows no progress bar; only verify near track end or every 45s.
                let delta = max(0, Date().timeIntervalSince(lastElapsedSyncDate))
                let remaining = max(0, currentTrack.duration - (backgroundElapsedTime + delta))
                let nextSeconds = min(45.0, max(8.0, remaining + 1.2))
                interval = .seconds(nextSeconds)
                tolerance = .seconds(2)
            }
            try? await Task.sleep(for: interval, tolerance: tolerance)
            guard !Task.isCancelled && isMonitoring && isDisplayActive && isPlaying else { break }
            await pollLiveMediaIfNeeded(preferredSource: hasActiveTrack ? currentTrack.source : nil)
        }
        if !Task.isCancelled {
            pollTask = nil
        }
    }

    private func updatePlaybackTickState() {
        let shouldTick = isMonitoring && isDisplayActive && hasActiveTrack && isPlaying && isProgressVisible
        if shouldTick {
            guard tickTask == nil else { return }
            tickTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(500), tolerance: .milliseconds(50))
                    guard !Task.isCancelled, let self else { break }
                    self.advancePlaybackTick()
                }
            }
        } else {
            tickTask?.cancel()
            tickTask = nil
        }
    }

    private func clearActiveTrackIfNeeded() {
        if isUsingLivePlayer {
            isUsingLivePlayer = false
        }
        if hasActiveTrack {
            hasActiveTrack = false
        }
        if isPlaying {
            isPlaying = false
        }
        if elapsedTime != 0 {
            elapsedTime = 0
        }
        backgroundElapsedTime = 0
        if currentTrack != .empty {
            currentTrack = .empty
        }
        updatePlaybackTickState()
        updatePollTaskForPlaybackState()
    }

    // MARK: - Internal Polling & Artwork Hydration

    private func advancePlaybackTick() {
        guard hasActiveTrack && isPlaying && isProgressVisible else {
            updatePlaybackTickState()
            return
        }
        // Derive progress from the last player sample, even after a delayed wake.
        let delta = max(0, Date().timeIntervalSince(lastElapsedSyncDate))
        let next = min(currentTrack.duration, backgroundElapsedTime + delta)
        if next != elapsedTime {
            elapsedTime = next
        }
    }

    private func pollLiveMediaIfNeeded(preferredSource: MediaSource? = nil) async {
        guard isMonitoring, !Self.scriptableBundleIDs.isDisjoint(with: runningPlayers) else { return }
        let result = await bridge.queryActivePlayer(
            runningBundleIDs: runningPlayers,
            preferredSource: preferredSource
        )
        guard !Task.isCancelled, isMonitoring else { return }
        guard let live = result else {
            clearActiveTrackIfNeeded()
            return
        }

        let trackKey = "\(live.source.rawValue)-\(live.title)-\(live.artist)"
        let hasCachedArt = bridge.hasCachedArtwork(for: trackKey)

        let isNewTrack = currentTrack.id != trackKey
        if !isUsingLivePlayer {
            isUsingLivePlayer = true
        }
        if !hasActiveTrack {
            hasActiveTrack = true
        }
        if isNewTrack || currentTrack.album != live.album || currentTrack.duration != max(1, live.duration)
            || currentTrack.title != live.title || currentTrack.artist != live.artist
            || (!currentTrack.hasArtwork && hasCachedArt) {
            currentTrack = MediaTrack(
                id: trackKey, title: live.title, artist: live.artist, album: live.album,
                duration: live.duration, source: live.source,
                palette: isNewTrack ? ArtworkPalette.procedural(forKey: trackKey) : currentTrack.palette,
                artworkData: nil,
                artworkRevision: hasCachedArt ? max(1, currentTrack.artworkRevision) : 0,
                bpmHint: 108
            )
        }
        if isPlaying != live.isPlaying {
            isPlaying = live.isPlaying
        }

        let clampedElapsed = min(currentTrack.duration, max(0, live.elapsed))
        backgroundElapsedTime = clampedElapsed
        lastElapsedSyncDate = Date()

        if isNewTrack {
            if elapsedTime != clampedElapsed {
                elapsedTime = clampedElapsed
            }
        } else if isProgressVisible {
            let drift = abs(elapsedTime - clampedElapsed)
            if drift >= 0.4 || (!live.isPlaying && drift >= 0.05) {
                elapsedTime = clampedElapsed
            }
        }

        updatePlaybackTickState()
        updatePollTaskForPlaybackState()

        if !hasCachedArt && (isNewTrack || artworkTask == nil) {
            hydrateArtworkIfNeeded(
                trackKey: trackKey,
                source: live.source,
                artworkURLString: live.artworkURLString
            )
        }
    }

    private func hydrateArtworkIfNeeded(trackKey: String, source: MediaSource, artworkURLString: String?) {
        artworkTask?.cancel()
        artworkTask = Task { [weak self] in
            guard let self else { return }
            let cached = await self.bridge.fetchArtworkIfNeeded(
                trackKey: trackKey,
                source: source,
                artworkURLString: artworkURLString
            )
            guard !Task.isCancelled, cached, self.currentTrack.id == trackKey else { return }
            let updated = MediaTrack(
                id: self.currentTrack.id,
                title: self.currentTrack.title,
                artist: self.currentTrack.artist,
                album: self.currentTrack.album,
                duration: self.currentTrack.duration,
                source: self.currentTrack.source,
                palette: self.currentTrack.palette,
                artworkData: nil,
                artworkRevision: self.currentTrack.artworkRevision + 1,
                bpmHint: self.currentTrack.bpmHint
            )
            if self.currentTrack != updated {
                self.currentTrack = updated
            }
        }
    }

    private func scheduleQuickRefresh(
        delayNanoseconds: UInt64 = 350_000_000,
        preferredSource: MediaSource? = nil
    ) {
        guard isMonitoring, isDisplayActive else { return }
        quickRefreshTask?.cancel()
        quickRefreshTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: delayNanoseconds)
            guard !Task.isCancelled, let self, self.isMonitoring, self.isDisplayActive else { return }
            await self.pollLiveMediaIfNeeded(preferredSource: preferredSource)
        }
    }

    private static func formatTime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", mins, secs)
    }
}
