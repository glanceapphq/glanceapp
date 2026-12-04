import XCTest
@testable import Glance

/// The spotlight tool: drawing, editing and dimming in the export.
@MainActor
final class SpotlightTests: XCTestCase {
    private var model: EditorModel!
    private var canvas: CanvasDriver!

    private func setUpModel() {
        model = .blank(store: makeIsolatedDefaults())
        canvas = CanvasDriver(model: model)
    }

    private func addSpotlight(from start: CGPoint = CGPoint(x: 100, y: 50), to end: CGPoint = CGPoint(x: 200, y: 150)) {
        model.activeTool = .spotlight
        canvas.drag(from: start, to: end)
    }

    private var spotlightRects: [CGRect] { model.spotlights.map(\.rect) }

    // MARK: Editing

    func testDrawingAddsSpotlights() {
        setUpModel()
        addSpotlight()
        addSpotlight(from: CGPoint(x: 250, y: 50), to: CGPoint(x: 300, y: 100))
        XCTAssertEqual(spotlightRects, [CGRect(x: 100, y: 50, width: 100, height: 100), CGRect(x: 250, y: 50, width: 50, height: 50)])

        // A click is not a spotlight.
        canvas.click(CGPoint(x: 20, y: 200))
        XCTAssertEqual(model.spotlights.count, 2)
    }

