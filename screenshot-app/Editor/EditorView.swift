import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Callbacks from the editor UI to its window controller.
struct EditorActions {
    let close: () -> Void
    let copy: () -> Void
    let save: () -> Void
    var copyText: () -> Void = {}
    var hideSensitiveData: () -> Void = {}
    var pin: () -> Void = {}
}

/// Root view of the editor window: toolbar, zoomable canvas and inspector.
struct EditorView: View {
    static let toolbarHeight: CGFloat = 44
    static let inspectorWidth: CGFloat = 220
    static let cornerRadius: CGFloat = 12

    @Bindable var model: EditorModel
    let actions: EditorActions

    var body: some View {
        VStack(spacing: 0) {
            EditorToolbar(model: model, actions: actions)
            Divider()
            HStack(spacing: 0) {
                CanvasScrollView(
                    canvasSize: model.canvasSize,
                    zoom: $model.zoom,
                    zoomToFitRequest: model.zoomToFitRequest,
                    // Always capture the mouse so annotations can be selected even without a tool.
                    cursor: model.activeTool?.cursor ?? .arrow,
                    cursorRects: handleCursorRects,
                    onDrag: model.handleCanvasDrag,
                    textField: model.textFieldRequest,
                    textColor: NSColor(model.textEditingColor.color),
                    onTextCommit: model.commitText
                ) {
                    CompositionView(model: model)
                        .overlay(alignment: .topLeading) {
                            SelectionFrame(model: model)
                        }
                }
                Divider()
                EditorInspector(model: model)
                    .frame(width: Self.inspectorWidth)
            }
        }
        .clipShape(.rect(cornerRadius: Self.cornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Self.cornerRadius)
                .strokeBorder(.separator)
        }
    }

    /// Resize cursors over the selected annotation's handles, in canvas space.
    private var handleCursorRects: [CanvasCursorRect] {
        let size = 14 / max(model.zoom, 0.01)
        let origin = model.screenshotOrigin
        return model.selectionHandles.map { handle, point in
            CanvasCursorRect(
                rect: CGRect(x: point.x + origin.x - size / 2, y: point.y + origin.y - size / 2, width: size, height: size),
                cursor: handle.cursor
            )
        }
    }
}

struct EditorToolbar: View {
    let model: EditorModel
    let actions: EditorActions

