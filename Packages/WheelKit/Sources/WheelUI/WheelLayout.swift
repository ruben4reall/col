import CoreGraphics
import Foundation

/// Where the petals of a wheel sit, and which one is under a point. What is drawn and what is hit come from here.
///
/// Up to eight petals make one ring, the first at the top and the rest clockwise. More go to a second ring around it:
/// the first ones, the most useful, stay nearest the pointer.
public struct WheelLayout: Equatable, Sendable {
    public struct Petal: Equatable, Sendable {
        /// The middle of the petal, in radians, counterclockwise from three o'clock.
        public let angle: CGFloat
        /// How much of the circle it has.
        public let span: CGFloat
        public let inner: CGFloat
        public let outer: CGFloat
    }

    /// The hole the dragged file sits in.
    public static let hole: CGFloat = 50
    static let depth: CGFloat = 78
    static let secondDepth: CGFloat = 66
    static let gap: CGFloat = 6
    /// The glass reaches this far past the petals, on both sides.
    static let rim: CGFloat = 8
    static let ringLimit = 8
    /// Room around the glass for a petal that grows and for the shadow.
    static let margin: CGFloat = 34

    public let petals: [Petal]
    public let radius: CGFloat

    public init(count: Int) {
        let first = Self.hole, firstEnd = Self.hole + Self.depth
        guard count > Self.ringLimit else {
            petals = Self.ring(count, inner: first, outer: firstEnd)
            radius = firstEnd + Self.rim
            return
        }
        let second = firstEnd + Self.gap, secondEnd = second + Self.secondDepth
        // Petals about as wide in both rings, so none is harder to reach than another.
        let a = (first + firstEnd) / 2, b = (second + secondEnd) / 2
        let inside = min(Self.ringLimit, max(4, Int((CGFloat(count) * a / (a + b)).rounded())))
        petals = Self.ring(inside, inner: first, outer: firstEnd) + Self.ring(count - inside, inner: second, outer: secondEnd)
        radius = secondEnd + Self.rim
    }

    private static func ring(_ count: Int, inner: CGFloat, outer: CGFloat) -> [Petal] {
        guard count > 0 else { return [] }
        let span = 2 * CGFloat.pi / CGFloat(count)
        return (0..<count).map { Petal(angle: .pi / 2 - CGFloat($0) * span, span: span, inner: inner, outer: outer) }
    }

    /// The side of the square the wheel is drawn in.
    public var side: CGFloat { ((radius + Self.margin) * 2).rounded() }

    /// The petal under a point given from the centre of the wheel. The gaps belong to the nearest petal, and so does the
    /// glass around the ring: only the hole and the outside are nobody's.
    public func index(at point: CGPoint) -> Int? {
        let distance = hypot(point.x, point.y)
        guard distance >= Self.hole - Self.rim, distance <= radius + 4 else { return nil }
        let angle = atan2(point.y, point.x)
        let rings = Set(petals.map(\.inner)).sorted()
        let inner = rings.last { distance >= $0 - Self.gap / 2 } ?? rings.first
        return petals.indices.filter { petals[$0].inner == inner }.min { a, b in
            Self.distance(angle, petals[a].angle) < Self.distance(angle, petals[b].angle)
        }
    }

    private static func distance(_ a: CGFloat, _ b: CGFloat) -> CGFloat {
        let turn = 2 * CGFloat.pi
        let d = abs(a - b).truncatingRemainder(dividingBy: turn)
        return min(d, turn - d)
    }

    /// How far round it is, clockwise, from one angle to another.
    private static func sweep(from a: CGFloat, to b: CGFloat) -> CGFloat {
        let turn = 2 * CGFloat.pi
        let d = (a - b).truncatingRemainder(dividingBy: turn)
        return d < 0 ? d + turn : d
    }

    /// Where a petal's label is centred, from the centre of the wheel: a little past the middle, where it is widest.
    public func labelCentre(_ i: Int) -> CGPoint {
        let p = petals[i]
        let r = p.inner + (p.outer - p.inner) * 0.54
        return CGPoint(x: cos(p.angle) * r, y: sin(p.angle) * r)
    }

