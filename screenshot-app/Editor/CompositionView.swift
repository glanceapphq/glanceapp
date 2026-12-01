import SwiftUI

/// The final image: background, padding (plus any extra space for the aspect ratio), the screenshot
/// (in an optional window frame) with rounded corners and a soft shadow, and annotations.
///
/// Drawn at 1 point = 1 screenshot point. The editor shows it inside a zoomable
/// scroll view, and export renders the very same view, so what you see is what you get.
struct CompositionView: View {
    let model: EditorModel

    var body: some View {
        let screenshot = model.screenshot
        let pixelatedRects = model.pixelatedRects
        let layout = model.layout

        VStack(spacing: 0) {
            if model.windowFrame != .none {
                WindowTitleBar(style: model.windowFrame, title: model.frameTitle)
            }
            Image(decorative: screenshot.image, scale: screenshot.scale)
                .overlay {
                    if !pixelatedRects.isEmpty, let pixelated = model.pixelatedScreenshot {
                        PixelationLayer(pixelatedImage: pixelated, scale: screenshot.scale, rects: pixelatedRects)
                    }
                }
        }
        .frame(width: layout.frameRect.width, height: layout.frameRect.height)
        // One clip for bar and screenshot: outer corners rounded, the join between them square.
        .clipShape(.rect(cornerRadius: model.cornerRadius))
        // Flatten first: `.shadow` otherwise shadows each layer separately, including the pixelation overlay.
        .compositingGroup()
        .shadow(color: .black.opacity(0.3), radius: 20, x: 0, y: 10)
        // Place the frame at its origin rather than padding it equally on all sides:
        // with an aspect ratio, the extra background makes the margins uneven.
        .padding(.leading, layout.frameRect.minX)
        .padding(.top, layout.frameRect.minY)
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .background {
            if let style = model.preferences.backgroundStyle {
                Rectangle().fill(style)
            }
        }
        .overlay {
            AnnotationLayer(
                annotations: model.visibleAnnotations,
                origin: layout.screenshotOrigin
            )
        }
        .clipped()
    }
}
