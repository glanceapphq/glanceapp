import SwiftUI

/// Editing state for a single screenshot.
@Observable
final class EditorModel {
    static let zoomRange: ClosedRange<CGFloat> = 0.1...8
    static let paddingRange: ClosedRange<CGFloat> = 0...160
    static let cornerRadiusRange: ClosedRange<CGFloat> = 0...32
    static let blurRange: ClosedRange<CGFloat> = 0...40

    let screenshot: Screenshot

    // Styling is remembered between screenshots (see `EditorPreferences`).
    var padding: CGFloat { didSet { savePreferences() } }
    var cornerRadius: CGFloat { didSet { savePreferences() } }
    var background: CanvasBackground {
        didSet {
            savePreferences()
            updateBackgroundImage()
        }
    }
    /// Colours of the custom background; see `EditorPreferences.customBackground`.
    var customBackground: CustomBackground? { didSet { savePreferences() } }
    /// The image for `CanvasBackground.image`; see `EditorPreferences.backgroundImage`.
    /// Use `selectBackgroundImage(_:)` to show one.
    private(set) var backgroundImage: String? {
        didSet {
            savePreferences()
            updateBackgroundImage()
        }
    }
    var backgroundBlur: CGFloat { didSet { savePreferences() } }
    var annotationColor: AnnotationColor { didSet { savePreferences() } }
    var aspectRatio: CanvasAspectRatio {
        didSet {
            savePreferences()
            // The canvas can change size a lot (9:16 is much taller), so fit it again
            // the way a new screenshot opens: large canvases shrink, small ones stay at 100%.
            if aspectRatio != oldValue { requestZoomToFit(allowsUpscaling: false) }
        }
    }
    var windowFrame: WindowFrameStyle { didSet { savePreferences() } }
    /// Style for new pixelate areas. Use `selectRedactionStyle(_:)` to also restyle the selected one.
    var redactionStyle: RedactionStyle { didSet { savePreferences() } }
    /// Title shown in the window frame's title bar; empty hides it.
    /// Belongs to this image: kept in its `EditorDocument`, not remembered for the next screenshot.
    var frameTitle: String

    /// Whether a field in the inspector (e.g. the frame title) has keyboard focus,
    /// so single-key tool shortcuts don't steal its typing.
    var isTypingInInspector = false

    var activeTool: EditorTool? = .arrow

    /// Committed annotations, in drawing order.
    private(set) var annotations: [Annotation] = []
    /// The annotation currently being dragged out, not yet committed.
    private(set) var draft: Annotation?
    /// Selected annotation, shown with a selection frame and affected by delete/recolor.
    private(set) var selectedAnnotationID: UUID?

    // History holds snapshots of `annotations`, so every kind of change undoes the same way.
    private var undoStack: [[Annotation]] = []
    private var redoStack: [[Annotation]] = []
    /// In-progress move or resize of the selected annotation.
    @ObservationIgnored private var annotationDrag: AnnotationDrag?
    /// Vertical extent a highlight being drawn keeps while Shift is held; see `HighlightAnnotation.band`.
    @ObservationIgnored private var highlightBand: ClosedRange<CGFloat>?

    /// Text currently being typed, or `nil` when not editing text.
    private(set) var textEditing: TextEditingSession?

    @ObservationIgnored private var pixelatedCache: CGImage?
    @ObservationIgnored private var blurredCache: CGImage?

    /// The decoded background image while the image background is shown, loaded off the main
    /// actor so `CompositionView` never decodes. Held here, so the editor keeps drawing it
    /// even after the library drops it from its cache.
    private(set) var backgroundCGImage: CGImage?
    /// Which image `backgroundCGImage` is (or is being loaded), to skip redundant loads.
    @ObservationIgnored private var shownBackgroundImage: String?
    @ObservationIgnored private var backgroundLoad: Task<Void, Never>?
    /// Where background images are stored.
    @ObservationIgnored let backgroundLibrary: BackgroundImageLibrary
    /// Where styling is remembered.
    @ObservationIgnored private let preferencesStore: UserDefaults

