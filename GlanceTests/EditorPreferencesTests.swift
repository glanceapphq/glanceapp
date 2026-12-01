import AppKit
import SwiftUI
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

    func testCustomBackgroundRoundTrip() {
        let store = makeIsolatedDefaults()
        var preferences = EditorPreferences.defaults
        preferences.background = .custom
        preferences.customBackground = .gradient(0x123456, 0xFEDCBA, direction: .diagonalUp)
        preferences.save(to: store)
        XCTAssertEqual(EditorPreferences.load(from: store), preferences)

        preferences.customBackground = .solid(0x00FF7F)
        preferences.save(to: store)
        XCTAssertEqual(EditorPreferences.load(from: store), preferences)

        // Clearing the custom colours removes them from the store.
        preferences.customBackground = nil
        preferences.save(to: store)
        XCTAssertNil(store.object(forKey: "editor.customBackground"))
        XCTAssertNil(EditorPreferences.load(from: store).customBackground)
    }

    func testHexConversion() {
        for hex: UInt32 in [0x000000, 0xFFFFFF, 0x667EEA, 0x764BA2, 0x010203, 0xFE00FF] {
            XCTAssertEqual(CustomBackground.hex(from: Color(hex: hex)), hex, String(hex, radix: 16))
        }

        // The colour panel may hand back Display P3 or grayscale colours; they're stored as sRGB.
        XCTAssertEqual(CustomBackground.hex(from: NSColor(white: 1, alpha: 1)), 0xFFFFFF)
        XCTAssertEqual(CustomBackground.hex(from: NSColor(displayP3Red: 1, green: 1, blue: 1, alpha: 1)), 0xFFFFFF)
        let p3Red = CustomBackground.hex(from: NSColor(displayP3Red: 1, green: 0, blue: 0, alpha: 1))
        XCTAssertEqual(p3Red >> 16, 0xFF, "out-of-gamut red is clamped to sRGB red")
        // Alpha is ignored: backgrounds are opaque.
        XCTAssertEqual(CustomBackground.hex(from: NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 0.2)), 0x0000FF)
    }

    func testPresetsSavedBeforeCustomBackgroundsStillLoad() {
        // A store written by 1.3: only the preset name, no custom colours.
        let store = makeIsolatedDefaults()
        for preset in CanvasBackground.presets {
            store.set(preset.rawValue, forKey: "editor.background")
            let loaded = EditorPreferences.load(from: store)
            XCTAssertEqual(loaded.background, preset)
            XCTAssertNil(loaded.customBackground)
        }
    }

    func testInvalidCustomBackgroundFallsBackToDefaults() throws {
        let invalid: [Data] = [
            Data("not json".utf8),
            Data(#"{"kind":"radial","from":0,"to":0,"direction":"vertical"}"#.utf8),
            Data(#"{"kind":"solid","from":0,"to":0,"direction":"sideways"}"#.utf8),
            Data(#"{"kind":"gradient","from":16777216,"to":0,"direction":"vertical"}"#.utf8),
            Data(#"{"kind":"gradient","from":-1,"to":0,"direction":"vertical"}"#.utf8),
            Data(#"{"kind":"solid"}"#.utf8),
        ]
        for data in invalid {
            let store = makeIsolatedDefaults()
            store.set("custom", forKey: "editor.background")
            store.set(data, forKey: "editor.customBackground")

            let loaded = EditorPreferences.load(from: store)
            XCTAssertEqual(loaded.background, .custom, String(decoding: data, as: UTF8.self))
            XCTAssertNil(loaded.customBackground, String(decoding: data, as: UTF8.self))
        }

        // A string where data is expected.
        let store = makeIsolatedDefaults()
        store.set("violet", forKey: "editor.customBackground")
        XCTAssertNil(EditorPreferences.load(from: store).customBackground)

        // With no stored colours, Custom draws Violet's.
        let model = EditorModel.blank(store: makeIsolatedDefaults())
        model.background = .custom
        XCTAssertEqual(model.editableCustomBackground, .default)
        XCTAssertEqual(CustomBackground.default, CanvasBackground.violet.preset)
    }

    func testCustomBackgroundStartsFromSelectedPresetAndIsKept() {
        let store = makeIsolatedDefaults()
        let model = EditorModel.blank(store: store)
        model.background = .mint
        model.selectCustomBackground()
        XCTAssertEqual(model.background, .custom)
        XCTAssertEqual(model.customBackground, CanvasBackground.mint.preset)

        // Switching to a preset and back keeps the picked colours.
        model.editableCustomBackground.from = 0xABCDEF
        model.editableCustomBackground.direction = .horizontal
        model.background = .sky
        model.selectCustomBackground()
        XCTAssertEqual(model.customBackground?.from, 0xABCDEF)
        XCTAssertEqual(model.customBackground?.direction, .horizontal)

        // They carry over to the next screenshot.
        let next = EditorModel.blank(store: store)
        XCTAssertEqual(next.background, .custom)
        XCTAssertEqual(next.customBackground, model.customBackground)

        // Reset goes back to Violet and forgets them.
        next.resetStyle()
        XCTAssertEqual(next.background, .violet)
        XCTAssertNil(next.customBackground)
        XCTAssertTrue(next.hasDefaultStyle)
        XCTAssertEqual(EditorPreferences.load(from: store), .defaults)
    }

    func testCustomBackgroundStartsFromVioletWhenNoneIsSelected() {
        let transparent = EditorModel.blank(store: makeIsolatedDefaults())
        transparent.background = .none
        transparent.selectCustomBackground()
        XCTAssertEqual(transparent.customBackground, .default)

        let white = EditorModel.blank(store: makeIsolatedDefaults())
        white.background = .white
        white.selectCustomBackground()
        XCTAssertEqual(white.customBackground, .solid(0xFFFFFF))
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
