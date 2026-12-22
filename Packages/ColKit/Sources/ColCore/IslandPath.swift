import CoreGraphics

public enum IslandPath {
    /// The island's outline in a top-left space: the top edge lies on y = 0 and the body is centred on `centerX`.
    ///
    /// Every shape is built from the same sequence of segments, so Core Animation can morph one into another.
    /// The lower corners use a curve that eases into the straight edges (continuous curvature), which reads softer
    /// than a circular arc at the same radius.
    public static func make(_ shape: IslandShape, centerX: CGFloat) -> CGPath {
        if shape.isFloating { return floating(shape, centerX: centerX) }
        let ear = max(0, min(shape.earRadius, shape.height / 3))
        let left = centerX - shape.width / 2
        let right = centerX + shape.width / 2
        let bottom = shape.height
        // How far the corner reaches along each edge, kept inside the straight part of the body.
        let reach = max(0, min(shape.cornerRadius * smoothing, (bottom - ear), shape.width / 2))
        let handle = reach * handleRatio

        let path = CGMutablePath()
        path.move(to: CGPoint(x: left - ear, y: 0))
        path.addQuadCurve(to: CGPoint(x: left, y: ear), control: CGPoint(x: left, y: 0))
        path.addLine(to: CGPoint(x: left, y: bottom - reach))
        path.addCurve(
            to: CGPoint(x: left + reach, y: bottom),
            control1: CGPoint(x: left, y: bottom - handle),
            control2: CGPoint(x: left + handle, y: bottom)
        )
        path.addLine(to: CGPoint(x: right - reach, y: bottom))
        path.addCurve(
            to: CGPoint(x: right, y: bottom - reach),
            control1: CGPoint(x: right - handle, y: bottom),
            control2: CGPoint(x: right, y: bottom - handle)
        )
        path.addLine(to: CGPoint(x: right, y: ear))
        path.addQuadCurve(to: CGPoint(x: right + ear, y: 0), control: CGPoint(x: right, y: 0))
        path.closeSubpath()
        return path
    }

    /// The floating island: the same corner four times over.
    private static func floating(_ shape: IslandShape, centerX: CGFloat) -> CGPath {
        rounded(CGRect(x: centerX - shape.width / 2, y: shape.gap, width: shape.width, height: shape.height), radius: shape.cornerRadius)
    }

    /// A rectangle with the island's continuous corners, always drawn with the same segments: the floating island, and
    /// the intro's waves around it, which may reach past the top edge.
    public static func rounded(_ rect: CGRect, radius cornerRadius: CGFloat) -> CGPath {
        let left = rect.minX, right = rect.maxX
        let top = rect.minY, bottom = rect.maxY
        let (reach, handle) = corner(radius: cornerRadius, in: rect.size)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: left + reach, y: top))
        path.addCurve(to: CGPoint(x: left, y: top + reach), control1: CGPoint(x: left + handle, y: top), control2: CGPoint(x: left, y: top + handle))
        path.addLine(to: CGPoint(x: left, y: bottom - reach))
        path.addCurve(to: CGPoint(x: left + reach, y: bottom), control1: CGPoint(x: left, y: bottom - handle), control2: CGPoint(x: left + handle, y: bottom))
        path.addLine(to: CGPoint(x: right - reach, y: bottom))
        path.addCurve(to: CGPoint(x: right, y: bottom - reach), control1: CGPoint(x: right - handle, y: bottom), control2: CGPoint(x: right, y: bottom - handle))
        path.addLine(to: CGPoint(x: right, y: top + reach))
        path.addCurve(to: CGPoint(x: right - reach, y: top), control1: CGPoint(x: right, y: top + handle), control2: CGPoint(x: right - handle, y: top))
        path.closeSubpath()
        return path
    }

    /// A floating corner's reach along each edge, and the distance of its handles. An island too slim for the wide
    /// continuous corner, a capsule, has two halves of a circle at its ends instead.
    static func corner(radius: CGFloat, in size: CGSize) -> (reach: CGFloat, handle: CGFloat) {
        let limit = min(size.height, size.width) / 2
        let radius = min(radius, limit), wide = radius * smoothing
        guard radius > 0 else { return (0, 0) }
        let reach = min(wide, limit)
        let roundness = (wide - reach) / (wide - radius)
        return (reach, reach * (handleRatio + (circleRatio - handleRatio) * roundness))
    }

    /// A continuous corner spreads over more of each edge than a circular arc of the same radius.
    static let smoothing: CGFloat = 1.28
    /// Distance of the Bézier handles from the corner, as a share of the reach. A circle would sit at 0.448.
    static let handleRatio: CGFloat = 0.36
    /// The same for a quarter of a circle.
    static let circleRatio: CGFloat = 0.448
}
