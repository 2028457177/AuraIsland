import AppKit
import SwiftUI

extension IslandTab {
    var order: Int { Self.allCases.firstIndex(of: self) ?? 0 }

    func neighbor(for translation: CGFloat) -> Self? {
        guard translation != 0 else { return nil }
        let index = order + (translation < 0 ? 1 : -1)
        return Self.allCases.indices.contains(index) ? Self.allCases[index] : nil
    }
}

/// One physical gesture can advance at most one page. A vertical or ambiguous
/// start belongs to the list for the remainder of the gesture, including inertia.
@MainActor
final class TabSwipe: ObservableObject {
    static let threshold: CGFloat = 54
    @Published private(set) var translation: CGFloat = 0
    private enum Axis { case pending, horizontal, vertical }
    private var axis = Axis.pending
    private var origin: IslandTab?
    private var delta = CGSize.zero
    private var swallowMomentum = false

    func reset() {
        origin = nil
        axis = .pending
        delta = .zero
        if translation != 0 { translation = 0 }
    }

    func handle(phase: NSEvent.Phase, momentum: NSEvent.Phase,
                dx: CGFloat, dy: CGFloat, tab: IslandTab, select: (IslandTab) -> Void) -> Bool {
        if !momentum.isEmpty { return swallowMomentum }
        if phase.contains(.began) {
            reset()
            swallowMomentum = false
            origin = tab
        }
        guard origin == tab else { return false }
        if phase.contains(.cancelled) {
            let claimed = axis == .horizontal
            withAnimation(IslandPhysics.dragReleaseSpring) { reset() }
            return claimed
        }

        delta.width += dx
        delta.height += dy
        if axis == .pending, max(abs(delta.width), abs(delta.height)) >= 5 {
            axis = abs(delta.width) > 1.5 * abs(delta.height) ? .horizontal : .vertical
        }
        let claimed = axis == .horizontal
        if phase.contains(.ended) {
            let target = claimed && abs(delta.width) >= Self.threshold ? tab.neighbor(for: delta.width) : nil
            swallowMomentum = claimed
            withAnimation(IslandPhysics.tabSwitchSpring) {
                reset()
                if let target { select(target) }
            }
        } else if claimed {
            translation = delta.width
        }
        return claimed
    }
}

/// Only the current page follows the fingers. Keep the header, notch and
/// theme controls stationary and avoid invalidating the full panel per event.
struct SwipeFeedback: ViewModifier {
    @ObservedObject var swipe: TabSwipe
    let tab: IslandTab
    let theme: IslandTheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let raw = swipe.translation
        let target = tab.neighbor(for: raw)
        let reached = abs(raw) >= TabSwipe.threshold
        let offset = IslandPhysics.rubberBandOffset(raw, limit: target == nil ? 12 : 54, resistance: 1)
        content
            .offset(x: reduceMotion ? 0 : offset)
            .overlay(alignment: raw < 0 ? .trailing : .leading) {
                if let target, !reduceMotion {
                    Image(systemName: target.iconName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(reached ? theme.primaryButtonForeground : theme.textSecondary)
                        .frame(width: 28, height: 28)
                        .background {
                            Circle().fill(reached ? AnyShapeStyle(theme.primaryButtonGradient) : AnyShapeStyle(theme.cardHoverFill))
                        }
                        .scaleEffect(reached ? 1 : 0.84)
                        .animation(IslandPhysics.microSpring, value: reached)
                        .opacity(min(1, abs(raw) / TabSwipe.threshold))
                        .offset(x: raw < 0 ? 12 : -12)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                }
            }
    }
}
