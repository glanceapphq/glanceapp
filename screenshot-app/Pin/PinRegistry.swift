import AppKit

/// Open pins, each kept alive until its window closes. Memory only: pins don't survive a restart.
final class PinRegistry {
    private(set) var pins: [UUID: PinWindowController] = [:]

    /// Handles a pin's Open in Editor command.
    var onOpenInEditor: ((PinWindowController) -> Void)?

    /// Shows `image` in a new pin on `screen`.
    /// - Parameter captureID: History entry the image was made from.
    @discardableResult
    func pin(_ image: Screenshot, captureID: UUID, on screen: NSScreen?) -> PinWindowController {
        let pin = PinWindowController(image: image, captureID: captureID)
        pin.onClose = { [weak self, id = pin.id] in self?.pins[id] = nil }
        pin.onOpenInEditor = { [weak self, weak pin] in
            guard let pin else { return }
            self?.onOpenInEditor?(pin)
        }
        let index = pins.count
        pins[pin.id] = pin
        pin.show(on: screen, index: index)
        return pin
    }
}
