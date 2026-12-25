import AppKit

/// Keeps a finished image floating above all other windows, in every Space.
///
/// The window is a non-activating panel: clicking or dragging a pin gives it the keyboard
/// (for Esc and ⌘W) without taking the user out of the app they're working in.
final class PinWindowController: NSObject, NSWindowDelegate, NSMenuItemValidation {
    static let opacities: [CGFloat] = [1, 0.75, 0.5]

    let id = UUID()
    /// The rendered composition, exactly as it would be exported.
    let image: Screenshot
    /// The history entry Open in Editor goes back to.
    var captureID: UUID

    var onClose: (() -> Void)?
    var onOpenInEditor: (() -> Void)?

    private(set) var window: NSWindow?
    private let layout: PinLayout
    /// Kept apart from the window's size, which is rounded to whole points:
    /// otherwise the tiny steps of a slow pinch would be lost.
    private var scale: CGFloat = 1

    init(image: Screenshot, captureID: UUID) {
        self.image = image
        self.captureID = captureID
        self.layout = PinLayout(imageSize: image.size)
    }

    /// Shows the pin on `screen` (or the main screen), leaving the keyboard with the current window.
    /// - Parameter index: Number of pins already open, to place this one beside them.
    func show(on screen: NSScreen?, index: Int = 0) {
        guard window == nil else { return }
        let visible = Self.visibleFrame(of: screen ?? .main)
        scale = layout.initialScale(in: visible)
        let window = makeWindow(frame: layout.initialFrame(in: visible, index: index), visibleFrame: visible)
        self.window = window
        window.orderFrontRegardless()
        // The shadow follows the image's alpha; recompute once it's drawn.
        window.displayIfNeeded()
        window.invalidateShadow()
    }

    func close() {
        window?.close()
    }

    /// Resizes by `factor`, keeping the aspect ratio and the image point under `anchor` (screen coordinates).
    func resize(by factor: CGFloat, around anchor: CGPoint) {
        guard let window, factor > 0 else { return }
        let range = layout.scaleRange(in: Self.visibleFrame(of: window.screen))
        // Dragging an edge can go past the range; carry on from there instead of jumping back.
        let target = scale * factor
        scale = factor > 1 ? min(target, max(range.upperBound, scale)) : max(target, min(range.lowerBound, scale))
        window.setFrame(layout.frame(window.frame, scaledTo: scale, around: anchor), display: true)
    }

    // MARK: - Menu

