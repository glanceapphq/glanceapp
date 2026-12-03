import AppKit
import ImageIO
import Observation
import UniformTypeIdentifiers

/// Placing a background image like CSS `object-fit: cover`.
nonisolated enum CoverFill {
    /// Where to draw an image of `imageSize` so it covers `canvasSize`: scaled uniformly
    /// (never stretched) to the smallest size that covers it, and centred. Whatever sticks out
    /// is cropped by the caller.
    static func rect(imageSize: CGSize, canvasSize: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return CGRect(origin: .zero, size: canvasSize) }
        let scale = max(canvasSize.width / imageSize.width, canvasSize.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: (canvasSize.width - size.width) / 2,
            y: (canvasSize.height - size.height) / 2,
            width: size.width,
            height: size.height
        )
    }
}

/// The user's background images: up to `limit` recent ones, newest first.
///
/// The sandbox lets the app read a file picked in the open panel only until it quits, so
/// rather than keeping security-scoped bookmarks, a chosen image is *copied* into the app's
/// container (`Application Support/Backgrounds/`), downscaled and re-encoded as JPEG.
/// That survives restarts, keeps working if the original is moved or deleted, and keeps
/// exports fast. Removing an image from the list deletes its copy.
///
/// The folder is the source of truth: the list is its JPEG files, ordered by modification date.
@Observable
final class BackgroundImageLibrary {
    static let limit = 6
    /// Longest side of a stored image, in pixels: enough for a 4K canvas.
    nonisolated static let maxPixelSize = 3840
    /// Types the open panel offers.
    static let supportedTypes: [UTType] = [.png, .jpeg, .heic, .heif]

    static let shared = BackgroundImageLibrary(directory: defaultDirectory)

