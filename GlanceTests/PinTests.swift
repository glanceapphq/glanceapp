import AppKit
import XCTest
@testable import Glance

@MainActor
final class PinTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1500, height: 1000)

    /// A 300×200 pt image at 2x.
    private func makeImage() -> Screenshot {
        Screenshot(image: TestImage.make(width: 600, height: 400) { context in
            context.fill(CGRect(x: 0, y: 0, width: 600, height: 400), red: 1, green: 0, blue: 0)
        }, scale: 2)
    }

    private func key(_ characters: String, code: UInt16, modifiers: NSEvent.ModifierFlags = []) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code
        )!
    }

    // MARK: Layout

    func testSmallImageOpensAtRealSize() {
        let frame = PinLayout(imageSize: CGSize(width: 300, height: 200)).initialFrame(in: screen, index: 0)
        XCTAssertEqual(frame.size, CGSize(width: 300, height: 200))
        XCTAssertTrue(screen.contains(frame))
    }

    func testLargeImageIsCappedInBothDirections() {
        let wide = PinLayout(imageSize: CGSize(width: 3000, height: 1000)).initialFrame(in: screen, index: 0)
        XCTAssertEqual(wide.size, CGSize(width: 900, height: 300))
        let tall = PinLayout(imageSize: CGSize(width: 1000, height: 3000)).initialFrame(in: screen, index: 0)
        XCTAssertEqual(tall.size, CGSize(width: 200, height: 600))
    }

    func testNewPinsStayOnScreenAndDontCoverEachOther() {
        let layout = PinLayout(imageSize: CGSize(width: 3000, height: 2000))
        let offset = screen.offsetBy(dx: -1500, dy: 300)
        let frames = (0..<4).map { layout.initialFrame(in: offset, index: $0) }
        XCTAssertEqual(Set(frames.map(\.minX)).count, 4)
        XCTAssertTrue(frames.allSatisfy(offset.contains))
    }

    func testResizingKeepsThePointUnderThePointer() {
        let layout = PinLayout(imageSize: CGSize(width: 300, height: 200))
        let frame = CGRect(x: 100, y: 100, width: 300, height: 200)
        let resized = layout.frame(frame, scaledTo: 2, around: CGPoint(x: 100, y: 300))
        XCTAssertEqual(resized, CGRect(x: 100, y: -100, width: 600, height: 400), "the top-left corner stays in place")
    }

    func testScaleRangeContainsInitialScale() {
        for size in [CGSize(width: 10, height: 10), CGSize(width: 8000, height: 20), CGSize(width: 5000, height: 4000)] {
            let layout = PinLayout(imageSize: size)
            XCTAssertTrue(layout.scaleRange(in: screen).contains(layout.initialScale(in: screen)), "\(size)")
        }
    }

    // MARK: Window

    func testPinFloatsInEverySpace() throws {
        let registry = PinRegistry()
        let pin = registry.pin(makeImage(), captureID: UUID(), on: nil)
        defer { pin.close() }
        let window = try XCTUnwrap(pin.window)
        XCTAssertEqual(window.level, .floating)
        XCTAssertTrue(window.collectionBehavior.isSuperset(of: [.canJoinAllSpaces, .fullScreenAuxiliary]))
        XCTAssertTrue(window.styleMask.contains(.nonactivatingPanel))
        XCTAssertFalse(window.hidesOnDeactivate)
        XCTAssertTrue(window.canBecomeKey)
        XCTAssertTrue(window.isVisible)
    }

    func testSmallResizeStepsAddUpAndKeepAspectRatio() throws {
        let registry = PinRegistry()
        let pin = registry.pin(makeImage(), captureID: UUID(), on: nil)
        defer { pin.close() }
        let window = try XCTUnwrap(pin.window)
        let start = window.frame.size
        // Each step is less than half a point, which rounding would swallow.
        for _ in 0..<200 {
            pin.resize(by: 0.999, around: CGPoint(x: window.frame.midX, y: window.frame.midY))
        }
        XCTAssertEqual(window.frame.width, start.width * pow(0.999, 200), accuracy: 1)
        XCTAssertEqual(window.frame.width / window.frame.height, 1.5, accuracy: 0.02)
    }

    func testOpacityMenuChangesOnlyItsPin() throws {
        let registry = PinRegistry()
        let first = registry.pin(makeImage(), captureID: UUID(), on: nil)
        let second = registry.pin(makeImage(), captureID: UUID(), on: nil)
        defer { [first, second].forEach { $0.close() } }

        let menu = first.makeMenu()
        XCTAssertEqual(menu.items.filter { !$0.isSeparatorItem }.map(\.title), ["Copy", "Save…", "Open in Editor", "Opacity", "Close"])
        let opacity = try XCTUnwrap(menu.item(withTitle: "Opacity")?.submenu)
        opacity.performActionForItem(at: 2)

        XCTAssertEqual(try XCTUnwrap(first.window).alphaValue, 0.5, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(second.window).alphaValue, 1)
        opacity.update()
        XCTAssertEqual(opacity.items.map(\.state), [.off, .off, .on])
    }

    // MARK: Registry

    func testClosingOnePinKeepsTheOthers() throws {
        let registry = PinRegistry()
        let first = registry.pin(makeImage(), captureID: UUID(), on: nil)
        let second = registry.pin(makeImage(), captureID: UUID(), on: nil)
        XCTAssertEqual(registry.pins.count, 2)

        first.close()
        XCTAssertNil(first.window)
        XCTAssertNil(registry.pins[first.id])
        XCTAssertTrue(try XCTUnwrap(registry.pins[second.id]?.window).isVisible)

        second.close()
        XCTAssertTrue(registry.pins.isEmpty)
    }

    func testClosedPinIsReleased() {
        let registry = PinRegistry()
        weak var pin: PinWindowController?
        autoreleasepool {
            pin = registry.pin(makeImage(), captureID: UUID(), on: nil)
            XCTAssertNotNil(pin)
            pin?.close()
        }
        XCTAssertNil(pin)
    }

    func testEscapeAndCommandWClose() throws {
        let registry = PinRegistry()
        let first = registry.pin(makeImage(), captureID: UUID(), on: nil)
        let second = registry.pin(makeImage(), captureID: UUID(), on: nil)

        try XCTUnwrap(first.window?.firstResponder as? PinView).keyDown(with: key("\u{1b}", code: 53))
        XCTAssertEqual(Set(registry.pins.keys), [second.id])

        XCTAssertTrue(try XCTUnwrap(second.window).performKeyEquivalent(with: key("w", code: 13, modifiers: .command)))
        XCTAssertTrue(registry.pins.isEmpty)
    }

    func testOpenInEditorReportsThePin() throws {
        let registry = PinRegistry()
        var opened: UUID?
        registry.onOpenInEditor = { opened = $0.captureID }
        let captureID = UUID()
        let pin = registry.pin(makeImage(), captureID: captureID, on: nil)
        defer { pin.close() }

        let menu = pin.makeMenu()
        menu.performActionForItem(at: menu.indexOfItem(withTitle: "Open in Editor"))
        XCTAssertEqual(opened, captureID)
        XCTAssertNotNil(pin.window, "the pin stays open")
    }

    // MARK: Editor

    func testEditorPinsTheExportedImage() throws {
        let editor = EditorWindowController(screenshot: makeImage(), document: nil, preferences: makeIsolatedDefaults())
        var pinned: Screenshot?
        editor.onPin = { image, _ in pinned = image }
        editor.pin()

        let model = EditorModel(screenshot: makeImage())
        let exported = try XCTUnwrap(TestImage.decodePNG(try RenderService().render(model).pngData))
        let image = try XCTUnwrap(pinned)
        XCTAssertEqual(image.scale, 2)
        XCTAssertEqual([image.image.width, image.image.height], [exported.width, exported.height])
        for (x, y) in [(5, 5), (exported.width / 2, exported.height / 2), (exported.width - 5, 5)] {
            XCTAssertEqual(TestImage.pixel(of: image.image, x: x, y: y), TestImage.pixel(of: exported, x: x, y: y))
        }
    }
}
