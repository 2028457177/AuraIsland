import SwiftUI

/// AuraIsland Media Console with clean editorial hierarchy, theme-tuned materiality,
/// and frameless Apple/Braun transport controls.
public struct MediaTabView: View {
    @ObservedObject public var store: IslandStateStore
    @StateObject private var timelineState = MediaTimelineState()

    public init(store: IslandStateStore) {
        self.store = store
    }

    private var theme: IslandTheme { store.currentTheme }
    private var track: MediaTrack { store.media.currentTrack }
    private var displayedProgress: Double { timelineState.dragScrubProgress ?? store.media.progress }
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
        let installedApps = Array(store.media.installedMusicApps.prefix(3))
        let medallionSize: CGFloat = isNotched ? 64 : 54

        return HStack(spacing: isNotched ? 20 : 16) {
            // Sculpted minimal medallion
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                theme.primaryAccent.opacity(0.22),
                                theme.deepAccent.opacity(0.08),
                                theme.cardFill
                            ],
                            center: .topLeading,
                            startRadius: 4,
                            endRadius: medallionSize * 0.72
                        )
                    )
                    .frame(width: medallionSize, height: medallionSize)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                LinearGradient(
                                    colors: [theme.hairlineBright, theme.hairlineSubtle],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.8
                            )
                    )
                    .shadow(color: theme.glowColor.opacity(0.24 * theme.haloOpacityScale), radius: 12, x: 0, y: 4)

                Image(systemName: "music.note")
                    .font(.system(size: isNotched ? 22 : 18, weight: .semibold))
                    .foregroundStyle(theme.accentGradient)
            }

            VStack(alignment: .leading, spacing: isNotched ? 10 : 7) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text("当前未播放媒体")
                            .font(isNotched ? .system(size: 15.5, weight: .semibold) : IslandTypography.heroTitle)
                            .foregroundStyle(theme.textPrimary)

                        HStack(spacing: 4) {
                            Circle()
                                .fill(IslandColors.statusSuccess.opacity(0.90))
                                .frame(width: 5, height: 5)
                            Text("自动监听中")
                                .font(.system(size: 9.5, weight: .medium, design: theme.usesTechnicalTypography ? .monospaced : .default))
                                .foregroundStyle(theme.textTertiary)
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 19)
                        .islandPillSurface(theme: theme, isActive: false)
                    }

                    Text("打开任意音乐播放器后将自动同步专辑封面与进度")
                        .font(IslandTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                }

                HStack(spacing: 8) {
                    if installedApps.isEmpty {
                        Button {
                            store.media.refreshInstalledMusicApps()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(theme.primaryAccent)
                                Text("刷新播放器列表")
                                    .font(IslandTypography.caption)
                                    .foregroundStyle(theme.textPrimary)
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 29)
                            .islandPillSurface(theme: theme, isActive: true)
                        }
                        .buttonStyle(IslandPressButtonStyle())
                    } else {
                        ForEach(Array(installedApps.enumerated()), id: \.element.id) { index, app in
                            Button {
                                store.media.openMusicApp(app)
                            } label: {
                                HStack(spacing: 5.5) {
                                    Image(systemName: app.symbolName)
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(index == 0 ? theme.primaryAccent : theme.secondaryAccent)
                                    Text("打开 \(app.displayName)")
                                        .font(IslandTypography.caption)
                                        .foregroundStyle(theme.textPrimary)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 12)
                                .frame(height: 29)
                                .islandPillSurface(theme: theme, isActive: index == 0)
                            }
                            .buttonStyle(IslandPressButtonStyle())
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, isNotched ? 6 : 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    // MARK: - Active Media Player Console

    private var activePlayerBody: some View {
        let artSize: CGFloat = store.isThemePickerOpen ? (isNotched ? 72 : 62) : (isNotched ? IslandLayout.expandedArtworkSize : 76)
        let rowSpacing: CGFloat = store.isThemePickerOpen ? 12 : (isNotched ? 18 : 14)

        return VStack(spacing: rowSpacing) {
            HStack(alignment: .center, spacing: isNotched ? 18 : 14) {
                ProceduralArtworkView(
                    track: track,
                    size: artSize,
                    cornerRadius: IslandRadius.artwork,
                    isPlaying: store.media.isPlaying,
                    showGloss: true,
                    theme: theme
                )

                VStack(alignment: .leading, spacing: store.isThemePickerOpen ? 8 : (isNotched ? 11 : 8)) {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(track.title)
                                .font(isNotched ? .system(size: 16.5, weight: .semibold) : IslandTypography.heroTitle)
                                .foregroundStyle(theme.textPrimary)
                                .lineLimit(1)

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
                            style: .expanded,
                            bpm: track.bpmHint,
                            seed: track.palette.seed,
                            isPausedTimeline: store.isSnapshotMode || store.mode != .expanded,
                            staticPhase: store.isSnapshotMode ? 1.85 : nil,
                            usesSegmentedBars: theme.usesSegmentedBars
                        )
                        .frame(width: isNotched ? 72 : 62, height: isNotched ? 28 : 24)
                        .padding(.top, 2)
                    }

                    scrubberBar
                }
            }

            transportRow
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private var scrubberBar: some View {
        let canScrub = track.source.supportsAppleScriptMetadata && track.duration > 1
        let liveElapsed: String = {
            guard canScrub else { return "正在播放" }
            if let scrub = timelineState.dragScrubProgress {
                return Self.formatDuration(scrub * track.duration)
            }
            return store.media.formattedElapsed
        }()
        let liveRemaining: String = {
            guard canScrub else { return track.source.rawValue }
            if let scrub = timelineState.dragScrubProgress {
                let rem = max(0, track.duration * (1.0 - scrub))
                return "-\(Self.formatDuration(rem))"
            }
            return store.media.formattedRemaining
        }()

        return VStack(spacing: 4.5) {
            GeometryReader { proxy in
                let width = max(1, proxy.size.width)
                let fillWidth = max(6, width * (canScrub ? displayedProgress : 0.38))
                let isActive = timelineState.isHoveringTimeline || timelineState.dragScrubProgress != nil
                let trackHeight: CGFloat = isActive ? 6.0 : 4.0

                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(theme.controlTrackFill)
                        .frame(height: trackHeight)

                    Capsule(style: .continuous)
                        .fill(theme.horizontalAccentGradient)
                        .frame(width: fillWidth, height: trackHeight)
                        .shadow(color: theme.primaryAccent.opacity(isActive ? 0.45 : (0.28 * theme.haloOpacityScale)), radius: isActive ? 5 : 3.5, x: 0, y: 0)

                    if canScrub {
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
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard canScrub else { return }
                            let fraction = min(1.0, max(0.0, value.location.x / width))
                            timelineState.dragScrubProgress = fraction
                        }
                        .onEnded { value in
                            guard canScrub else { return }
                            let fraction = min(1.0, max(0.0, value.location.x / width))
                            store.media.seek(toProgress: fraction)
                            timelineState.dragScrubProgress = nil
                        }
                )
            }
            .frame(height: 14)
            .onHover { hovering in
                guard canScrub else { return }
                withAnimation(IslandPhysics.microSpring) {
                    timelineState.isHoveringTimeline = hovering
                }
            }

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
            withAnimation(IslandPhysics.microSpring) {
                hoverState.isHovered = hovering
            }
        }
        .help(helpText)
    }
}

@MainActor
private final class MediaSkipHoverState: ObservableObject {
    @Published var isHovered: Bool = false
}

@MainActor
private final class MediaTimelineState: ObservableObject {
    @Published var isHoveringTimeline: Bool = false
    @Published var dragScrubProgress: Double? = nil
}
