import XCTest
@testable import Glance

@MainActor
final class EditorPreferencesTests: XCTestCase {
    func testEmptyStoreGivesDefaults() {
        XCTAssertEqual(EditorPreferences.load(from: makeIsolatedDefaults()), .defaults)
    }

    func testRoundTrip() {
        let store = makeIsolatedDefaults()
        let preferences = EditorPreferences(padding: 72, cornerRadius: 0, background: .mint, annotationColor: .blue, aspectRatio: .story, windowFrame: .dark)
        preferences.save(to: store)
        XCTAssertEqual(EditorPreferences.load(from: store), preferences)
    }

    func testOutOfRangeAndInvalidValues() {
        let store = makeIsolatedDefaults()
        store.set(999.0, forKey: "editor.padding")
        store.set("bogus", forKey: "editor.background")
        store.set("3:2", forKey: "editor.aspectRatio")
        store.set("sepia", forKey: "editor.windowFrame")

        let loaded = EditorPreferences.load(from: store)
        XCTAssertEqual(loaded.padding, EditorModel.paddingRange.upperBound)
        XCTAssertEqual(loaded.background, EditorPreferences.defaults.background)
        XCTAssertEqual(loaded.aspectRatio, .auto)
        XCTAssertEqual(loaded.windowFrame, .none)
    }

    func testEditorRemembersStyleChanges() {
        let store = makeIsolatedDefaults()
        let model = EditorModel.blank(store: store)
        model.background = .rose
        model.padding = 20
        model.aspectRatio = .square
        model.windowFrame = .light

        let next = EditorModel.blank(store: store)
        XCTAssertEqual(next.background, .rose)
        XCTAssertEqual(next.padding, 20)
        XCTAssertEqual(next.aspectRatio, .square)
        XCTAssertEqual(next.windowFrame, .light)

        next.resetStyle()
        XCTAssertEqual(next.windowFrame, .none)
        XCTAssertEqual(EditorPreferences.load(from: store), .defaults)
    }

    func testFrameTitleBelongsToTheImage() {
        let store = makeIsolatedDefaults()
        let model = EditorModel.blank(store: store)
        model.windowFrame = .dark
        model.frameTitle = "MessageEntity.swift"

        // A new screenshot keeps the frame style but not the title.
        let next = EditorModel.blank(store: store)
        XCTAssertEqual(next.windowFrame, .dark)
        XCTAssertEqual(next.frameTitle, "")

        // Reopening from Recent Captures restores both, even after the style changed since.
        next.windowFrame = .none
        let reopened = EditorModel(screenshot: model.screenshot, document: model.document, preferencesStore: store)
        XCTAssertEqual(reopened.windowFrame, .dark)
        XCTAssertEqual(reopened.frameTitle, "MessageEntity.swift")

        // Resetting the style keeps the image's title.
        reopened.resetStyle()
        XCTAssertEqual(reopened.frameTitle, "MessageEntity.swift")
    }
}
