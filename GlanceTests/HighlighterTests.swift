import XCTest
@testable import Glance

/// The highlighter tool: drawing, editing, blending in the export, and hit-test order by layer.
@MainActor
final class HighlighterTests: XCTestCase {
    private var model: EditorModel!
    private var canvas: CanvasDriver!

    private func setUpModel() {
        model = .blank(store: makeIsolatedDefaults())
        canvas = CanvasDriver(model: model)
    }

    private func addHighlight(from start: CGPoint = CGPoint(x: 100, y: 50), to end: CGPoint = CGPoint(x: 200, y: 70)) {
        model.activeTool = .highlighter
        canvas.drag(from: start, to: end)
    }

    private var highlightRects: [CGRect] { model.highlights.map(\.rect) }

    // MARK: Drawing

    func testDrawingAddsHighlightInCurrentColour() {
        setUpModel()
        model.selectColor(.green)
        addHighlight()
        XCTAssertEqual(highlightRects, [CGRect(x: 100, y: 50, width: 100, height: 20)])
        XCTAssertEqual(model.highlights.first?.color, .green)

        // A click is not a highlight.
        canvas.click(CGPoint(x: 20, y: 200))
        XCTAssertEqual(model.highlights.count, 1)
    }

    func testShiftFromStartDrawsOneLineCenteredOnPress() {
        setUpModel()
        model.activeTool = .highlighter
        canvas.drag(from: CGPoint(x: 10, y: 100), to: CGPoint(x: 150, y: 140), shift: true)
        XCTAssertEqual(highlightRects, [CGRect(x: 10, y: 90, width: 140, height: HighlightAnnotation.lineHeight)])
    }

    func testShiftMidDragKeepsHeightSoFar() {
        setUpModel()
        model.activeTool = .highlighter
        let start = canvas.canvas(CGPoint(x: 10, y: 100))
        model.handleCanvasDrag(.began(location: start, clickCount: 1))
        model.handleCanvasDrag(.changed(start: start, location: canvas.canvas(CGPoint(x: 40, y: 130)), isConstrained: false))
        // Shift pressed: the 30 pt band stays while the pointer wanders vertically.
        model.handleCanvasDrag(.changed(start: start, location: canvas.canvas(CGPoint(x: 120, y: 180)), isConstrained: true))
        model.handleCanvasDrag(.changed(start: start, location: canvas.canvas(CGPoint(x: 200, y: 60)), isConstrained: true))
        model.handleCanvasDrag(.ended)
        XCTAssertEqual(highlightRects, [CGRect(x: 10, y: 100, width: 190, height: 30)])

        // The band doesn't leak into the next highlight.
        canvas.drag(from: CGPoint(x: 10, y: 200), to: CGPoint(x: 60, y: 230))
        XCTAssertEqual(highlightRects.last, CGRect(x: 10, y: 200, width: 50, height: 30))
    }

    func testBandAndRect() {
        let band = HighlightAnnotation.band(drawn: CGRect(x: 0, y: 10, width: 50, height: 30), start: CGPoint(x: 0, y: 40))
        XCTAssertEqual(band, 10...40)
        XCTAssertEqual(HighlightAnnotation.band(drawn: CGRect(x: 0, y: 10, width: 50, height: 1), start: CGPoint(x: 0, y: 10)), 0...20)
        XCTAssertEqual(HighlightAnnotation.rect(from: CGPoint(x: 0, y: 10), to: CGPoint(x: 80, y: 90), band: band), CGRect(x: 0, y: 10, width: 80, height: 30))
        XCTAssertEqual(HighlightAnnotation.rect(from: CGPoint(x: 0, y: 10), to: CGPoint(x: 80, y: 90), band: nil), CGRect(x: 0, y: 10, width: 80, height: 80))
    }

    // MARK: Editing

    func testHitTestingLikeRectangle() {
        let highlight = Annotation.highlight(HighlightAnnotation(rect: CGRect(x: 100, y: 50, width: 100, height: 40), color: .yellow))
        let inside = CGPoint(x: 150, y: 70)
        let edge = CGPoint(x: 102, y: 70)

        XCTAssertTrue(highlight.contains(edge, tolerance: 6, includeInterior: false))
        XCTAssertFalse(highlight.contains(inside, tolerance: 6, includeInterior: false), "tools can draw on a highlight")
        XCTAssertTrue(highlight.contains(inside, tolerance: 6, includeInterior: true))
        XCTAssertFalse(highlight.contains(CGPoint(x: 20, y: 20), tolerance: 6, includeInterior: true))
    }

