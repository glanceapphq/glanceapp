import AppKit
import SwiftUI

/// What to drag out of the editor: the pasteboard item and the picture shown under the pointer.
struct EditorDragPayload {
    let item: ImageDragItem
    let image: NSImage
}

/// Toolbar thumbnail of the composition that drags the finished image into other apps.
///
/// Lives in the toolbar rather than on the canvas, where dragging draws annotations.
/// The thumbnail is drawn by SwiftUI; an AppKit view on top runs the drag, because
/// SwiftUI's `.onDrag` can't offer image data and a file promise in one item.
struct DragHandle: View {
    static let size = CGSize(width: 34, height: 26)

    let model: EditorModel
    /// Renders the composition when a drag starts; `nil` if it couldn't (the error is reported elsewhere).
    let makePayload: () -> EditorDragPayload?
    /// Called when a drag ends; `true` if the image was dropped somewhere.
    let onDragEnd: (Bool) -> Void

    var body: some View {
        let canvas = model.canvasSize
        let scale = min(Self.size.width / max(canvas.width, 1), Self.size.height / max(canvas.height, 1))

        CompositionView(model: model)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: canvas.width * scale, height: canvas.height * scale, alignment: .topLeading)
            .frame(width: Self.size.width, height: Self.size.height)
            .overlay {
                DragSourceRepresentable(makePayload: makePayload, onDragEnd: onDragEnd)
            }
            .help("Drag into another app, or to Finder to save a PNG")
            .accessibilityElement()
            .accessibilityLabel("Drag image")
    }
}

private struct DragSourceRepresentable: NSViewRepresentable {
    let makePayload: () -> EditorDragPayload?
    let onDragEnd: (Bool) -> Void

    func makeNSView(context: Context) -> DragSourceView {
        DragSourceView()
    }

    func updateNSView(_ view: DragSourceView, context: Context) {
        view.makePayload = makePayload
        view.onDragEnd = onDragEnd
    }
}

/// Transparent view that starts a dragging session once the mouse moves while pressed.
final class DragSourceView: NSView, NSDraggingSource {
    /// Longest side of the image shown under the pointer while dragging, in points.
    static let dragImageMaxSide: CGFloat = 160

    var makePayload: () -> EditorDragPayload? = { nil }
    var onDragEnd: (Bool) -> Void = { _ in }

    private var mouseDownEvent: NSEvent?

    // The toolbar's empty space moves the window; this view must not.
    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownEvent = event
    }

    override func mouseUp(with event: NSEvent) {
        mouseDownEvent = nil
    }

    override func mouseDragged(with event: NSEvent) {
        guard let mouseDownEvent else { return }
        // Wait for a small movement so a click doesn't render and drag.
        let start = mouseDownEvent.locationInWindow
        let location = event.locationInWindow
        guard hypot(location.x - start.x, location.y - start.y) >= 3 else { return }
        self.mouseDownEvent = nil

        guard let payload = makePayload() else { return }
        let item = NSDraggingItem(pasteboardWriter: payload.item)
        item.setDraggingFrame(dragFrame(for: payload.image.size, at: convert(start, from: nil)), contents: payload.image)
        beginDraggingSession(with: [item], event: mouseDownEvent, source: self)
    }

    // MARK: - NSDraggingSource

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        onDragEnd(operation != [])
    }

    // MARK: - Private

    /// A scaled-down frame for the drag image, centered on the point where the drag started.
    private func dragFrame(for imageSize: CGSize, at point: CGPoint) -> CGRect {
        let longest = max(imageSize.width, imageSize.height, 1)
        let scale = min(1, Self.dragImageMaxSide / longest)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height)
    }
}
