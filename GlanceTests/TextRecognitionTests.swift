import AppKit
import XCTest
@testable import Glance

@MainActor
final class TextRecognitionTests: XCTestCase {
    private func line(_ text: String, x: CGFloat, y: CGFloat, width: CGFloat = 80, height: CGFloat = 20) -> RecognizedLine {
        RecognizedLine(text: text, bounds: CGRect(x: x, y: y, width: width, height: height))
    }

    // MARK: - Coordinate conversion

    func testConvertsVisionRectToTopLeftScreenshotPoints() {
        // Vision: the bottom-left quarter of the image.
        let rect = TextRecognitionService.screenshotRect(
            fromNormalized: CGRect(x: 0, y: 0, width: 0.5, height: 0.25),
            in: CGSize(width: 400, height: 200)
        )
        XCTAssertEqual(rect, CGRect(x: 0, y: 150, width: 200, height: 50))
    }

    func testConvertsTopRightVisionRect() {
        let rect = TextRecognitionService.screenshotRect(
            fromNormalized: CGRect(x: 0.75, y: 0.9, width: 0.25, height: 0.1),
            in: CGSize(width: 400, height: 200)
        )
        XCTAssertEqual(rect.minX, 300, accuracy: 0.001)
        XCTAssertEqual(rect.minY, 0, accuracy: 0.001)
        XCTAssertEqual(rect.width, 100, accuracy: 0.001)
        XCTAssertEqual(rect.height, 20, accuracy: 0.001)
    }

    // MARK: - Line ordering

    func testOrdersLinesTopToBottom() {
        let result = TextRecognitionResult(lines: [
            line("third", x: 10, y: 100),
            line("first", x: 10, y: 10),
            line("second", x: 10, y: 50),
        ])
        XCTAssertEqual(result.string, "first\nsecond\nthird")
        XCTAssertEqual(result.rows.count, 3)
    }

    func testJoinsPiecesOfOneRowLeftToRight() {
        let result = TextRecognitionResult(lines: [
            line("Cancel", x: 200, y: 12),
            line("Title", x: 10, y: 0, height: 30),
            line("OK", x: 120, y: 10),
            line("Body", x: 10, y: 60),
        ])
        XCTAssertEqual(result.string, "Title OK Cancel\nBody")
    }

    func testCloseButSeparateLinesStayApart() {
        // 4 pt of overlap on 20 pt lines is less than half a line: separate rows.
        let result = TextRecognitionResult(lines: [
            line("one", x: 10, y: 0),
            line("two", x: 10, y: 16),
        ])
        XCTAssertEqual(result.string, "one\ntwo")
    }

    func testEmptyResult() {
        let result = TextRecognitionResult(lines: [])
        XCTAssertTrue(result.isEmpty)
        XCTAssertEqual(result.string, "")
    }

    func testHUDMessages() {
        XCTAssertEqual(TextCopier.message(for: TextRecognitionResult(lines: [])), "No text found")
        XCTAssertEqual(TextCopier.message(for: TextRecognitionResult(lines: [line("a", x: 0, y: 0)])), "Copied 1 line")
        XCTAssertEqual(
            TextCopier.message(for: TextRecognitionResult(lines: [line("a", x: 0, y: 0), line("b", x: 0, y: 40), line("c", x: 0, y: 80)])),
            "Copied 3 lines"
        )
    }

    // MARK: - Recognition

    func testRecognizesRenderedTextInReadingOrder() async throws {
        let image = Self.image(lines: ["Hello Glance", "Copy this text"], scale: 2)
        let result = try await TextRecognitionService().recognizeText(in: image, scale: 2)

        XCTAssertEqual(result.string, "Hello Glance\nCopy this text")
        // Boxes are in points: the first line is near the top of the 400×160 pt image.
        let first = try XCTUnwrap(result.rows.first?.first)
        XCTAssertLessThan(first.bounds.minY, 60)
        XCTAssertLessThanOrEqual(first.bounds.maxX, 400)
    }

    func testFindsNothingInABlankImage() async throws {
        let image = TestImage.make(width: 200, height: 100) { $0.fill(CGRect(x: 0, y: 0, width: 200, height: 100), red: 1, green: 1, blue: 1) }
        let result = try await TextRecognitionService().recognizeText(in: image, scale: 1)
        XCTAssertTrue(result.isEmpty)
    }

    /// Black text on white, one line per string, 400×160 pt at `scale`.
    private static func image(lines: [String], scale: CGFloat) -> CGImage {
        let size = CGSize(width: 400, height: 160)
        return TestImage.make(width: Int(size.width * scale), height: Int(size.height * scale)) { context in
            context.fill(CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale), red: 1, green: 1, blue: 1)
            context.scaleBy(x: scale, y: scale)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 28), .foregroundColor: NSColor.black]
            for (index, text) in lines.enumerated() {
                // Core Graphics counts from the bottom: the first line goes at the top.
                (text as NSString).draw(at: CGPoint(x: 20, y: size.height - 50 - CGFloat(index) * 60), withAttributes: attributes)
            }
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}