    func testSelectMoveResizeDeleteAndUndo() {
        setUpModel()
        addHighlight()
        model.activeTool = nil
        canvas.click(CGPoint(x: 150, y: 60))
        guard case .highlight = model.selectedAnnotation else { return XCTFail("interior click selects the highlight") }
        XCTAssertEqual(model.selectionHandles.count, 8)

        canvas.drag(from: CGPoint(x: 150, y: 60), to: CGPoint(x: 170, y: 70))
        XCTAssertEqual(highlightRects, [CGRect(x: 120, y: 60, width: 100, height: 20)])

        canvas.dragHandle(.bottomRight, by: CGSize(width: 30, height: 10))
        XCTAssertEqual(highlightRects, [CGRect(x: 120, y: 60, width: 130, height: 30)])

        // Shift keeps the height, as when drawing, instead of making a square.
        canvas.dragHandle(.topLeft, by: CGSize(width: -20, height: -40), shift: true)
        XCTAssertEqual(highlightRects, [CGRect(x: 100, y: 60, width: 150, height: 30)])

        model.deleteSelection()
        XCTAssertTrue(model.highlights.isEmpty)

        model.undo()
        XCTAssertEqual(highlightRects, [CGRect(x: 100, y: 60, width: 150, height: 30)])
        model.undo()
        model.undo()
        model.undo()
        XCTAssertEqual(highlightRects, [CGRect(x: 100, y: 50, width: 100, height: 20)])
        model.redo()
        XCTAssertEqual(highlightRects, [CGRect(x: 120, y: 60, width: 100, height: 20)])
    }

    func testRecolourAndUndo() {
        setUpModel()
        addHighlight()
        model.activeTool = nil
        canvas.click(CGPoint(x: 150, y: 60))
        let original = model.annotationColor

        model.selectColor(original == .blue ? .green : .blue)
        XCTAssertNotEqual(model.highlights.first?.color, original)
        model.undo()
        XCTAssertEqual(model.highlights.first?.color, original)
    }

    // MARK: Hit-test order

    func testAnnotationAboveSpotlightIsSelectedWhateverTheOrder() {
        setUpModel()
        model.activeTool = .arrow
        canvas.drag(from: CGPoint(x: 120, y: 100), to: CGPoint(x: 180, y: 100))
        model.activeTool = .spotlight
        canvas.drag(from: CGPoint(x: 100, y: 50), to: CGPoint(x: 200, y: 150))
        XCTAssertEqual(model.annotations.count, 2)

        model.activeTool = nil
        canvas.click(CGPoint(x: 150, y: 100))
        guard case .arrow = model.selectedAnnotation else { return XCTFail("the arrow is drawn on top, so it's selected") }

        // Where only the spotlight is, it's still selected.
        canvas.click(CGPoint(x: 150, y: 130))
        guard case .spotlight = model.selectedAnnotation else { return XCTFail("spotlight interior selects it") }
    }

    func testHighlightAbovePixelationAndBelowRectangle() {
        setUpModel()
        let area = CGRect(x: 100, y: 50, width: 100, height: 40)
        // Added top layer first, so insertion order alone would get every case wrong.
        // The rectangle covers only the left part: without a tool, its inside counts too.
        model.addAnnotation(.rectangle(RectangleAnnotation(rect: CGRect(x: 100, y: 50, width: 30, height: 40), color: .red)))
        model.addAnnotation(.highlight(HighlightAnnotation(rect: area, color: .yellow)))
        model.addAnnotation(.pixelate(PixelateAnnotation(rect: area)))
        model.activeTool = nil

        canvas.click(CGPoint(x: 115, y: 70))
        guard case .rectangle = model.selectedAnnotation else { return XCTFail("rectangle is on top") }

        canvas.click(CGPoint(x: 150, y: 70))
        guard case .highlight = model.selectedAnnotation else { return XCTFail("highlight is above pixelation") }
    }

