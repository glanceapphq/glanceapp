import AppKit
import SwiftUI

/// Presents an `EditorView` for one screenshot in a borderless, floating, translucent window.
///
/// The controller owns the window; when it closes, the window, hosting view and
/// model are released and `onClose` lets the owner drop its reference.
final class EditorWindowController: NSObject, NSWindowDelegate {
    /// Smallest window size; the toolbar must fit in this width (see `EditorToolbarTests`).
    static let minimumSize = CGSize(width: 1020, height: 400)

    /// Called when the window closes, with the final edits, or `nil` if the user discarded them.
    var onClose: ((EditorDocument?) -> Void)?
    /// Called with the rendered composition when the user pins it, and the screen the editor is on.
    var onPin: ((Screenshot, NSScreen?) -> Void)?

    private let model: EditorModel
    private let renderService = RenderService()
    private let exportService = ExportService()
    private let textCopier = TextCopier()
    private let sensitiveDataHider = SensitiveDataHider()
    private var window: NSWindow?
    private var isDiscarded = false
    /// The Hide Sensitive Data run in progress, so a second press doesn't start another.
    private var hideTask: Task<Void, Never>?
    /// Whether this is a new capture rather than one reopened from Recent Captures,
    /// so "Hide sensitive data in new captures" runs once and never on reopening.
    private var hidesSensitiveDataOnShow: Bool

    init(screenshot: Screenshot, document: EditorDocument? = nil, preferences: UserDefaults = .standard) {
        self.model = EditorModel(screenshot: screenshot, document: document)
        self.hidesSensitiveDataOnShow = document == nil && preferences.bool(forKey: SensitiveDataHider.hidesInNewCapturesKey)
    }

    /// Shows the editor centered on `screen` (or the main screen).
    func show(on screen: NSScreen?) {
        let window = window ?? makeWindow(on: screen ?? NSScreen.main)
        self.window = window

        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // The shadow follows the rounded content's alpha; recompute once it's drawn.
        window.invalidateShadow()

        // Starts after the window is up, so recognition never delays opening.
        if hidesSensitiveDataOnShow {
            hidesSensitiveDataOnShow = false
            hideSensitiveData(isAutomatic: true)
        }
    }

    /// Covers emails, phone numbers, card numbers and keys with pixelate areas, as one undo step.
    ///
    /// - Parameter isAutomatic: Run because of the setting rather than the button. Then the
    ///   HUD only speaks up when something was hidden, so every capture isn't announced.
    func hideSensitiveData(isAutomatic: Bool = false) {
        guard hideTask == nil else { return }
        hideTask = Task { [weak self, model, sensitiveDataHider] in
            do {
                let outcome = try await sensitiveDataHider.hideSensitiveData(in: model)
                if !isAutomatic || outcome.hidden > 0 {
                    ResultHUD.shared.show(SensitiveDataHider.message(for: outcome), systemImage: SensitiveDataHider.systemImage(for: outcome))
                }
            } catch is CancellationError {
                // The editor closed mid-run: nothing to report.
            } catch {
                self?.presentError(error, title: "Couldn’t recognize text")
            }
            self?.hideTask = nil
        }
    }

    /// User-initiated close: asks before discarding annotation changes.
    func requestClose() {
        guard model.hasAnnotationChanges, let window else {
            close()
            return
        }

        let alert = NSAlert()
        alert.messageText = "Discard your changes?"
        alert.informativeText = "Your annotations haven't been copied or saved."
        alert.addButton(withTitle: "Discard")
        alert.addButton(withTitle: "Cancel")
        alert.buttons.first?.hasDestructiveAction = true
        alert.beginSheetModal(for: window) { [weak self] response in
            if response == .alertFirstButtonReturn {
                self?.isDiscarded = true
                self?.close()
            }
        }
    }

    func close() {
        window?.close()
    }

    /// Copies the rendered composition to the clipboard and closes the editor.
    func copy() {
        export { image in exportService.copyToPasteboard(image) }
    }

    /// Copies the text in the composition as plain text. The editor stays open.
    ///
    /// Reads the composition rather than the original screenshot, so text that was
    /// pixelated or blurred stays hidden, and what's copied matches what's shown.
    func copyText() {
        window?.makeFirstResponder(nil)
        let image: CGImage
        do {
            image = try renderService.renderImage(model)
        } catch {
            presentError(error)
            return
        }
        let scale = model.screenshot.scale
        Task {
            do {
                try await textCopier.copyText(in: image, scale: scale)
            } catch {
                presentError(error, title: "Couldn’t recognize text")
            }
        }
    }

