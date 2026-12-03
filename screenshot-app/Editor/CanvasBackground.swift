import AppKit
import SwiftUI

/// Background of the composition: a preset, the user's custom one, an image, or none.
///
/// Raw values are stored in `UserDefaults`; don't change them. The custom colours live
/// separately in `CustomBackground` and the image in `EditorPreferences.backgroundImage`,
/// so this stays a plain `String` enum and old saved values keep loading.
nonisolated enum CanvasBackground: String, CaseIterable, Identifiable, Sendable {
    case none
    case white
    case midnight
    case violet
    case sky
    case mint
    case peach
    case rose
    case custom
    /// A picture from `BackgroundImageLibrary`; drawn by `CompositionView`, not as a `style`.
    case image

    /// The ready-made backgrounds, in the order shown in the inspector (everything but `custom` and `image`).
    static var presets: [CanvasBackground] { allCases.filter { $0 != .custom && $0 != .image } }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "None"
        default: rawValue.capitalized
        }
    }

    /// The preset's colours, or `nil` for `none`, `custom` and `image`.
    /// Also the starting point when the user first switches to a custom background.
    var preset: CustomBackground? {
        switch self {
        case .none, .custom, .image: nil
        case .white: .solid(0xFFFFFF)
        case .midnight: .gradient(0x232526, 0x414345)
        case .violet: .gradient(0x667EEA, 0x764BA2)
        case .sky: .gradient(0x4FACFE, 0x00F2FE)
        case .mint: .gradient(0x43E97B, 0x38F9D7)
        case .peach: .gradient(0xF6D365, 0xFDA085)
        case .rose: .gradient(0xFF9A9E, 0xFECFEF)
        }
    }

    /// Fill for the background, or `nil` for a transparent one or an image.
    /// - Parameter custom: The user's custom colours, used when this is `custom`;
    ///   `nil` (never customised) falls back to `CustomBackground.default`.
    func style(custom: CustomBackground?) -> AnyShapeStyle? {
        switch self {
        case .none, .image: nil
        case .custom: (custom ?? .default).style
        default: preset?.style
        }
    }
}

/// The user's own background: one colour, or a two-colour linear gradient.
///
/// Colours are opaque sRGB `0xRRGGBB` values, so they're stored and restored exactly
/// (transparency is what `CanvasBackground.none` is for). Stored as JSON; see `EditorPreferences`.
nonisolated struct CustomBackground: Codable, Equatable, Sendable {
    enum Kind: String, Codable, CaseIterable, Identifiable, Sendable {
        case solid
        case gradient

        var id: String { rawValue }

        var title: String {
            switch self {
            case .solid: "Solid"
            case .gradient: "Gradient"
            }
        }
    }

    /// Where a gradient goes, named by the arrow shown for it.
    enum Direction: String, Codable, CaseIterable, Identifiable, Sendable {
        /// Top left to bottom right ↘, like the presets.
        case diagonalDown
        /// Top to bottom ↓.
        case vertical
        /// Left to right →.
        case horizontal
        /// Bottom left to top right ↗.
        case diagonalUp

        var id: String { rawValue }

        var arrow: String {
            switch self {
            case .diagonalDown: "↘"
            case .vertical: "↓"
            case .horizontal: "→"
            case .diagonalUp: "↗"
            }
        }

        var help: String {
            switch self {
            case .diagonalDown: "Top left to bottom right"
            case .vertical: "Top to bottom"
            case .horizontal: "Left to right"
            case .diagonalUp: "Bottom left to top right"
            }
        }

        var startPoint: UnitPoint {
            switch self {
            case .diagonalDown: .topLeading
            case .vertical: .top
            case .horizontal: .leading
            case .diagonalUp: .bottomLeading
            }
        }

        var endPoint: UnitPoint {
            switch self {
            case .diagonalDown: .bottomTrailing
            case .vertical: .bottom
            case .horizontal: .trailing
            case .diagonalUp: .topTrailing
            }
        }
    }

    static let maxHex: UInt32 = 0xFFFFFF

    var kind: Kind
    /// The solid colour, or the gradient's first colour.
    var from: UInt32
    /// The gradient's second colour; kept (but unused) while `kind` is `solid`,
    /// so switching back to a gradient brings it back.
    var to: UInt32
    var direction: Direction

    /// Custom colours before the user picks any: Violet's.
    static let `default` = CanvasBackground.violet.preset!

    static func solid(_ color: UInt32) -> CustomBackground {
        CustomBackground(kind: .solid, from: color, to: color, direction: .diagonalDown)
    }

    static func gradient(_ from: UInt32, _ to: UInt32, direction: Direction = .diagonalDown) -> CustomBackground {
        CustomBackground(kind: .gradient, from: from, to: to, direction: direction)
    }

    /// Whether every colour is a valid `0xRRGGBB` value. Decoding accepts any `UInt32`,
    /// so stored data is checked with this before it's used.
    var isValid: Bool { from <= Self.maxHex && to <= Self.maxHex }

    var style: AnyShapeStyle {
        switch kind {
        case .solid:
            AnyShapeStyle(Color(hex: from))
        case .gradient:
            AnyShapeStyle(LinearGradient(
                colors: [Color(hex: from), Color(hex: to)],
                startPoint: direction.startPoint,
                endPoint: direction.endPoint
            ))
        }
    }

    /// The `0xRRGGBB` sRGB value of `color`, ignoring alpha. Colours outside sRGB
    /// (e.g. Display P3 from the colour panel) are converted to the nearest sRGB colour.
    static func hex(from color: Color) -> UInt32 {
        hex(from: NSColor(color))
    }

    static func hex(from color: NSColor) -> UInt32 {
        guard let srgb = color.usingColorSpace(.sRGB) else { return 0 }
        func byte(_ component: CGFloat) -> UInt32 {
            UInt32((component.clamped(to: 0...1) * 255).rounded())
        }
        return byte(srgb.redComponent) << 16 | byte(srgb.greenComponent) << 8 | byte(srgb.blueComponent)
    }
}

extension Color {
    /// Creates an sRGB color from a `0xRRGGBB` value.
    nonisolated init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