    // MARK: Rendering

    /// Renders a screenshot that is white with a black bar at (100, 60, 100×10), highlighted
    /// at (100, 50, 100×40) in `color`, at 2x.
    private func render(_ color: AnnotationColor, configure: (EditorModel) -> Void = { _ in }) throws -> (EditorModel, CGImage) {
        let screenshot = Screenshot(
            image: TestImage.make(width: 800, height: 480) {
                $0.fill(CGRect(x: 0, y: 0, width: 800, height: 480), red: 1, green: 1, blue: 1)
                // Core Graphics origin is bottom-left: 60–70 pt from the top is 340–360 px from the bottom.
                $0.fill(CGRect(x: 200, y: 340, width: 200, height: 20), red: 0, green: 0, blue: 0)
            },
            scale: 2
        )
        let model = EditorModel(screenshot: screenshot, preferencesStore: makeIsolatedDefaults())
        configure(model)
        model.addAnnotation(.highlight(HighlightAnnotation(rect: CGRect(x: 100, y: 50, width: 100, height: 40), color: color)))
        let image = try XCTUnwrap(TestImage.decodePNG(try RenderService().render(model).pngData))
        return (model, image)
    }

    /// Pixel at `point` in screenshot space.
    private func pixel(_ image: CGImage, _ model: EditorModel, _ point: CGPoint) -> [UInt8] {
        let origin = model.screenshotOrigin
        return TestImage.pixel(of: image, x: Int((origin.x + point.x) * 2), y: Int((origin.y + point.y) * 2))
    }

    func testTintsWhileDarkContentStaysReadable() throws {
        for background in [CanvasBackground.none, EditorPreferences.defaults.background] {
            let (model, image) = try render(.yellow) { $0.background = background }
            let context = "\(background)"

            // White under yellow (FFCC00) multiplied at 45%: red stays, blue drops to about 140.
            let tinted = pixel(image, model, CGPoint(x: 150, y: 80))
            XCTAssertEqual(tinted[0], 255, "\(context) \(tinted)")
            XCTAssertEqual(Int(tinted[1]), 235, accuracy: 6, "\(context) \(tinted)")
            XCTAssertEqual(Int(tinted[2]), 140, accuracy: 6, "\(context) \(tinted)")
            XCTAssertEqual(tinted[3], 255, "\(context): still opaque")

            // Black stays black, so text under the highlight is as crisp as before.
            XCTAssertEqual(pixel(image, model, CGPoint(x: 150, y: 65)), [0, 0, 0, 255], context)

            // Outside the highlight nothing changes.
            XCTAssertEqual(pixel(image, model, CGPoint(x: 150, y: 120)), [255, 255, 255, 255], context)
        }
    }

    func testWhiteHighlightIsVisible() throws {
        let (model, image) = try render(.white)
        // Black under 35% white is about 89; white stays white.
        let onBlack = pixel(image, model, CGPoint(x: 150, y: 65))
        XCTAssertEqual(Int(onBlack[0]), 89, accuracy: 6, "\(onBlack)")
        XCTAssertEqual(onBlack[0], onBlack[2])
    }

    func testDrawnAboveSpotlightDimmingAndBelowAnnotations() throws {
        let (model, image) = try render(.yellow) {
            // Spotlight elsewhere: the highlighted area is dimmed, the highlight still tints it.
            $0.addAnnotation(.spotlight(SpotlightAnnotation(rect: CGRect(x: 300, y: 150, width: 50, height: 50))))
            $0.addAnnotation(.rectangle(RectangleAnnotation(rect: CGRect(x: 140, y: 70, width: 40, height: 30), color: .blue)))
        }
        let dimmedTinted = pixel(image, model, CGPoint(x: 120, y: 80))
        XCTAssertGreaterThan(Int(dimmedTinted[0]), Int(dimmedTinted[2]) + 40, "yellow tint over dimming: \(dimmedTinted)")

        // The rectangle's top edge, inside the highlight, isn't tinted.
        let edge = pixel(image, model, CGPoint(x: 160, y: 70))
        XCTAssertGreaterThan(Int(edge[2]), Int(edge[0]) + 150, "blue on top: \(edge)")
    }
}