    /// Canvas magnification; `1` shows the screenshot at its native point size.
    var zoom: CGFloat = 1
    /// Asks the canvas to fit itself into the visible area whenever it changes.
    private(set) var zoomToFitRequest = ZoomToFitRequest(id: 0, allowsUpscaling: false)

    /// - Parameters:
    ///   - document: Earlier edits to restore, e.g. when reopening from history;
    ///     `nil` starts with no annotations and the remembered style.
    ///   - preferencesStore: Where styling is remembered between screenshots.
    ///   - backgroundLibrary: Where background images are stored.
    init(
        screenshot: Screenshot,
        document: EditorDocument? = nil,
        preferencesStore: UserDefaults = .standard,
        backgroundLibrary: BackgroundImageLibrary = .shared
    ) {
        // A remembered image may have been removed since, e.g. when reopening an old capture.
        let preferences = (document?.preferences ?? .load(from: preferencesStore))
            .resolvingMissingImage(exists: backgroundLibrary.contains)
        self.screenshot = screenshot
        self.preferencesStore = preferencesStore
        self.backgroundLibrary = backgroundLibrary
        self.padding = preferences.padding
        self.cornerRadius = preferences.cornerRadius
        self.background = preferences.background
        self.customBackground = preferences.customBackground
        self.backgroundImage = preferences.backgroundImage
        self.backgroundBlur = preferences.backgroundBlur
        self.annotationColor = preferences.annotationColor
        self.aspectRatio = preferences.aspectRatio
        self.windowFrame = preferences.windowFrame
        self.redactionStyle = preferences.redactionStyle
        self.frameTitle = document?.frameTitle ?? ""
        self.annotations = document?.annotations ?? []
        updateBackgroundImage()
    }

    /// Current edits, for reopening the screenshot later.
    var document: EditorDocument {
        EditorDocument(annotations: annotations, preferences: preferences, frameTitle: frameTitle)
    }

    var preferences: EditorPreferences {
        EditorPreferences(
            padding: padding,
            cornerRadius: cornerRadius,
            background: background,
            customBackground: customBackground,
            backgroundImage: backgroundImage,
            backgroundBlur: backgroundBlur,
            annotationColor: annotationColor,
            aspectRatio: aspectRatio,
            windowFrame: windowFrame,
            redactionStyle: redactionStyle
        )
    }

    var hasDefaultStyle: Bool { preferences == .defaults }

    /// Restores default styling (and saves it as the new preference).
    func resetStyle() {
        let defaults = EditorPreferences.defaults
        padding = defaults.padding
        cornerRadius = defaults.cornerRadius
        background = defaults.background
        customBackground = defaults.customBackground
        backgroundImage = defaults.backgroundImage
        backgroundBlur = defaults.backgroundBlur
        annotationColor = defaults.annotationColor
        aspectRatio = defaults.aspectRatio
        windowFrame = defaults.windowFrame
        redactionStyle = defaults.redactionStyle
    }

    /// Switches to the custom background. The first time, its colours start from the
    /// selected preset (or Violet's, for None), so it begins from something good-looking.
    func selectCustomBackground() {
        if customBackground == nil {
            customBackground = background.preset ?? .default
        }
        background = .custom
    }

    /// The custom colours being edited, starting from the defaults if none were picked yet.
    var editableCustomBackground: CustomBackground {
        get { customBackground ?? .default }
        set { customBackground = newValue }
    }

    // MARK: Background image

    /// Copies the image at `url` into the background library and shows it.
    func chooseBackgroundImage(contentsOf url: URL) async throws {
        let name = try await backgroundLibrary.add(contentsOf: url)
        selectBackgroundImage(name)
    }

    /// Shows one of the library's images as the background.
    func selectBackgroundImage(_ name: String) {
        guard backgroundLibrary.contains(name) else { return }
        backgroundImage = name
        background = .image
    }

    /// Deletes an image from the library. If it's the current background, Violet takes its place.
    func removeBackgroundImage(_ name: String) {
        backgroundLibrary.remove(name)
        guard backgroundImage == name else { return }
        backgroundImage = nil
        if background == .image {
            background = EditorPreferences.defaults.background
        }
    }

