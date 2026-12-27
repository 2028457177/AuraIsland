import SwiftUI

/// Renders the static coastal backdrop once per `(theme, isDay, size)` and only runs
/// a lightweight `TimelineView` for moving elements while visible and hovered.
struct InteractiveCoast: View {
    let theme: IslandTheme
    let isDay: Bool
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var input = CoastInput()

    var body: some View {
        if reduceMotion || !active {
            CoastalScene(theme: theme, isDay: isDay)
                .equatable()
                .allowsHitTesting(false)
        } else {
            GeometryReader { proxy in
                ZStack {
                    StaticCoastalBackdrop(theme: theme, isDay: isDay)
                        .equatable()
                        .drawingGroup()

                    TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { tick in
                        let time = tick.date.timeIntervalSinceReferenceDate
                        ZStack {
                            DynamicCoastalOverlay(
                                theme: theme,
                                isDay: isDay,
                                time: time,
                                beamSlope: input.slope(at: time),
                                pulseAge: tick.date.timeIntervalSince(input.tappedAt)
                            )
                            StaticCoastalForeground(theme: theme, isDay: isDay)
                                .equatable()
                            if !isDay {
                                CoastalLanternGlowOverlay(time: time)
                            }
                        }
                    }
                }
                .mask { CoastalScene.edgeMask }
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    guard active, !isDay else { return }
                    let now = Date.timeIntervalSinceReferenceDate
                    if case .active(let point) = phase, point.x >= proxy.size.width * 0.5 {
                        let y = point.y / max(1, proxy.size.height)
                        input.steer(toward: max(-0.44, min(0.52, (y - 0.46) * 1.8)), at: now)
                    } else if input.target != nil {
                        input.steer(toward: nil, at: now)
                    }
                }
                .onTapGesture(coordinateSpace: .local) { point in
                    guard active, point.x > proxy.size.width * 0.5 else { return }
                    input.tappedAt = Date()
                }
                .onDisappear { input.reset() }
            }
            .accessibilityHidden(true)
        }
    }
}

/// Sample input on the scene clock instead of rendering once per mouse event.
private final class CoastInput: ObservableObject {
    var tappedAt = Date.distantPast
    func reset() {
        target = nil
        changedAt = 0
        tappedAt = .distantPast
    }

    var target: CGFloat?
    private var start: CGFloat = 0
    private var changedAt: TimeInterval = 0

    func slope(at time: TimeInterval) -> CGFloat {
        let destination = target ?? (0.12 + 0.25 * sin(time * 1.25))
        let t = max(0, time - changedAt) * 17
        return destination + (start - destination) * exp(-t)
    }

    func steer(toward slope: CGFloat?, at time: TimeInterval) {
        start = self.slope(at: time)
        changedAt = time
        target = slope
    }
}
