import AppKit
import XCTest
@testable import Glance

/// Hide Sensitive Data: what the detector finds, where the areas go, and how they undo.
@MainActor
final class SensitiveDataTests: XCTestCase {
    private let detector = SensitiveDataDetector()

    /// The matched substrings of `text`, with their kinds.
    private func found(_ text: String) -> [(SensitiveDataDetector.Kind, String)] {
        detector.matches(in: text).map { ($0.kind, String(text[$0.range])) }
    }

    private func assertFinds(_ kind: SensitiveDataDetector.Kind, _ expected: String, in text: String, file: StaticString = #filePath, line: UInt = #line) {
        let matches = found(text)
        XCTAssertEqual(matches.count, 1, "\(matches)", file: file, line: line)
        XCTAssertEqual(matches.first?.0, kind, file: file, line: line)
        XCTAssertEqual(matches.first?.1, expected, file: file, line: line)
    }

    private func assertFindsNothing(in text: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(found(text).isEmpty, "\(found(text))", file: file, line: line)
    }

    // MARK: - Emails

    func testFindsEmails() {
        assertFinds(.email, "jane.doe+news@example.co.uk", in: "Contact: jane.doe+news@example.co.uk today")
        assertFinds(.email, "dev@mail.example.com", in: "dev@mail.example.com")
        XCTAssertEqual(found("a@b.io, c@d.org").map(\.1), ["a@b.io", "c@d.org"])
    }

    func testIgnoresThingsThatOnlyLookLikeEmails() {
        assertFindsNothing(in: "Follow @glanceapp on X")
        assertFindsNothing(in: "user@localhost")
    }

    // MARK: - Phones

    func testFindsPhoneNumbers() {
        assertFinds(.phone, "+1 (415) 555-0132", in: "Call +1 (415) 555-0132 now")
        XCTAssertEqual(found("Tel: +380 44 123 4567").map(\.0), [.phone])
    }

    func testIgnoresShortNumbersAndDates() {
        assertFindsNothing(in: "Version 1.11, build 15, 2026")
        assertFindsNothing(in: "Total: $1,299.00")
        assertFindsNothing(in: "Updated 2026-12-21")
    }

    // MARK: - Cards

    func testLuhn() {
        XCTAssertTrue(SensitiveDataDetector.isLuhnValid([4, 2, 4, 2, 4, 2, 4, 2, 4, 2, 4, 2, 4, 2, 4, 2]))
        XCTAssertTrue(SensitiveDataDetector.isLuhnValid([7, 9, 9, 2, 7, 3, 9, 8, 7, 1, 3]))
        XCTAssertFalse(SensitiveDataDetector.isLuhnValid([4, 2, 4, 2, 4, 2, 4, 2, 4, 2, 4, 2, 4, 2, 4, 1]))
        XCTAssertFalse(SensitiveDataDetector.isLuhnValid([5]))
    }

    func testFindsValidCardNumbers() {
        assertFinds(.card, "4242 4242 4242 4242", in: "Card 4242 4242 4242 4242 exp 12/28")
        assertFinds(.card, "5555-5555-5555-4444", in: "5555-5555-5555-4444")
        assertFinds(.card, "378282246310005", in: "Amex 378282246310005")
    }

    func testIgnoresCardNumbersWithABadChecksum() {
        XCTAssertFalse(found("Card 4242 4242 4242 4241").contains { $0.0 == .card })
        XCTAssertFalse(found("0000 0000 0000 0000").contains { $0.0 == .card })
    }

    // MARK: - Tokens

    func testFindsTokensByPrefix() {
        let tokens = [
            "sk-proj-4fJ8kLm2NpQ7rStUvWxYz012",
            "sk-ant-api03-abcdefghijklmnopqrstu",
            "sk_live_51HxYzAbCdEfGhIjKlMn",
            "ghp_1234567890abcdefghijABCDEFGHIJ",
            "github_pat_11ABCDEFG0123456789_abcdefghij",
            "xoxb-1234567890-abcdefghij",
            "AKIAIOSFODNN7EXAMPLE",
            "AIzaSyD-1234567890abcdefghijklmnopqrstu",
            "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0In0.sig_nature-1",
        ]
        for token in tokens {
            assertFinds(.token, token, in: "key = \(token);")
        }
    }