    var body: some View {
        HStack(spacing: 12) {
            Button(action: actions.close) {
                Image(systemName: "xmark")
            }
            .keyboardShortcut(unlessEditingText(KeyboardShortcut("w", modifiers: .command)))
            .help("Close (⌘W)")
            // Esc only clears the selection. It deliberately never closes the editor,
            // so a stray key press can't throw away work.
            .background {
                Button("Deselect", action: model.clearSelection)
                    .keyboardShortcut(unlessEditingText(.cancelAction))
                    .opacity(0)
                    .accessibilityHidden(true)
            }

            Divider().frame(height: 20)

            HStack(spacing: 2) {
                ForEach(EditorTool.allCases) { tool in
                    ToolButton(systemImage: tool.systemImage, isSelected: model.activeTool == tool) {
                        model.activeTool = model.activeTool == tool ? nil : tool
                    }
                    .keyboardShortcut(unlessEditingText(KeyboardShortcut(KeyEquivalent(tool.shortcutKey), modifiers: [])))
                    .help("\(tool.title) (\(tool.shortcutKey.uppercased()))")
                }
            }

            // Pixelate areas have no colour, so their style takes the colours' place.
            // The dots stay in the layout (hidden) so the toolbar doesn't shift.
            let showsRedactionStyle = model.showsRedactionStyle
            HStack(spacing: 6) {
                ForEach(AnnotationColor.allCases) { color in
                    ColorDot(color: color, isSelected: model.annotationColor == color) {
                        model.selectColor(color)
                    }
                }
            }
            .opacity(showsRedactionStyle ? 0 : 1)
            .disabled(showsRedactionStyle)
            .accessibilityHidden(showsRedactionStyle)
            .overlay {
                if showsRedactionStyle {
                    ChipPicker(
                        selection: Binding(get: { model.displayedRedactionStyle }, set: { model.selectRedactionStyle($0) }),
                        title: \.title,
                        help: \.help
                    )
                }
            }

            Divider().frame(height: 20)

            Button(action: model.undo) {
                Image(systemName: "arrow.uturn.backward")
            }
            .keyboardShortcut(unlessEditingText(KeyboardShortcut("z", modifiers: .command)))
            .disabled(!model.canUndo)
            .help("Undo (⌘Z)")

            Button(action: model.redo) {
                Image(systemName: "arrow.uturn.forward")
            }
            .keyboardShortcut(unlessEditingText(KeyboardShortcut("z", modifiers: [.command, .shift])))
            .disabled(!model.canRedo)
            .help("Redo (⇧⌘Z)")

            Button(action: model.deleteSelection) {
                Image(systemName: "trash")
            }
            .keyboardShortcut(unlessEditingText(KeyboardShortcut(.delete, modifiers: [])))
            .disabled(!model.hasSelection)
            .help("Delete Selected Annotation (⌫)")

            Button(action: actions.hideSensitiveData) {
                Image(systemName: "checkmark.shield")
            }
            .keyboardShortcut(unlessEditingText(KeyboardShortcut("h", modifiers: [.command, .shift])))
            .help("Hide Sensitive Data: pixelate emails, phone numbers, card numbers and keys (⇧⌘H)")
            .accessibilityLabel("Hide Sensitive Data")

            Spacer()

            HStack(spacing: 4) {
                Button(action: model.zoomOut) {
                    Image(systemName: "minus.magnifyingglass")
                }
                .keyboardShortcut("-", modifiers: .command)
                .help("Zoom Out (⌘-)")

                Button(action: model.zoomToActualSize) {
                    Text(model.zoom, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit()
                        .frame(minWidth: 44)
                }
                .keyboardShortcut("1", modifiers: .command)
                .help("Actual Size (⌘1)")

                Button(action: model.zoomIn) {
                    Image(systemName: "plus.magnifyingglass")
                }
                .keyboardShortcut("=", modifiers: .command)
                .help("Zoom In (⌘+)")

                Button(action: model.zoomToFit) {
                    Image(systemName: "arrow.up.left.and.down.right.magnifyingglass")
                }
                .keyboardShortcut("0", modifiers: .command)
                .help("Zoom to Fit (⌘0)")
            }

            Divider().frame(height: 20)

            HStack(spacing: 8) {
                // Labelled like Copy and Save: an icon alone was easy to miss.
                Button("Pin", action: actions.pin)
                    .buttonStyle(.bordered)
                    .keyboardShortcut(unlessEditingText(KeyboardShortcut("p", modifiers: [.command, .shift])))
                    .help("Pin the image on top of all windows (⇧⌘P)")

                Button("Copy Text", action: actions.copyText)
                    .buttonStyle(.bordered)
                    .keyboardShortcut(unlessEditingText(KeyboardShortcut("c", modifiers: [.command, .option])))
                    .help("Copy the text in the image (⌥⌘C)")

                Button("Copy", action: actions.copy)
                    .buttonStyle(.bordered)
                    .keyboardShortcut(unlessEditingText(KeyboardShortcut("c", modifiers: .command)))
                    .help("Copy to Clipboard (⌘C)")

                Button("Save", action: actions.save)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut("s", modifiers: .command)
                    .help("Save as PNG to \(SaveFolder().title) (⌘S)")
            }
            .controlSize(.small)
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .frame(height: EditorView.toolbarHeight)
        // The window is borderless; let the toolbar's empty space move it.
        .background {
            Color.clear
                .contentShape(.rect)
                .gesture(WindowDragGesture())
        }
    }
}

extension EditorToolbar {
    /// Disables shortcuts that would steal keys from a text field while typing:
    /// the inline text on the canvas or a field in the inspector.
    func unlessEditingText(_ shortcut: KeyboardShortcut) -> KeyboardShortcut? {
        model.isEditingText || model.isTypingInInspector ? nil : shortcut
    }
}

private extension EditorTool {
    var cursor: NSCursor {
        switch self {
        case .text: .iBeam
        case .arrow, .line, .rectangle, .ellipse, .pen, .highlighter, .counter, .pixelate, .spotlight: .crosshair
        }
    }
}

private extension AnnotationHandle {
    var cursor: NSCursor {
        switch self {
        case .start, .end: .crosshair
        case .topLeft: .frameResize(position: .topLeft, directions: .all)
        case .top: .frameResize(position: .top, directions: .all)
        case .topRight: .frameResize(position: .topRight, directions: .all)
        case .right: .frameResize(position: .right, directions: .all)
        case .bottomRight: .frameResize(position: .bottomRight, directions: .all)
        case .bottom: .frameResize(position: .bottom, directions: .all)
        case .bottomLeft: .frameResize(position: .bottomLeft, directions: .all)
        case .left: .frameResize(position: .left, directions: .all)
        }
    }
}

/// Dashed frame and resize handles of the selected annotation.
/// Editor-only: not part of `CompositionView`, so never exported.
private struct SelectionFrame: View {
    let model: EditorModel

    var body: some View {
        // Keep line weights and handle sizes constant on screen at any zoom.
        let scale = 1 / max(model.zoom, 0.01)
        let handleSize = 8 * scale
        let origin = model.screenshotOrigin

        ZStack(alignment: .topLeading) {
            if let frame = model.selectionFrame?.offsetBy(dx: origin.x, dy: origin.y) {
                Rectangle()
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 1.5 * scale, dash: [4 * scale, 3 * scale]))
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
            }

            ForEach(Array(model.selectionHandles.enumerated()), id: \.offset) { _, handle in
                Circle()
                    .fill(.white)
                    .stroke(Color.accentColor, lineWidth: 1.5 * scale)
                    .shadow(color: .black.opacity(0.25), radius: scale)
                    .frame(width: handleSize, height: handleSize)
                    .offset(x: handle.point.x + origin.x - handleSize / 2, y: handle.point.y + origin.y - handleSize / 2)
            }
        }
        .allowsHitTesting(false)
    }
}

