import AppKit
import SwiftUI
import XCTest
@testable import Glance

/// The ellipse and line tools: drawing, Shift constraints, hit testing on the outline, resizing and recolouring.
@MainActor
final class EllipseAndLineTests: XCTestCase {
    private var model: EditorModel!
    private var canvas: CanvasDriver!

    private func setUpModel() {
        model = .blank(store: makeIsolatedDefaults())
        canvas = CanvasDriver(model: model)
    }

    private var ellipse: EllipseAnnotation? {
        model.annotations.lazy.compactMap { if case .ellipse(let ellipse) = $0 { ellipse } else { nil } }.first
    }

    private var line: LineAnnotation? {
        model.annotations.lazy.compactMap { if case .line(let line) = $0 { line } else { nil } }.first
    }

    /// Draws an ellipse in (100, 50, 200×100) and selects it by clicking its left edge.
    private func addEllipse() {
        model.activeTool = .ellipse
        canvas.drag(from: CGPoint(x: 100, y: 50), to: CGPoint(x: 300, y: 150))
        model.activeTool = nil
        canvas.click(CGPoint(x: 100, y: 100))
    }

    /// Draws a line from (50, 200) to (150, 200) and selects it.
    private func addLine() {
        model.activeTool = .line
        canvas.drag(from: CGPoint(x: 50, y: 200), to: CGPoint(x: 150, y: 200))
        model.activeTool = nil
        canvas.click(CGPoint(x: 100, y: 200))
    }

    // MARK: Drawing

    func testDrawingEllipseAndLineInCurrentColour() {
        setUpModel()
        model.selectColor(.blue)
        addEllipse()
        addLine()
        XCTAssertEqual(ellipse?.rect, CGRect(x: 100, y: 50, width: 200, height: 100))
        XCTAssertEqual(ellipse?.color, .blue)
        XCTAssertEqual(line?.start, CGPoint(x: 50, y: 200))
        XCTAssertEqual(line?.end, CGPoint(x: 150, y: 200))
        XCTAssertEqual(line?.color, .blue)

        // Clicks are neither.
        model.activeTool = .ellipse
        canvas.click(CGPoint(x: 350, y: 220))
        model.activeTool = .line
        canvas.click(CGPoint(x: 350, y: 220))
        XCTAssertEqual(model.annotations.count, 2)
    }