    /// Makes sure the background image is decoded, for exporting before it finished loading.
    func loadBackgroundImageNow() {
        guard backgroundCGImage == nil, background == .image, let name = backgroundImage else { return }
        backgroundCGImage = backgroundLibrary.loadImageNow(named: name)
    }

    /// Loads (or releases) the decoded image whenever the image background is selected or changes.
    private func updateBackgroundImage() {
        let name = background == .image ? backgroundImage : nil
        guard name != shownBackgroundImage else { return }
        shownBackgroundImage = name
        backgroundLoad?.cancel()
        backgroundLoad = nil

        guard let name else {
            backgroundCGImage = nil
            return
        }
        if let cached = backgroundLibrary.cachedImage(named: name) {
            backgroundCGImage = cached
            return
        }
        backgroundCGImage = nil
        backgroundLoad = Task { [weak self, backgroundLibrary] in
            let image = await backgroundLibrary.loadImage(named: name)
            guard let self, !Task.isCancelled, shownBackgroundImage == name else { return }
            if let image {
                backgroundCGImage = image
            } else {
                // Deleted or damaged behind our back: fall back like a missing file.
                removeBackgroundImage(name)
            }
        }
    }

    private func savePreferences() {
        preferences.save(to: preferencesStore)
    }

    /// Canvas size and screenshot position for the current padding, aspect ratio and window frame.
    var layout: CanvasLayout {
        CanvasLayout(
            screenshotSize: screenshot.size,
            padding: padding,
            aspectRatio: aspectRatio,
            titleBarHeight: windowFrame.titleBarHeight,
            scale: screenshot.scale
        )
    }

    /// Size of the full composition (screenshot, padding and any extra background for the aspect ratio) in points.
    var canvasSize: CGSize { layout.size }

    /// Top-left corner of the screenshot on the canvas. Use it, not `padding`, to convert between
    /// canvas and screenshot space: with an aspect ratio the screenshot is offset by more than the padding.
    var screenshotOrigin: CGPoint { layout.screenshotOrigin }

    // MARK: Annotations

    /// Committed annotations plus the one being drawn, minus text being re-edited
    /// (the text field shows it instead).
    var visibleAnnotations: [Annotation] {
        let editingID = textEditing?.annotationID
        return annotations.filter { $0.id != editingID } + [draft].compactMap { $0 }
    }

    /// Areas to pixelate, in screenshot space.
    var pixelatedRects: [CGRect] { redactedRects(.pixelate) }

    /// Areas to blur, in screenshot space.
    var blurredRects: [CGRect] { redactedRects(.blur) }

    private func redactedRects(_ style: RedactionStyle) -> [CGRect] {
        visibleAnnotations.compactMap {
            if case .pixelate(let pixelate) = $0, pixelate.style == style { pixelate.rect } else { nil }
        }
    }

    /// Highlights, in drawing order.
    var highlights: [HighlightAnnotation] {
        visibleAnnotations.compactMap {
            if case .highlight(let highlight) = $0 { highlight } else { nil }
        }
    }

    /// Areas left bright while the rest of the screenshot is dimmed.
    var spotlights: [SpotlightAnnotation] {
        visibleAnnotations.compactMap {
            if case .spotlight(let spotlight) = $0 { spotlight } else { nil }
        }
    }

    /// Pixelated copy of the screenshot, created on first use.
    var pixelatedScreenshot: CGImage? {
        if pixelatedCache == nil {
            pixelatedCache = Pixelator.pixelate(screenshot.image, blockSize: 12 * screenshot.scale)
        }
        return pixelatedCache
    }

    /// Blurred copy of the screenshot, created on first use. The radius matches the pixelation
    /// block size, strong enough that text is unreadable at normal sizes.
    var blurredScreenshot: CGImage? {
        if blurredCache == nil {
            blurredCache = Blurrer.blur(screenshot.image, radius: 12 * screenshot.scale)
        }
        return blurredCache
    }

    /// Whether the toolbar offers the redaction style instead of colours: while drawing with the
    /// Pixelate tool, or when a pixelate area is selected. Pixelate areas have no colour.
    var showsRedactionStyle: Bool {
        if let selected = selectedAnnotation {
            if case .pixelate = selected { return true }
            return false
        }
        return activeTool == .pixelate
    }

