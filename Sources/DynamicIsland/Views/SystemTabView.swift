import SwiftUI

/// AuraIsland System Telemetry & Quick-Control Cockpit with bold numeric hierarchy
/// and full theme-reactive materiality.
/// Splits telemetry observation (`SystemTelemetryRow`) from interactive controls
/// (`SystemQuickControlBar`) so 1.5s CPU/MEM ticks never invalidate controls and
/// volume drags never redraw the battery gauge or Bezier sparklines.
public struct SystemTabView: View {
    @ObservedObject public var store: IslandStateStore

    public init(store: IslandStateStore) {
        self.store = store
    }

    private var theme: IslandTheme { store.currentTheme }
    private var isNotched: Bool { store.notchMetrics.hasNotch }

    public var body: some View {
        let cardsHeight: CGFloat = store.isThemePickerOpen
            ? (isNotched ? 104 : 75)
            : (isNotched ? 142 : 104)

        VStack(spacing: store.isThemePickerOpen ? 9 : (isNotched ? 12 : 9)) {
            SystemTelemetryRow(
                metrics: store.metrics,
                theme: theme,
                isNotched: isNotched,
                isThemePickerOpen: store.isThemePickerOpen,
                cardsHeight: cardsHeight
            )

            SystemQuickControlBar(
                controls: store.systemControl,
                theme: theme
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Top Telemetry Row (Observes `SystemMetricsService` Only)

private struct SystemTelemetryRow: View {
    @ObservedObject var metrics: SystemMetricsService
    let theme: IslandTheme
    let isNotched: Bool
    let isThemePickerOpen: Bool
    let cardsHeight: CGFloat

    private var snapshot: SystemMetricsSnapshot { metrics.current }

    private var batteryRingColor: Color {
        let battery = snapshot.battery
        if battery.isCharging { return IslandColors.statusSuccess }
        if battery.percentage <= 20 { return IslandColors.statusCritical }
        if battery.percentage <= 40 { return IslandColors.statusWarning }
        return IslandColors.statusSuccess
    }

    var body: some View {
        HStack(spacing: isNotched ? 12 : 10) {
            batteryCard(height: cardsHeight)
            sparklineMetricCard(
                title: "CPU",
                valueText: "\(snapshot.cpuPercent)%",
                subtitle: "实时负载",
                points: metrics.cpuHistory,
                lineColors: theme.cpuSparklineColors,
                accentColor: theme.cpuSparklineColors.first ?? theme.primaryAccent,
                height: cardsHeight
            )
            sparklineMetricCard(
                title: "MEM",
                valueText: "\(snapshot.memoryPercent)%",
                subtitle: snapshot.formattedMemorySummary,
                points: metrics.memoryHistory,
                lineColors: theme.memSparklineColors,
                accentColor: theme.memSparklineColors.first ?? theme.secondaryAccent,
                height: cardsHeight
            )
        }
        .frame(height: cardsHeight)
    }

    private func batteryCard(height: CGFloat) -> some View {
        let battery = snapshot.battery
        let ringSize: CGFloat = isThemePickerOpen ? (isNotched ? 54 : 40) : (isNotched ? IslandLayout.batteryRingDiameter : 56)

        return VStack(spacing: 0) {
            Spacer(minLength: 0)

            ZStack {
                // Braun Hardware precision watch-dial radial ticks around the gauge
                if theme.usesPrecisionDialDetails && ringSize >= 54 {
                    PrecisionDialTicks(ringDiameter: ringSize, color: theme.textSecondary)
                }

                Circle()
                    .stroke(theme.controlTrackFill, lineWidth: IslandStroke.miniRingWidth)
                    .frame(width: ringSize, height: ringSize)

                Circle()
                    .trim(from: 0, to: battery.fraction)
                    .stroke(
                        LinearGradient(
                            colors: [batteryRingColor, batteryRingColor.opacity(0.68)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: IslandStroke.miniRingWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: ringSize, height: ringSize)
                    .shadow(color: batteryRingColor.opacity(0.32), radius: 5, x: 0, y: 0)

                VStack(spacing: 1) {
                    if battery.isCharging {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: isThemePickerOpen ? 8.5 : (isNotched ? 9.5 : 8.5), weight: .bold))
                            .foregroundStyle(batteryRingColor)
                    }
                    Text("\(battery.percentage)%")
                        .font(.system(size: isThemePickerOpen ? 12 : (isNotched ? 14.5 : 12.5), weight: .bold, design: .monospaced))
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
        .padding(.vertical, isThemePickerOpen ? 7 : 10)
        .frame(width: isNotched ? 136 : 114, height: height)
        .islandCardSurface(theme: theme, cornerRadius: 15)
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
        VStack(alignment: .leading, spacing: isThemePickerOpen ? 4 : 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: 10, weight: .bold, design: theme.usesTechnicalTypography ? .monospaced : .default))
                    .tracking(0.9)
                    .foregroundStyle(theme.textSecondary)

                Spacer()

                Text(valueText)
                    .font(.system(size: isNotched ? 15 : 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(accentColor)
                    .islandTabularNumbers()
            }

            SparklineAreaChart(
                points: points,
                lineColors: lineColors,
                accentColor: accentColor,
                gridColor: theme.usesPrecisionDialDetails ? theme.hairlineMedium : theme.hairlineSubtle,
                dotColor: theme.textPrimary,
                usesPrecisionGrid: theme.usesPrecisionDialDetails
            )
            .equatable()
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack {
                Text(subtitle)
                    .font(.system(size: 10, weight: .medium, design: theme.usesTechnicalTypography ? .monospaced : .default))
                    .foregroundStyle(theme.textTertiary)
                    .lineLimit(1)
                    .islandTabularNumbers()
                Spacer()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, isThemePickerOpen ? 7 : 10)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .islandCardSurface(theme: theme, cornerRadius: 15)
    }
}

// MARK: - Bottom Quick-Control Strip (Observes `SystemControlService` Only)

private struct SystemQuickControlBar: View {
    @ObservedObject var controls: SystemControlService
    let theme: IslandTheme

    var body: some View {
        let barH = IslandControlTokens.quickControlBarHeight

        HStack(spacing: 8) {
            VolumeControlPill(controls: controls, theme: theme, height: barH)

            Button {
                withAnimation(IslandPhysics.microSpring) {
                    controls.toggleKeepAwake()
                }
            } label: {
                HStack(spacing: 5.5) {
                    if controls.isKeepAwakeEnabled {
                        Circle()
                            .fill(theme.primaryAccent)
                            .frame(width: 5, height: 5)
                            .shadow(color: theme.primaryAccent.opacity(0.75), radius: 3)
                    } else {
                        Image(systemName: "cup.and.saucer.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(theme.textSecondary)
                    }
                    Text("保持亮屏")
                        .font(IslandTypography.caption)
                        .foregroundStyle(controls.isKeepAwakeEnabled ? theme.textPrimary : theme.textSecondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 12)
                .frame(height: barH)
                .islandQuickTogglePill(theme: theme, isActive: controls.isKeepAwakeEnabled)
            }
            .buttonStyle(IslandPressButtonStyle())
            .help(controls.isKeepAwakeEnabled ? "点击关闭防休眠" : "防止屏幕自动休眠")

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
                .islandQuickTogglePill(theme: theme, isActive: controls.isCapturingScreenshot)
            }
            .buttonStyle(IslandPressButtonStyle())
            .help("区域截屏并复制到剪贴板")
        }
    }
}

/// Isolated volume slider container so drag/hover updates never re-render sibling quick controls or telemetry cards.
private struct VolumeControlPill: View {
    @ObservedObject var controls: SystemControlService
    let theme: IslandTheme
    let height: CGFloat
    @StateObject private var volumeDragState = VolumeDragState()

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

    var body: some View {
        HStack(spacing: 9) {
            Button {
                controls.toggleMute()
            } label: {
                Image(systemName: controls.volumeSymbolName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(controls.isMuted ? theme.textTertiary : theme.primaryAccent)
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
        .frame(height: height)
        .islandControlBarSurface(theme: theme, isHighlighted: volumeDragState.dragFraction != nil)
    }

    private var volumeSliderTrack: some View {
        let isInteractive = volumeDragState.isHovering || volumeDragState.dragFraction != nil
        return GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            let thumbSize = isInteractive ? IslandControlTokens.volumeThumbDiameter + 1.5 : IslandControlTokens.volumeThumbDiameter
            let trackH = isInteractive ? 6.0 : IslandControlTokens.volumeTrackHeight
            let fillW = max(trackH, width * displayedVolumeFraction)
            let thumbX = min(width - thumbSize * 0.5, max(thumbSize * 0.5, width * displayedVolumeFraction))

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(theme.controlTrackFill)
                    .frame(height: trackH)

                Capsule(style: .continuous)
                    .fill(theme.horizontalAccentGradient)
                    .frame(width: fillW, height: trackH)
                    .opacity(controls.isMuted && volumeDragState.dragFraction == nil ? 0.35 : 1.0)
                    .shadow(color: theme.primaryAccent.opacity(isInteractive ? 0.42 : (0.25 * theme.haloOpacityScale)), radius: isInteractive ? 5 : 3.5, x: 0, y: 0)

                Circle()
                    .fill(theme.textPrimary)
                    .frame(width: thumbSize, height: thumbSize)
                    .overlay(
                        Circle()
                            .strokeBorder(theme.hairlineBright.opacity(0.75), lineWidth: 0.65)
                    )
                    .shadow(color: Color.black.opacity(0.45), radius: 3, x: 0, y: 1)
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
        .onHover { hovering in
            withAnimation(IslandPhysics.microSpring) {
                volumeDragState.isHovering = hovering
            }
        }
    }
}

@MainActor
private final class VolumeDragState: ObservableObject {
    @Published var dragFraction: Double? = nil
    @Published var isHovering: Bool = false
}

// MARK: - Smooth Gradient-Area Sparkline

private struct SparklineAreaChart: View, Equatable {
    let points: [Double]
    let lineColors: [Color]
    let accentColor: Color
    let gridColor: Color
    let dotColor: Color
    let usesPrecisionGrid: Bool

    var body: some View {
        GeometryReader { proxy in
            let w = max(1, proxy.size.width)
            let h = max(1, proxy.size.height)
            let normalized = normalizedPoints(in: CGSize(width: w, height: h))

            ZStack {
                VStack {
                    Rectangle().fill(gridColor.opacity(0.75)).frame(height: 0.5)
                    Spacer()
                    if usesPrecisionGrid {
                        Rectangle().fill(gridColor.opacity(0.45)).frame(height: 0.5)
                        Spacer()
                    }
                    Rectangle().fill(gridColor.opacity(0.85)).frame(height: 0.5)
                }

                if usesPrecisionGrid {
                    HStack {
                        Spacer()
                        Rectangle().fill(gridColor.opacity(0.35)).frame(width: 0.5)
                        Spacer()
                        Rectangle().fill(gridColor.opacity(0.35)).frame(width: 0.5)
                        Spacer()
                    }
                }

                if normalized.count >= 2 {
                    let linePath = smoothPath(through: normalized)
                    let areaPath = closedAreaPath(from: linePath, points: normalized, height: h)

                    areaPath
                        .fill(
                            LinearGradient(
                                colors: [
                                    accentColor.opacity(0.38),
                                    accentColor.opacity(0.11),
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
                            style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)
                        )
                        .shadow(color: accentColor.opacity(0.21), radius: 2.5, x: 0, y: 1)

                    if let last = normalized.last {
                        ZStack {
                            Circle()
                                .fill(accentColor.opacity(0.26))
                                .frame(width: 11, height: 11)
                            Circle()
                                .fill(dotColor)
                                .frame(width: 5.5, height: 5.5)
                                .shadow(color: accentColor.opacity(0.85), radius: 3.5, x: 0, y: 0)
                        }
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