    func testShiftDrawsCircleAnd45DegreeLine() throws {
        setUpModel()
        model.activeTool = .ellipse
        canvas.drag(from: CGPoint(x: 100, y: 50), to: CGPoint(x: 160, y: 200), shift: true)
        XCTAssertEqual(ellipse?.rect, CGRect(x: 100, y: 50, width: 150, height: 150))

        model.activeTool = .line
        canvas.drag(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 110, y: 30), shift: true)
        let line = try XCTUnwrap(line)
        XCTAssertEqual(line.end.y, 10, accuracy: 0.01, "snapped to horizontal")
        canvas.drag(from: CGPoint(x: 300, y: 10), to: CGPoint(x: 380, y: 100), shift: true)
        guard case .line(let diagonal) = model.annotations.last else { return XCTFail() }
        XCTAssertEqual(diagonal.end.x - diagonal.start.x, diagonal.end.y - diagonal.start.y, accuracy: 0.01)
    }

    // MARK: Hit testing

    func testEllipseHitTestFollowsOutline() {
        let shape = Annotation.ellipse(EllipseAnnotation(rect: CGRect(x: 100, y: 50, width: 200, height: 100), color: .red))
        func hits(_ x: CGFloat, _ y: CGFloat, interior: Bool = false) -> Bool {
            shape.contains(CGPoint(x: x, y: y), tolerance: 4, includeInterior: interior)
        }
        // On the outline, and just off it on either side.
        XCTAssertTrue(hits(100, 100))
        XCTAssertTrue(hits(200, 50))
        XCTAssertTrue(hits(200, 145))
        XCTAssertTrue(hits(296, 100))
        // Centre and the bounding box's corners are not the outline.
        XCTAssertFalse(hits(200, 100))
        XCTAssertFalse(hits(105, 55))
        XCTAssertFalse(hits(295, 145))
        // Without a tool the inside counts, but the corners outside the ellipse still don't.
        XCTAssertTrue(hits(200, 100, interior: true))
        XCTAssertFalse(hits(105, 55, interior: true))
    }

    func testOutlineDistanceOnFlatEllipse() {
        let flat = EllipseAnnotation(rect: CGRect(x: 0, y: 0, width: 200, height: 20), color: .red)
        // Near the pointed end the outline is close to the axis: comparing radii alone would say 10.
        XCTAssertEqual(flat.distance(toOutlineFrom: CGPoint(x: 190, y: 10)), 4.264, accuracy: 0.01)
        XCTAssertEqual(flat.distance(toOutlineFrom: CGPoint(x: 100, y: 0)), 0, accuracy: 0.01)
        XCTAssertEqual(flat.distance(toOutlineFrom: CGPoint(x: 100, y: 10)), 10, accuracy: 0.01)
        XCTAssertEqual(flat.distance(toOutlineFrom: CGPoint(x: 230, y: 10)), 30, accuracy: 0.01)

        let degenerate = EllipseAnnotation(rect: CGRect(x: 0, y: 0, width: 100, height: 0), color: .red)
        XCTAssertEqual(degenerate.distance(toOutlineFrom: CGPoint(x: 50, y: 5)), 5, accuracy: 0.01)
    }

    func testLineHitTestFollowsSegment() {
        let shape = Annotation.line(LineAnnotation(start: CGPoint(x: 0, y: 0), end: CGPoint(x: 100, y: 100), color: .red))
        XCTAssertTrue(shape.contains(CGPoint(x: 50, y: 53), tolerance: 4, includeInterior: true))
        // Inside the bounding box, away from the segment.
        XCTAssertFalse(shape.contains(CGPoint(x: 80, y: 20), tolerance: 4, includeInterior: true))
    }

    func testDrawingInsideEllipseWithToolAddsNewAnnotation() {
        setUpModel()
        addEllipse()
        model.activeTool = .arrow
        canvas.drag(from: CGPoint(x: 180, y: 100), to: CGPoint(x: 220, y: 100))
        XCTAssertEqual(model.annotations.count, 2)
        XCTAssertEqual(ellipse?.rect, CGRect(x: 100, y: 50, width: 200, height: 100), "the ellipse didn't move")
    }

    // MARK: Editing

    func testEllipseHandlesResizeWithAndWithoutShift() {
        setUpModel()
        addEllipse()
        XCTAssertEqual(model.selectionHandles.count, 8)

        canvas.dragHandle(.right, by: CGSize(width: 40, height: 30))
        XCTAssertEqual(ellipse?.rect, CGRect(x: 100, y: 50, width: 240, height: 100))

        canvas.dragHandle(.bottomRight, by: CGSize(width: 0, height: 20), shift: true)
        XCTAssertEqual(ellipse?.rect.width, ellipse?.rect.height, "Shift keeps a circle")

        model.undo()
        model.undo()
        XCTAssertEqual(ellipse?.rect, CGRect(x: 100, y: 50, width: 200, height: 100))
    }

    func testLineEndHandlesResizeWithAndWithoutShift() throws {
        setUpModel()
        addLine()
        XCTAssertNil(model.selectionFrame, "lines show only their end handles")
        XCTAssertEqual(model.selectionHandles.map(\.handle), [.start, .end])

        canvas.dragHandle(.end, by: CGSize(width: 20, height: 30))
        XCTAssertEqual(line?.end, CGPoint(x: 170, y: 230))
        XCTAssertEqual(line?.start, CGPoint(x: 50, y: 200))

        canvas.dragHandle(.start, by: CGSize(width: 0, height: 70), shift: true)
        let line = try XCTUnwrap(line)
        XCTAssertEqual(line.end, CGPoint(x: 170, y: 230), "the other end stays")
        let angle = atan2(line.start.y - line.end.y, line.start.x - line.end.x)
        let step = CGFloat.pi / 4
        XCTAssertEqual(angle, (angle / step).rounded() * step, accuracy: 0.001)
    }

    func testMoveRecolourDeleteAndUndo() {
        setUpModel()
        model.selectColor(.red)
        addEllipse()
        // From the inside, which counts without a tool (the edge point is under the left handle).
        canvas.drag(from: CGPoint(x: 200, y: 100), to: CGPoint(x: 210, y: 120))
        XCTAssertEqual(ellipse?.rect.origin, CGPoint(x: 110, y: 70))

        model.selectColor(.green)
        XCTAssertEqual(ellipse?.color, .green)

        addLine()
        model.selectColor(.yellow)
        XCTAssertEqual(line?.color, .yellow)
        XCTAssertEqual(ellipse?.color, .green)

        model.deleteSelection()
        XCTAssertNil(line)
        model.undo()
        XCTAssertNotNil(line)
        model.undo()
        XCTAssertEqual(line?.color, .green, "drawn in the colour picked last")
        model.redo()
        XCTAssertEqual(line?.color, .yellow)
    }

    // MARK: Rendering

    func testExportDrawsEllipseOutlineOnly() throws {
        setUpModel()
        let before = try XCTUnwrap(TestImage.decodePNG(try RenderService().render(model).pngData))
        model.addAnnotation(.ellipse(EllipseAnnotation(rect: CGRect(x: 100, y: 50, width: 200, height: 100), color: .red)))
        let after = try XCTUnwrap(TestImage.decodePNG(try RenderService().render(model).pngData))

        let origin = model.screenshotOrigin
        let scale = CGFloat(after.width) / model.canvasSize.width
        func pixel(_ image: CGImage, _ x: CGFloat, _ y: CGFloat) -> [UInt8] {
            TestImage.pixel(of: image, x: Int((x + origin.x) * scale), y: Int((y + origin.y) * scale))
        }
        let edge = pixel(after, 100, 100)
        XCTAssertGreaterThan(edge[0], 200)
        XCTAssertLessThan(edge[1], 120)
        XCTAssertEqual(pixel(after, 200, 100), pixel(before, 200, 100), "the inside is untouched")
    }

    // MARK: Toolbar

    func testToolbarFitsMinimumWindowWidth() {
        setUpModel()
        let toolbar = NSHostingView(rootView: EditorToolbar(model: model, actions: EditorActions(close: {}, copy: {}, save: {})))
        XCTAssertLessThanOrEqual(toolbar.fittingSize.width, EditorWindowController.minimumSize.width)
    }
}