    /// The style the toolbar shows as chosen: the selected area's, otherwise the one for new areas.
    var displayedRedactionStyle: RedactionStyle {
        if case .pixelate(let pixelate) = selectedAnnotation { return pixelate.style }
        return redactionStyle
    }

    var isEditingText: Bool { textEditing != nil }
    var canUndo: Bool { !undoStack.isEmpty && !isEditingText }
    var canRedo: Bool { !redoStack.isEmpty && !isEditingText }

    /// Where the canvas should show its text field, in canvas space.
    var textFieldRequest: CanvasTextFieldRequest? {
        let origin = screenshotOrigin
        return textEditing.map {
            CanvasTextFieldRequest(
                id: $0.id,
                origin: CGPoint(x: $0.origin.x + origin.x, y: $0.origin.y + origin.y),
                text: $0.text,
                fontSize: $0.fontSize
            )
        }
    }

    /// Color of the text being typed.
    var textEditingColor: AnnotationColor {
        textEditing?.color ?? annotationColor
    }

    var selectedAnnotation: Annotation? {
        annotations.first { $0.id == selectedAnnotationID }
    }

    var hasSelection: Bool { selectedAnnotation != nil }

    /// Gap between an annotation and its selection frame; constant on screen at any zoom.
    var selectionOutset: CGFloat { 4 / max(zoom, 0.01) }

    /// Selection frame around the selected annotation in screenshot space, or `nil`
    /// for arrows and lines, which show only their endpoint handles.
    var selectionFrame: CGRect? {
        guard let annotation = selectedAnnotation else { return nil }
        if annotation.endpoints != nil { return nil }
        return annotation.bounds.insetBy(dx: -selectionOutset, dy: -selectionOutset)
    }

    /// Resize handles of the selected annotation and where they are, in screenshot space.
    var selectionHandles: [(handle: AnnotationHandle, point: CGPoint)] {
        guard let annotation = selectedAnnotation else { return [] }
        if let endpoints = annotation.endpoints {
            return [(.start, endpoints.start), (.end, endpoints.end)]
        }
        guard let frame = selectionFrame else { return [] }
        return annotation.handles.map { ($0, frame.point(for: $0)) }
    }
    /// Whether annotations changed since the editor opened.
    private(set) var hasAnnotationChanges = false

