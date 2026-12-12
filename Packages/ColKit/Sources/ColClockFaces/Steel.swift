import AppKit

/// Metal, as light draws it: turned rings, applied markers, hands.
enum Steel {
    /// A polished ring: hard changes from light to dark.
    static func polish(_ context: CGContext, _ outer: CGFloat, _ inner: CGFloat, turned: Bool = false) {
        let values: [(CGFloat, CGFloat)] = [
            (0, 0.82), (0.05, 0.50), (0.10, 0.26), (0.16, 0.62), (0.22, 0.34), (0.30, 0.20), (0.38, 0.52), (0.45, 0.28),
            (0.52, 0.16), (0.60, 0.44), (0.68, 0.24), (0.75, 0.60), (0.81, 0.97), (0.86, 1.0), (0.90, 0.70), (0.95, 0.96), (1, 0.82),
        ]
        ring(context, outer, inner, values.map { ($0.0, turned ? 1.08 - $0.1 : $0.1) })
    }

    /// A brushed ring: slow changes, and the fine circles the brush leaves.
    static func brush(_ context: CGContext, _ outer: CGFloat, _ inner: CGFloat, dark: CGFloat = 0) {
        let values: [(CGFloat, CGFloat)] = [
            (0, 0.74), (0.09, 0.50), (0.20, 0.60), (0.31, 0.40), (0.42, 0.50), (0.52, 0.34), (0.63, 0.46), (0.73, 0.55),
            (0.84, 0.86), (0.92, 0.62), (1, 0.74),
        ]
        ring(context, outer, inner, values.map { ($0.0, $0.1 * (1 - dark)) })
        context.scoped {
            context.clipRing(outer, inner)
            var grain = Grain(41)
            let step = max((outer - inner) / 90, 0.35)
            context.setLineWidth(step)
            for radius in stride(from: inner, to: outer, by: step) {
                let value = grain.next()
                context.setStrokeColor(CGColor(gray: value > 0.5 ? 1 : 0, alpha: abs(value - 0.5) * 0.16))
                context.beginPath()
                context.disc(radius)
                context.strokePath()
            }
        }
    }

    private static func ring(_ context: CGContext, _ outer: CGFloat, _ inner: CGFloat, _ values: [(CGFloat, CGFloat)]) {
        context.scoped {
            context.clipRing(outer, inner)
            context.fillConic(values.map { ($0.0, tone($0.1).cg()) })
        }
    }

    /// Steel is a little blue in its shadows.
    static func tone(_ light: CGFloat) -> Tone {
        Tone(light * 0.975, light * 0.99, min(light * 1.02 + 0.006, 1))
    }

    /// A bar of polished steel along y, light on its left flank and dark on its right, as a bevelled marker or hand.
    enum Finish { case bright, blued, black }

    /// `finish`: steel as it is, fired to a deep blue as hands are over a light dial, or blackened.
    static func bar(_ context: CGContext, _ path: CGPath, finish: Finish = .bright) {
        let box = path.boundingBoxOfPath
        func tone(_ light: CGFloat) -> Tone {
            switch finish {
            case .bright: Self.tone(light)
            case .blued: Tone(0.015 + light * light * 0.13, 0.03 + light * light * 0.25, 0.10 + light * light * 0.52)
            case .black: Tone(white: 0.035 + light * light * 0.22)
            }
        }
        context.scoped {
            context.addPath(path)
            context.clip()
            context.fillLinear([
                (0, tone(1.0).cg()), (0.22, tone(0.88).cg()), (0.499, tone(0.74).cg()),
                (0.501, tone(0.46).cg()), (0.80, tone(0.34).cg()), (1, tone(0.58).cg()),
            ], from: CGPoint(x: box.minX, y: 0), to: CGPoint(x: box.maxX, y: 0))
        }
    }
}
