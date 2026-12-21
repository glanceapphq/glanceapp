import AppKit

/// Copies the text in an image to the clipboard and confirms it in the HUD:
/// shared by Capture Text and the editor's Copy Text.
struct TextCopier {
    private let recognition = TextRecognitionService()

    /// Recognizes the text in `image` (`scale` pixels per point) and copies it as plain text.
    /// The clipboard is left alone when no text is found.
    func copyText(in image: CGImage, scale: CGFloat) async throws {
        let text = try await recognition.recognizeText(in: image, scale: scale)
        if !text.isEmpty {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(text.string, forType: .string)
        }
        ResultHUD.shared.show(Self.message(for: text), systemImage: text.isEmpty ? "text.magnifyingglass" : "doc.on.clipboard")
    }

    /// "Copied 3 lines", "Copied 1 line" or "No text found".
    static func message(for text: TextRecognitionResult) -> String {
        switch text.rows.count {
        case 0: "No text found"
        case 1: "Copied 1 line"
        case let count: "Copied \(count) lines"
        }
    }
}
