import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import Glance

@MainActor
final class BackgroundImageTests: XCTestCase {
    // MARK: - Helpers

    /// An empty folder, deleted when the test ends.
    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "GlanceTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    private func makeLibrary() throws -> BackgroundImageLibrary {
        BackgroundImageLibrary(directory: try makeTemporaryDirectory().appending(path: "Backgrounds", directoryHint: .isDirectory))
    }

    /// Writes `image` as a PNG to a fresh temporary file, standing in for a file the user picks.
    private func writePNG(_ image: CGImage) throws -> URL {
        let url = try makeTemporaryDirectory().appending(path: "picked.png", directoryHint: .notDirectory)
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return url
    }

    /// A solid-colour image file.
    private func writeSolidPNG(width: Int = 64, height: Int = 64, red: CGFloat, green: CGFloat, blue: CGFloat) throws -> URL {
        try writePNG(TestImage.make(width: width, height: height) { context in
            context.fill(CGRect(x: 0, y: 0, width: width, height: height), red: red, green: green, blue: blue)
        })
    }

    private func makeModel(store: UserDefaults, library: BackgroundImageLibrary, document: EditorDocument? = nil) -> EditorModel {
        EditorModel(
            screenshot: Screenshot(image: TestImage.make(width: 800, height: 480), scale: 2),
            document: document,
            preferencesStore: store,
            backgroundLibrary: library
        )
    }

    private func render(_ model: EditorModel) throws -> CGImage {
        try XCTUnwrap(TestImage.decodePNG(try RenderService().render(model).pngData))
    }

    private func assertColour(_ pixel: [UInt8], _ expected: [Int], accuracy: Int = 24, _ message: String, line: UInt = #line) {
        XCTAssertEqual(pixel[3], 255, "\(message): opaque \(pixel)", line: line)
        for channel in 0..<3 {
            XCTAssertEqual(Int(pixel[channel]), expected[channel], accuracy: accuracy, "\(message): \(pixel)", line: line)
        }
    }

    // MARK: - Cover fill

    func testCoverFillCoversCentresAndNeverStretches() {
        let cases: [(image: CGSize, canvas: CGSize)] = [
            (CGSize(width: 1600, height: 900), CGSize(width: 400, height: 400)),   // wide image, square canvas
            (CGSize(width: 900, height: 1600), CGSize(width: 800, height: 450)),   // tall image, wide canvas
            (CGSize(width: 200, height: 100), CGSize(width: 1000, height: 500)),   // same ratio, upscaled
            (CGSize(width: 3000, height: 2000), CGSize(width: 1080, height: 1920)), // story
        ]
        for (image, canvas) in cases {
            let rect = CoverFill.rect(imageSize: image, canvasSize: canvas)
            let message = "\(image) in \(canvas)"

            // Covers the whole canvas, and fits it exactly along one axis.
            XCTAssertLessThanOrEqual(rect.minX, 0.001, message)
            XCTAssertLessThanOrEqual(rect.minY, 0.001, message)
            XCTAssertGreaterThanOrEqual(rect.maxX, canvas.width - 0.001, message)
            XCTAssertGreaterThanOrEqual(rect.maxY, canvas.height - 0.001, message)
            XCTAssertTrue(abs(rect.width - canvas.width) < 0.001 || abs(rect.height - canvas.height) < 0.001, message)
            // Centred.
            XCTAssertEqual(rect.midX, canvas.width / 2, accuracy: 0.001, message)
            XCTAssertEqual(rect.midY, canvas.height / 2, accuracy: 0.001, message)
            // Same aspect ratio as the image.
            XCTAssertEqual(rect.width / rect.height, image.width / image.height, accuracy: 0.0001, message)
        }

        // 2:1 image on a 300×300 canvas: 600×300, 150 cut off each side.
        XCTAssertEqual(
            CoverFill.rect(imageSize: CGSize(width: 1000, height: 500), canvasSize: CGSize(width: 300, height: 300)),
            CGRect(x: -150, y: 0, width: 600, height: 300)
        )
    }

    // MARK: - Library

    func testChosenImageIsCopiedDownscaledAndSurvivesRestart() async throws {
        let library = try makeLibrary()
        let original = try writeSolidPNG(width: 5000, height: 1000, red: 0, green: 0, blue: 1)

        let name = try await library.add(contentsOf: original)
        XCTAssertEqual(library.fileNames, [name])
        XCTAssertTrue(FileManager.default.fileExists(atPath: library.url(for: name).path))

        // Stored at most 3840 px on the long side, keeping the aspect ratio.
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(library.url(for: name) as CFURL, nil))
        let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        XCTAssertEqual(properties[kCGImagePropertyPixelWidth] as? Int, 3840)
        XCTAssertEqual(properties[kCGImagePropertyPixelHeight] as? Int, 768)

        // The original can go; a new library (the next launch) still finds and loads the copy.
        try FileManager.default.removeItem(at: original)
        let relaunched = BackgroundImageLibrary(directory: library.directory)
        XCTAssertEqual(relaunched.fileNames, [name])
        let image = try XCTUnwrap(relaunched.loadImageNow(named: name))
        assertColour(TestImage.pixel(of: image, x: 10, y: 10), [0, 0, 255], "copy is the picked image")
    }

    func testTransparentImagesAreFlattenedOntoWhite() async throws {
        let library = try makeLibrary()
        let name = try await library.add(contentsOf: try writePNG(TestImage.make(width: 32, height: 32)))
        let image = try XCTUnwrap(library.loadImageNow(named: name))
        assertColour(TestImage.pixel(of: image, x: 5, y: 5), [255, 255, 255], "transparent becomes white")
    }

    func testUnreadableFileThrows() async throws {
        let library = try makeLibrary()
        let url = try makeTemporaryDirectory().appending(path: "notes.png", directoryHint: .notDirectory)
        try Data("not an image".utf8).write(to: url)

        do {
            _ = try await library.add(contentsOf: url)
            XCTFail("expected an error")
        } catch ImageImportError.unreadable(let fileName) {
            XCTAssertEqual(fileName, "notes.png")
        }
        XCTAssertTrue(library.fileNames.isEmpty)
    }

    func testSameImageTwiceIsStoredOnce() async throws {
        let library = try makeLibrary()
        let red = try writeSolidPNG(red: 1, green: 0, blue: 0)
        let first = try await library.add(contentsOf: red)
        _ = try await library.add(contentsOf: try writeSolidPNG(red: 0, green: 1, blue: 0))

        let again = try await library.add(contentsOf: red)
        XCTAssertEqual(again, first)
        XCTAssertEqual(library.fileNames.count, 2)
        XCTAssertEqual(library.fileNames.first, first, "chosen again, so it's the newest")
    }

    func testRecentImagesAreCappedAndRemovedFilesDeleted() async throws {
        let library = try makeLibrary()
        var names: [String] = []
        for index in 0...BackgroundImageLibrary.limit {
            let shade = CGFloat(index) / CGFloat(BackgroundImageLibrary.limit)
            names.append(try await library.add(contentsOf: try writeSolidPNG(red: shade, green: 0.5, blue: 1 - shade)))
        }

        // The oldest is dropped, and so is its file.
        XCTAssertEqual(library.fileNames, Array(names.dropFirst().reversed()))
        XCTAssertFalse(FileManager.default.fileExists(atPath: library.url(for: names[0]).path))

        let removed = names[3]
        library.remove(removed)
        XCTAssertFalse(library.contains(removed))
        XCTAssertFalse(FileManager.default.fileExists(atPath: library.url(for: removed).path))
        XCTAssertNil(library.loadImageNow(named: removed))
        XCTAssertEqual(BackgroundImageLibrary(directory: library.directory).fileNames, library.fileNames)
    }

    func testFileNameValidation() {
        XCTAssertTrue(BackgroundImageLibrary.isValidFileName("\(UUID().uuidString).jpg"))
        for name in ["", "../secret.jpg", "a/b.jpg", ".hidden.jpg", "photo.png"] {
            XCTAssertFalse(BackgroundImageLibrary.isValidFileName(name), name)
        }
    }

    // MARK: - Preferences

    func testImagePreferencesRoundTrip() {
        let store = makeIsolatedDefaults()
        var preferences = EditorPreferences.defaults
        preferences.background = .image
        preferences.backgroundImage = "\(UUID().uuidString).jpg"
        preferences.backgroundBlur = 12
        preferences.save(to: store)
        XCTAssertEqual(EditorPreferences.load(from: store), preferences)

        preferences.backgroundImage = nil
        preferences.save(to: store)
        XCTAssertNil(store.object(forKey: "editor.backgroundImage"))
    }

    func testInvalidImagePreferences() {
        let store = makeIsolatedDefaults()
        store.set("image", forKey: "editor.background")
        store.set("../../Library/Preferences/x.jpg", forKey: "editor.backgroundImage")
        store.set(500.0, forKey: "editor.backgroundBlur")

        let loaded = EditorPreferences.load(from: store)
        XCTAssertNil(loaded.backgroundImage)
        XCTAssertEqual(loaded.backgroundBlur, EditorModel.blurRange.upperBound)
        // Image with no image: Violet.
        XCTAssertEqual(loaded.resolvingMissingImage { _ in true }.background, .violet)
    }

    func testMissingFileFallsBackToViolet() throws {
        var preferences = EditorPreferences.defaults
        preferences.background = .image
        preferences.backgroundImage = "gone.jpg"
        preferences.backgroundBlur = 8

        let resolved = preferences.resolvingMissingImage { _ in false }
        XCTAssertEqual(resolved.background, .violet)
        XCTAssertNil(resolved.backgroundImage)
        XCTAssertEqual(resolved.backgroundBlur, 8)
        XCTAssertEqual(preferences.resolvingMissingImage { _ in true }, preferences, "existing file is kept")

        // A missing image that isn't selected is just forgotten.
        preferences.background = .mint
        XCTAssertEqual(preferences.resolvingMissingImage { _ in false }.background, .mint)

        // The editor applies it when opening.
        let store = makeIsolatedDefaults()
        preferences.background = .image
        preferences.save(to: store)
        let model = makeModel(store: store, library: try makeLibrary())
        XCTAssertEqual(model.background, .violet)
        XCTAssertNil(model.backgroundImage)
    }

    func testEditorRemembersRestoresAndResetsImage() async throws {
        let store = makeIsolatedDefaults()
        let library = try makeLibrary()
        let model = makeModel(store: store, library: library)
        try await model.chooseBackgroundImage(contentsOf: try writeSolidPNG(red: 1, green: 0, blue: 0))
        model.backgroundBlur = 20
        let name = try XCTUnwrap(model.backgroundImage)
        XCTAssertEqual(model.background, .image)
        XCTAssertNotNil(model.backgroundCGImage)

        // The next screenshot uses it too.
        let next = makeModel(store: store, library: library)
        XCTAssertEqual(next.background, .image)
        XCTAssertEqual(next.backgroundImage, name)
        XCTAssertEqual(next.backgroundBlur, 20)

        // Reopening from Recent Captures restores it after the style changed.
        next.background = .sky
        next.backgroundBlur = 0
        let reopened = makeModel(store: store, library: library, document: model.document)
        XCTAssertEqual(reopened.background, .image)
        XCTAssertEqual(reopened.backgroundImage, name)
        XCTAssertEqual(reopened.backgroundBlur, 20)

        // Reset forgets the selection and blur, but keeps the image in the recent list.
        reopened.resetStyle()
        XCTAssertEqual(reopened.background, .violet)
        XCTAssertNil(reopened.backgroundImage)
        XCTAssertEqual(reopened.backgroundBlur, 0)
        XCTAssertNil(reopened.backgroundCGImage)
        XCTAssertTrue(reopened.hasDefaultStyle)
        XCTAssertEqual(EditorPreferences.load(from: store), .defaults)
        XCTAssertTrue(library.contains(name))
    }

    func testRemovingTheSelectedImageFallsBackToViolet() async throws {
        let store = makeIsolatedDefaults()
        let library = try makeLibrary()
        let model = makeModel(store: store, library: library)
        try await model.chooseBackgroundImage(contentsOf: try writeSolidPNG(red: 1, green: 0, blue: 0))
        let name = try XCTUnwrap(model.backgroundImage)

        model.removeBackgroundImage(name)
        XCTAssertEqual(model.background, .violet)
        XCTAssertNil(model.backgroundImage)
        XCTAssertNil(model.backgroundCGImage)
        XCTAssertTrue(library.fileNames.isEmpty)

        // A reopened capture that used it falls back too.
        var document = model.document
        document.preferences.background = .image
        document.preferences.backgroundImage = name
        XCTAssertEqual(makeModel(store: store, library: library, document: document).background, .violet)
    }

    // MARK: - Rendering

    func testImageIsExportedCoverFilledAtEveryAspectRatio() async throws {
        // Left half red, right half blue: whatever the crop, the left edge is red and the right edge blue.
        let width = 1200, height = 800
        let picked = try writePNG(TestImage.make(width: width, height: height) { context in
            context.fill(CGRect(x: 0, y: 0, width: width, height: height), red: 0, green: 0, blue: 1)
            context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height), red: 1, green: 0, blue: 0)
        })
        let model = makeModel(store: makeIsolatedDefaults(), library: try makeLibrary())
        try await model.chooseBackgroundImage(contentsOf: picked)

        for aspectRatio in CanvasAspectRatio.allCases {
            model.aspectRatio = aspectRatio
            let image = try render(model)
            for y in [1, image.height / 2, image.height - 2] {
                assertColour(TestImage.pixel(of: image, x: 1, y: y), [255, 0, 0], "\(aspectRatio) left at \(y)")
                assertColour(TestImage.pixel(of: image, x: image.width - 2, y: y), [0, 0, 255], "\(aspectRatio) right at \(y)")
            }
        }
    }

    func testBlurLeavesNoTransparentOrDarkEdges() async throws {
        let model = makeModel(store: makeIsolatedDefaults(), library: try makeLibrary())
        try await model.chooseBackgroundImage(contentsOf: try writeSolidPNG(red: 0, green: 0.8, blue: 0.4))
        model.backgroundBlur = EditorModel.blurRange.upperBound

        for aspectRatio in [CanvasAspectRatio.auto, .story] {
            model.aspectRatio = aspectRatio
            let image = try render(model)
            let edges = [
                (0, 0), (image.width - 1, 0), (0, image.height - 1), (image.width - 1, image.height - 1),
                (image.width / 2, 0), (0, image.height / 2),
            ]
            for (x, y) in edges {
                assertColour(TestImage.pixel(of: image, x: x, y: y), [0, 204, 102], accuracy: 12, "\(aspectRatio) at (\(x), \(y))")
            }
        }
    }

    func testExportWaitsForAnImageStillLoading() async throws {
        let store = makeIsolatedDefaults()
        let library = try makeLibrary()
        let first = makeModel(store: store, library: library)
        try await first.chooseBackgroundImage(contentsOf: try writeSolidPNG(red: 1, green: 0, blue: 0))

        // A fresh library (as after a relaunch) has nothing cached, so the editor starts loading in the background.
        let model = makeModel(store: store, library: BackgroundImageLibrary(directory: library.directory))
        XCTAssertNil(model.backgroundCGImage)
        assertColour(TestImage.pixel(of: try render(model), x: 1, y: 1), [255, 0, 0], "exported with the image")
    }
}