    func testShiftDrawsSquare() {
        setUpModel()
        model.activeTool = .spotlight
        canvas.drag(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 110, y: 40), shift: true)
        XCTAssertEqual(spotlightRects, [CGRect(x: 10, y: 10, width: 100, height: 100)])
    }

    func testHitTestingLikeRectangle() {
        let spotlight = Annotation.spotlight(SpotlightAnnotation(rect: CGRect(x: 100, y: 50, width: 100, height: 100)))
        let inside = CGPoint(x: 150, y: 100)
        let edge = CGPoint(x: 102, y: 100)

        XCTAssertTrue(spotlight.contains(edge, tolerance: 6, includeInterior: false))
        XCTAssertFalse(spotlight.contains(inside, tolerance: 6, includeInterior: false), "tools can draw inside a spotlight")
        XCTAssertTrue(spotlight.contains(inside, tolerance: 6, includeInterior: true))
        XCTAssertFalse(spotlight.contains(CGPoint(x: 20, y: 20), tolerance: 6, includeInterior: true))
    }

    func testArrowInsideSpotlightIsDrawnNotGrabbed() {
        setUpModel()
        addSpotlight()
        model.activeTool = .arrow
        canvas.drag(from: CGPoint(x: 130, y: 80), to: CGPoint(x: 170, y: 120))
        XCTAssertEqual(model.annotations.count, 2)
        XCTAssertEqual(spotlightRects, [CGRect(x: 100, y: 50, width: 100, height: 100)])
    }

    func testSelectMoveResizeDeleteAndUndo() {
        setUpModel()
        addSpotlight()
        model.activeTool = nil
        canvas.click(CGPoint(x: 150, y: 100))
        guard case .spotlight = model.selectedAnnotation else { return XCTFail("interior click selects the spotlight") }
        XCTAssertEqual(model.selectionHandles.count, 8)

        canvas.drag(from: CGPoint(x: 150, y: 100), to: CGPoint(x: 170, y: 110))
        XCTAssertEqual(spotlightRects, [CGRect(x: 120, y: 60, width: 100, height: 100)])

        canvas.dragHandle(.bottomRight, by: CGSize(width: 30, height: 10))
        XCTAssertEqual(spotlightRects, [CGRect(x: 120, y: 60, width: 130, height: 110)])

        canvas.dragHandle(.topLeft, by: CGSize(width: -10, height: -80), shift: true)
        XCTAssertEqual(spotlightRects.first?.width, spotlightRects.first?.height)

        model.deleteSelection()
        XCTAssertTrue(model.spotlights.isEmpty)

        model.undo()
        model.undo()
        XCTAssertEqual(spotlightRects, [CGRect(x: 120, y: 60, width: 130, height: 110)])
        model.undo()
        model.undo()
        XCTAssertEqual(spotlightRects, [CGRect(x: 100, y: 50, width: 100, height: 100)])
        model.redo()
        XCTAssertEqual(spotlightRects, [CGRect(x: 120, y: 60, width: 100, height: 100)])
    }

    func testColourChangeIsIgnored() {
        setUpModel()
        addSpotlight()
        model.activeTool = nil
        canvas.click(CGPoint(x: 150, y: 100))

        model.selectColor(.blue)
        XCTAssertEqual(model.spotlights.count, 1)
        XCTAssertEqual(model.annotationColor, .blue, "still sets the colour for new annotations")
        // Recolouring added no history entry: one undo removes the spotlight itself.
        model.undo()
        XCTAssertTrue(model.spotlights.isEmpty)
    }

    // MARK: Rendering

    /// Renders a white screenshot with a spotlight at (100, 50, 100×100), at 2x.
    private func renderWhiteScreenshot(configure: (EditorModel) -> Void = { _ in }) throws -> (EditorModel, CGImage) {
        let screenshot = Screenshot(
            image: TestImage.make(width: 800, height: 480) { $0.fill(CGRect(x: 0, y: 0, width: 800, height: 480), red: 1, green: 1, blue: 1) },
            scale: 2
        )
        let model = EditorModel(screenshot: screenshot, preferencesStore: makeIsolatedDefaults())
        configure(model)
        model.addAnnotation(.spotlight(SpotlightAnnotation(rect: CGRect(x: 100, y: 50, width: 100, height: 100))))
        let image = try XCTUnwrap(TestImage.decodePNG(try RenderService().render(model).pngData))
        return (model, image)
    }

    /// Pixel at `point` in screenshot space.
    private func pixel(_ image: CGImage, _ model: EditorModel, _ point: CGPoint) -> [UInt8] {
        let origin = model.screenshotOrigin
        return TestImage.pixel(of: image, x: Int((origin.x + point.x) * 2), y: Int((origin.y + point.y) * 2))
    }

    func testDimsOutsideOnly() throws {
        for aspectRatio in CanvasAspectRatio.allCases {
            for frame in [WindowFrameStyle.none, .dark] {
                let (model, image) = try renderWhiteScreenshot {
                    $0.aspectRatio = aspectRatio
                    $0.windowFrame = frame
                    $0.selectCustomBackground()
                    $0.editableCustomBackground = .solid(0x3366CC)
                }
                let context = "\(aspectRatio), \(frame)"

                XCTAssertEqual(pixel(image, model, CGPoint(x: 150, y: 100)), [255, 255, 255, 255], "inside unchanged: \(context)")
                // White under 55% black is about 115.
                let outside = pixel(image, model, CGPoint(x: 300, y: 200))
                XCTAssertEqual(Int(outside[0]), 115, accuracy: 4, "outside dimmed: \(context) \(outside)")
                XCTAssertEqual(outside[0], outside[2], "dimmed with black: \(context)")

                // The background isn't dimmed (top-left corner, away from the frame's shadow).
                XCTAssertEqual(TestImage.pixel(of: image, x: 1, y: 1), [0x33, 0x66, 0xCC, 255], "background: \(context)")
            }
        }
    }

    func testOverlappingSpotlightsStayBright() throws {
        let (model, image) = try renderWhiteScreenshot {
            $0.addAnnotation(.spotlight(SpotlightAnnotation(rect: CGRect(x: 150, y: 100, width: 100, height: 100))))
        }
        for point in [CGPoint(x: 120, y: 70), CGPoint(x: 175, y: 125), CGPoint(x: 230, y: 180)] {
            XCTAssertEqual(pixel(image, model, point), [255, 255, 255, 255], "\(point)")
        }
    }

    func testWindowTitleBarIsNotDimmed() throws {
        let (model, image) = try renderWhiteScreenshot { $0.windowFrame = .light }
        let frameRect = model.layout.frameRect
        let bar = TestImage.pixel(of: image, x: Int((frameRect.maxX - 4) * 2), y: Int((frameRect.minY + 6) * 2))
        XCTAssertGreaterThan(bar[0], 200, "light bar stays light: \(bar)")
    }

    func testAnnotationsDrawAboveDimming() throws {
        let (model, image) = try renderWhiteScreenshot {
            $0.addAnnotation(.rectangle(RectangleAnnotation(rect: CGRect(x: 300, y: 180, width: 60, height: 40), color: .yellow)))
        }
        // On the rectangle's top edge, outside the spotlight: full-strength yellow.
        let edge = pixel(image, model, CGPoint(x: 330, y: 180))
        XCTAssertGreaterThan(edge[0], 240, "\(edge)")
        XCTAssertGreaterThan(edge[1], 190, "\(edge)")
    }
}