private struct ToolButton: View {
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .frame(width: 26, height: 26)
                .foregroundStyle(isSelected ? Color.accentColor : .primary)
                .background(isSelected ? Color.accentColor.opacity(0.18) : .clear, in: .rect(cornerRadius: 6))
                .contentShape(.rect)
        }
    }
}

private struct ColorDot: View {
    let color: AnnotationColor
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(color.color)
                .overlay { Circle().strokeBorder(.black.opacity(0.15)) }
                .frame(width: 14, height: 14)
                .padding(3)
                .overlay {
                    if isSelected {
                        Circle().strokeBorder(Color.accentColor, lineWidth: 2)
                    }
                }
        }
        .buttonStyle(.plain)
        .help(color.rawValue.capitalized)
    }
}

private struct EditorInspector: View {
    @Bindable var model: EditorModel
    @FocusState private var isTitleFocused: Bool
    @State private var isDropTargeted = false
    @State private var imageErrorMessage: String?

    private let swatchColumns = Array(repeating: GridItem(.fixed(36), spacing: 8), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Scrolls when the window is short, so the sections never push the reset button out of view.
            ScrollView {
                sections
                    .padding(16)
            }
            .scrollBounceBehavior(.basedOnSize)

            Button("Reset to Defaults", action: model.resetStyle)
                .controlSize(.small)
                .disabled(model.hasDefaultStyle)
                .help("Restore default background, blur, aspect, padding, corner radius, frame, annotation color and pixelate style")
                .padding([.horizontal, .bottom], 16)
                .padding(.top, 8)
        }
        .onChange(of: isTitleFocused) { _, isFocused in
            model.isTypingInInspector = isFocused
        }
        .alert(
            "Couldn’t use the image",
            isPresented: Binding(get: { imageErrorMessage != nil }, set: { if !$0 { imageErrorMessage = nil } }),
            presenting: imageErrorMessage
        ) { _ in
            Button("OK") {}
        } message: { message in
            Text(message)
        }
    }

    private var sections: some View {
        VStack(alignment: .leading, spacing: 20) {
            InspectorSection("Background") {
                LazyVGrid(columns: swatchColumns, alignment: .leading, spacing: 8) {
                    ForEach(CanvasBackground.presets) { background in
                        BackgroundSwatch(background: background, isSelected: model.background == background) {
                            model.background = background
                        }
                    }
                    CustomBackgroundSwatch(custom: model.customBackground, isSelected: model.background == .custom) {
                        model.selectCustomBackground()
                    }
                    ForEach(model.backgroundLibrary.fileNames, id: \.self) { name in
                        ImageBackgroundSwatch(
                            thumbnail: model.backgroundLibrary.thumbnails[name],
                            isSelected: model.background == .image && model.backgroundImage == name,
                            select: { model.selectBackgroundImage(name) },
                            remove: { model.removeBackgroundImage(name) }
                        )
                    }
                    ChooseImageSwatch(action: chooseBackgroundImage)
                }
                // Dropping an image file anywhere on the swatches sets it as the background.
                .dropDestination(for: URL.self) { urls, _ in
                    guard let url = urls.first(where: Self.isImageFile) else { return false }
                    useBackgroundImage(at: url)
                    return true
                } isTargeted: {
                    isDropTargeted = $0
                }
                .overlay {
                    if isDropTargeted {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(Color.accentColor, lineWidth: 2)
                            .padding(-4)
                    }
                }

                if model.background == .image {
                    HStack(spacing: 8) {
                        Text("Blur")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        SliderRow(value: $model.backgroundBlur, range: EditorModel.blurRange)
                    }
                    .help("Blur the image so it doesn’t compete with the screenshot")
                }

                // Inline rather than in a popover: a transient popover can close when the colour
                // panel is clicked, disconnecting its colour well mid-pick. Inline also keeps the canvas in view.
                if model.background == .custom {
                    CustomBackgroundEditor(custom: $model.editableCustomBackground)
                }
            }

            InspectorSection("Aspect") {
                ChipPicker(selection: $model.aspectRatio, title: \.title, help: \.help)
            }

            InspectorSection("Padding") {
                SliderRow(value: $model.padding, range: EditorModel.paddingRange)
            }

            InspectorSection("Corner Radius") {
                SliderRow(value: $model.cornerRadius, range: EditorModel.cornerRadiusRange)
            }

            InspectorSection("Frame") {
                ChipPicker(selection: $model.windowFrame, title: \.title, help: \.help)

                if model.windowFrame != .none {
                    TextField("Title", text: $model.frameTitle, prompt: Text("Title (optional)"))
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.small)
                        .labelsHidden()
                        .focused($isTitleFocused)
                        .onSubmit { isTitleFocused = false }
                        .help("Shown centred in the title bar; leave empty for none")

                    if model.screenshot.isWindowCapture {
                        Text("This capture already has a title bar.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension EditorInspector {
    private func chooseBackgroundImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = BackgroundImageLibrary.supportedTypes
        panel.message = "Choose an image for the background."
        panel.prompt = "Choose"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        useBackgroundImage(at: url)
    }

    private func useBackgroundImage(at url: URL) {
        Task {
            do {
                try await model.chooseBackgroundImage(contentsOf: url)
            } catch {
                imageErrorMessage = error.localizedDescription
            }
        }
    }

    private static func isImageFile(_ url: URL) -> Bool {
        guard url.isFileURL else { return false }
        let type = (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType
            ?? UTType(filenameExtension: url.pathExtension)
        return type?.conforms(to: .image) ?? false
    }
}

private struct InspectorSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            content
        }
    }
}

private struct SliderRow: View {
    @Binding var value: CGFloat
    let range: ClosedRange<CGFloat>

    var body: some View {
        HStack {
            Slider(value: $value, in: range, step: 1)
            Text("\(Int(value))")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 28, alignment: .trailing)
        }
    }
}

