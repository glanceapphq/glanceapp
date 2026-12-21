import CoreGraphics
import Vision

/// One line of text found in an image.
nonisolated struct RecognizedLine: Equatable, Sendable {
    let text: String
    /// Where the line is, in screenshot points with a top-left origin, like annotations.
    let bounds: CGRect
}

/// All text found in an image, with each line's position kept for features that need it
/// (auto-redaction, code from a screenshot).
nonisolated struct TextRecognitionResult: Equatable, Sendable {
    /// Lines in reading order: rows top to bottom, each row left to right.
    let rows: [[RecognizedLine]]

    init(lines: [RecognizedLine]) {
        rows = Self.rows(from: lines)
    }

    var lines: [RecognizedLine] { rows.flatMap(\.self) }

    var isEmpty: Bool { rows.isEmpty }

    /// Plain text: one line per row, with the pieces of a row joined by spaces.
    var string: String {
        rows.map { $0.map(\.text).joined(separator: " ") }.joined(separator: "\n")
    }

    /// Groups lines into visual rows, so line breaks follow the layout rather than Vision's order.
    ///
    /// A line joins the current row when it overlaps the row vertically by at least half the
    /// height of the shorter of the two; this tolerates slightly tilted or mixed-size text
    /// without merging lines that are merely close together.
    static func rows(from lines: [RecognizedLine]) -> [[RecognizedLine]] {
        var rows: [[RecognizedLine]] = []
        var band = CGRect.null

        for line in lines.sorted(by: { $0.bounds.midY < $1.bounds.midY }) {
            let overlap = min(band.maxY, line.bounds.maxY) - max(band.minY, line.bounds.minY)
            if !rows.isEmpty, overlap >= min(band.height, line.bounds.height) / 2 {
                rows[rows.count - 1].append(line)
                band = band.union(line.bounds)
            } else {
                rows.append([line])
                band = line.bounds
            }
        }
        return rows.map { $0.sorted { $0.bounds.minX < $1.bounds.minX } }
    }
}

/// Recognizes text on-device with Vision. Needs no network and no entitlement.
nonisolated struct TextRecognitionService {
    /// Finds all text in `image`, whose size in points is its pixel size divided by `scale`.
    @concurrent
    func recognizeText(in image: CGImage, scale: CGFloat) async throws -> TextRecognitionResult {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true

        let observations = try await request.perform(on: image)
        let size = CGSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
        let lines = observations.compactMap { observation -> RecognizedLine? in
            guard let text = observation.topCandidates(1).first?.string, !text.isEmpty else { return nil }
            return RecognizedLine(text: text, bounds: Self.screenshotRect(fromNormalized: observation.boundingBox.cgRect, in: size))
        }
        return TextRecognitionResult(lines: lines)
    }

    /// Converts a Vision rectangle (normalized 0…1, bottom-left origin) to screenshot points
    /// (top-left origin) for an image `size` points large.
    static func screenshotRect(fromNormalized rect: CGRect, in size: CGSize) -> CGRect {
        CGRect(
            x: rect.minX * size.width,
            y: (1 - rect.maxY) * size.height,
            width: rect.width * size.width,
            height: rect.height * size.height
        )
    }
}
