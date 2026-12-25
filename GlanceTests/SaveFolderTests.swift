import XCTest
@testable import Glance

@MainActor
final class SaveFolderTests: XCTestCase {
    private func makeTemporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "GlanceTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return folder
    }

    private func makeImage() throws -> RenderedImage {
        try RenderService().render(.blank(store: makeIsolatedDefaults()))
    }

    /// App Review rejects pre-set save locations: until the user picks a folder there is none.
    func testHasNoFolderUntilOneIsChosen() {
        let folder = SaveFolder(store: makeIsolatedDefaults())
        XCTAssertNil(folder.folder)
        XCTAssertNil(folder.title)
    }

    func testSavingWithoutAFolderReportsAnError() throws {
        let folder = SaveFolder(store: makeIsolatedDefaults())
        XCTAssertThrowsError(try ExportService().save(try makeImage(), to: folder)) { error in
            guard case ExportError.noSaveFolder = error else { return XCTFail("unexpected error: \(error)") }
        }
    }

    func testOpenPanelStartsAtChosenFolder() throws {
        let directory = try makeTemporaryFolder()
        let folder = SaveFolder(store: makeIsolatedDefaults())
        try folder.choose(directory)
        let panel = folder.makeOpenPanel()
        XCTAssertTrue(panel.canChooseDirectories)
        XCTAssertFalse(panel.canChooseFiles)
        XCTAssertEqual(panel.directoryURL?.resolvingSymlinksInPath().standardizedFileURL,
                       directory.resolvingSymlinksInPath().standardizedFileURL)
    }

    func testSavesIntoChosenFolderWithoutOverwriting() throws {
        let directory = try makeTemporaryFolder()
        let folder = SaveFolder(store: makeIsolatedDefaults())
        try folder.choose(directory)
        XCTAssertEqual(folder.title, directory.lastPathComponent)

        let image = try makeImage()
        let first = try ExportService().save(image, to: folder)
        let second = try ExportService().save(image, to: folder)

        XCTAssertEqual(first.deletingLastPathComponent().resolvingSymlinksInPath(), directory.resolvingSymlinksInPath())
        XCTAssertNotEqual(first, second)
        XCTAssertTrue(first.lastPathComponent.hasPrefix("Screenshot "))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false)).count, 2)
        XCTAssertNotNil(TestImage.decodePNG(try Data(contentsOf: second)))
    }

    func testDeletedFolderReportsAnError() throws {
        let directory = try makeTemporaryFolder()
        let folder = SaveFolder(store: makeIsolatedDefaults())
        try folder.choose(directory)
        try FileManager.default.removeItem(at: directory)

        XCTAssertThrowsError(try ExportService().save(try makeImage(), to: folder)) { error in
            guard case ExportError.saveFolderUnavailable = error else { return XCTFail("unexpected error: \(error)") }
        }
    }

    func testSaveTooltipNamesTheFolderOnlyWhenChosen() {
        XCTAssertEqual(EditorToolbar.saveHelp(folderTitle: "Desktop"), "Save as PNG to Desktop (⌘S)")
        XCTAssertEqual(EditorToolbar.saveHelp(folderTitle: nil), "Save as PNG (⌘S)")
    }
}
