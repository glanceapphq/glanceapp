import AppKit
import CoreImage
import SwiftUI

/// Annotation tools available in the editor.
enum EditorTool: String, CaseIterable, Identifiable {
    case arrow
    case line
    case rectangle
    case ellipse
    case pen
    case highlighter
    case text
    case counter
    case pixelate
    case spotlight

    var id: String { rawValue }

    var title: String { rawValue.capitalized }

    var systemImage: String {
        switch self {
        case .arrow: "arrow.up.right"
        case .line: "line.diagonal"
        case .rectangle: "rectangle"
        case .ellipse: "circle"
        case .pen: "scribble"
        case .highlighter: "highlighter"
        case .text: "textformat"
        case .counter: "1.circle"
        case .pixelate: "checkerboard.rectangle"
        case .spotlight: "light.max"
        }
    }

    /// Single-key shortcut that selects the tool.
    var shortcutKey: Character {
        switch self {
        case .arrow: "a"
        case .line: "l"
        case .rectangle: "r"
        case .ellipse: "o"
        case .pen: "d"
        case .highlighter: "h"
        case .text: "t"
        case .counter: "n"
        case .pixelate: "p"
        case .spotlight: "s"
        }
    }
}

/// Colors offered for annotations.
nonisolated enum AnnotationColor: String, CaseIterable, Identifiable, Sendable {
    case red, orange, yellow, green, blue, white

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .red: Color(hex: 0xFF3B30)
        case .orange: Color(hex: 0xFF9500)
        case .yellow: Color(hex: 0xFFCC00)
        case .green: Color(hex: 0x34C759)
        case .blue: Color(hex: 0x007AFF)
        case .white: .white
        }
    }

    /// Readable color for text drawn on top of this color.
    var contrastingColor: Color {
        switch self {
        case .yellow, .white: .black
        default: .white
        }
    }
}

// MARK: - Annotation types

/// Everything that can be drawn on a screenshot.
///
/// All geometry is in screenshot coordinates (points, origin at the screenshot's
/// top-left), so annotations stay attached to the same content when padding changes.
nonisolated enum Annotation: Identifiable, Sendable {
    case arrow(ArrowAnnotation)
    case line(LineAnnotation)
    case rectangle(RectangleAnnotation)
    case ellipse(EllipseAnnotation)
    case pen(PenAnnotation)
    case highlight(HighlightAnnotation)
    case text(TextAnnotation)
    case counter(CounterAnnotation)
    case pixelate(PixelateAnnotation)
    case spotlight(SpotlightAnnotation)

    var id: UUID {
        switch self {
        case .arrow(let arrow): arrow.id
        case .line(let line): line.id
        case .rectangle(let rectangle): rectangle.id
        case .ellipse(let ellipse): ellipse.id
        case .pen(let pen): pen.id
        case .highlight(let highlight): highlight.id
        case .text(let text): text.id
        case .counter(let counter): counter.id
        case .pixelate(let pixelate): pixelate.id
        case .spotlight(let spotlight): spotlight.id
        }
    }
}

/// A vector arrow from `start` to `end`.
nonisolated struct ArrowAnnotation: Identifiable, Sendable {
    let id = UUID()
    var start: CGPoint
    var end: CGPoint
    var color: AnnotationColor
    var lineWidth: CGFloat = 6

    var length: CGFloat {
        hypot(end.x - start.x, end.y - start.y)
    }

    /// Filled outline: a shaft tapering from the tail towards the head, plus a triangular head.
    var path: Path {
        let length = self.length
        guard length > 0 else { return Path() }

        let direction = CGPoint(x: (end.x - start.x) / length, y: (end.y - start.y) / length)
        let normal = CGPoint(x: -direction.y, y: direction.x)

        let headLength = min(max(lineWidth * 3.5, 14), length)
        let headHalfWidth = headLength * 0.45
        let tailHalfWidth = lineWidth * 0.2
        let shaftHalfWidth = lineWidth * 0.5

        let base = CGPoint(x: end.x - direction.x * headLength, y: end.y - direction.y * headLength)

        func offset(_ point: CGPoint, by distance: CGFloat) -> CGPoint {
            CGPoint(x: point.x + normal.x * distance, y: point.y + normal.y * distance)
        }

        var path = Path()
        path.move(to: offset(start, by: tailHalfWidth))
        path.addLine(to: offset(base, by: shaftHalfWidth))
        path.addLine(to: offset(base, by: headHalfWidth))
        path.addLine(to: end)
        path.addLine(to: offset(base, by: -headHalfWidth))
        path.addLine(to: offset(base, by: -shaftHalfWidth))
        path.addLine(to: offset(start, by: -tailHalfWidth))
        path.closeSubpath()
        return path
    }

    /// Returns `end` rotated around `start` to the nearest multiple of 45°.
    static func snappedEnd(from start: CGPoint, to end: CGPoint) -> CGPoint {
        let step = CGFloat.pi / 4
        let angle = (atan2(end.y - start.y, end.x - start.x) / step).rounded() * step
        let length = hypot(end.x - start.x, end.y - start.y)
        return CGPoint(x: start.x + cos(angle) * length, y: start.y + sin(angle) * length)
    }
}

