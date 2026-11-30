import SwiftUI

/// A macOS-style window frame drawn around the screenshot: a title bar with traffic lights on top.
///
/// Raw values are stored in `UserDefaults`; don't change them.
enum WindowFrameStyle: String, CaseIterable, Identifiable {
    case none
    case light
    case dark

    /// Height of the title bar, in points, as in a standard macOS window.
    static let titleBarHeight: CGFloat = 28

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "None"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    /// Height the frame adds above the screenshot.
    var titleBarHeight: CGFloat {
        self == .none ? 0 : Self.titleBarHeight
    }
}

/// The title bar of a window frame. Sits directly above the screenshot.
///
/// Uses fixed colours rather than system ones (`.primary`, `windowBackgroundColor`),
/// so the export looks the same whatever appearance the Mac is in.
struct WindowTitleBar: View {
    static let lightSize: CGFloat = 12
    static let lightSpacing: CGFloat = 8
    static let leadingInset: CGFloat = 12

    let style: WindowFrameStyle
    let title: String

    var body: some View {
        ZStack {
            background

            HStack(spacing: Self.lightSpacing) {
                TrafficLight(color: Color(red: 1, green: 0.373, blue: 0.341))
                TrafficLight(color: Color(red: 0.996, green: 0.737, blue: 0.180))
                TrafficLight(color: Color(red: 0.157, green: 0.784, blue: 0.251))
            }
            .padding(.leading, Self.leadingInset)
            .frame(maxWidth: .infinity, alignment: .leading)

            if !title.isEmpty {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(titleColor)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    // Keep clear of the traffic lights on both sides, so the title stays centred.
                    .padding(.horizontal, Self.leadingInset + 3 * Self.lightSize + 2 * Self.lightSpacing + 12)
            }
        }
        .frame(height: WindowFrameStyle.titleBarHeight)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(separatorColor)
                .frame(height: 1)
        }
    }

    private var background: Color {
        style == .dark ? Color(white: 0.17) : Color(white: 0.93)
    }

    private var titleColor: Color {
        style == .dark ? Color(white: 0.85) : Color(white: 0.3)
    }

    private var separatorColor: Color {
        style == .dark ? .black.opacity(0.6) : .black.opacity(0.1)
    }
}

private struct TrafficLight: View {
    let color: Color

    var body: some View {
        Circle()
            .fill(color)
            .overlay { Circle().strokeBorder(.black.opacity(0.12), lineWidth: 0.5) }
            .frame(width: WindowTitleBar.lightSize, height: WindowTitleBar.lightSize)
    }
}
