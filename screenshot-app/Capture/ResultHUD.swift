import AppKit
import SwiftUI

/// A short message shown next to the pointer that fades out on its own, e.g. "Copied 3 lines".
///
/// Uses a borderless, non-activating panel that ignores the mouse, so it never takes focus
/// from the app the user is working in. VoiceOver announces the same message.
@MainActor
final class ResultHUD {
    static let shared = ResultHUD()

    private static let visibleDuration: Duration = .milliseconds(1500)
    private static let fadeDuration: TimeInterval = 0.25
    /// Offset from the pointer, so the message doesn't sit under the cursor.
    private static let pointerOffset = CGSize(width: 16, height: -16)

    private var panel: NSPanel?
    private var hideTask: Task<Void, Never>?

    /// Shows `message` near the pointer, replacing any message still on screen.
    func show(_ message: String, systemImage: String) {
        hideTask?.cancel()
        panel?.close()

        let content = NSHostingView(rootView: HUDContent(message: message, systemImage: systemImage))
        let size = content.fittingSize
        let panel = NSPanel(
            contentRect: CGRect(origin: origin(for: size), size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = content
        panel.orderFrontRegardless()
        self.panel = panel

        NSAccessibility.post(
            element: NSApp as Any,
            notification: .announcementRequested,
            userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.high.rawValue]
        )

        hideTask = Task { [weak self] in
            try? await Task.sleep(for: Self.visibleDuration)
            guard !Task.isCancelled else { return }
            self?.fadeOut(panel)
        }
    }

    private func fadeOut(_ panel: NSPanel) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeDuration
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                panel.close()
                if self?.panel === panel { self?.panel = nil }
            }
        }
    }

    /// Bottom-left of a panel `size` large, below and right of the pointer, kept on its screen.
    private func origin(for size: CGSize) -> CGPoint {
        let pointer = NSEvent.mouseLocation
        var origin = CGPoint(x: pointer.x + Self.pointerOffset.width, y: pointer.y + Self.pointerOffset.height - size.height)
        if let visible = NSScreen.screens.first(where: { $0.frame.contains(pointer) })?.visibleFrame {
            origin.x = min(max(origin.x, visible.minX), visible.maxX - size.width)
            origin.y = min(max(origin.y, visible.minY), visible.maxY - size.height)
        }
        return origin
    }
}

private struct HUDContent: View {
    let message: String
    let systemImage: String

    var body: some View {
        Label(message, systemImage: systemImage)
            .font(.callout.weight(.medium))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: .capsule)
            .overlay { Capsule().strokeBorder(.separator) }
            // Keeps the border inside the panel's bounds.
            .padding(1)
            .fixedSize()
    }
}