    func makeMenu() -> NSMenu {
        let opacityMenu = NSMenu()
        for opacity in Self.opacities {
            let item = menuItem("\(Int(opacity * 100))%", #selector(changeOpacity))
            item.representedObject = opacity
            opacityMenu.addItem(item)
        }
        let opacityItem = NSMenuItem(title: "Opacity", action: nil, keyEquivalent: "")
        opacityItem.submenu = opacityMenu

        let menu = NSMenu()
        menu.items = [
            menuItem("Copy", #selector(copyImage)),
            menuItem("Save…", #selector(saveImage)),
            menuItem("Open in Editor", #selector(openInEditor)),
            .separator(),
            opacityItem,
            .separator(),
            menuItem("Close", #selector(closePin)),
        ]
        return menu
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if let opacity = item.representedObject as? CGFloat, let window {
            item.state = abs(window.alphaValue - opacity) < 0.01 ? .on : .off
        }
        return true
    }

    private func menuItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func changeOpacity(_ sender: NSMenuItem) {
        guard let opacity = sender.representedObject as? CGFloat else { return }
        window?.alphaValue = opacity
    }

    @objc private func copyImage() {
        do {
            ExportService().copyToPasteboard(try RenderService().encode(image.image, size: image.size))
            ResultHUD.shared.show("Copied", systemImage: "doc.on.clipboard")
        } catch {
            presentError(error)
        }
    }

    /// Saves to the folder from Settings, asking for one the first time, like the editor.
    @objc private func saveImage() {
        let folder = SaveFolder()
        do {
            if folder.folder == nil {
                let panel = folder.makeOpenPanel(message: "Choose where Glance saves screenshots. You can change it later in Settings.")
                // Pins don't activate the app, and the panel would open behind other windows.
                NSApp.activate()
                guard panel.runModal() == .OK, let url = panel.url else { return }
                try folder.choose(url)
            }
            try ExportService().save(try RenderService().encode(image.image, size: image.size), to: folder)
            ResultHUD.shared.show("Saved to \(folder.title ?? "folder")", systemImage: "checkmark")
        } catch {
            presentError(error)
        }
    }

    @objc private func openInEditor() {
        onOpenInEditor?()
    }

    @objc private func closePin() {
        close()
    }

    // MARK: - NSWindowDelegate

    func windowDidResize(_ notification: Notification) {
        window?.invalidateShadow()
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        guard let window else { return }
        scale = window.frame.width / image.size.width
    }

    func windowWillClose(_ notification: Notification) {
        window?.delegate = nil
        window = nil
        onClose?()
        onClose = nil
    }

    // MARK: - Private

    private func presentError(_ error: Error) {
        let alert = NSAlert(error: error)
        alert.messageText = "Export Failed"
        alert.informativeText = error.localizedDescription
        NSApp.activate()
        alert.runModal()
    }

    private func makeWindow(frame: CGRect, visibleFrame: CGRect) -> NSWindow {
        let window = PinPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel, .resizable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true
        window.isMovableByWindowBackground = true
        // Setting this explicitly also catches clicks on transparent pixels, which would
        // otherwise go to the window behind.
        window.ignoresMouseEvents = false
        window.contentAspectRatio = image.size
        window.contentMinSize = layout.size(at: layout.scaleRange(in: visibleFrame).lowerBound)
        window.title = "Pinned Screenshot"
        window.delegate = self

        let view = PinView(image: image.image)
        view.menu = makeMenu()
        view.onClose = { [weak self] in self?.close() }
        view.onResize = { [weak self] factor in self?.resize(by: factor, around: NSEvent.mouseLocation) }
        window.contentView = view
        window.initialFirstResponder = view
        window.makeFirstResponder(view)
        return window
    }

    private static func visibleFrame(of screen: NSScreen?) -> CGRect {
        screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
    }
}

/// Borderless panels can't become key by default; pins need Esc and ⌘W.
private final class PinPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// The pinned image, with a close button while the pointer is over it.
final class PinView: NSView {
    private static let closeButtonSize: CGFloat = 22
    private static let closeButtonInset: CGFloat = 6

    var onClose: () -> Void = {}
    var onResize: (_ factor: CGFloat) -> Void = { _ in }

    private let image: CGImage
    private lazy var closeButton = makeCloseButton()

    init(image: CGImage) {
        self.image = image
        super.init(frame: .zero)
        wantsLayer = true
        // The layer scales the image itself, so resizing never redraws it.
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        layerContentsPlacement = .scaleAxesIndependently
        addSubview(closeButton)

        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Pinned screenshot")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.contents = image
        // Mipmaps keep text readable when a large image is shown small.
        layer?.minificationFilter = .trilinear
    }

    override func layout() {
        super.layout()
        let size = Self.closeButtonSize
        // Centered on pins too low for the full inset.
        let inset = min(Self.closeButtonInset, (bounds.height - size) / 2)
        closeButton.frame = CGRect(x: Self.closeButtonInset, y: bounds.height - inset - size, width: size, height: size)
    }

    // MARK: Mouse

    override var mouseDownCanMoveWindow: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        // Active always: the app is usually in the background while a pin is in use.
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) {
        closeButton.isHidden = false
    }

    override func mouseExited(with event: NSEvent) {
        closeButton.isHidden = true
    }

    override func magnify(with event: NSEvent) {
        onResize(1 + event.magnification)
    }

    override func scrollWheel(with event: NSEvent) {
        // Momentum would keep resizing after the fingers are lifted.
        guard event.momentumPhase.isEmpty, event.scrollingDeltaY != 0 else { return }
        let sensitivity: CGFloat = event.hasPreciseScrollingDeltas ? 0.004 : 0.04
        onResize(exp(event.scrollingDeltaY * sensitivity))
    }

    // MARK: Keyboard

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        let escape: UInt16 = 53
        if event.keyCode == escape {
            onClose()
        } else {
            super.keyDown(with: event)
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // `characters` rather than `charactersIgnoringModifiers`: with ⌘ held, non-Latin
        // layouts report the Latin letter there.
        guard event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command,
              event.characters?.lowercased() == "w"
        else { return super.performKeyEquivalent(with: event) }
        onClose()
        return true
    }

    // MARK: Private

    private func makeCloseButton() -> NSButton {
        let button = PinCloseButton()
        let configuration = NSImage.SymbolConfiguration(pointSize: 18, weight: .medium)
            .applying(.init(paletteColors: [.white, .black.withAlphaComponent(0.65)]))
        button.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Close")?
            .withSymbolConfiguration(configuration)
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.toolTip = "Close (⌘W)"
        button.target = self
        button.action = #selector(closeClicked)
        button.isHidden = true
        return button
    }

    @objc private func closeClicked() {
        onClose()
    }
}

/// Works on the first click, without focusing the pin first.
private final class PinCloseButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