    /// Applies a mouse interaction on the canvas.
    ///
    /// Dragging a handle of the selected annotation resizes it. Pressing on an existing
    /// annotation selects it and dragging moves it; double-clicking text edits it.
    /// Pressing on empty space clears the selection and uses the active tool.
    func handleCanvasDrag(_ drag: CanvasDrag) {
        switch drag {
        case let .began(location, clickCount):
            let point = toScreenshotSpace(location)
            if let selected = selectedAnnotation, let handle = handle(at: point) {
                annotationDrag = AnnotationDrag(original: selected, handle: handle, start: point, snapshot: annotations)
                return
            }
            if let hit = annotation(at: point) {
                if clickCount >= 2, case .text(let text) = hit {
                    beginEditing(text)
                    return
                }
                selectedAnnotationID = hit.id
                annotationDrag = AnnotationDrag(original: hit, handle: nil, start: point, snapshot: annotations)
                return
            }
            selectedAnnotationID = nil

            switch activeTool {
            case .counter:
                addAnnotation(.counter(CounterAnnotation(center: point, number: nextCounterNumber, color: annotationColor)))
            case .text:
                textEditing = TextEditingSession(origin: point, color: annotationColor)
            case .pen:
                // Starts as a dot, so a click without a drag still draws something.
                draft = .pen(PenAnnotation(points: [point], color: annotationColor))
            case .arrow, .line, .rectangle, .ellipse, .highlighter, .pixelate, .spotlight, nil:
                break
            }

        case let .changed(start, location, isConstrained):
            if annotationDrag != nil {
                dragSelection(to: toScreenshotSpace(location), isConstrained: isConstrained)
                return
            }

            let start = toScreenshotSpace(start)
            let end = toScreenshotSpace(location)
            switch activeTool {
            case .arrow:
                let end = isConstrained ? ArrowAnnotation.snappedEnd(from: start, to: end) : end
                draft = .arrow(ArrowAnnotation(start: start, end: end, color: annotationColor))
            case .line:
                let end = isConstrained ? ArrowAnnotation.snappedEnd(from: start, to: end) : end
                draft = .line(LineAnnotation(start: start, end: end, color: annotationColor))
            case .rectangle:
                draft = .rectangle(RectangleAnnotation(rect: CGRect(corner: start, to: end, square: isConstrained), color: annotationColor))
            case .ellipse:
                draft = .ellipse(EllipseAnnotation(rect: CGRect(corner: start, to: end, square: isConstrained), color: annotationColor))
            case .pen:
                var pen: PenAnnotation
                if case .pen(let drawn) = draft { pen = drawn } else { pen = PenAnnotation(points: [start], color: annotationColor) }
                // Every event is kept until the stroke ends (then it's simplified), except repeats,
                // e.g. from pressing Shift without moving.
                if pen.points.last != end {
                    pen.points.append(end)
                    draft = .pen(pen)
                }
            case .highlighter:
                // Shift locks the band where it is when pressed; releasing it frees the height again.
                if isConstrained {
                    // From the previous draft, not this event: the pointer may already have moved.
                    var drawn: CGRect?
                    if case .highlight(let highlight) = draft { drawn = highlight.rect }
                    highlightBand = highlightBand ?? HighlightAnnotation.band(drawn: drawn, start: start)
                } else {
                    highlightBand = nil
                }
                let rect = HighlightAnnotation.rect(from: start, to: end, band: highlightBand)
                draft = .highlight(HighlightAnnotation(rect: rect, color: annotationColor))
            case .pixelate:
                draft = .pixelate(PixelateAnnotation(rect: CGRect(corner: start, to: end, square: isConstrained), style: redactionStyle))
            case .spotlight:
                draft = .spotlight(SpotlightAnnotation(rect: CGRect(corner: start, to: end, square: isConstrained)))
            case .text, .counter, nil:
                break
            }

        case .ended:
            if let annotationDrag {
                self.annotationDrag = nil
                if annotationDrag.didChange {
                    recordHistory(annotationDrag.snapshot)
                }
                return
            }

            if case .pen(var pen) = draft {
                pen.points = PenAnnotation.simplified(pen.points, tolerance: PenAnnotation.simplificationTolerance / zoom)
                draft = .pen(pen)
            }
            if let draft, Self.isLargeEnough(draft) {
                addAnnotation(draft)
            }
            draft = nil
            highlightBand = nil
        }
    }

    /// Finishes text editing. New text is added unless it's blank; edited text is
    /// updated, or deleted when cleared.
    func commitText(_ text: String) {
        guard let session = textEditing else { return }
        textEditing = nil

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)

        guard let id = session.annotationID else {
            guard !trimmed.isEmpty else { return }
            addAnnotation(.text(TextAnnotation(origin: session.origin, text: trimmed, color: session.color, fontSize: session.fontSize)))
            return
        }

        guard let index = annotations.firstIndex(where: { $0.id == id }), case .text(var edited) = annotations[index] else { return }
        if trimmed.isEmpty {
            change { $0.remove(at: index) }
            return
        }