/// A plain straight line from `start` to `end`, for underlining or connecting things.
nonisolated struct LineAnnotation: Identifiable, Sendable {
    let id = UUID()
    var start: CGPoint
    var end: CGPoint
    var color: AnnotationColor
    var lineWidth: CGFloat = 4

    var length: CGFloat {
        hypot(end.x - start.x, end.y - start.y)
    }

    /// The centre line; stroke it with round caps (`strokeStyle`).
    var path: Path {
        var path = Path()
        path.move(to: start)
        path.addLine(to: end)
        return path
    }

    var strokeStyle: StrokeStyle {
        StrokeStyle(lineWidth: lineWidth, lineCap: .round)
    }
}

/// An outlined rectangle.
nonisolated struct RectangleAnnotation: Identifiable, Sendable {
    let id = UUID()
    var rect: CGRect
    var color: AnnotationColor
    var lineWidth: CGFloat = 4

    var path: Path {
        Path(roundedRect: rect, cornerRadius: 4)
    }
}

/// An outlined ellipse filling `rect`, for circling things.
nonisolated struct EllipseAnnotation: Identifiable, Sendable {
    let id = UUID()
    var rect: CGRect
    var color: AnnotationColor
    var lineWidth: CGFloat = 4

    var path: Path {
        Path(ellipseIn: rect)
    }

    /// Shortest distance from `point` to the outline (its centre line, ignoring `lineWidth`).
    ///
    /// Uses a few iterations of the trig-free nearest-point method (approximating the ellipse
    /// locally by a circle at its centre of curvature), which converges in about three steps
    /// even for very flat ellipses, where comparing radii in a unit circle overestimates the
    /// distance near the ends and makes the outline hard to click.
    func distance(toOutlineFrom point: CGPoint) -> CGFloat {
        let a = rect.width / 2
        let b = rect.height / 2
        let px = abs(point.x - rect.midX)
        let py = abs(point.y - rect.midY)

        // A flat ellipse is drawn as a line along its long axis (one of a, b is about zero).
        guard a > 0.001, b > 0.001 else {
            return CGPoint(x: px, y: py).distance(toSegmentFrom: .zero, to: CGPoint(x: a, y: b))
        }

        // Work in the first quadrant: (tx, ty) is the nearest point's direction on the unit circle.
        var tx: CGFloat = 0.70710678
        var ty: CGFloat = 0.70710678
        for _ in 0..<4 {
            let x = a * tx
            let y = b * ty
            // Centre of curvature at (x, y).
            let ex = (a * a - b * b) * tx * tx * tx / a
            let ey = (b * b - a * a) * ty * ty * ty / b
            let r = hypot(x - ex, y - ey)
            let q = hypot(px - ex, py - ey)
            guard q > 0 else { break }
            tx = ((px - ex) * r / q + ex) / a
            ty = ((py - ey) * r / q + ey) / b
            tx = tx.clamped(to: 0...1)
            ty = ty.clamped(to: 0...1)
            let t = hypot(tx, ty)
            tx /= t
            ty /= t
        }
        return hypot(px - a * tx, py - b * ty)
    }

    /// Whether `point` is inside the ellipse (not merely inside its bounding rectangle).
    func interiorContains(_ point: CGPoint) -> Bool {
        let a = rect.width / 2
        let b = rect.height / 2
        guard a > 0, b > 0 else { return false }
        let dx = (point.x - rect.midX) / a
        let dy = (point.y - rect.midY) / b
        return dx * dx + dy * dy <= 1
    }
}