    /// Pins the rendered composition above all other windows. The editor stays open.
    func pin() {
        // End text editing first so text still being typed is committed and included.
        window?.makeFirstResponder(nil)
        do {
            let image = try renderService.renderImage(model)
            onPin?(Screenshot(image: image, scale: model.screenshot.scale), window?.screen)
        } catch {
            presentError(error)
        }
    }

    /// Saves the rendered composition as PNG and closes the editor.
    ///
    /// The first time (or when the folder is gone) the user picks the save folder in an
    /// open panel; later saves go straight there.
    func save() {
        let folder = SaveFolder()
        guard folder.folder != nil else {
            chooseSaveFolder(folder, message: "Choose where Glance saves screenshots. You can change it later in Settings.")
            return
        }
        export { image in try exportService.save(image, to: folder) }
    }

    func windowWillClose(_ notification: Notification) {
        hideTask?.cancel()
        window?.delegate = nil
        window?.contentView = nil
        window = nil
        onClose?(isDiscarded ? nil : model.document)
        onClose = nil
    }

    // MARK: - Private

    /// Renders the composition and hands it to `deliver`. Closes on success; reports errors on the window.
    private func export(_ deliver: (RenderedImage) throws -> Void) {
        // End text editing first so text still being typed is committed and included.
        window?.makeFirstResponder(nil)
        do {
            try deliver(try renderService.render(model))
            close()
        } catch {
            presentError(error)
        }
    }

    /// Asks for the save folder in a sheet, then saves into it.
    private func chooseSaveFolder(_ folder: SaveFolder, message: String) {
        guard let window else { return }
        let panel = folder.makeOpenPanel(message: message)
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url, let self else { return }
            do {
                try folder.choose(url)
            } catch {
                self.presentError(error)
                return
            }
            self.save()
        }
    }

    private func presentError(_ error: Error, title: String = "Export Failed") {
        let alert = NSAlert(error: error)
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        if let window {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }

    private func makeWindow(on screen: NSScreen?) -> NSWindow {
        let window = EditorWindow(
            contentRect: initialFrame(on: screen),
            styleMask: [.borderless, .resizable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true
        window.minSize = Self.minimumSize
        window.collectionBehavior = [.fullScreenAuxiliary]
        window.delegate = self
        window.contentView = makeContentView()
        return window
    }

    /// Translucent rounded background with the SwiftUI editor on top.
    private func makeContentView() -> NSView {
        let background = NSVisualEffectView()
        background.material = .underWindowBackground
        background.blendingMode = .behindWindow
        background.state = .active
        background.maskImage = .roundedRectMask(cornerRadius: EditorView.cornerRadius)

        let actions = EditorActions(
            close: { [weak self] in self?.requestClose() },
            copy: { [weak self] in self?.copy() },
            save: { [weak self] in self?.save() },
            copyText: { [weak self] in self?.copyText() },
            hideSensitiveData: { [weak self] in self?.hideSensitiveData() },
            pin: { [weak self] in self?.pin() }
        )
        let editor = NSHostingView(rootView: EditorView(model: model, actions: actions))
        editor.frame = background.bounds
        editor.autoresizingMask = [.width, .height]
        background.addSubview(editor)
        return background
    }

    /// Fits the composition at 100% when possible, capped to most of the screen.
    private func initialFrame(on screen: NSScreen?) -> CGRect {
        let visible = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let canvas = model.canvasSize
        let margin: CGFloat = 40

        let width = min(max(canvas.width + EditorView.inspectorWidth + margin, Self.minimumSize.width), visible.width * 0.85)
        let height = min(max(canvas.height + EditorView.toolbarHeight + margin, 480), visible.height * 0.85)

        return CGRect(
            x: visible.midX - width / 2,
            y: visible.midY - height / 2,
            width: width,
            height: height
        ).integral
    }
}

/// Borderless windows can't become key or main by default; the editor needs keyboard input.
private final class EditorWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private extension NSImage {
    /// A stretchable rounded-rect mask, for `NSVisualEffectView.maskImage`.
    static func roundedRectMask(cornerRadius radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: CGSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}
