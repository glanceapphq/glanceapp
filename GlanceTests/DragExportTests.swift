import AppKit
import XCTest
@testable import Glance

@MainActor
final class DragExportTests: XCTestCase {
    private func makeImage() throws -> RenderedImage {
        let model = EditorModel.blank(store: makeIsolatedDefaults())
        model.addAnnotation(.arrow(ArrowAnnotation(start: CGPoint(x: 20, y: 20), end: CGPoint(x: 120, y: 80), color: .red)))
        return try RenderService().render(model)
    }

    private func makeTemporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "GlanceTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return folder
    }

    func testDragItemCarriesTheSameDataAsCopy() throws {
        let image = try makeImage()
        let item = ExportService().dragItem(for: image)

        let types = item.writableTypes(for: NSPasteboard(name: .drag))
        XCTAssertTrue(types.contains(.png))
        XCTAssertTrue(types.contains(.tiff))
        XCTAssertEqual(item.pasteboardPropertyList(forType: .png) as? Data, image.pngData)
        XCTAssertEqual(item.pasteboardPropertyList(forType: .tiff) as? Data, image.tiffData)
    }

    func testPromisedFileIsNamedLikeASavedScreenshot() throws {
        var components = DateComponents()
        (components.year, components.month, components.day) = (2026, 11, 21)
        (components.hour, components.minute, components.second) = (15, 4, 32)
        let date = try XCTUnwrap(Calendar.current.date(from: components))

        let item = ExportService().dragItem(for: try makeImage(), date: date)
        XCTAssertEqual(item.filePromiseProvider(item, fileNameForType: item.fileType), "Screenshot 2026-11-21 at 15.04.32.png")
    }

    func testPromisedFileIsTheFullResolutionPNG() throws {
        let model = EditorModel.blank(store: makeIsolatedDefaults())
        let image = try RenderService().render(model)
        let item = ExportService().dragItem(for: image)
        let url = try makeTemporaryFolder().appending(path: item.fileName)

        let written = expectation(description: "promise fulfilled")
        item.filePromiseProvider(item, writePromiseTo: url) { error in
            XCTAssertNil(error)
            written.fulfill()
        }
        wait(for: [written], timeout: 5)

        let data = try Data(contentsOf: url)
        XCTAssertEqual(data, image.pngData)
        let decoded = try XCTUnwrap(TestImage.decodePNG(data))
        XCTAssertEqual(decoded.width, Int(model.canvasSize.width * 2), "Retina: 2 pixels per point")
        XCTAssertEqual(decoded.height, Int(model.canvasSize.height * 2))
    }

    func testPromiseNeverOverwritesAnExistingFile() throws {
        let item = ExportService().dragItem(for: try makeImage())
        let url = try makeTemporaryFolder().appending(path: item.fileName)
        try Data("keep".utf8).write(to: url)

        let failed = expectation(description: "promise failed")
        item.filePromiseProvider(item, writePromiseTo: url) { error in
            XCTAssertNotNil(error)
            failed.fulfill()
        }
        wait(for: [failed], timeout: 5)
        XCTAssertEqual(try Data(contentsOf: url), Data("keep".utf8))
    }

    func testDroppingClearsTheUnsavedChangesWarning() {
        let model = EditorModel.blank(store: makeIsolatedDefaults())
        model.addAnnotation(.arrow(ArrowAnnotation(start: .zero, end: CGPoint(x: 50, y: 50), color: .red)))
        XCTAssertTrue(model.hasAnnotationChanges)

        model.markAnnotationsExported()
        XCTAssertFalse(model.hasAnnotationChanges)

        model.addAnnotation(.arrow(ArrowAnnotation(start: .zero, end: CGPoint(x: 80, y: 20), color: .red)))
        XCTAssertTrue(model.hasAnnotationChanges, "later edits warn again")
    }
}
