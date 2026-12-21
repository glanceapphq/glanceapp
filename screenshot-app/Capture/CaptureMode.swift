import AppKit
import Carbon.HIToolbox

/// The kinds of capture the app supports. The raw value doubles as the hot key ID and settings key.
enum CaptureMode: UInt32, CaseIterable, Identifiable {
    case area = 1
    case fullScreen = 2
    /// Select an area like `area`, then copy the text in it instead of opening the editor.
    case text = 3

    var id: UInt32 { rawValue }

    var title: String {
        switch self {
        case .area: "Capture Area"
        case .fullScreen: "Capture Full Screen"
        case .text: "Capture Text"
        }
    }

    var defaultHotKey: HotKey {
        switch self {
        case .area: HotKey(keyCode: UInt32(kVK_ANSI_1), key: "1", modifiers: [.command, .shift])
        case .fullScreen: HotKey(keyCode: UInt32(kVK_ANSI_2), key: "2", modifiers: [.command, .shift])
        // ⇧⌘3–6 belong to macOS screenshots, and ⇧⌘T reopens closed tabs in browsers.
        case .text: HotKey(keyCode: UInt32(kVK_ANSI_8), key: "8", modifiers: [.command, .shift])
        }
    }
}
