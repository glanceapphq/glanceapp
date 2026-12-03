import AppKit
import UniformTypeIdentifiers

/// Pasteboard item for dragging a rendered image out of the editor.
///
/// Apps that accept images read the PNG or TIFF data (the same representations Copy
/// puts on the clipboard). Finder and the Desktop take the file promise instead and get
/// a PNG named like a saved screenshot. One item carries both, so each app picks what it
/// understands.
///
/// Nonisolated: AppKit asks for the data and fulfils the promise off the main thread.
/// It only holds immutable data, so that's safe.
nonisolated final class ImageDragItem: NSFilePromiseProvider, NSFilePromiseProviderDelegate, @unchecked Sendable {
    let pngData: Data
    let tiffData: Data?
    /// File name for the promised file, e.g. "Screenshot 2026-11-21 at 15.04.32.png".
    let fileName: String

    private let writeQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.qualityOfService = .userInitiated
        return queue
    }()

    init(pngData: Data, tiffData: Data?, fileName: String) {
        self.pngData = pngData
        self.tiffData = tiffData
        self.fileName = fileName
        super.init()
        fileType = UTType.png.identifier
        // `delegate` is weak; the item delegating to itself keeps no retain cycle.
        delegate = self
    }

    // MARK: - NSPasteboardWriting

    override func writableTypes(for pasteboard: NSPasteboard) -> [NSPasteboard.PasteboardType] {
        var types = super.writableTypes(for: pasteboard) + [.png]
        if tiffData != nil {
            // Some apps only read TIFF.
            types.append(.tiff)
        }
        return types
    }

    override func pasteboardPropertyList(forType type: NSPasteboard.PasteboardType) -> Any? {
        switch type {
        case .png: pngData
        case .tiff: tiffData
        default: super.pasteboardPropertyList(forType: type)
        }
    }

    // MARK: - NSFilePromiseProviderDelegate

    func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, fileNameForType fileType: String) -> String {
        fileName
    }

    func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, writePromiseTo url: URL, completionHandler: @escaping (Error?) -> Void) {
        do {
            // The receiver picks the URL; never replace a file that's already there.
            try pngData.write(to: url, options: .withoutOverwriting)
            completionHandler(nil)
        } catch {
            completionHandler(error)
        }
    }

    func operationQueue(for filePromiseProvider: NSFilePromiseProvider) -> OperationQueue {
        writeQueue
    }
}
