import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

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

// MARK: - Shared File-URL Drop Resolver

enum ShelfDropLoader {
    /// Resolves file URLs from dragged `NSItemProvider`s off the main thread and delivers them on `.main`.
    static func loadFileURLs(
        from providers: [NSItemProvider],
        completion: @escaping @MainActor ([URL]) -> Void
    ) -> Bool {
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !fileProviders.isEmpty else { return false }

        let group = DispatchGroup()
        let lock = NSLock()
        var resolvedURLs: [URL] = []

        for provider in fileProviders {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                var url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else if let directURL = item as? URL {
                    url = directURL
                } else if let nsURL = item as? NSURL {
                    url = nsURL as URL
                } else if let string = item as? String {
                    url = URL(string: string)
                }
                if let validURL = url, validURL.isFileURL {
                    lock.lock()
                    resolvedURLs.append(validURL)
                    lock.unlock()
                }
            }
        }

        group.notify(queue: .main) {
            MainActor.assumeIsolated {
                completion(resolvedURLs)
            }
        }
        return true
    }
}

/// Serializes ImageIO thumbnail & Finder file-icon loading off the main actor.
/// Skipped rows can cancel while waiting here, before opening a file or allocating a decode buffer.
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

    func loadFileIcon(_ url: URL) -> NSImage? {
        guard !Task.isCancelled else { return nil }
        return autoreleasepool {
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            icon.size = NSSize(width: 32, height: 32)
            return icon
        }
    }
}

@MainActor
public final class ShelfStore: ObservableObject {
    private static let persistedPathsKey = "com.auraisland.shelfFilePaths"

    @Published public private(set) var items: [ShelfFileItem] = []

    private let persistToDefaults: Bool
    private let thumbnails = NSCache<NSUUID, NSImage>()
    private let fileIcons = NSCache<NSUUID, NSImage>()
    private var restoreTask: Task<Void, Never>?

    public init(persistToDefaults: Bool = true) {
        thumbnails.countLimit = 24
        thumbnails.totalCostLimit = 512 * 1024
        fileIcons.countLimit = 32
        self.persistToDefaults = persistToDefaults
        if persistToDefaults {
            restorePersistedFilesAsync()
        }
    }

    deinit {
        restoreTask?.cancel()
    }

    public var isEmpty: Bool { items.isEmpty }
    public var count: Int { items.count }

    /// Only visible image rows request thumbnails. Keeps the downsampled
    /// pixels directly without a PNG encode and second decode on the UI thread.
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

    /// Loads Finder file icons off the main actor so scrolling or opening the Shelf tab
    /// never blocks the UI thread on LaunchServices / iCloud Drive disk stat.
    func fileIcon(for item: ShelfFileItem) async -> NSImage? {
        guard !Task.isCancelled else { return nil }
        let key = item.id as NSUUID
        if let cached = fileIcons.object(forKey: key) { return cached }
        guard let icon = await ShelfThumbnailLoader.shared.loadFileIcon(item.url),
              !Task.isCancelled, items.contains(where: { $0.id == item.id }) else { return nil }
        fileIcons.setObject(icon, forKey: key)
        return icon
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
        fileIcons.removeObject(forKey: id as NSUUID)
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
        fileIcons.removeAllObjects()
        savePersistedFiles()
    }

    /// Internal QA snapshot loader (never persisted or exposed to production UI).
    internal func loadSnapshotItems(_ previewItems: [ShelfFileItem]) {
        thumbnails.removeAllObjects()
        fileIcons.removeAllObjects()
        items = previewItems
    }

    // MARK: - Persistence

    private func restorePersistedFilesAsync() {
        guard let savedPaths = UserDefaults.standard.stringArray(forKey: Self.persistedPathsKey),
              !savedPaths.isEmpty
        else {
            return
        }
        restoreTask?.cancel()
        restoreTask = Task { [weak self] in
            let result: ([ShelfFileItem], [String]) = await Task.detached(priority: .utility) {
                var restored: [ShelfFileItem] = []
                var validPaths: [String] = []
                var seen = Set<URL>()
                for path in savedPaths {
                    guard !Task.isCancelled else { break }
                    guard FileManager.default.fileExists(atPath: path) else { continue }
                    let url = URL(fileURLWithPath: path).standardizedFileURL
                    guard seen.insert(url).inserted else { continue }
                    restored.append(ShelfFileItem.from(url: url))
                    validPaths.append(url.path)
                }
                return (restored, validPaths)
            }.value

            guard !Task.isCancelled, let self else { return }
            let (restored, validPaths) = result
            if self.items.isEmpty {
                self.items = restored
            } else if !restored.isEmpty {
                let existing = Set(self.items.map { $0.url.standardizedFileURL })
                let merged = restored.filter { !existing.contains($0.url.standardizedFileURL) }
                if !merged.isEmpty {
                    self.items.append(contentsOf: merged)
                }
            }
            if validPaths.count != savedPaths.count {
                UserDefaults.standard.set(validPaths, forKey: Self.persistedPathsKey)
            }
        }
    }

    private func savePersistedFiles() {
        guard persistToDefaults else { return }
        let paths = items.map { $0.url.standardizedFileURL.path }
        UserDefaults.standard.set(paths, forKey: Self.persistedPathsKey)
    }
}