/// A freehand stroke through `points`, drawn as a smooth curve.
///
/// A single point (a click without a drag) is drawn as a dot.
nonisolated struct PenAnnotation: Identifiable, Sendable {
    /// How far, in points on screen, a simplified stroke may stray from the pointer's path.
    /// Enough to iron out the steps of mouse and trackpad input, too little to see.
    static let simplificationTolerance: CGFloat = 0.75

    let id = UUID()
    var points: [CGPoint]
    var color: AnnotationColor
    var lineWidth: CGFloat = 4

    /// Whether the stroke is a single dot: one point, or several in the same place.
    var isDot: Bool {
        guard let first = points.first else { return true }
        return points.allSatisfy { $0 == first }
    }

    /// Turns sharper than this (between the directions into and out of a point) stay corners
    /// instead of being rounded, so a check mark or a zigzag keeps its points.
    static let cornerAngle: CGFloat = .pi * 7 / 18 // 70°

    /// The curve through the points (a Catmull-Rom spline as cubic Béziers); stroke it with
    /// `strokeStyle`. For a dot it's the filled circle instead (see `dotPath`).
    ///
    /// Plain Catmull-Rom would round every corner, and after simplification the points around a
    /// corner are far apart, so a check mark would bulge by several points. Sharp turns
    /// (`cornerAngle`) therefore get no tangent, and each control arm is at most a third of its
    /// segment, so unevenly spaced points can't overshoot into loops.
    var path: Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        guard points.count > 2 else {
            if points.count == 2 { path.addLine(to: points[1]) }
            return path
        }

        let last = points.count - 1
        let tangents = points.indices.map { index -> CGPoint in
            let previous = points[max(index - 1, 0)]
            let point = points[index]
            let next = points[min(index + 1, last)]
            if index > 0 && index < last {
                let incoming = CGPoint(x: point.x - previous.x, y: point.y - previous.y)
                let outgoing = CGPoint(x: next.x - point.x, y: next.y - point.y)
                let lengths = hypot(incoming.x, incoming.y) * hypot(outgoing.x, outgoing.y)
                guard lengths > 0, (incoming.x * outgoing.x + incoming.y * outgoing.y) / lengths > cos(Self.cornerAngle) else { return .zero }
            }
            return CGPoint(x: (next.x - previous.x) / 6, y: (next.y - previous.y) / 6)
        }

        /// `tangent` shortened to at most a third of a segment `length` long.
        func arm(_ tangent: CGPoint, length: CGFloat) -> CGPoint {
            let size = hypot(tangent.x, tangent.y)
            guard size > length / 3 else { return tangent }
            let factor = length / 3 / size
            return CGPoint(x: tangent.x * factor, y: tangent.y * factor)
        }

        for index in 0..<last {
            let start = points[index]
            let end = points[index + 1]
            let length = hypot(end.x - start.x, end.y - start.y)
            let arm1 = arm(tangents[index], length: length)
            let arm2 = arm(tangents[index + 1], length: length)
            path.addCurve(
                to: end,
                control1: CGPoint(x: start.x + arm1.x, y: start.y + arm1.y),
                control2: CGPoint(x: end.x - arm2.x, y: end.y - arm2.y)
            )
        }
        return path
    }

    /// The dot drawn for a click, as wide as the stroke.
    var dotPath: Path {
        let center = points.first ?? .zero
        return Path(ellipseIn: CGRect(x: center.x - lineWidth / 2, y: center.y - lineWidth / 2, width: lineWidth, height: lineWidth))
    }

    var strokeStyle: StrokeStyle {
        StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
    }

    /// Shortest distance from `point` to the stroke's polyline (its centre line, ignoring `lineWidth`).
    ///
    /// The drawn curve stays close to the polyline (corners stay sharp, control arms are short),
    /// well within the hit tolerance.
    func distance(to point: CGPoint) -> CGFloat {
        guard let first = points.first else { return .infinity }
        guard points.count > 1 else { return hypot(point.x - first.x, point.y - first.y) }
        return zip(points, points.dropFirst())
            .map { point.distance(toSegmentFrom: $0, to: $1) }
            .min() ?? .infinity
    }

    /// The same stroke after dragging a bounding-box `handle` by `offset`: every point keeps its
    /// relative position in the box, so the drawing stretches (or mirrors, past the opposite edge).
    ///
    /// The box is the curve's own bounds, which scale with the points, so the handle stays under the pointer.
    /// - Parameter keepingAspectRatio: For corner handles, scales both axes by the same amount:
    ///   whichever of the two changes more.
    func resized(_ handle: AnnotationHandle, by offset: CGSize, keepingAspectRatio: Bool) -> PenAnnotation {
        let box = path.boundingRect
        guard !isDot, !box.isNull else { return self }

        // Which edge follows the pointer on each axis; the opposite one is the anchor.
        let horizontal: (anchor: CGFloat, moving: CGFloat)?
        switch handle {
        case .topLeft, .left, .bottomLeft: horizontal = (box.maxX, box.minX)
        case .topRight, .right, .bottomRight: horizontal = (box.minX, box.maxX)
        default: horizontal = nil
        }
        let vertical: (anchor: CGFloat, moving: CGFloat)?
        switch handle {
        case .topLeft, .top, .topRight: vertical = (box.maxY, box.minY)
        case .bottomLeft, .bottom, .bottomRight: vertical = (box.minY, box.maxY)
        default: vertical = nil
        }

        /// Scale along one axis, or `nil` if it doesn't change (or can't: a straight stroke has no width to stretch).
        func scale(_ edges: (anchor: CGFloat, moving: CGFloat)?, by delta: CGFloat) -> CGFloat? {
            guard let edges, abs(edges.moving - edges.anchor) > 0.001 else { return nil }
            return (edges.moving + delta - edges.anchor) / (edges.moving - edges.anchor)
        }
        var scaleX = scale(horizontal, by: offset.width)
        var scaleY = scale(vertical, by: offset.height)

        if keepingAspectRatio, let x = scaleX, let y = scaleY {
            // Each axis keeps its own direction, so dragging past the opposite edge still mirrors.
            let magnitude = abs(x - 1) >= abs(y - 1) ? abs(x) : abs(y)
            scaleX = x < 0 ? -magnitude : magnitude
            scaleY = y < 0 ? -magnitude : magnitude
        }

        func map(_ value: CGFloat, _ edges: (anchor: CGFloat, moving: CGFloat)?, _ scale: CGFloat?) -> CGFloat {
            guard let edges, let scale else { return value }
            return edges.anchor + (value - edges.anchor) * scale
        }
        var resized = self
        resized.points = points.map { CGPoint(x: map($0.x, horizontal, scaleX), y: map($0.y, vertical, scaleY)) }
        return resized
    }

    /// `points` with the ones that barely change the shape removed (Ramer–Douglas–Peucker):
    /// every removed point is within `tolerance` of the simplified polyline. The ends always stay.
    static func simplified(_ points: [CGPoint], tolerance: CGFloat) -> [CGPoint] {
        guard points.count > 2 else { return points }
        var keep = [Bool](repeating: false, count: points.count)
        keep[0] = true
        keep[points.count - 1] = true

        // Iterative, so a very long stroke can't overflow the stack.
        var ranges = [(0, points.count - 1)]
        while let (first, last) = ranges.popLast() {
            guard last - first > 1 else { continue }
            var farthest = first
            var farthestDistance: CGFloat = 0
            for index in (first + 1)..<last {
                let distance = points[index].distance(toSegmentFrom: points[first], to: points[last])
                if distance > farthestDistance {
                    farthest = index
                    farthestDistance = distance
                }
            }
            guard farthestDistance > tolerance else { continue }
            keep[farthest] = true
            ranges.append((first, farthest))
            ranges.append((farthest, last))
        }
        return zip(points, keep).compactMap { $1 ? $0 : nil }
    }
}

