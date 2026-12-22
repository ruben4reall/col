import AppKit
import ColCore

/// How the island moves between states. Opening overshoots a little, like something with weight; closing settles
/// without a bounce so the island tucks back into the notch cleanly.
@MainActor
enum Motion {
    ///
    /// A floating island has no notch to tuck into: it settles with a touch of give instead, like something that hangs
    /// in the air.
    static func animation(toward state: IslandState, floats: Bool = false) -> CABasicAnimation {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let fade = CABasicAnimation()
            fade.duration = 0.2
            fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            return fade
        }
        let factor = Preferences.motionStyle.factor
        let spring = switch state {
        case .expanded: CASpringAnimation(perceptualDuration: 0.5 * factor, bounce: 0.22)
        // The pointer brings the peek on all day long: the quietest of the three, a touch of give and no wobble.
        case .peek: CASpringAnimation(perceptualDuration: 0.35 * factor, bounce: 0.2)
        case .collapsed: CASpringAnimation(perceptualDuration: (floats ? 0.45 : 0.38) * factor, bounce: floats ? 0.18 : 0)
        }
        spring.duration = spring.settlingDuration
        return spring
    }

    /// Pointer rest before a peeking island opens by itself.
    static var hoverDwell: Duration { .milliseconds(Int(Preferences.hoverDelay * 1000)) }
    /// Time the pointer may spend off the open island before it closes.
    static let exitGrace: Duration = .milliseconds(220)
}
