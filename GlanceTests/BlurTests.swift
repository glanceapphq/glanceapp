import XCTest
@testable import Glance

/// Blur as an alternative style of the Pixelate tool: preferences, restyling with undo, rendering.
@MainActor
final class BlurTests: XCTestCase {
    private var model: EditorModel!
    private var canvas: CanvasDriver!
    private var store: UserDefaults!

    private func setUpModel() {
        store = makeIsolatedDefaults()
        model = .blank(store: store)
        canvas = CanvasDriver(model: model)
    }

    private func drawArea(from start: CGPoint = CGPoint(x: 100, y: 50), to end: CGPoint = CGPoint(x: 200, y: 150)) {
        model.activeTool = .pixelate
        canvas.drag(from: start, to: end)
    }

    private var styles: [RedactionStyle] {
        model.annotations.compactMap {
            if case .pixelate(let pixelate) = $0 { pixelate.style } else { nil }
        }
    }

    // MARK: Preferences

    func testPixelateIsTheDefault() {
        XCTAssertEqual(EditorPreferences.defaults.redactionStyle, .pixelate)
        setUpModel()
        drawArea()
        XCTAssertEqual(styles, [.pixelate])
    }

    func testStyleIsRemembered() {
        setUpModel()
        model.selectRedactionStyle(.blur)
        XCTAssertEqual(EditorPreferences.load(from: store).redactionStyle, .blur)
        XCTAssertEqual(EditorModel.blank(store: store).redactionStyle, .blur, "the next screenshot starts with Blur")
    }

    func testInvalidStoredStyleFallsBackToPixelate() {
        let store = makeIsolatedDefaults()
        store.set("smudge", forKey: "editor.redactionStyle")
        XCTAssertEqual(EditorPreferences.load(from: store).redactionStyle, .pixelate)
    }

    func testResetRestoresPixelate() {
        setUpModel()
        model.selectRedactionStyle(.blur)
        XCTAssertFalse(model.hasDefaultStyle)
        model.resetStyle()
        XCTAssertEqual(model.redactionStyle, .pixelate)
        XCTAssertTrue(model.hasDefaultStyle)
    }

    // MARK: Editing

    func testNewAreasUseTheChosenStyle() {
        setUpModel()
        model.selectRedactionStyle(.blur)
        drawArea()
        model.selectRedactionStyle(.pixelate)
        XCTAssertEqual(styles, [.blur], "no area was selected, so the drawn one keeps its style")
        drawArea(from: CGPoint(x: 250, y: 50), to: CGPoint(x: 300, y: 100))
        XCTAssertEqual(styles, [.blur, .pixelate])

        // Mixed areas go to their own layers.
        XCTAssertEqual(model.blurredRects, [CGRect(x: 100, y: 50, width: 100, height: 100)])
        XCTAssertEqual(model.pixelatedRects, [CGRect(x: 250, y: 50, width: 50, height: 50)])
    }

    func testRestylingTheSelectedAreaUndoes() {
        setUpModel()
        drawArea()
        model.activeTool = nil
        canvas.click(CGPoint(x: 150, y: 100))
        XCTAssertNotNil(model.selectedAnnotation)
        XCTAssertEqual(model.displayedRedactionStyle, .pixelate)

        model.selectRedactionStyle(.blur)
        XCTAssertEqual(styles, [.blur])
        XCTAssertEqual(model.displayedRedactionStyle, .blur)

        // Choosing the style it already has adds no history.
        model.selectRedactionStyle(.blur)
        model.undo()
        XCTAssertEqual(styles, [.pixelate])
        model.redo()
        XCTAssertEqual(styles, [.blur])
    }

    func testToolbarShowsStyleOnlyForPixelate() {
        setUpModel()
        model.activeTool = .arrow
        XCTAssertFalse(model.showsRedactionStyle)
        model.activeTool = .pixelate
        XCTAssertTrue(model.showsRedactionStyle)

        // A selected arrow shows colours even with the Pixelate tool active.
        model.addAnnotation(.arrow(ArrowAnnotation(start: CGPoint(x: 10, y: 200), end: CGPoint(x: 100, y: 200), color: .red)))
        canvas.click(CGPoint(x: 50, y: 200))
        guard case .arrow = model.selectedAnnotation else { return XCTFail("arrow is selected") }
        XCTAssertFalse(model.showsRedactionStyle)

        // A selected pixelate area shows its style with any tool.
        model.clearSelection()
        model.addAnnotation(.pixelate(PixelateAnnotation(rect: CGRect(x: 100, y: 50, width: 100, height: 100), style: .blur)))
        model.activeTool = nil
        canvas.click(CGPoint(x: 150, y: 100))
        XCTAssertTrue(model.showsRedactionStyle)
        XCTAssertEqual(model.displayedRedactionStyle, .blur)
    }

    func testRecoloringLeavesStyleAlone() {
        setUpModel()
        model.addAnnotation(.pixelate(PixelateAnnotation(rect: CGRect(x: 100, y: 50, width: 100, height: 100), style: .blur)))
        model.activeTool = nil
        canvas.click(CGPoint(x: 150, y: 100))
        model.selectColor(.blue)
        XCTAssertEqual(styles, [.blur])
    }

