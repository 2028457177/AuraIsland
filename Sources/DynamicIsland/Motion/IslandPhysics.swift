import SwiftUI

// MARK: - Island Spring Physics & Jelly Deformation Engine

public enum IslandPhysics {
    /// A short overshoot with a definite end avoids relayout for the long
    /// sub-pixel tail of a spring on a 600-point wide window.
    public static let expandSpring: Animation = .timingCurve(0.22, 0.72, 0.22, 1.14, duration: 0.36)

    public static let collapseSpring: Animation = .spring(duration: 0.30, bounce: 0.05)

    /// Reach the exact hardware edge without the last few pixels of spring settling.
    public static let collapseAnimation: Animation = .timingCurve(0.29, 0.0, 0.13, 1, duration: 0.25)

    /// Nimble hover peek expansion.
    public static let peekSpring: Animation = .spring(duration: 0.34, bounce: 0.14)

    /// Expressive elastic pop for transient HUD pills (charging, shelf drop, timer done).
    public static let hudPopSpring: Animation = .spring(duration: 0.38, bounce: 0.24)

    /// Smooth capsule morph when switching tabs inside the expanded island.
    public static let tabSwitchSpring: Animation = .spring(duration: 0.34, bounce: 0.14)

    /// Tactile micro-interaction spring for buttons and theme pills.
    public static let microSpring: Animation = .spring(duration: 0.22, bounce: 0.16)

    /// Instant, crisp elastic snap-back the millisecond the user releases a drag pull.
    public static let dragReleaseSpring: Animation = .spring(duration: 0.26, bounce: 0.26)

    /// Asymmetric content reveal: settles in smoothly slightly after the shell starts opening.
    public static let contentAppearAnimation: Animation = .easeOut(duration: 0.22).delay(0.04)

    /// Asymmetric content dismiss: vanishes swiftly so text/controls are never squashed by the collapsing shell.
    public static let contentDisappearAnimation: Animation = .easeIn(duration: 0.12)

    /// Returns the direction-appropriate liquid spring curve for the target island mode.
    public static func modeAnimation(for targetMode: IslandMode) -> Animation {
        switch targetMode {
        case .expanded:
            return expandSpring
        case .peek:
            return peekSpring
        case .collapsed:
            return collapseAnimation
        }
    }

    /// Selects the ideal physical spring curve for a given island mode transition.
    public static func transitionAnimation(from oldMode: IslandMode, to newMode: IslandMode) -> Animation {
        modeAnimation(for: newMode)
    }

    // MARK: - Interactive Rubber-Band & Jelly Stretch Math

    /// Classic Apple asymptotic rubber-band resistance: yields smoothly near zero, resists strongly past `limit`.
    public static func rubberBandOffset(
        _ rawOffset: CGFloat,
        limit: CGFloat = 24,
        resistance: CGFloat = 0.55
    ) -> CGFloat {
        guard limit > 0 else { return 0 }
        let absOffset = abs(rawOffset)
        let damped = (1.0 - (1.0 / ((absOffset * resistance / limit) + 1.0))) * limit
        return rawOffset >= 0 ? damped : -damped
    }

    /// Subtle tactile press scale factor.
    public static func pressScale(isPressed: Bool, intensity: CGFloat = 0.032) -> CGFloat {
        isPressed ? max(0.88, 1.0 - intensity) : 1.0
    }
}

// MARK: - Tactile Micro-Spring Button Style

public struct IslandPressButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    public let pressScaleIntensity: CGFloat

    public init(pressScaleIntensity: CGFloat = 0.045) {
        self.pressScaleIntensity = pressScaleIntensity
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1 : IslandPhysics.pressScale(isPressed: configuration.isPressed, intensity: pressScaleIntensity))
            .brightness(configuration.isPressed ? 0.06 : 0.0)
            .animation(configuration.isPressed ? .easeOut(duration: 0.075) : IslandPhysics.microSpring, value: configuration.isPressed)
    }
}