    func testFindsRandomLookingStrings() {
        assertFinds(.token, "Zk3pQ9vX2mL7wR4tY8nB6cF1", in: "secret: Zk3pQ9vX2mL7wR4tY8nB6cF1")
    }

    func testIgnoresOrdinaryLongWords() {
        assertFindsNothing(in: "risk-assessment-procedures-for-everyone")
        assertFindsNothing(in: "NSPrivacyAccessedAPICategoryUserDefaults")
        // Hex hashes and UUIDs identify things but aren't secrets.
        assertFindsNothing(in: "commit 3f9a1c2b7e4d5a6f8091b2c3d4e5f60718293a4b")
        assertFindsNothing(in: "id 123e4567-e89b-12d3-a456-426614174000")
        assertFindsNothing(in: "/Users/someone/Projects/glanceapp/screenshot-app/Editor")
        assertFindsNothing(in: "Aa1Aa1Aa1Aa1Aa1Aa1Aa1Aa1Aa1")
    }

    func testFindsSeveralKindsOnOneLineWithoutOverlaps() {
        let text = "mail ops@example.com, call +1 415 555 0132, key ghp_1234567890abcdefghijABCDEFGHIJ"
        XCTAssertEqual(found(text).map(\.0), [.email, .phone, .token])
    }

    func testFindsNothingInPlainText() {
        assertFindsNothing(in: "The quick brown fox jumps over the lazy dog.")
        assertFindsNothing(in: "")
    }

    // MARK: - Areas

    func testAreaCoversOnlyTheMatchPadded() {
        // 40 characters across 400 pt: 10 pt each. "a@b.io" is characters 6..<12.
        let line = RecognizedLine(text: "Email a@b.io and nothing else here......", bounds: CGRect(x: 100, y: 50, width: 400, height: 20))
        let areas = SensitiveDataHider.areas(for: [line], in: CGSize(width: 800, height: 600))
        XCTAssertEqual(areas, [CGRect(x: 158, y: 48, width: 64, height: 24)])
    }

    func testAreasStayInsideTheScreenshot() {
        let line = RecognizedLine(text: "a@b.io", bounds: CGRect(x: 0, y: 0, width: 60, height: 20))
        let areas = SensitiveDataHider.areas(for: [line], in: CGSize(width: 800, height: 600))
        XCTAssertEqual(areas, [CGRect(x: 0, y: 0, width: 62, height: 22)])
    }

    func testNoAreasForPlainText() {
        let line = RecognizedLine(text: "Hello world", bounds: CGRect(x: 0, y: 0, width: 100, height: 20))
        XCTAssertTrue(SensitiveDataHider.areas(for: [line], in: CGSize(width: 800, height: 600)).isEmpty)
    }

    // MARK: - Editor

    private func pixelateAreas(in model: EditorModel) -> [PixelateAnnotation] {
        model.annotations.compactMap { if case .pixelate(let pixelate) = $0 { pixelate } else { nil } }
    }

    func testHidingIsOneUndoStepAndAlwaysPixelates() {
        let model = EditorModel.blank(store: makeIsolatedDefaults())
        model.selectRedactionStyle(.blur)
        let added = model.hideAreas([CGRect(x: 10, y: 10, width: 50, height: 20), CGRect(x: 10, y: 50, width: 80, height: 20)])

        XCTAssertEqual(added, 2)
        XCTAssertEqual(pixelateAreas(in: model).count, 2)
        XCTAssertTrue(pixelateAreas(in: model).allSatisfy { $0.style == .pixelate })
        XCTAssertTrue(model.hasAnnotationChanges)

        model.undo()
        XCTAssertTrue(model.annotations.isEmpty)
        XCTAssertFalse(model.canUndo)
    }