/// A semi-transparent marker over an area, like a highlighter pen on paper (see `HighlightLayer`).
nonisolated struct HighlightAnnotation: Identifiable, Sendable {
    /// Height of a highlight drawn with Shift held from the start: about one line of UI text.
    static let lineHeight: CGFloat = 20

    let id = UUID()
    var rect: CGRect
    var color: AnnotationColor

    var path: Path {
        Path(roundedRect: rect, cornerRadius: min(2, rect.width / 2, rect.height / 2))
    }

    /// Vertical extent a Shift-drag keeps while the pointer moves sideways.
    ///
    /// Pressing Shift mid-drag keeps the height drawn so far (`drawn`), so you can size the band
    /// to the text first. Holding it from the start (nothing drawn yet) gives one line centered on
    /// the press at `start`, since a drag along a line of text usually starts halfway up it.
    static func band(drawn: CGRect?, start: CGPoint) -> ClosedRange<CGFloat> {
        if let drawn, drawn.height >= 4 { return drawn.minY...drawn.maxY }
        return (start.y - lineHeight / 2)...(start.y + lineHeight / 2)
    }

    /// The rectangle from `start` to `end`, or only its horizontal span within `band` if one is given.
    static func rect(from start: CGPoint, to end: CGPoint, band: ClosedRange<CGFloat>?) -> CGRect {
        guard let band else { return CGRect(corner: start, to: end) }
        return CGRect(corner: CGPoint(x: start.x, y: band.lowerBound), to: CGPoint(x: end.x, y: band.upperBound))
    }
}

/// A single line of text whose top-left corner is at `origin`.
nonisolated struct TextAnnotation: Identifiable, Sendable {
    static let defaultFontSize: CGFloat = 24
    static let fontSizeRange: ClosedRange<CGFloat> = 10...200

    let id = UUID()
    var origin: CGPoint
    var text: String
    var color: AnnotationColor
    var fontSize: CGFloat = Self.defaultFontSize
}

/// A numbered badge centered at `center`, for marking steps.
nonisolated struct CounterAnnotation: Identifiable, Sendable {
    static let defaultDiameter: CGFloat = 28
    static let diameterRange: ClosedRange<CGFloat> = 16...200

    let id = UUID()
    var center: CGPoint
    var number: Int
    var color: AnnotationColor
    var diameter: CGFloat = Self.defaultDiameter

    var circle: Path {
        let radius = diameter / 2
        return Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: diameter, height: diameter))
    }

    /// Font size of the number, proportional to the badge.
    var fontSize: CGFloat { diameter * 15 / 28 }
}

/// An area of the screenshot hidden behind large pixels, or a smooth blur (see `RedactionStyle`).
nonisolated struct PixelateAnnotation: Identifiable, Sendable {
    let id = UUID()
    var rect: CGRect
    var style: RedactionStyle = .pixelate
}

/// How a `PixelateAnnotation` hides what's beneath it.
nonisolated enum RedactionStyle: String, CaseIterable, Identifiable, Sendable {
    /// Blocks of averaged pixels (`Pixelator`): the safe choice for passwords and keys.
    case pixelate
    /// A strong Gaussian blur (`Blurrer`): smoother looking, but not as safe.
    case blur

    var id: String { rawValue }

    var title: String { rawValue.capitalized }

    var help: String {
        switch self {
        case .pixelate: "Blocks of averaged pixels. Safest for passwords and keys."
        case .blur: "Smooth blur. For passwords and keys, Pixelate is safer."
        }
    }
}

/// An area of the screenshot left bright while the rest of it is dimmed (see `SpotlightLayer`).
nonisolated struct SpotlightAnnotation: Identifiable, Sendable {
    /// Corner radius of the bright area, so it doesn't look like a hard cut.
    static let cornerRadius: CGFloat = 6

    let id = UUID()
    var rect: CGRect

    var path: Path {
        Path(roundedRect: rect, cornerRadius: min(Self.cornerRadius, rect.width / 2, rect.height / 2))
    }
}

// MARK: - Editing geometry

