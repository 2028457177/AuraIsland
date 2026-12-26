import SwiftUI

/// AuraIsland 1.0 System Telemetry & Commercial Quick-Control Cockpit in Midnight Rose:
/// - Top telemetry row: Battery Ring + CPU & MEM Midnight Rose Sparklines
/// - Bottom Quick-Control Strip: Interactive Volume Slider + Mute, Keep Awake toggle, Quick Screenshot.
public struct SystemTabView: View {
    @ObservedObject public var store: IslandStateStore
    @StateObject private var volumeDragState = VolumeDragState()

    public init(store: IslandStateStore) {
        self.store = store
    }

    private var theme: IslandTheme { .midnightRose }
    private var snapshot: SystemMetricsSnapshot { store.metrics.current }
    private var controls: SystemControlService { store.systemControl }
    private var isNotched: Bool { store.notchMetrics.hasNotch }

    private var batteryRingColor: Color {
        let battery = snapshot.battery
        if battery.isCharging { return IslandColors.statusSuccess }
        if battery.percentage <= 20 { return IslandColors.statusCritical }
        if battery.percentage <= 40 { return IslandColors.statusWarning }
        return IslandColors.statusSuccess
    }

    private var displayedVolumeFraction: Double {
        if controls.isMuted && volumeDragState.dragFraction == nil {
            return 0
        }
        return volumeDragState.dragFraction ?? controls.volumeFraction
    }

    private var displayedVolumePercent: Int {
        if let drag = volumeDragState.dragFraction {
            return Int((drag * 100.0).rounded())
        }
        return controls.isMuted ? 0 : controls.volume
    }

