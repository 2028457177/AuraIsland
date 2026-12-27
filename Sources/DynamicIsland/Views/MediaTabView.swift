import SwiftUI

/// AuraIsland Media Console with clean editorial hierarchy, theme-tuned materiality,
/// and frameless Apple/Braun transport controls.
public struct MediaTabView: View {
    @ObservedObject public var store: IslandStateStore

    public init(store: IslandStateStore) {
        self.store = store
    }

    private var theme: IslandTheme { store.currentTheme }
    private var track: MediaTrack { store.media.currentTrack }
    private var isNotched: Bool { store.notchMetrics.hasNotch }

    public var body: some View {
        if store.media.hasActiveTrack {
            activePlayerBody
        } else {
            silentIdleEmptyState
        }
    }

    // MARK: - Clean Silent Idle Empty State

    private var silentIdleEmptyState: some View {
        let installedApps = store.media.installedMusicApps.prefix(3)
        // Use the existing system sample, so changing scenes needs no new timer.
        let isDay = store.metrics.current.isDaylight

        return VStack(alignment: .leading, spacing: isNotched ? 18 : 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(installedApps.isEmpty ? "未找到音乐播放器" : "想听点什么？")
                    .font(.system(size: isNotched ? 21 : 18, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Text(installedApps.isEmpty ? "安装播放器后，刷新列表即可打开。" : "选择播放器，开始播放后自动同步。")
                    .font(IslandTypography.caption)
                    .foregroundStyle(theme.textSecondary)
            }

            HStack(spacing: 6) {
                if installedApps.isEmpty {
                    Button {
                        store.media.refreshInstalledMusicApps()
                    } label: {
                        Label("刷新播放器列表", systemImage: "arrow.clockwise")
                            .font(IslandTypography.caption)
                            .foregroundStyle(theme.textPrimary)
                            .padding(.horizontal, 12)
                            .frame(height: 30)
                            .islandPillSurface(theme: theme, isActive: true)
                    }
                    .buttonStyle(IslandPressButtonStyle())
                } else {
                    ForEach(installedApps) { app in
                        let primary = app.id == installedApps.first?.id
                        Button {
                            store.media.openMusicApp(app)
                        } label: {
                            HStack(spacing: 5) {
                                if primary || installedApps.count < 3 {
                                    Image(systemName: app.symbolName)
                                }
                                Text(app.displayName).lineLimit(1)
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(primary ? theme.primaryButtonForeground : theme.textPrimary)
                            .padding(.horizontal, installedApps.count == 3 ? 8 : 11)
                            .frame(minWidth: 32, minHeight: 31)
                            .background {
                                Capsule().fill(primary ? AnyShapeStyle(theme.primaryButtonGradient) : AnyShapeStyle(theme.cardHoverFill))
                            }
                            .contentShape(Capsule())
                        }
                        .buttonStyle(IslandPressButtonStyle())
                        .accessibilityLabel("打开 " + app.displayName)
                        .help("打开 " + app.displayName)
                    }
                }
            }
        }
        .padding(.leading, isNotched ? 16 : 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background {
            InteractiveCoast(theme: theme, isDay: isDay, isSnapshot: store.isSnapshotMode,
                             isVisible: store.mode == .expanded && store.activeTab == .media)
                .padding(.horizontal, -18)
                .padding(.bottom, -16)
                .padding(.top, -8)
        }
    }

    // MARK: - Active Media Player Console

    private var activePlayerBody: some View {
        let artSize: CGFloat = store.isThemePickerOpen ? (isNotched ? 80 : 66) : (isNotched ? IslandLayout.expandedArtworkSize : 84)
        let rowSpacing: CGFloat = store.isThemePickerOpen ? 12 : (isNotched ? 18 : 14)

        return VStack(spacing: rowSpacing) {
            HStack(alignment: .center, spacing: isNotched ? 20 : 16) {
                ProceduralArtworkView(
                    track: track,
                    size: artSize,
                    cornerRadius: IslandRadius.artwork,
                    isPlaying: store.media.isPlaying,
                    showGloss: true,
                    theme: theme
                )
                .equatable()

                VStack(alignment: .leading, spacing: store.isThemePickerOpen ? 8 : (isNotched ? 11 : 8)) {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(track.title)
                                .font(isNotched ? .system(size: 18, weight: .semibold) : IslandTypography.heroTitle)
                                .foregroundStyle(theme.textPrimary)
                                .lineLimit(1)
                                .help(track.title)

                            HStack(spacing: 5) {
                                Text(track.artist)
                                    .font(IslandTypography.body)
                                    .foregroundStyle(theme.textSecondary)
                                    .lineLimit(1)

                                if !track.album.isEmpty {
                                    Text("·")
                                        .font(IslandTypography.caption)
                                        .foregroundStyle(theme.textTertiary)
                                    Text(track.album)
                                        .font(IslandTypography.caption)
                                        .foregroundStyle(theme.textTertiary)
                                        .lineLimit(1)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        AudioVisualizerView(
                            isPlaying: store.media.isPlaying,
                            colors: theme.accentColors,
                            player: track.source.bundleIdentifier,
                            style: .expanded,
                            bpm: track.bpmHint,
                            seed: track.palette.seed,
                            isPausedTimeline: store.mode != .expanded,
                            staticPhase: store.isSnapshotMode ? 1.85 : nil,
                            usesSegmentedBars: theme.usesSegmentedBars
                        )
                        .frame(width: isNotched ? 72 : 62, height: isNotched ? 30 : 24)
                        .padding(.top, 2)
                    }

                    MediaScrubberBar(store: store, media: store.media, track: track, theme: theme)
                }
            }

            transportRow
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private var transportRow: some View {
        let playSize: CGFloat = store.isThemePickerOpen ? 34 : (isNotched ? 40 : 36)

        return HStack(spacing: 0) {
            // Left: Quiet player source chip
            Button {
                if let app = store.media.installedMusicApps.first(where: { $0.source == track.source }) {
                    store.media.openMusicApp(app)
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: track.source.symbolName)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(theme.primaryAccent)
                    Text(track.source.rawValue)
                        .font(.system(size: 10.5, weight: .medium, design: theme.usesTechnicalTypography ? .monospaced : .default))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .frame(height: 25)
                .islandPillSurface(theme: theme, isActive: false)
            }
            .buttonStyle(IslandPressButtonStyle())
            .frame(width: 142, alignment: .leading)
            .help("切换到 \(track.source.rawValue)")

            Spacer(minLength: 0)

            // Center: Frameless skip controls flanking a sculptural Play/Pause centerpiece
            HStack(spacing: isNotched ? 22 : 16) {
                MediaSkipButton(symbol: "backward.fill", theme: theme, helpText: "上一曲") {
                    store.media.previousTrack()
                }

                Button {
                    store.media.togglePlayPause()
                } label: {
                    Image(systemName: store.media.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: store.isThemePickerOpen ? 13 : 15, weight: .bold))
                        .foregroundStyle(theme.primaryButtonForeground)
                        .contentTransition(.symbolEffect(.replace))
                        .animation(IslandPhysics.microSpring, value: store.media.isPlaying)
                        .offset(x: store.media.isPlaying ? 0 : 1)
                        .frame(width: playSize, height: playSize)
                        .background(
                            Circle()
                                .fill(theme.primaryButtonGradient)
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.white.opacity(0.32), lineWidth: 0.65)
                                )
                        )
                        .shadow(color: theme.glowColor.opacity(0.28 * theme.haloOpacityScale), radius: 10, x: 0, y: 3)
                }
                .buttonStyle(IslandPressButtonStyle(pressScaleIntensity: 0.06))
                .help(store.media.isPlaying ? "暂停" : "播放")

                MediaSkipButton(symbol: "forward.fill", theme: theme, helpText: "下一曲") {
                    store.media.nextTrack()
                }
            }

            Spacer(minLength: 0)

            // Right: Quiet sync indicator
            HStack(spacing: 5) {
                Circle()
                    .fill(store.media.isPlaying ? theme.primaryAccent : theme.textTertiary)
                    .frame(width: 5, height: 5)
                    .shadow(color: store.media.isPlaying ? theme.primaryAccent.opacity(0.65) : .clear, radius: 3)
                Text(track.source.supportsAppleScriptMetadata ? "实时同步" : "媒体键控制")
                    .font(.system(size: 10, weight: .medium, design: theme.usesTechnicalTypography ? .monospaced : .default))
                    .foregroundStyle(theme.textTertiary)
                    .lineLimit(1)
            }
            .frame(width: 142, alignment: .trailing)
        }
    }
}

private struct MediaSkipButton: View {
    let symbol: String
    let theme: IslandTheme
    let helpText: String
    let action: () -> Void

    @StateObject private var hoverState = MediaSkipHoverState()

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(hoverState.isHovered ? theme.textPrimary : theme.textPrimary.opacity(0.82))
                .frame(width: 34, height: 34)
                .background(
                    Circle()
                        .fill(hoverState.isHovered ? theme.cardHoverFill : Color.clear)
                )
        }
        .buttonStyle(IslandPressButtonStyle())
        .onHover { hovering in
            guard hoverState.isHovered != hovering else { return }
            withAnimation(IslandPhysics.microSpring) {
                hoverState.isHovered = hovering
            }
        }
        .help(helpText)
    }
}

/// Isolated scrubber bar so hover/drag updates never invalidate sibling artwork, visualizer, or transport views.
private struct MediaScrubberBar: View {
    @ObservedObject var store: IslandStateStore
    @ObservedObject var media: MediaMonitor
    let track: MediaTrack
    let theme: IslandTheme
    @StateObject private var timelineState = MediaTimelineState()