nonisolated extension Annotation {
    /// Area the annotation covers, in screenshot space.
    var bounds: CGRect {
        switch self {
        case .arrow(let arrow):
            arrow.path.boundingRect
        case .line(let line):
            CGRect(corner: line.start, to: line.end).insetBy(dx: -line.lineWidth / 2, dy: -line.lineWidth / 2)
        case .rectangle(let rectangle):
            rectangle.rect.insetBy(dx: -rectangle.lineWidth / 2, dy: -rectangle.lineWidth / 2)
        case .ellipse(let ellipse):
            ellipse.rect.insetBy(dx: -ellipse.lineWidth / 2, dy: -ellipse.lineWidth / 2)
        case .pen(let pen):
            pen.isDot ? pen.dotPath.boundingRect : pen.path.boundingRect.insetBy(dx: -pen.lineWidth / 2, dy: -pen.lineWidth / 2)
        case .highlight(let highlight):
            highlight.rect
        case .text(let text):
            CGRect(origin: text.origin, size: text.size)
        case .counter(let counter):
            counter.circle.boundingRect
        case .pixelate(let pixelate):
            pixelate.rect
        case .spotlight(let spotlight):
            spotlight.rect
        }
    }

    /// Whether `point` (screenshot space) hits the annotation.
    ///
    /// - Parameters:
    ///   - tolerance: Extra slack around thin shapes, in points.
    ///   - includeInterior: Whether the inside of area shapes (rectangle, ellipse, highlight, pixelate,
    ///     spotlight) counts. When `false` only their edges do, so new annotations can be drawn inside them.
    ///     An ellipse's inside is the ellipse itself, never the corners of its bounding rectangle.
    func contains(_ point: CGPoint, tolerance: CGFloat, includeInterior: Bool) -> Bool {
        switch self {
        case .arrow(let arrow):
            return point.distance(toSegmentFrom: arrow.start, to: arrow.end) <= arrow.lineWidth / 2 + tolerance
        case .line(let line):
            return point.distance(toSegmentFrom: line.start, to: line.end) <= line.lineWidth / 2 + tolerance
        case .rectangle(let rectangle):
            return Self.outline(rectangle.rect, contains: point, halfWidth: rectangle.lineWidth / 2 + tolerance, includeInterior: includeInterior)
        case .ellipse(let ellipse):
            if includeInterior && ellipse.interiorContains(point) { return true }
            return ellipse.distance(toOutlineFrom: point) <= ellipse.lineWidth / 2 + tolerance
        case .pen(let pen):
            // Only the stroke itself, never the empty space inside a loop. The bounds check
            // skips measuring every segment of a long stroke for clicks nowhere near it.
            guard bounds.insetBy(dx: -tolerance, dy: -tolerance).contains(point) else { return false }
            return pen.distance(to: point) <= pen.lineWidth / 2 + tolerance
        case .highlight(let highlight):
            // Filled, but treated like a rectangle: the text it marks is where arrows and
            // labels go, so drawing on a highlight with a tool mustn't grab it instead.
            return Self.outline(highlight.rect, contains: point, halfWidth: tolerance, includeInterior: includeInterior)
        case .pixelate(let pixelate):
            return Self.outline(pixelate.rect, contains: point, halfWidth: tolerance, includeInterior: includeInterior)
        case .spotlight(let spotlight):
            // Like a rectangle, the inside only counts without a tool: spotlights are where
            // arrows and labels usually go, so drawing inside one mustn't grab it instead.
            return Self.outline(spotlight.rect, contains: point, halfWidth: tolerance, includeInterior: includeInterior)
        case .text, .counter:
            return bounds.insetBy(dx: -tolerance, dy: -tolerance).contains(point)
        }
    }

    /// The same annotation moved by `offset`.
    func offset(by offset: CGSize) -> Annotation {
        func move(_ point: CGPoint) -> CGPoint {
            CGPoint(x: point.x + offset.width, y: point.y + offset.height)
        }

        switch self {
        case .arrow(var arrow):
            arrow.start = move(arrow.start)
            arrow.end = move(arrow.end)
            return .arrow(arrow)
        case .line(var line):
            line.start = move(line.start)
            line.end = move(line.end)
            return .line(line)
        case .rectangle(var rectangle):
            rectangle.rect = rectangle.rect.offsetBy(dx: offset.width, dy: offset.height)
            return .rectangle(rectangle)
        case .ellipse(var ellipse):
            ellipse.rect = ellipse.rect.offsetBy(dx: offset.width, dy: offset.height)
            return .ellipse(ellipse)
        case .pen(var pen):
            pen.points = pen.points.map(move)
            return .pen(pen)
        case .highlight(var highlight):
            highlight.rect = highlight.rect.offsetBy(dx: offset.width, dy: offset.height)
            return .highlight(highlight)
        case .text(var text):
            text.origin = move(text.origin)
            return .text(text)
        case .counter(var counter):
            counter.center = move(counter.center)
            return .counter(counter)
        case .pixelate(var pixelate):
            pixelate.rect = pixelate.rect.offsetBy(dx: offset.width, dy: offset.height)
            return .pixelate(pixelate)
        case .spotlight(var spotlight):
            spotlight.rect = spotlight.rect.offsetBy(dx: offset.width, dy: offset.height)
            return .spotlight(spotlight)
        }
    }

    /// The same annotation in `color`, or `nil` if it has no color (pixelate, spotlight).
    func recolored(_ color: AnnotationColor) -> Annotation? {
        switch self {
        case .arrow(var arrow):
            arrow.color = color
            return .arrow(arrow)
        case .line(var line):
            line.color = color
            return .line(line)
        case .rectangle(var rectangle):
            rectangle.color = color
            return .rectangle(rectangle)
        case .ellipse(var ellipse):
            ellipse.color = color
            return .ellipse(ellipse)
        case .pen(var pen):
            pen.color = color
            return .pen(pen)
        case .highlight(var highlight):
            highlight.color = color
            return .highlight(highlight)
        case .text(var text):
            text.color = color
            return .text(text)
        case .counter(var counter):
            counter.color = color
            return .counter(counter)
        case .pixelate, .spotlight:
            return nil
        }
    }

    /// The same area hidden in `style`, or `nil` if it isn't a pixelate area.
    func restyled(_ style: RedactionStyle) -> Annotation? {
        guard case .pixelate(var pixelate) = self else { return nil }
        pixelate.style = style
        return .pixelate(pixelate)
    }

    /// Handles offered for resizing the annotation.
    var handles: [AnnotationHandle] {
        switch self {
        case .arrow, .line: [.start, .end]
        case .rectangle, .ellipse, .highlight, .pixelate, .spotlight: Self.frameHandles
        // A dot has nothing to stretch.
        case .pen(let pen): pen.isDot ? [] : Self.frameHandles
        case .text, .counter: [.bottomRight]
        }
    }

    private static let frameHandles: [AnnotationHandle] = [.topLeft, .top, .topRight, .right, .bottomRight, .bottom, .bottomLeft, .left]

    /// The two ends of a line-like annotation (arrow, line), which is selected and resized by its
    /// end handles instead of a frame; `nil` for everything else.
    var endpoints: (start: CGPoint, end: CGPoint)? {
        switch self {
        case .arrow(let arrow): (arrow.start, arrow.end)
        case .line(let line): (line.start, line.end)
        default: nil
        }
    }

    /// The same annotation after dragging `handle` by `offset`.
    ///
    /// Works from the drag offset rather than the pointer location, so grabbing a handle
    /// slightly off its center doesn't make the shape jump.
    ///
    /// - Parameter constrained: Snaps arrows and lines to 45°, keeps rectangles square and ellipses
    ///   circular (corner handles only) and keeps a highlight's height, as when drawing them.
    ///   Pen strokes keep their proportions (corner handles only).
    func resized(_ handle: AnnotationHandle, by offset: CGSize, constrained: Bool) -> Annotation {
        /// Moves the endpoint under `handle` by `offset`, snapped to 45° around the other end.
        func moveEndpoint(_ start: inout CGPoint, _ end: inout CGPoint) {
            func moved(_ point: CGPoint, around anchor: CGPoint) -> CGPoint {
                let point = CGPoint(x: point.x + offset.width, y: point.y + offset.height)
                return constrained ? ArrowAnnotation.snappedEnd(from: anchor, to: point) : point
            }
            switch handle {
            case .start: start = moved(start, around: end)
            case .end: end = moved(end, around: start)
            default: break
            }
        }

        switch self {
        case .arrow(var arrow):
            moveEndpoint(&arrow.start, &arrow.end)
            return .arrow(arrow)

        case .line(var line):
            moveEndpoint(&line.start, &line.end)
            return .line(line)

        case .rectangle(var rectangle):
            rectangle.rect = rectangle.rect.resized(handle, by: offset, square: constrained)
            return .rectangle(rectangle)

        case .ellipse(var ellipse):
            ellipse.rect = ellipse.rect.resized(handle, by: offset, square: constrained)
            return .ellipse(ellipse)

        case .pen(let pen):
            return .pen(pen.resized(handle, by: offset, keepingAspectRatio: constrained))

        case .highlight(var highlight):
            let offset = constrained ? CGSize(width: offset.width, height: 0) : offset
            highlight.rect = highlight.rect.resized(handle, by: offset, square: false)
            return .highlight(highlight)

        case .pixelate(var pixelate):
            pixelate.rect = pixelate.rect.resized(handle, by: offset, square: constrained)
            return .pixelate(pixelate)

        case .spotlight(var spotlight):
            spotlight.rect = spotlight.rect.resized(handle, by: offset, square: constrained)
            return .spotlight(spotlight)

        case .text(var text):
            // Scale the font so the text's corner follows the pointer.
            let size = text.size
            guard size.width > 0, size.height > 0 else { return self }
            let ratio = max((size.width + offset.width) / size.width, (size.height + offset.height) / size.height)
            text.fontSize = (text.fontSize * ratio).clamped(to: TextAnnotation.fontSizeRange)
            return .text(text)

        case .counter(var counter):
            // The badge grows around its center, so the corner moves by the change in radius.
            counter.diameter = (counter.diameter + 2 * max(offset.width, offset.height)).clamped(to: CounterAnnotation.diameterRange)
            return .counter(counter)
        }
    }

    /// Which layer the annotation is drawn in, higher on top; clicks hit higher layers first.
    ///
    /// The order follows `CompositionView`: pixelation and spotlight dimming sit on the screenshot,
    /// highlights above them, and `AnnotationLayer` above everything.
    var drawingLayer: Int {
        switch self {
        case .pixelate, .spotlight: 0
        case .highlight: 1
        case .arrow, .line, .rectangle, .ellipse, .pen, .text, .counter: 2
        }
    }

    private static func outline(_ rect: CGRect, contains point: CGPoint, halfWidth: CGFloat, includeInterior: Bool) -> Bool {
        let outer = rect.insetBy(dx: -halfWidth, dy: -halfWidth)
        guard outer.contains(point) else { return false }
        if includeInterior { return true }
        let inner = rect.insetBy(dx: halfWidth, dy: halfWidth)
        return inner.isNull || !inner.contains(point)
    }
}