    func testHidingAgainAddsNothing() {
        let model = EditorModel.blank(store: makeIsolatedDefaults())
        let rects = [CGRect(x: 10, y: 10, width: 50, height: 20)]
        XCTAssertEqual(model.hideAreas(rects), 1)
        XCTAssertEqual(model.hideAreas(rects), 0)
        XCTAssertEqual(model.annotations.count, 1)
    }

    func testSkipsWhatIsAlreadyCovered() {
        let model = EditorModel.blank(store: makeIsolatedDefaults())
        // An area the user drew by hand covers the first match.
        model.addAnnotation(.pixelate(PixelateAnnotation(rect: CGRect(x: 0, y: 0, width: 200, height: 100), style: .blur)))
        let added = model.hideAreas([
            CGRect(x: 10, y: 10, width: 50, height: 20),
            CGRect(x: 10, y: 150, width: 50, height: 20),
            CGRect(x: 20, y: 155, width: 10, height: 10), // inside the second one
        ])
        XCTAssertEqual(added, 1)
        XCTAssertEqual(pixelateAreas(in: model).last?.rect, CGRect(x: 10, y: 150, width: 50, height: 20))
    }

    func testHiddenAreasCanBeDeletedOneByOne() {
        let model = EditorModel.blank(store: makeIsolatedDefaults())
        model.hideAreas([CGRect(x: 10, y: 10, width: 50, height: 20), CGRect(x: 10, y: 100, width: 50, height: 20)])
        model.activeTool = nil
        CanvasDriver(model: model).click(CGPoint(x: 30, y: 20))
        model.deleteSelection()
        XCTAssertEqual(pixelateAreas(in: model).map(\.rect), [CGRect(x: 10, y: 100, width: 50, height: 20)])
    }

    func testHUDMessages() {
        typealias Outcome = SensitiveDataHider.Outcome
        XCTAssertEqual(SensitiveDataHider.message(for: Outcome(found: 0, hidden: 0)), "Nothing sensitive found")
        XCTAssertEqual(SensitiveDataHider.message(for: Outcome(found: 2, hidden: 0)), "Already hidden")
        XCTAssertEqual(SensitiveDataHider.message(for: Outcome(found: 1, hidden: 1)), "Hidden 1 item")
        XCTAssertEqual(SensitiveDataHider.message(for: Outcome(found: 4, hidden: 4)), "Hidden 4 items")
    }

    // MARK: - End to end

    func testHidesAnEmailInARenderedScreenshot() async throws {
        let image = Self.image(text: "Write to jane@example.com today", scale: 2)
        let model = EditorModel(screenshot: Screenshot(image: image, scale: 2), preferencesStore: makeIsolatedDefaults())

        let outcome = try await SensitiveDataHider().hideSensitiveData(in: model)
        XCTAssertEqual(outcome, SensitiveDataHider.Outcome(found: 1, hidden: 1))

        // Only the address is covered, not the words around it.
        let area = try XCTUnwrap(pixelateAreas(in: model).first).rect
        XCTAssertGreaterThan(area.minX, 80)
        XCTAssertLessThan(area.maxX, 460)
        XCTAssertGreaterThan(area.width, 150)

        let again = try await SensitiveDataHider().hideSensitiveData(in: model)
        XCTAssertEqual(again.hidden, 0)
    }

    /// Black text on white in one line, 560×80 pt at `scale`.
    private static func image(text: String, scale: CGFloat) -> CGImage {
        let size = CGSize(width: 560, height: 80)
        return TestImage.make(width: Int(size.width * scale), height: Int(size.height * scale)) { context in
            context.fill(CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale), red: 1, green: 1, blue: 1)
            context.scaleBy(x: scale, y: scale)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 28), .foregroundColor: NSColor.black]
            (text as NSString).draw(at: CGPoint(x: 20, y: 24), withAttributes: attributes)
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}
