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
        let blurredRects = model.blurredRects
        let spotlights = model.spotlights
        let layout = model.layout

        VStack(spacing: 0) {
            if model.windowFrame != .none {
                WindowTitleBar(style: model.windowFrame, title: model.frameTitle)
            }
            Image(decorative: screenshot.image, scale: screenshot.scale)
                .overlay {
                    if !pixelatedRects.isEmpty, let pixelated = model.pixelatedScreenshot {
                        RedactionLayer(image: pixelated, scale: screenshot.scale, rects: pixelatedRects)
                    }
                }
                .overlay {
                    if !blurredRects.isEmpty, let blurred = model.blurredScreenshot {
                        RedactionLayer(image: blurred, scale: screenshot.scale, rects: blurredRects)
                    }
                }
                .overlay {
                    // Above pixelation and blur, below the other annotations (`AnnotationLayer`).
                    if !spotlights.isEmpty {
                        SpotlightLayer(spotlights: spotlights)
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
            if model.background == .image {
                if let image = model.backgroundCGImage {
                    BackgroundImageLayer(image: image, blur: model.backgroundBlur, canvasSize: layout.size)
                }
            } else if let style = model.preferences.backgroundStyle {
                Rectangle().fill(style)
            }
        }
        .overlay {
            // Above the screenshot, its pixelation and spotlights; below the other annotations.
            // Over the whole canvas rather than on the screenshot, like `AnnotationLayer`,
            // so a highlight isn't cut off at the screenshot's edge.
            let highlights = model.highlights
            if !highlights.isEmpty {
                HighlightLayer(highlights: highlights, origin: layout.screenshotOrigin)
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

/// The background image, cover-filled into the canvas and optionally blurred.
private struct BackgroundImageLayer: View {
    let image: CGImage
    let blur: CGFloat
    let canvasSize: CGSize

    var body: some View {
        // Blurring near an edge mixes in what's beyond it. Cover-filling a canvas grown by the
        // blur radius keeps real pixels there, and `opaque` stops any transparency creeping in,
        // so edges are neither see-through nor darkened. The overflow is clipped.
        let rect = CoverFill.rect(
            imageSize: CGSize(width: image.width, height: image.height),
            canvasSize: CGSize(width: canvasSize.width + blur * 2, height: canvasSize.height + blur * 2)
        )
        Image(decorative: image, scale: 1)
            .resizable()
            .interpolation(.high)
            .frame(width: rect.width, height: rect.height)
            .blur(radius: blur, opaque: true)
            .position(x: rect.midX - blur, y: rect.midY - blur)
            .frame(width: canvasSize.width, height: canvasSize.height)
            .clipped()
    }
}
