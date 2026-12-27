import SwiftUI

/// Keep the last frame in place while the launcher is unattended.
struct InteractiveCoast: View {
    let theme: IslandTheme
    let isDay: Bool
    let isSnapshot: Bool
    let isVisible: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var input = CoastInput()

    var body: some View {
        if reduceMotion || isSnapshot {
            CoastalScene(theme: theme, isDay: isDay)
                .equatable()
                .allowsHitTesting(false)
        } else {
            GeometryReader { proxy in
                ZStack {
                    StaticCoastalBackdrop(theme: theme, isDay: isDay)
                        .equatable()

                    TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !isVisible || input.isResting)) { tick in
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
                .task(id: isVisible && !input.isResting) {
                    guard isVisible, !input.isResting else { return }
                    // One deadline per burst. Mouse movement only extends the
                    // deadline, without scheduling a task for each event.
                    while !Task.isCancelled {
                        let delay = input.deadline - ProcessInfo.processInfo.systemUptime
                        if delay <= 0 { input.isResting = true; return }
                        do { try await Task.sleep(for: .seconds(delay), tolerance: .milliseconds(100)) }
                        catch { return }
                    }
                }
                .onChange(of: isVisible) { _, visible in
                    if visible { input.wake() }
                }
                .onContinuousHover { phase in
                    let now = Date.timeIntervalSinceReferenceDate
                    if case .active(let point) = phase, point.x >= proxy.size.width * 0.5 {
                        input.wake()
                        guard !isDay else { return }
                        let y = point.y / max(1, proxy.size.height)
                        input.steer(toward: max(-0.44, min(0.52, (y - 0.46) * 1.8)), at: now)
                    } else if input.target != nil {
                        input.wake()
                        input.steer(toward: nil, at: now)
                    }
                }
                .onTapGesture(coordinateSpace: .local) { point in
                    guard point.x > proxy.size.width * 0.5 else { return }
                    input.tappedAt = Date()
                    input.wake()
                }
                .onAppear { input.wake() }
                .onDisappear { input.reset() }
            }
            .accessibilityHidden(true)
        }
    }
}

/// Sample input on the scene clock instead of rendering once per mouse event.
private final class CoastInput: ObservableObject {
    @Published var isResting = false
    private(set) var deadline = ProcessInfo.processInfo.systemUptime + 3
    func wake() {
        deadline = ProcessInfo.processInfo.systemUptime + 3
        if isResting { isResting = false }
    }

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
