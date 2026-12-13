import CoreGraphics

// A document can hold any number: a size of 1e300, a width that is not one. `Int(_:)` stops the whole app on those, so
// in this module the plain conversions below take the standard ones' place. They cut the decimals just the same, and
// hold what no page, sheet or film could mean at a thousand million million, not a number at 0.

extension Int {
    init(_ value: Double) {
        self = value.isNaN ? 0 : Int(exactly: Swift.min(1e15, Swift.max(-1e15, value)).rounded(.towardZero)) ?? 0
    }

    init(_ value: CGFloat) { self.init(Double(value)) }
}