    private var displayedProgress: Double { timelineState.dragScrubProgress ?? media.progress }

    var body: some View {
        let canScrub = track.source.supportsAppleScriptMetadata && track.duration > 1
        let liveElapsed: String = {
            guard canScrub else { return media.isPlaying ? "正在播放" : "已暂停" }
            if let scrub = timelineState.dragScrubProgress {
                return Self.formatDuration(scrub * track.duration)
            }
            return media.formattedElapsed
        }()
        let liveRemaining: String = {
            guard canScrub else { return track.source.rawValue }
            if let scrub = timelineState.dragScrubProgress {
                let rem = max(0, track.duration * (1.0 - scrub))
                return "-\(Self.formatDuration(rem))"
            }
            return media.formattedRemaining
        }()

        VStack(spacing: 4.5) {
            GeometryReader { proxy in
                let width = max(1, proxy.size.width)
                let fillWidth = width * displayedProgress
                let preview = canScrub ? (timelineState.dragScrubProgress ?? timelineState.hoverProgress) : nil
                let isActive = preview != nil
                let trackHeight: CGFloat = isActive ? 6.0 : 4.0

                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(theme.controlTrackFill)
                        .frame(height: trackHeight)

                    if canScrub {
                        Capsule(style: .continuous)
                            .fill(theme.horizontalAccentGradient)
                            .frame(width: fillWidth, height: trackHeight)
                            .shadow(color: theme.primaryAccent.opacity(isActive ? 0.45 : (0.28 * theme.haloOpacityScale)), radius: isActive ? 5 : 3.5, x: 0, y: 0)

                        let knobSize: CGFloat = isActive ? 11.0 : 7.0
                        Circle()
                            .fill(theme.textPrimary)
                            .frame(width: knobSize, height: knobSize)
                            .overlay(
                                Circle()
                                    .strokeBorder(theme.primaryAccent.opacity(isActive ? 0.55 : 0.0), lineWidth: 1.0)
                            )
                            .shadow(color: Color.black.opacity(0.45), radius: 2.5, x: 0, y: 1)
                            .offset(x: min(width - knobSize, max(0, fillWidth - knobSize * 0.5)))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .animation(IslandPhysics.microSpring, value: isActive)
                .overlay(alignment: .topLeading) {
                    if let preview {
                        let x = width * preview
                        let inset = min(width / 2, 74)
                        if timelineState.dragScrubProgress == nil {
                            Circle()
                                .fill(theme.textPrimary.opacity(0.85))
                                .frame(width: 5, height: 5)
                                .position(x: x, y: 7)
                                .allowsHitTesting(false)
                        }
                        Text(Self.formatDuration(preview * track.duration))
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(theme.primaryButtonForeground)
                            .padding(.horizontal, 6)
                            .frame(height: 15)
                            .background(theme.primaryButtonGradient, in: Capsule())
                            .fixedSize()
                            .position(x: min(width - inset, max(inset, x)), y: 25)
                            .allowsHitTesting(false)
                    }
                }
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    if case .active(let point) = phase, canScrub, store.mode == .expanded {
                        timelineState.setHoverProgress(min(1, max(0, point.x / width)))
                    } else {
                        timelineState.setHoverProgress(nil)
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard canScrub, store.mode == .expanded else { return }
                            let fraction = min(1.0, max(0.0, value.location.x / width))
                            timelineState.setDragScrubProgress(fraction)
                        }
                        .onEnded { value in
                            guard timelineState.dragScrubProgress != nil else { return }
                            defer { timelineState.setDragScrubProgress(nil) }
                            guard canScrub, store.mode == .expanded else { return }
                            let fraction = min(1.0, max(0.0, value.location.x / width))
                            media.seek(toProgress: fraction)
                        }
                )
            }
            .frame(height: 14)
            .onChange(of: store.mode) { timelineState.reset() }
            .onChange(of: track.id) { timelineState.reset() }
            .onDisappear { timelineState.reset() }

            HStack {
                Text(liveElapsed)
                    .font(IslandTypography.monoMicro)
                    .foregroundStyle(timelineState.dragScrubProgress != nil ? theme.textPrimary : theme.textSecondary)
                    .islandTabularNumbers()

                Spacer()

                Text(liveRemaining)
                    .font(IslandTypography.monoMicro)
                    .foregroundStyle(theme.textTertiary)
                    .islandTabularNumbers()
            }
        }
    }

    private static func formatDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", mins, secs)
    }
}

@MainActor
private final class MediaSkipHoverState: ObservableObject {
    @Published var isHovered: Bool = false
}

@MainActor
private final class MediaTimelineState: ObservableObject {
    @Published var hoverProgress: Double?
    @Published var dragScrubProgress: Double?

    func setHoverProgress(_ value: Double?) {
        switch (hoverProgress, value) {
        case (nil, nil):
            return
        case let (old?, new?) where abs(old - new) < 0.002:
            return
        default:
            hoverProgress = value
        }
    }

    func setDragScrubProgress(_ value: Double?) {
        switch (dragScrubProgress, value) {
        case (nil, nil):
            return
        case let (old?, new?) where abs(old - new) < 0.001:
            return
        default:
            dragScrubProgress = value
        }
    }

    func reset() {
        if hoverProgress != nil { hoverProgress = nil }
        if dragScrubProgress != nil { dragScrubProgress = nil }
    }
}
