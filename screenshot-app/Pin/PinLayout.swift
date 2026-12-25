import CoreGraphics

/// Size and position of a pin: a pure function of the image, the screen and the scale.
struct PinLayout {
    /// Largest part of the screen a new pin covers, in each direction.
    static let maximumScreenFraction: CGFloat = 0.6
    /// Shrinking stops here, so a pin stays easy to see and grab.
    private static let minimumLongSide: CGFloat = 80
    private static let minimumShortSide: CGFloat = 16
    private static let screenMargin: CGFloat = 24
    /// Each open pin moves the next one by this much, so new pins don't hide earlier ones.
    private static let cascadeStep: CGFloat = 28
    private static let cascadeLength = 8

    /// Image size in points: the pin's size at scale 1.
    let imageSize: CGSize

    /// Real size, or smaller to stay within `maximumScreenFraction` of `visibleFrame`.
    func initialScale(in visibleFrame: CGRect) -> CGFloat {
        min(1, fittingScale(in: visibleFrame) * Self.maximumScreenFraction)
    }

    /// Scales the user can resize to: up to filling the screen, or real size if that's larger.
    func scaleRange(in visibleFrame: CGRect) -> ClosedRange<CGFloat> {
        let longSide = max(imageSize.width, imageSize.height)
        let shortSide = min(imageSize.width, imageSize.height)
        let readable = max(Self.minimumLongSide / longSide, Self.minimumShortSide / shortSide)
        // Images that are tiny, or very long and thin, may already open smaller than that.
        return min(readable, initialScale(in: visibleFrame))...max(1, fittingScale(in: visibleFrame))
    }

    /// Whole points: windows can't have fractional sizes.
    func size(at scale: CGFloat) -> CGSize {
        CGSize(width: max((imageSize.width * scale).rounded(), 1), height: max((imageSize.height * scale).rounded(), 1))
    }

    /// Top-right corner of the screen, out of the way of the centered editor.
    /// - Parameter index: Number of pins already open.
    func initialFrame(in visibleFrame: CGRect, index: Int) -> CGRect {
        let size = size(at: initialScale(in: visibleFrame))
        let offset = Self.screenMargin + CGFloat(index % Self.cascadeLength) * Self.cascadeStep
        return CGRect(
            x: max(visibleFrame.maxX - offset - size.width, visibleFrame.minX).rounded(),
            y: max(visibleFrame.maxY - offset - size.height, visibleFrame.minY).rounded(),
            width: size.width,
            height: size.height
        )
    }

    /// `frame` resized to `scale`, keeping the point of the image under `anchor` in place.
    func frame(_ frame: CGRect, scaledTo scale: CGFloat, around anchor: CGPoint) -> CGRect {
        let size = size(at: scale)
        let unit = CGPoint(x: (anchor.x - frame.minX) / frame.width, y: (anchor.y - frame.minY) / frame.height)
        return CGRect(
            x: (anchor.x - unit.x * size.width).rounded(),
            y: (anchor.y - unit.y * size.height).rounded(),
            width: size.width,
            height: size.height
        )
    }

    private func fittingScale(in visibleFrame: CGRect) -> CGFloat {
        min(visibleFrame.width / imageSize.width, visibleFrame.height / imageSize.height)
    }
}