/// A point on an annotation that can be dragged to resize it.
nonisolated enum AnnotationHandle: Sendable {
    /// Arrow and line endpoints.
    case start, end
    /// Points on the selection frame.
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left
}

nonisolated extension TextAnnotation {
    /// Rendered size of the text (bold system font, matching `AnnotationLayer`).
    var size: CGSize {
        let font = NSFont.systemFont(ofSize: fontSize, weight: .bold)
        return (text as NSString).size(withAttributes: [.font: font])
    }
}

nonisolated extension CGPoint {
    /// Shortest distance from this point to the segment `a`–`b`.
    func distance(toSegmentFrom a: CGPoint, to b: CGPoint) -> CGFloat {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else { return hypot(x - a.x, y - a.y) }

        let t = (((x - a.x) * dx + (y - a.y) * dy) / lengthSquared).clamped(to: 0...1)
        return hypot(x - (a.x + t * dx), y - (a.y + t * dy))
    }
}

extension CGRect {
    /// Rectangle spanning two corner points; `square` makes it a square along the longer side.
    nonisolated init(corner start: CGPoint, to end: CGPoint, square: Bool = false) {
        var width = end.x - start.x
        var height = end.y - start.y
        if square {
            let side = max(abs(width), abs(height))
            width = width < 0 ? -side : side
            height = height < 0 ? -side : side
        }
        self = CGRect(x: start.x, y: start.y, width: width, height: height).standardized
    }
}