        selectedAnnotationID = id
        guard trimmed != edited.text || session.color != edited.color else { return }
        edited.text = trimmed
        edited.color = session.color
        change { $0[index] = .text(edited) }
    }

    func addAnnotation(_ annotation: Annotation) {
        change { $0.append(annotation) }
    }

    /// Adds a pixelate area over each of `rects` as one undo step, for Hide Sensitive Data.
    ///
    /// Always pixelates, whatever `redactionStyle` is, because these are secrets. Skips rects
    /// already inside a pixelate or blur area (or inside another of `rects`), so running it
    /// again adds nothing. Returns how many areas were added.
    @discardableResult
    func hideAreas(_ rects: [CGRect]) -> Int {
        var hidden = annotations.compactMap { annotation -> CGRect? in
            if case .pixelate(let pixelate) = annotation { pixelate.rect.standardized } else { nil }
        }
        var added: [CGRect] = []
        // Largest first, so a small rect inside a bigger new one is skipped rather than kept.
        for rect in rects.map(\.standardized).sorted(by: { $0.width * $0.height > $1.width * $1.height }) {
            // Half a point of slack absorbs rounding from earlier runs.
            guard !rect.isEmpty, !hidden.contains(where: { $0.insetBy(dx: -0.5, dy: -0.5).contains(rect) }) else { continue }
            added.append(rect)
            hidden.append(rect)
        }
        guard !added.isEmpty else { return 0 }
        change { annotations in
            annotations.append(contentsOf: added.map { .pixelate(PixelateAnnotation(rect: $0, style: .pixelate)) })
        }
        return added.count
    }

    func deleteSelection() {
        guard let id = selectedAnnotation?.id else { return }
        change { $0.removeAll { $0.id == id } }
        selectedAnnotationID = nil
    }

    func clearSelection() {
        selectedAnnotationID = nil
    }

    /// Sets the color for new annotations and recolors the selected one.
    func selectColor(_ color: AnnotationColor) {
        annotationColor = color
        textEditing?.color = color

        guard let selected = selectedAnnotation,
              let recolored = selected.recolored(color),
              let index = annotations.firstIndex(where: { $0.id == selected.id })
        else { return }
        change { $0[index] = recolored }
    }

    /// Sets the style for new pixelate areas and restyles the selected one, like `selectColor(_:)`.
    func selectRedactionStyle(_ style: RedactionStyle) {
        redactionStyle = style

        guard let selected = selectedAnnotation,
              case .pixelate(let pixelate) = selected, pixelate.style != style,
              let restyled = selected.restyled(style),
              let index = annotations.firstIndex(where: { $0.id == selected.id })
        else { return }
        change { $0[index] = restyled }
    }

    func undo() {
        guard canUndo, let previous = undoStack.popLast() else { return }
        redoStack.append(annotations)
        annotations = previous
        selectedAnnotationID = nil
    }

    func redo() {
        guard canRedo, let next = redoStack.popLast() else { return }
        undoStack.append(annotations)
        annotations = next
        selectedAnnotationID = nil
    }

    /// Applies an undoable change to `annotations`.
    private func change(_ body: (inout [Annotation]) -> Void) {
        recordHistory(annotations)
        body(&annotations)
    }

    private func recordHistory(_ snapshot: [Annotation]) {
        undoStack.append(snapshot)
        redoStack.removeAll()
        hasAnnotationChanges = true
    }

    /// Starts editing an existing text annotation in place.
    private func beginEditing(_ text: TextAnnotation) {
        selectedAnnotationID = nil
        textEditing = TextEditingSession(origin: text.origin, text: text.text, color: text.color, fontSize: text.fontSize, annotationID: text.id)
    }

    /// Handle of the selected annotation under `point`. Hit size stays constant on screen.
    private func handle(at point: CGPoint) -> AnnotationHandle? {
        let radius = 7 / zoom
        return selectionHandles
            .filter { hypot($0.point.x - point.x, $0.point.y - point.y) <= radius }
            .min { hypot($0.point.x - point.x, $0.point.y - point.y) < hypot($1.point.x - point.x, $1.point.y - point.y) }?
            .handle
    }

    /// Topmost annotation under `point`, in the order they appear on the canvas: by drawing layer
    /// first (an arrow over a spotlight wins whichever was added first), then the newest.
    /// Hit slack stays constant on screen regardless of zoom.
    private func annotation(at point: CGPoint) -> Annotation? {
        let tolerance = 6 / zoom
        // Without a tool, clicking inside area shapes selects them too.
        let includeInterior = activeTool == nil
        return annotations.enumerated()
            .filter { $0.element.contains(point, tolerance: tolerance, includeInterior: includeInterior) }
            .max { ($0.element.drawingLayer, $0.offset) < ($1.element.drawingLayer, $1.offset) }?
            .element
    }

    /// Moves the dragged annotation, or resizes it when a handle is being dragged.
    /// `isConstrained` locks moves to an axis and constrains resizing (see `Annotation.resized`).
    private func dragSelection(to point: CGPoint, isConstrained: Bool) {
        guard var drag = annotationDrag, let index = annotations.firstIndex(where: { $0.id == drag.original.id }) else { return }

        var offset = CGSize(width: point.x - drag.start.x, height: point.y - drag.start.y)

        // Live update without history; the whole drag is recorded once when it ends.
        if let handle = drag.handle {
            annotations[index] = drag.original.resized(handle, by: offset, constrained: isConstrained)
        } else {
            if isConstrained {
                if abs(offset.width) > abs(offset.height) { offset.height = 0 } else { offset.width = 0 }
            }
            annotations[index] = drag.original.offset(by: offset)
        }
        drag.didChange = drag.didChange || offset != .zero
        annotationDrag = drag
    }

    private var nextCounterNumber: Int {
        let numbers = annotations.compactMap {
            if case .counter(let counter) = $0 { counter.number } else { nil }
        }
        return (numbers.max() ?? 0) + 1
    }

    /// Filters out clicks and tiny accidental drags.
    private static func isLargeEnough(_ annotation: Annotation) -> Bool {
        switch annotation {
        case .arrow(let arrow): arrow.length >= 4
        case .line(let line): line.length >= 4
        case .rectangle(let rectangle): rectangle.rect.width >= 4 && rectangle.rect.height >= 4
        case .ellipse(let ellipse): ellipse.rect.width >= 4 && ellipse.rect.height >= 4
        case .highlight(let highlight): highlight.rect.width >= 4 && highlight.rect.height >= 4
        case .pixelate(let pixelate): pixelate.rect.width >= 4 && pixelate.rect.height >= 4
        case .spotlight(let spotlight): spotlight.rect.width >= 4 && spotlight.rect.height >= 4
        case .pen, .text, .counter: true
        }
    }

    // MARK: Zoom

    func zoomIn() { setZoom(zoom * 1.25) }
    func zoomOut() { setZoom(zoom / 1.25) }
    func zoomToActualSize() { setZoom(1) }
    func zoomToFit() { requestZoomToFit(allowsUpscaling: true) }

    /// Canvas points → screenshot points (annotations are stored relative to the screenshot).
    private func toScreenshotSpace(_ point: CGPoint) -> CGPoint {
        let origin = screenshotOrigin
        return CGPoint(x: point.x - origin.x, y: point.y - origin.y)
    }

    private func requestZoomToFit(allowsUpscaling: Bool) {
        zoomToFitRequest = ZoomToFitRequest(id: zoomToFitRequest.id + 1, allowsUpscaling: allowsUpscaling)
    }

    private func setZoom(_ value: CGFloat) {
        zoom = value.clamped(to: Self.zoomRange)
    }
}