    // MARK: Rendering

    func testBlurredImageHasTheScreenshotsSize() throws {
        let image = TestImage.make(width: 301, height: 157)
        let blurred = try XCTUnwrap(Blurrer.blur(image, radius: 24))
        XCTAssertEqual(blurred.width, 301)
        XCTAssertEqual(blurred.height, 157)
    }

    func testBlurHasNoDarkOrTransparentEdges() throws {
        // Solid red: clamping to the extent keeps edges exactly red, never mixed with transparent black.
        let image = TestImage.make(width: 200, height: 120) {
            $0.fill(CGRect(x: 0, y: 0, width: 200, height: 120), red: 1, green: 0, blue: 0)
        }
        let blurred = try XCTUnwrap(Blurrer.blur(image, radius: 24))
        for (x, y) in [(0, 0), (199, 0), (0, 119), (199, 119), (100, 0), (0, 60)] {
            let pixel = TestImage.pixel(of: blurred, x: x, y: y)
            XCTAssertEqual(pixel[3], 255, "opaque at (\(x), \(y)): \(pixel)")
            XCTAssertGreaterThanOrEqual(pixel[0], 250, "not darkened at (\(x), \(y)): \(pixel)")
            XCTAssertLessThanOrEqual(pixel[1], 5, "(\(x), \(y)): \(pixel)")
        }
    }

    func testBlurSmearsSharpContent() throws {
        // Black and white stripes 4 px wide merge into one even gray, so text-sized detail is gone.
        // (Core Image blurs in linear light, so half black, half white is about 188 in sRGB, not 128.)
        let image = TestImage.make(width: 200, height: 200) { context in
            context.fill(CGRect(x: 0, y: 0, width: 200, height: 200), red: 1, green: 1, blue: 1)
            for x in stride(from: 0, to: 200, by: 8) {
                context.fill(CGRect(x: x, y: 0, width: 4, height: 200), red: 0, green: 0, blue: 0)
            }
        }
        let blurred = try XCTUnwrap(Blurrer.blur(image, radius: 24))
        // 96 is in a black stripe, 100 in a white one: both end up the same gray.
        let onBlack = TestImage.pixel(of: blurred, x: 96, y: 100)
        let onWhite = TestImage.pixel(of: blurred, x: 100, y: 100)
        XCTAssertEqual(Int(onBlack[0]), Int(onWhite[0]), accuracy: 4, "\(onBlack) vs \(onWhite)")
        XCTAssertEqual(Int(onBlack[0]), 188, accuracy: 20, "\(onBlack)")
    }

    func testExportBlursOnlyInsideBlurAreas() throws {
        // White with black stripes 2 pt apart; one area blurred, one pixelated, the rest untouched.
        let screenshot = Screenshot(
            image: TestImage.make(width: 800, height: 480) { context in
                context.fill(CGRect(x: 0, y: 0, width: 800, height: 480), red: 1, green: 1, blue: 1)
                for x in stride(from: 0, to: 800, by: 8) {
                    context.fill(CGRect(x: x, y: 0, width: 4, height: 480), red: 0, green: 0, blue: 0)
                }
            },
            scale: 2
        )
        let model = EditorModel(screenshot: screenshot, preferencesStore: makeIsolatedDefaults())
        model.addAnnotation(.pixelate(PixelateAnnotation(rect: CGRect(x: 20, y: 20, width: 100, height: 100), style: .blur)))
        model.addAnnotation(.pixelate(PixelateAnnotation(rect: CGRect(x: 200, y: 20, width: 100, height: 100))))
        let image = try XCTUnwrap(TestImage.decodePNG(try RenderService().render(model).pngData))

        let origin = model.screenshotOrigin
        func pixel(_ x: CGFloat, _ y: CGFloat) -> [UInt8] {
            TestImage.pixel(of: image, x: Int((origin.x + x) * 2), y: Int((origin.y + y) * 2))
        }
        // 68 pt is 136 px (black stripe), 70 pt is 140 px (white stripe): blurred to the same gray.
        let blurredBlack = pixel(68, 70)
        let blurredWhite = pixel(70, 70)
        XCTAssertEqual(Int(blurredBlack[0]), Int(blurredWhite[0]), accuracy: 4, "blurred evenly: \(blurredBlack) vs \(blurredWhite)")
        XCTAssertEqual(Int(blurredWhite[0]), 188, accuracy: 20, "blurred to gray: \(blurredWhite)")
        XCTAssertEqual(blurredWhite[3], 255)
        let pixelated = pixel(250, 70)
        XCTAssertEqual(Int(pixelated[0]), 128, accuracy: 30, "pixelated to gray: \(pixelated)")
        // Outside both areas the stripes stay crisp: 148 pt is 296 px (black), 150 pt is 300 px (white).
        XCTAssertEqual(pixel(148, 70), [0, 0, 0, 255])
        XCTAssertEqual(pixel(150, 70), [255, 255, 255, 255])
    }
}