nonisolated extension CGRect {
    /// Position of a frame handle on this rectangle.
    func point(for handle: AnnotationHandle) -> CGPoint {
        switch handle {
        case .topLeft: CGPoint(x: minX, y: minY)
        case .top: CGPoint(x: midX, y: minY)
        case .topRight: CGPoint(x: maxX, y: minY)
        case .right: CGPoint(x: maxX, y: midY)
        case .bottomRight: CGPoint(x: maxX, y: maxY)
        case .bottom: CGPoint(x: midX, y: maxY)
        case .bottomLeft: CGPoint(x: minX, y: maxY)
        case .left: CGPoint(x: minX, y: midY)
        case .start, .end: CGPoint(x: midX, y: midY)
        }
    }

    /// The rectangle with the edges under `handle` moved by `offset`. Dragging past the
    /// opposite edge flips it; `square` keeps corner drags square.
    func resized(_ handle: AnnotationHandle, by offset: CGSize, square: Bool) -> CGRect {
        var left = minX, right = maxX, top = minY, bottom = maxY

        switch handle {
        case .topLeft, .left, .bottomLeft: left += offset.width
        case .topRight, .right, .bottomRight: right += offset.width
        default: break
        }
        switch handle {
        case .topLeft, .top, .topRight: top += offset.height
        case .bottomLeft, .bottom, .bottomRight: bottom += offset.height
        default: break
        }

        switch handle {
        case .topLeft: return CGRect(corner: CGPoint(x: maxX, y: maxY), to: CGPoint(x: left, y: top), square: square)
        case .topRight: return CGRect(corner: CGPoint(x: minX, y: maxY), to: CGPoint(x: right, y: top), square: square)
        case .bottomRight: return CGRect(corner: CGPoint(x: minX, y: minY), to: CGPoint(x: right, y: bottom), square: square)
        case .bottomLeft: return CGRect(corner: CGPoint(x: maxX, y: minY), to: CGPoint(x: left, y: bottom), square: square)
        default: return CGRect(corner: CGPoint(x: left, y: top), to: CGPoint(x: right, y: bottom))
        }
    }
}

// MARK: - Rendering

/// Draws vector annotations (everything except highlights, pixelation and spotlights) over the composition.
struct AnnotationLayer: View {
    let annotations: [Annotation]
    /// Position of the screenshot's top-left corner within the layer.
    let origin: CGPoint