/// Equal-width buttons for a small set of options, e.g. the aspect ratio presets.
///
/// Not a segmented `Picker`: an `NSSegmentedControl` sizes itself to its labels and
/// can't shrink five segments into the inspector, so it overflowed the trailing padding.
private struct ChipPicker<Value: CaseIterable & Identifiable & Equatable>: View where Value.AllCases: RandomAccessCollection {
    @Binding var selection: Value
    let title: (Value) -> String
    let help: (Value) -> String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Value.allCases) { option in
                let isSelected = selection == option
                Button {
                    selection = option
                } label: {
                    Text(title(option))
                        .font(.caption.weight(isSelected ? .semibold : .regular))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 22)
                        .foregroundStyle(isSelected ? Color.accentColor : .primary)
                        .background(isSelected ? Color.accentColor.opacity(0.18) : .clear, in: .rect(cornerRadius: 5))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help(help(option))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(.quaternary, in: .rect(cornerRadius: 7))
    }
}

private extension CanvasAspectRatio {
    var help: String {
        switch self {
        case .auto: "Screenshot and padding only"
        case .widescreen: "16:9 for X, LinkedIn and YouTube"
        case .square: "1:1 for square posts"
        case .portrait: "4:5 for portrait posts"
        case .story: "9:16 for stories"
        }
    }
}

private extension WindowFrameStyle {
    var help: String {
        switch self {
        case .none: "No window frame"
        case .light: "Light macOS window title bar"
        case .dark: "Dark macOS window title bar"
        }
    }
}