    /// Whether boxes given from a label's centre (a picture, lines of text) stay clear of the petal's edges.
    public func holds(_ boxes: [CGRect], in i: Int) -> Bool {
        let p = petals[i]
        let c = labelCentre(i)
        return boxes.allSatisfy { box in
            [CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.minX, y: box.maxY), CGPoint(x: box.maxX, y: box.minY), CGPoint(x: box.maxX, y: box.maxY)]
                .allSatisfy { corner in
                    let x = c.x + corner.x, y = c.y + corner.y
                    let r = hypot(x, y)
                    guard r > p.inner + 2, r < p.outer - 3 else { return false }
                    let off = p.span / 2 - Self.distance(atan2(y, x), p.angle)
                    return off > 0 && r * sin(min(off, .pi / 2)) > Self.gap / 2 + 3
                }
        }
    }

    // MARK: Outlines (from the centre of the wheel, y up)

    /// A petal: two sides that keep the same gap to their neighbours all the way, an arc at each end, and true round
    /// corners, wide ones outside and small ones inside.
    public func path(_ i: Int, grown: CGFloat = 0) -> CGPath {
        let p = petals[i]
        guard p.span < 2 * .pi - 0.01 else {
            return Self.ringPath(inner: p.inner, outer: p.outer + grown)
        }
        let half = Self.gap / 2 - min(grown, 1.5) / 2
        let outer = p.outer + grown
        let width = 2 * (p.inner + (outer - p.inner) * 0.7) * sin(min(p.span, .pi) / 2)
        let big = min(22, width * 0.28, (outer - p.inner) * 0.34)
        let small = min(9, big * 0.5)

        // One side of the petal, at `a` from its middle, `s` telling which: the corner's centre, where it leaves the
        // side, and the angle at which it meets the arc.
        func corner(_ s: CGFloat, radius r: CGFloat, fillet f: CGFloat, outside: Bool) -> (centre: CGPoint, onSide: CGPoint, onArc: CGFloat) {
            let along = p.angle + s * p.span / 2
            let u = CGPoint(x: cos(along), y: sin(along))
            let n = CGPoint(x: s * sin(along), y: -s * cos(along))
            let reach = outside ? r - f : r + f
            let a = sqrt(max(0, reach * reach - (half + f) * (half + f)))
            let centre = CGPoint(x: u.x * a + n.x * (half + f), y: u.y * a + n.y * (half + f))
            return (centre, CGPoint(x: u.x * a + n.x * half, y: u.y * a + n.y * half), atan2(centre.y, centre.x))
        }
        let o1 = corner(1, radius: outer, fillet: big, outside: true), o2 = corner(-1, radius: outer, fillet: big, outside: true)
        let i1 = corner(1, radius: p.inner, fillet: small, outside: false), i2 = corner(-1, radius: p.inner, fillet: small, outside: false)

        let path = CGMutablePath()
        /// Round a corner to a point on its circle, the short way: a corner is always less than half a turn.
        func turn(_ centre: CGPoint, _ radius: CGFloat, from: CGPoint, to: CGPoint) {
            let start = atan2(from.y - centre.y, from.x - centre.x)
            var sweep = atan2(to.y - centre.y, to.x - centre.x) - start
            if sweep > .pi { sweep -= 2 * .pi }
            if sweep < -.pi { sweep += 2 * .pi }
            path.addRelativeArc(center: centre, radius: radius, startAngle: start, delta: sweep)
        }
        func onCircle(_ r: CGFloat, _ angle: CGFloat) -> CGPoint { CGPoint(x: cos(angle) * r, y: sin(angle) * r) }
        // Clockwise from the inner corner of the first side.
        path.move(to: i1.onSide)
        path.addLine(to: o1.onSide)
        turn(o1.centre, big, from: o1.onSide, to: onCircle(outer, o1.onArc))
        path.addRelativeArc(center: .zero, radius: outer, startAngle: o1.onArc, delta: -Self.sweep(from: o1.onArc, to: o2.onArc))
        turn(o2.centre, big, from: onCircle(outer, o2.onArc), to: o2.onSide)
        path.addLine(to: i2.onSide)
        turn(i2.centre, small, from: i2.onSide, to: onCircle(p.inner, i2.onArc))
        path.addRelativeArc(center: .zero, radius: p.inner, startAngle: i2.onArc, delta: Self.sweep(from: i1.onArc, to: i2.onArc))
        turn(i1.centre, small, from: onCircle(p.inner, i1.onArc), to: i1.onSide)
        path.closeSubpath()
        return path
    }

    /// The glass: a disc with the hole the file sits in.
    public var glass: CGPath { Self.ringPath(inner: Self.hole - Self.rim, outer: radius) }

    static func ringPath(inner: CGFloat, outer: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.addEllipse(in: CGRect(x: -outer, y: -outer, width: outer * 2, height: outer * 2))
        // Wound the other way, so it stays a hole whatever the fill rule.
        path.move(to: CGPoint(x: inner, y: 0))
        path.addArc(center: .zero, radius: inner, startAngle: 0, endAngle: -2 * .pi, clockwise: true)
        path.closeSubpath()
        return path
    }
}