    var body: some View {
        Canvas { context, _ in
            context.translateBy(x: origin.x, y: origin.y)
            context.addFilter(.shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 1))

            for annotation in annotations {
                switch annotation {
                case .arrow(let arrow):
                    context.fill(arrow.path, with: .color(arrow.color.color))

                case .line(let line):
                    context.stroke(line.path, with: .color(line.color.color), style: line.strokeStyle)

                case .rectangle(let rectangle):
                    context.stroke(rectangle.path, with: .color(rectangle.color.color), lineWidth: rectangle.lineWidth)

                case .ellipse(let ellipse):
                    context.stroke(ellipse.path, with: .color(ellipse.color.color), lineWidth: ellipse.lineWidth)

                case .pen(let pen):
                    if pen.isDot {
                        context.fill(pen.dotPath, with: .color(pen.color.color))
                    } else {
                        context.stroke(pen.path, with: .color(pen.color.color), style: pen.strokeStyle)
                    }

                case .text(let text):
                    let label = Text(text.text)
                        .font(.system(size: text.fontSize, weight: .bold))
                        .foregroundStyle(text.color.color)
                    context.draw(label, at: text.origin, anchor: .topLeading)

                case .counter(let counter):
                    context.fill(counter.circle, with: .color(counter.color.color))
                    let label = Text("\(counter.number)")
                        .font(.system(size: counter.fontSize, weight: .bold).monospacedDigit())
                        .foregroundStyle(counter.color.contrastingColor)
                    context.draw(label, at: counter.center, anchor: .center)

                case .highlight, .pixelate, .spotlight:
                    // Drawn underneath, by `HighlightLayer` (it needs blending with the image,
                    // which drawing inside this canvas can't do), and on the screenshot itself:
                    // pixelation by `PixelationLayer`, dimming by `SpotlightLayer`.
                    break
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Draws highlights like a marker: tinted, with the content underneath still readable.
/// Sized like the whole canvas, between the composition and `AnnotationLayer`.
///
/// Each highlight is its own view with a blend mode rather than a fill in a `Canvas`: blend modes
/// inside a canvas only mix with what that canvas has drawn, while a view's blend mode mixes
/// with the composition below it, in the editor and in `ImageRenderer` alike.
struct HighlightLayer: View {
    let highlights: [HighlightAnnotation]
    /// Position of the screenshot's top-left corner within the layer.
    let origin: CGPoint

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(highlights) { highlight in
                let style = Self.style(for: highlight.color)
                highlight.path
                    .offsetBy(dx: origin.x, dy: origin.y)
                    .fill(highlight.color.color.opacity(style.opacity))
                    .blendMode(style.blendMode)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    /// Multiply keeps dark text dark and tints light areas, like ink on paper. White multiplies
    /// to nothing, so white highlights are drawn normally instead, as a light wash.
    static func style(for color: AnnotationColor) -> (opacity: Double, blendMode: BlendMode) {
        color == .white ? (0.35, .normal) : (0.45, .multiply)
    }
}

/// Shows a pixelated or blurred copy of the screenshot only inside `rects`.
/// Sized and positioned like the screenshot.
struct RedactionLayer: View {
    let image: CGImage
    let scale: CGFloat
    let rects: [CGRect]

    var body: some View {
        Image(decorative: image, scale: scale)
            .mask { RectsShape(rects: rects) }
            .allowsHitTesting(false)
    }
}

private nonisolated struct RectsShape: Shape {
    let rects: [CGRect]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRects(rects)
        return path
    }
}

/// Dims the screenshot everywhere except inside the spotlights. Sized and positioned like the screenshot.
///
/// It sits on the screenshot rather than in `AnnotationLayer`, so the screenshot's clip
/// (rounded corners, square under a window frame's title bar) shapes the dimming too, and the
/// background, padding and title bar stay undimmed. Annotations are drawn above it.
struct SpotlightLayer: View {
    static let dimming = Color.black.opacity(0.55)

    let spotlights: [SpotlightAnnotation]

    var body: some View {
        SpotlightShape(spotlights: spotlights)
            .fill(Self.dimming)
            .allowsHitTesting(false)
    }
}

/// The screenshot minus the union of the spotlights.
nonisolated struct SpotlightShape: Shape {
    let spotlights: [SpotlightAnnotation]

    func path(in rect: CGRect) -> Path {
        // Union first, then subtract: with even-odd filling alone, overlapping spotlights
        // would turn dark again where they overlap.
        let bright = spotlights.reduce(Path()) { $0.union($1.path) }
        return Path(rect).subtracting(bright)
    }
}

/// Creates pixelated copies of screenshots for `PixelateAnnotation`.
nonisolated enum Pixelator {
    /// Returns `image` made of square blocks `blockSize` pixels wide, each the average color of its area.
    ///
    /// Averages by downscaling with high-quality interpolation, then upscales without interpolation.
    /// (`CIPixellate` samples one pixel per block instead, which lets thin text vanish or flicker.)
    /// Each block keeps a single colour for its whole area, so there is nothing left to recover:
    /// that's why pixelation, not blur (`Blurrer`), is the default and the safe choice.
    static func pixelate(_ image: CGImage, blockSize: CGFloat) -> CGImage? {
        let block = max(Int(blockSize.rounded()), 1)
        let width = image.width
        let height = image.height
        let smallWidth = (width + block - 1) / block
        let smallHeight = (height + block - 1) / block

        let colorSpace = image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

        guard let small = CGContext(data: nil, width: smallWidth, height: smallHeight, bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace, bitmapInfo: bitmapInfo),
              let large = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace, bitmapInfo: bitmapInfo)
        else { return nil }

        small.interpolationQuality = .high
        small.draw(image, in: CGRect(x: 0, y: 0, width: smallWidth, height: smallHeight))
        guard let smallImage = small.makeImage() else { return nil }

        large.interpolationQuality = .none
        // Anchor the block grid at the top-left; partial blocks fall off the bottom/right edges.
        let gridHeight = smallHeight * block
        large.draw(smallImage, in: CGRect(x: 0, y: height - gridHeight, width: smallWidth * block, height: gridHeight))
        return large.makeImage()
    }
}

/// Creates blurred copies of screenshots for `PixelateAnnotation` in the `.blur` style.
///
/// Blur is the "pretty" option, not the "secure" one: a Gaussian blur spreads every pixel
/// smoothly over its neighbours, and short, predictable text (a password, a key, a card number)
/// can sometimes be matched by blurring guesses the same way. Pixelation (`Pixelator`) is safer.
nonisolated enum Blurrer {
    /// Returns `image` blurred with a Gaussian of `radius` pixels, the same size as `image`.
    ///
    /// The image is extended infinitely with its edge pixels before blurring and cropped back
    /// afterwards, so edges blur into themselves rather than into transparent black (which would
    /// show as dark, see-through borders).
    static func blur(_ image: CGImage, radius: CGFloat) -> CGImage? {
        let input = CIImage(cgImage: image)
        let extent = input.extent
        let output = input.clampedToExtent()
            .applyingGaussianBlur(sigma: radius)
            .cropped(to: extent)
        // RGBA output needs an RGB colour space; anything else (e.g. a grayscale import) becomes sRGB.
        let colorSpace = image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
        return CIContext().createCGImage(output, from: extent, format: .RGBA8, colorSpace: colorSpace)
    }
}