private struct BackgroundSwatch: View {
    let background: CanvasBackground
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if let style = background.style(custom: nil) {
                    RoundedRectangle(cornerRadius: 6).fill(style)
                } else {
                    RoundedRectangle(cornerRadius: 6).fill(.quaternary)
                    Image(systemName: "slash.circle")
                        .foregroundStyle(.secondary)
                }
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(.separator)
            }
            .frame(width: 36, height: 36)
            .padding(2)
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.accentColor, lineWidth: 2)
                }
            }
        }
        .buttonStyle(.plain)
        .help(background.title)
    }
}

/// The last background swatch: the user's own colours, marked with a colour wheel.
private struct CustomBackgroundSwatch: View {
    /// `nil` until the user first picks Custom.
    let custom: CustomBackground?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if let custom {
                    RoundedRectangle(cornerRadius: 6).fill(custom.style)
                } else {
                    RoundedRectangle(cornerRadius: 6).fill(.quaternary)
                }
                Circle()
                    .fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
                    .overlay { Circle().strokeBorder(.white, lineWidth: 1.5) }
                    .frame(width: 16, height: 16)
                    .shadow(color: .black.opacity(0.25), radius: 1)
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(.separator)
            }
            .frame(width: 36, height: 36)
            .padding(2)
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.accentColor, lineWidth: 2)
                }
            }
        }
        .buttonStyle(.plain)
        .help("Custom colours")
        .accessibilityLabel("Custom")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A swatch's 36 pt tile with a selection ring, for the image swatches.
private struct SwatchButton<Content: View>: View {
    let isSelected: Bool
    let help: String
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        Button(action: action) {
            ZStack {
                content
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(.separator)
            }
            .frame(width: 36, height: 36)
            .clipShape(.rect(cornerRadius: 6))
            .padding(2)
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.accentColor, lineWidth: 2)
                }
            }
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// One of the recent background images. Its context menu removes it (and deletes its copy).
private struct ImageBackgroundSwatch: View {
    /// `nil` while the preview is still being decoded.
    let thumbnail: NSImage?
    let isSelected: Bool
    let select: () -> Void
    let remove: () -> Void

    var body: some View {
        SwatchButton(isSelected: isSelected, help: "Background image", action: select) {
            if let thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 36, height: 36)
            } else {
                Rectangle().fill(.quaternary)
            }
        }
        .accessibilityLabel("Background image")
        .contextMenu {
            Button("Remove", role: .destructive, action: remove)
        }
    }
}

/// The last swatch: picks a new background image with the open panel.
private struct ChooseImageSwatch: View {
    let action: () -> Void

    var body: some View {
        SwatchButton(isSelected: false, help: "Choose Image… (or drop an image here)", action: action) {
            Rectangle().fill(.quaternary)
            Image(systemName: "photo.badge.plus")
                .foregroundStyle(.secondary)
        }
        .accessibilityLabel("Choose Image")
    }
}

/// Solid or gradient, its colours and the gradient's direction. Changes show on the canvas live.
private struct CustomBackgroundEditor: View {
    @Binding var custom: CustomBackground

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ChipPicker(selection: $custom.kind, title: \.title, help: \.help)

            HStack(spacing: 8) {
                colorWell(\.from, help: custom.kind == .solid ? "Background colour" : "Start colour")
                if custom.kind == .gradient {
                    Image(systemName: "arrow.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    colorWell(\.to, help: "End colour")
                }
            }

            if custom.kind == .gradient {
                ChipPicker(selection: $custom.direction, title: \.arrow, help: \.help)
            }
        }
        .onAppear(perform: Self.raiseColorPanel)
    }

    /// An opaque colour well bound to one of the `0xRRGGBB` colours.
    private func colorWell(_ keyPath: WritableKeyPath<CustomBackground, UInt32>, help: String) -> some View {
        ColorPicker(
            help,
            selection: Binding(
                get: { Color(hex: custom[keyPath: keyPath]) },
                set: { custom[keyPath: keyPath] = CustomBackground.hex(from: $0) }
            ),
            supportsOpacity: false
        )
        .labelsHidden()
        .help(help)
    }

    /// The editor window floats, and so does the shared colour panel: at the same level,
    /// clicking the editor would put it in front of the panel. One level up keeps the panel visible.
    private static func raiseColorPanel() {
        NSColorPanel.shared.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
    }
}

private extension CustomBackground.Kind {
    var help: String {
        switch self {
        case .solid: "One colour"
        case .gradient: "A gradient between two colours"
        }
    }
}