/// Annotations and style of an edited screenshot.
struct EditorDocument {
    var annotations: [Annotation]
    var preferences: EditorPreferences
    /// Title in the window frame; per image, so it lives here rather than in `preferences`.
    var frameTitle: String = ""
}

/// A request for the canvas to fit itself into the visible area.
struct ZoomToFitRequest: Equatable {
    /// Grows with each request, so asking twice in a row still triggers a second fit.
    let id: Int
    /// Whether small canvases may be zoomed past 100%: yes for Zoom to Fit (⌘0),
    /// no for automatic fits, so small captures stay at actual size.
    let allowsUpscaling: Bool
}

/// Dragging an existing annotation: moving it, or resizing it by one of its handles.
private struct AnnotationDrag {
    /// The annotation as it was when the drag started.
    let original: Annotation
    /// The handle being dragged, or `nil` when moving.
    let handle: AnnotationHandle?
    /// Where the drag started, in screenshot space.
    let start: CGPoint
    /// Annotations before the drag, recorded for undo if it actually changes something.
    let snapshot: [Annotation]
    var didChange = false
}

/// One text-typing session: each click with the text tool starts a new one, and
/// double-clicking existing text starts one that edits it.
struct TextEditingSession {
    let id = UUID()
    /// Top-left of the text, in screenshot space.
    let origin: CGPoint
    /// Text the field starts with.
    var text = ""
    var color: AnnotationColor
    var fontSize = TextAnnotation.defaultFontSize
    /// The text annotation being edited, or `nil` for new text.
    var annotationID: UUID?
}
