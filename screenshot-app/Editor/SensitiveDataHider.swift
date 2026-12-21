import CoreGraphics
import Foundation

/// Hide Sensitive Data: finds emails, phone numbers, card numbers and keys in the screenshot
/// on-device and covers each one with a regular pixelate area the user can still adjust.
struct SensitiveDataHider {
    /// `UserDefaults` key for "Hide sensitive data in new captures" (off by default).
    static let hidesInNewCapturesKey = "hidesSensitiveDataInNewCaptures"
    /// Room around each match, so the edges of glyphs are covered too.
    static let padding: CGFloat = 2

    private let recognition = TextRecognitionService()

    /// What one run did.
    struct Outcome: Equatable {
        /// Matches found in the screenshot, including ones already hidden.
        let found: Int
        /// Pixelate areas added.
        let hidden: Int
    }

    /// Reads the original screenshot, not the composition: areas live in screenshot
    /// coordinates, and areas the user already drew are skipped by `EditorModel.hideAreas(_:)`.
    func hideSensitiveData(in model: EditorModel) async throws -> Outcome {
        let screenshot = model.screenshot
        let text = try await recognition.recognizeText(in: screenshot.image, scale: screenshot.scale, usesLanguageCorrection: false)
        let rects = Self.areas(for: text.lines, in: screenshot.size)
        // Don't change an editor that closed while recognition ran.
        try Task.checkCancellation()
        return Outcome(found: rects.count, hidden: model.hideAreas(rects))
    }

    /// The area to hide for each sensitive match in `lines`: just the match, not its whole line,
    /// padded and kept inside a screenshot `size` points large.
    static func areas(for lines: [RecognizedLine], in size: CGSize, detector: SensitiveDataDetector = SensitiveDataDetector()) -> [CGRect] {
        let screenshotBounds = CGRect(origin: .zero, size: size)
        return lines.flatMap { line in
            detector.matches(in: line.text).compactMap { match -> CGRect? in
                let rect = line.bounds(of: match.range)
                    .insetBy(dx: -padding, dy: -padding)
                    .intersection(screenshotBounds)
                return rect.isNull || rect.isEmpty ? nil : rect
            }
        }
    }

    /// "Hidden 4 items", "Hidden 1 item", "Already hidden" or "Nothing sensitive found".
    static func message(for outcome: Outcome) -> String {
        switch (outcome.found, outcome.hidden) {
        case (0, _): "Nothing sensitive found"
        case (_, 0): "Already hidden"
        case (_, 1): "Hidden 1 item"
        case (_, let count): "Hidden \(count) items"
        }
    }

    static func systemImage(for outcome: Outcome) -> String {
        outcome.hidden > 0 ? "eye.slash" : "checkmark.shield"
    }
}
