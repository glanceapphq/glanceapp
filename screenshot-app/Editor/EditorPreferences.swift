import SwiftUI

/// Editor styling remembered between screenshots.
struct EditorPreferences: Equatable {
    var padding: CGFloat = 48
    var cornerRadius: CGFloat = 8
    var background: CanvasBackground = .violet
    /// Colours for `CanvasBackground.custom`; `nil` until the user first picks Custom.
    /// Kept while a preset is selected, so switching back to Custom brings them back.
    var customBackground: CustomBackground?
    var annotationColor: AnnotationColor = .red
    var aspectRatio: CanvasAspectRatio = .auto
    var windowFrame: WindowFrameStyle = .none

    static let defaults = EditorPreferences()

    private enum Key {
        static let padding = "editor.padding"
        static let cornerRadius = "editor.cornerRadius"
        static let background = "editor.background"
        /// `CustomBackground` as JSON.
        static let customBackground = "editor.customBackground"
        static let annotationColor = "editor.annotationColor"
        static let aspectRatio = "editor.aspectRatio"
        static let windowFrame = "editor.windowFrame"
    }

    /// Reads saved preferences, falling back to defaults for missing or invalid values.
    static func load(from store: UserDefaults = .standard) -> EditorPreferences {
        var preferences = EditorPreferences()
        if let padding = store.object(forKey: Key.padding) as? Double {
            preferences.padding = CGFloat(padding).clamped(to: EditorModel.paddingRange)
        }
        if let cornerRadius = store.object(forKey: Key.cornerRadius) as? Double {
            preferences.cornerRadius = CGFloat(cornerRadius).clamped(to: EditorModel.cornerRadiusRange)
        }
        if let background = store.string(forKey: Key.background).flatMap(CanvasBackground.init) {
            preferences.background = background
        }
        preferences.customBackground = store.data(forKey: Key.customBackground)
            .flatMap { try? JSONDecoder().decode(CustomBackground.self, from: $0) }
            .flatMap { $0.isValid ? $0 : nil }
        if let color = store.string(forKey: Key.annotationColor).flatMap(AnnotationColor.init) {
            preferences.annotationColor = color
        }
        if let aspectRatio = store.string(forKey: Key.aspectRatio).flatMap(CanvasAspectRatio.init) {
            preferences.aspectRatio = aspectRatio
        }
        if let windowFrame = store.string(forKey: Key.windowFrame).flatMap(WindowFrameStyle.init) {
            preferences.windowFrame = windowFrame
        }
        return preferences
    }

    /// Fill for the background, or `nil` for a transparent one.
    var backgroundStyle: AnyShapeStyle? {
        background.style(custom: customBackground)
    }

    func save(to store: UserDefaults = .standard) {
        store.set(Double(padding), forKey: Key.padding)
        store.set(Double(cornerRadius), forKey: Key.cornerRadius)
        store.set(background.rawValue, forKey: Key.background)
        if let customBackground, let data = try? JSONEncoder().encode(customBackground) {
            store.set(data, forKey: Key.customBackground)
        } else {
            store.removeObject(forKey: Key.customBackground)
        }
        store.set(annotationColor.rawValue, forKey: Key.annotationColor)
        store.set(aspectRatio.rawValue, forKey: Key.aspectRatio)
        store.set(windowFrame.rawValue, forKey: Key.windowFrame)
    }
}

extension Comparable {
    nonisolated func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