    public var body: some View {
        let cardsHeight: CGFloat = isNotched ? 130 : 102

        VStack(spacing: isNotched ? 12 : 9) {
            HStack(spacing: isNotched ? 12 : 10) {
                batteryCard(height: cardsHeight)
                sparklineMetricCard(
                    title: "CPU",
                    valueText: "\(snapshot.cpuPercent)%",
                    subtitle: "实时负载",
                    points: store.metrics.cpuHistory,
                    lineColors: [IslandColors.roseQuartz, IslandColors.sakuraVelvet],
                    accentColor: IslandColors.roseQuartz,
                    height: cardsHeight
                )
                sparklineMetricCard(
                    title: "MEM",
                    valueText: "\(snapshot.memoryPercent)%",
                    subtitle: snapshot.formattedMemorySummary,
                    points: store.metrics.memoryHistory,
                    lineColors: [IslandColors.sakuraVelvet, IslandColors.champagneBlush],
                    accentColor: IslandColors.sakuraVelvet,
                    height: cardsHeight
                )
            }
            .frame(height: cardsHeight)

            quickControlBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Top Telemetry Row

    private func batteryCard(height: CGFloat) -> some View {
        let battery = snapshot.battery
        let ringSize: CGFloat = isNotched ? IslandLayout.batteryRingDiameter : 56

        return VStack(spacing: isNotched ? 8 : 6) {
            Spacer(minLength: 0)

            ZStack {
                Circle()
                    .stroke(IslandColors.obsidianControlTrack, lineWidth: IslandStroke.miniRingWidth)
                    .frame(width: ringSize, height: ringSize)

                Circle()
                    .trim(from: 0, to: max(0.05, battery.fraction))
                    .stroke(
                        LinearGradient(
                            colors: [batteryRingColor, IslandColors.champagneBlush.opacity(0.85)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: IslandStroke.miniRingWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: ringSize, height: ringSize)
                    .shadow(color: batteryRingColor.opacity(0.42), radius: 6, x: 0, y: 0)

                VStack(spacing: 1) {
                    if battery.isCharging {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: isNotched ? 9.5 : 8.5, weight: .bold))
                            .foregroundStyle(batteryRingColor)
                    }
                    Text("\(battery.percentage)%")
                        .font(isNotched ? .system(size: 13.5, weight: .semibold, design: .monospaced) : IslandTypography.monoValue)
                        .foregroundStyle(theme.textPrimary)
                        .islandTabularNumbers()
                }
            }

            Spacer(minLength: 0)

            Text(battery.statusDescription)
                .font(IslandTypography.micro)
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .frame(width: isNotched ? 132 : 114, height: height)
        .islandCardSurface(cornerRadius: 15)
    }

    private func sparklineMetricCard(
        title: String,
        valueText: String,
        subtitle: String,
        points: [Double],
        lineColors: [Color],
        accentColor: Color,
        height: CGFloat
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: 9.5, weight: .bold, design: .default))
                    .tracking(0.8)
                    .foregroundStyle(theme.textSecondary)

                Spacer()

                Text(valueText)
                    .font(isNotched ? .system(size: 13, weight: .semibold, design: .monospaced) : IslandTypography.monoValue)
                    .foregroundStyle(accentColor)
                    .islandTabularNumbers()
            }

            SparklineAreaChart(
                points: points,
                lineColors: lineColors,
                accentColor: accentColor
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack {
                Text(subtitle)
                    .font(IslandTypography.micro)
                    .foregroundStyle(theme.textTertiary)
                    .lineLimit(1)
                    .islandTabularNumbers()
                Spacer()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .islandCardSurface(cornerRadius: 15)
    }

    // MARK: - Bottom Commercial Quick-Control Strip

    private var quickControlBar: some View {
        let barH = IslandControlTokens.quickControlBarHeight

        return HStack(spacing: 8) {
            // 1. Tactile Volume Slider + Mute Toggle
            HStack(spacing: 9) {
                Button {
                    controls.toggleMute()
                } label: {
                    Image(systemName: controls.volumeSymbolName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(controls.isMuted ? theme.textTertiary : theme.secondaryAccent)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(IslandPressButtonStyle())
                .help(controls.isMuted ? "取消静音" : "一键静音")

                volumeSliderTrack

                Text(controls.isMuted ? "静音" : "\(displayedVolumePercent)%")
                    .font(IslandTypography.monoMicro)
                    .foregroundStyle(controls.isMuted ? theme.textTertiary : theme.textSecondary)
                    .frame(width: 30, alignment: .trailing)
                    .islandTabularNumbers()
            }
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity)
            .frame(height: barH)
            .islandControlBarSurface(isHighlighted: volumeDragState.dragFraction != nil)

            // 2. Keep Awake (Prevent Display Sleep) Toggle Pill
            Button {
                withAnimation(IslandPhysics.microSpring) {
                    controls.toggleKeepAwake()
                }
            } label: {
                HStack(spacing: 5.5) {
                    Image(systemName: "cup.and.saucer.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(controls.isKeepAwakeEnabled ? theme.secondaryAccent : theme.textSecondary)
                    Text("保持亮屏")
                        .font(IslandTypography.caption)
                        .foregroundStyle(controls.isKeepAwakeEnabled ? theme.textPrimary : theme.textSecondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 12)
                .frame(height: barH)
                .islandQuickTogglePill(isActive: controls.isKeepAwakeEnabled)
            }
            .buttonStyle(IslandPressButtonStyle())
            .help(controls.isKeepAwakeEnabled ? "点击关闭防休眠" : "防止屏幕自动休眠")

            // 3. One-Tap Area Screenshot to Clipboard
            Button {
                controls.captureAreaToClipboard()
            } label: {
                HStack(spacing: 5.5) {
                    Image(systemName: "camera.viewfinder")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(controls.isCapturingScreenshot ? theme.primaryAccent : theme.secondaryAccent)
                    Text("快捷截屏")
                        .font(IslandTypography.caption)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 12)
                .frame(height: barH)
                .islandQuickTogglePill(isActive: controls.isCapturingScreenshot)
            }
            .buttonStyle(IslandPressButtonStyle())
            .help("区域截屏并复制到剪贴板")
        }
    }

    private var volumeSliderTrack: some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            let thumbSize = IslandControlTokens.volumeThumbDiameter
            let trackH = IslandControlTokens.volumeTrackHeight
            let fillW = max(trackH, width * displayedVolumeFraction)
            let thumbX = min(width - thumbSize * 0.5, max(thumbSize * 0.5, width * displayedVolumeFraction))

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(IslandControlTokens.volumeMutedTrack)
                    .frame(height: trackH)

                Capsule(style: .continuous)
                    .fill(IslandControlTokens.volumeFillGradient)
                    .frame(width: fillW, height: trackH)
                    .opacity(controls.isMuted && volumeDragState.dragFraction == nil ? 0.35 : 1.0)
                    .shadow(color: theme.primaryAccent.opacity(0.35), radius: 4, x: 0, y: 0)

                Circle()
                    .fill(IslandColors.textPrimary)
                    .frame(width: thumbSize, height: thumbSize)
                    .overlay(
                        Circle()
                            .strokeBorder(theme.secondaryAccent.opacity(0.55), lineWidth: 0.75)
                    )
                    .shadow(color: theme.primaryAccent.opacity(0.45), radius: 4, x: 0, y: 1)
                    .position(x: thumbX, y: proxy.size.height * 0.5)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let frac = min(1.0, max(0.0, value.location.x / width))
                        volumeDragState.dragFraction = frac
                        controls.setVolumeFraction(frac)
                    }
                    .onEnded { value in
                        let frac = min(1.0, max(0.0, value.location.x / width))
                        controls.setVolumeFraction(frac)
                        volumeDragState.dragFraction = nil
                    }
            )
        }
        .frame(height: 18)
    }
}

@MainActor
private final class VolumeDragState: ObservableObject {
    @Published var dragFraction: Double? = nil
}

// MARK: - Smooth Gradient-Area Sparkline

private struct SparklineAreaChart: View {
    let points: [Double]
    let lineColors: [Color]
    let accentColor: Color