    static var defaultDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "Backgrounds", directoryHint: .isDirectory)
    }

    let directory: URL
    /// File names of the stored images, newest first.
    private(set) var fileNames: [String] = []
    /// Small previews for the inspector swatches, filled in as they're decoded.
    private(set) var thumbnails: [String: NSImage] = [:]

    /// Decoded full-size images. Kept small: an editor holds on to the image it shows itself.
    @ObservationIgnored private var cache: [(name: String, image: CGImage)] = []
    private static let cacheLimit = 2
    private nonisolated static let thumbnailPixelSize = 96

    init(directory: URL) {
        self.directory = directory
        fileNames = Self.storedFileNames(in: directory)
        for name in fileNames { loadThumbnail(for: name) }
    }

    func contains(_ name: String) -> Bool {
        fileNames.contains(name)
    }

    func url(for name: String) -> URL {
        directory.appending(path: name, directoryHint: .notDirectory)
    }

    /// Whether `name` could be one of our files, so a stored preference can't point elsewhere.
    nonisolated static func isValidFileName(_ name: String) -> Bool {
        !name.isEmpty && !name.contains("/") && !name.hasPrefix(".") && name.hasSuffix(".jpg")
    }

    // MARK: - Adding and removing

    /// Copies the image at `url` into the library and returns its file name.
    ///
    /// Choosing the same image again reuses (and moves to the front) the stored copy.
    /// Beyond `limit`, the oldest images are deleted.
    func add(contentsOf url: URL) async throws -> String {
        let existing = fileNames.map { self.url(for: $0) }
        let imported = try await Self.importImage(from: url, into: directory, existing: existing)
        let name = imported.url.lastPathComponent

        fileNames.removeAll { $0 == name }
        fileNames.insert(name, at: 0)
        remember(imported.image, for: name)
        if thumbnails[name] == nil { loadThumbnail(for: name) }

        while fileNames.count > Self.limit, let oldest = fileNames.last {
            remove(oldest)
        }
        return name
    }

    /// Removes an image from the list and deletes its file.
    func remove(_ name: String) {
        guard Self.isValidFileName(name) else { return }
        fileNames.removeAll { $0 == name }
        thumbnails[name] = nil
        cache.removeAll { $0.name == name }
        try? FileManager.default.removeItem(at: url(for: name))
    }

    // MARK: - Loading

    /// The decoded image if it's in memory already; never touches the disk.
    func cachedImage(named name: String) -> CGImage? {
        cache.first { $0.name == name }?.image
    }

    /// Decodes the image off the main actor, or returns it from the cache.
    /// `nil` if the file is missing or unreadable.
    func loadImage(named name: String) async -> CGImage? {
        if let cached = cachedImage(named: name) { return cached }
        guard contains(name) else { return nil }
        let image = await Self.decode(url(for: name))
        if let image { remember(image, for: name) }
        return image
    }

    /// Decodes the image right away, for exporting when it hasn't been loaded yet.
    func loadImageNow(named name: String) -> CGImage? {
        if let cached = cachedImage(named: name) { return cached }
        guard contains(name), let image = Self.decodeSync(url(for: name)) else { return nil }
        remember(image, for: name)
        return image
    }

    // MARK: - Private

    private func remember(_ image: CGImage, for name: String) {
        cache.removeAll { $0.name == name }
        cache.insert((name, image), at: 0)
        if cache.count > Self.cacheLimit { cache.removeLast(cache.count - Self.cacheLimit) }
    }

    private func loadThumbnail(for name: String) {
        let url = url(for: name)
        Task { [weak self] in
            guard let image = await Self.thumbnail(of: url), let self, self.contains(name) else { return }
            self.thumbnails[name] = NSImage(cgImage: image, size: CGSize(width: image.width / 2, height: image.height / 2))
        }
    }

    private static func storedFileNames(in directory: URL) -> [String] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: .skipsHiddenFiles
        )) ?? []
        func date(_ url: URL) -> Date {
            (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        }
        return urls
            .filter { isValidFileName($0.lastPathComponent) }
            .sorted { date($0) > date($1) }
            .map(\.lastPathComponent)
    }

    private struct Imported: Sendable {
        let url: URL
        let image: CGImage
    }

    /// Downscales, flattens and encodes the image, then writes it to `directory`,
    /// or touches an identical stored copy instead.
    @concurrent
    private nonisolated static func importImage(from source: URL, into directory: URL, existing: [URL]) async throws -> Imported {
        let isAccessing = source.startAccessingSecurityScopedResource()
        defer { if isAccessing { source.stopAccessingSecurityScopedResource() } }

        guard let image = downscaledOpaqueImage(at: source), let data = jpegData(for: image) else {
            throw ImageImportError.unreadable(fileName: source.lastPathComponent)
        }

        let fileManager = FileManager.default
        // Encoding is deterministic, so the same picture chosen twice gives the same bytes.
        if let duplicate = existing.first(where: { (try? Data(contentsOf: $0)) == data }) {
            try? fileManager.setAttributes([.modificationDate: Date()], ofItemAtPath: duplicate.path)
            return Imported(url: duplicate, image: image)
        }

        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: "\(UUID().uuidString).jpg", directoryHint: .notDirectory)
        try data.write(to: url, options: .atomic)
        return Imported(url: url, image: image)
    }

    /// The image at most `maxPixelSize` on its long side, upright (EXIF orientation applied)
    /// and drawn over white: backgrounds are opaque, and JPEG has no alpha.
    private nonisolated static func downscaledOpaqueImage(at url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 0 else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let context = CGContext(
                  data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              )
        else { return nil }
        let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(rect)
        context.draw(image, in: rect)
        return context.makeImage()
    }

    private nonisolated static func jpegData(for image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    @concurrent
    private nonisolated static func decode(_ url: URL) async -> CGImage? {
        decodeSync(url)
    }

    private nonisolated static func decodeSync(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }

    @concurrent
    private nonisolated static func thumbnail(of url: URL) async -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: thumbnailPixelSize,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
