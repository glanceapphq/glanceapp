import XCTest
@testable import Glance

@MainActor
final class RenderTests: XCTestCase {
    func testExportMatchesCanvasAtScreenshotScale() throws {
        let model = EditorModel.blank(store: makeIsolatedDefaults())
        model.addAnnotation(.arrow(ArrowAnnotation(start: CGPoint(x: 20, y: 20), end: CGPoint(x: 120, y: 80), color: .red)))

        let image = try XCTUnwrap(TestImage.decodePNG(try RenderService().render(model).pngData))
        XCTAssertEqual(image.width, Int(model.canvasSize.width * 2))
        XCTAssertEqual(image.height, Int(model.canvasSize.height * 2))
        XCTAssertEqual(TestImage.pixel(of: image, x: 1, y: 1)[3], 255, "background is opaque")
    }

    func testWindowFrameIsExported() throws {
        let model = EditorModel.blank(store: makeIsolatedDefaults())
        model.background = .none
        model.cornerRadius = 0
        let unframed = try XCTUnwrap(TestImage.decodePNG(try RenderService().render(model).pngData))

        for frame in [WindowFrameStyle.light, .dark] {
            model.windowFrame = frame
            model.frameTitle = "Title"
            let image = try XCTUnwrap(TestImage.decodePNG(try RenderService().render(model).pngData))
            XCTAssertEqual(image.width, unframed.width, "\(frame)")
            XCTAssertEqual(image.height, unframed.height + Int(WindowFrameStyle.titleBarHeight * 2), "\(frame)")

            // Right end of the bar: plain bar colour, away from the lights and the title.
            let frameRect = model.layout.frameRect
            let bar = TestImage.pixel(of: image, x: Int((frameRect.maxX - 4) * 2), y: Int((frameRect.minY + 6) * 2))
            XCTAssertEqual(bar[3], 255, "\(frame): bar is opaque")
            if frame == .light {
                XCTAssertGreaterThan(bar[0], 200, "\(frame): light bar")
            } else {
                XCTAssertLessThan(bar[0], 80, "\(frame): dark bar")
            }

            // First traffic light is red.
            let lightCenter = CGPoint(
                x: frameRect.minX + WindowTitleBar.leadingInset + WindowTitleBar.lightSize / 2,
                y: frameRect.minY + WindowFrameStyle.titleBarHeight / 2
            )
            let red = TestImage.pixel(of: image, x: Int(lightCenter.x * 2), y: Int(lightCenter.y * 2))
            XCTAssertGreaterThan(Int(red[0]), Int(red[1]) + 100, "\(frame): red light \(red)")
        }
    }

    func testNoBackgroundKeepsTransparency() throws {
        let model = EditorModel.blank(store: makeIsolatedDefaults())
        model.background = .none

        let image = try XCTUnwrap(TestImage.decodePNG(try RenderService().render(model).pngData))
        XCTAssertEqual(TestImage.pixel(of: image, x: 1, y: 1)[3], 0)
    }

    func testCustomSolidBackgroundIsExportedExactly() throws {
        let model = EditorModel.blank(store: makeIsolatedDefaults())
        model.selectCustomBackground()
        model.editableCustomBackground = .solid(0x3366CC)

        let image = try XCTUnwrap(TestImage.decodePNG(try RenderService().render(model).pngData))
        XCTAssertEqual(TestImage.pixel(of: image, x: 1, y: 1), [0x33, 0x66, 0xCC, 255])
    }

    func testCustomGradientDirections() throws {
        let model = EditorModel.blank(store: makeIsolatedDefaults())
        model.selectCustomBackground()
        let black: [Int] = [0, 0, 0], white: [Int] = [255, 255, 255]

        // Top left, top right, bottom left, bottom right; `nil` where a diagonal gradient is mid-grey.
        let expected: [CustomBackground.Direction: [[Int]?]] = [
            .diagonalDown: [black, nil, nil, white],
            .vertical: [black, black, white, white],
            .horizontal: [black, white, black, white],
            .diagonalUp: [nil, white, black, nil],
        ]
        for direction in CustomBackground.Direction.allCases {
            model.editableCustomBackground = .gradient(0x000000, 0xFFFFFF, direction: direction)
            let image = try XCTUnwrap(TestImage.decodePNG(try RenderService().render(model).pngData))
            let corners = [(1, 1), (image.width - 2, 1), (1, image.height - 2), (image.width - 2, image.height - 2)]

            for (corner, colour) in zip(corners, try XCTUnwrap(expected[direction])) {
                guard let colour else { continue }
                let pixel = TestImage.pixel(of: image, x: corner.0, y: corner.1)
                for channel in 0..<3 {
                    XCTAssertEqual(Int(pixel[channel]), colour[channel], accuracy: 16, "\(direction) at \(corner): \(pixel)")
                }
            }
        }
    }

    func testPixelationAveragesEachBlock() throws {
        // Black left half, white right half: one 4×4 block averages to mid gray.
        let image = TestImage.make(width: 4, height: 4) { context in
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 4), red: 1, green: 1, blue: 1)
            context.fill(CGRect(x: 0, y: 0, width: 2, height: 4), red: 0, green: 0, blue: 0)
        }
        let pixelated = try XCTUnwrap(Pixelator.pixelate(image, blockSize: 4))

        for (x, y) in [(0, 0), (3, 3)] {
            let pixel = TestImage.pixel(of: pixelated, x: x, y: y)
            XCTAssertEqual(Int(pixel[0]), 128, accuracy: 30, "pixel (\(x), \(y)) is gray: \(pixel)")
        }
    }
}