    var body: some View {
        GeometryReader { proxy in
            let w = max(1, proxy.size.width)
            let h = max(1, proxy.size.height)
            let normalized = normalizedPoints(in: CGSize(width: w, height: h))

            ZStack {
                VStack {
                    Rectangle().fill(IslandColors.champagneBlush.opacity(0.045)).frame(height: 0.5)
                    Spacer()
                    Rectangle().fill(IslandColors.champagneBlush.opacity(0.055)).frame(height: 0.5)
                }

                if normalized.count >= 2 {
                    let linePath = smoothPath(through: normalized)
                    let areaPath = closedAreaPath(from: linePath, points: normalized, height: h)

                    areaPath
                        .fill(
                            LinearGradient(
                                colors: [
                                    accentColor.opacity(0.36),
                                    accentColor.opacity(0.08),
                                    Color.clear
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                    linePath
                        .stroke(
                            LinearGradient(
                                colors: lineColors,
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            style: StrokeStyle(lineWidth: 1.85, lineCap: .round, lineJoin: .round)
                        )
                        .shadow(color: accentColor.opacity(0.45), radius: 4, x: 0, y: 1)

                    if let last = normalized.last {
                        Circle()
                            .fill(IslandColors.textPrimary)
                            .frame(width: 5.5, height: 5.5)
                            .shadow(color: accentColor.opacity(0.95), radius: 4, x: 0, y: 0)
                            .position(last)
                    }
                }
            }
        }
    }

    private func normalizedPoints(in size: CGSize) -> [CGPoint] {
        let safePoints = points.isEmpty ? [0.25, 0.30] : points
        let count = safePoints.count
        let topPad: CGFloat = 5
        let bottomPad: CGFloat = 4
        let usableH = max(4, size.height - topPad - bottomPad)

        let minVal = max(0.0, (safePoints.min() ?? 0.0) - 0.10)
        let maxVal = min(1.0, max(minVal + 0.25, (safePoints.max() ?? 1.0) + 0.08))
        let span = max(0.05, maxVal - minVal)

        return safePoints.enumerated().map { idx, val in
            let x = count > 1 ? (CGFloat(idx) / CGFloat(count - 1)) * (size.width - 3) : size.width * 0.5
            let clamped = min(1.0, max(0.0, (val - minVal) / span))
            let y = topPad + usableH * (1.0 - CGFloat(clamped))
            return CGPoint(x: x, y: y)
        }
    }

    private func smoothPath(through pts: [CGPoint]) -> Path {
        var path = Path()
        guard let first = pts.first else { return path }
        path.move(to: first)

        for idx in 1..<pts.count {
            let prev = pts[idx - 1]
            let curr = pts[idx]
            let midX = (prev.x + curr.x) * 0.5
            path.addCurve(
                to: curr,
                control1: CGPoint(x: midX, y: prev.y),
                control2: CGPoint(x: midX, y: curr.y)
            )
        }
        return path
    }

    private func closedAreaPath(from line: Path, points pts: [CGPoint], height: CGFloat) -> Path {
        var area = line
        guard let first = pts.first, let last = pts.last else { return area }
        area.addLine(to: CGPoint(x: last.x, y: height))
        area.addLine(to: CGPoint(x: first.x, y: height))
        area.closeSubpath()
        return area
    }
}
