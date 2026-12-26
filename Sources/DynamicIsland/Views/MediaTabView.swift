import SwiftUI

/// AuraIsland 1.0 Media Console in flagship Midnight Rose:
/// - **Active Playback State**: real Apple Music / Spotify album artwork (or velvet-rose vinyl cover),
///   10-bar Midnight Rose spectrum, interactive scrubber timeline, frosted controls, and player badge.
/// - **Silent Idle Empty State**: restrained obsidian medallion + one-tap launch pills for real
///   installed music players on this Mac (Apple Music / Spotify / 网易云音乐 / QQ 音乐).
public struct MediaTabView: View {
    @ObservedObject public var store: IslandStateStore
    @StateObject private var timelineState = MediaTimelineState()

    public init(store: IslandStateStore) {
        self.store = store
    }

    private var theme: IslandTheme { .midnightRose }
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

    // MARK: - Refined Silent Idle Empty State

    private var silentIdleEmptyState: some View {
        let installedApps = Array(store.media.installedMusicApps.prefix(3))

        return ZStack {
            RadialGradient(
                colors: [
                    IslandColors.deepBerryGlow.opacity(0.18),
                    IslandColors.roseQuartz.opacity(0.06),
                    Color.clear
                ],
                center: UnitPoint(x: 0.22, y: 0.50),
                startRadius: 8,
                endRadius: isNotched ? 200 : 150
            )
            .allowsHitTesting(false)

            HStack(spacing: isNotched ? 22 : 16) {
                // Luminous Midnight Rose medallion
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    IslandColors.roseQuartz.opacity(0.24),
                                    IslandColors.deepBerryGlow.opacity(0.10),
                                    IslandColors.obsidianElevated
                                ],
                                center: .topLeading,
                                startRadius: 4,
                                endRadius: 44
                            )
                        )
                        .frame(width: isNotched ? 68 : 58, height: isNotched ? 68 : 58)
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [
                                            IslandColors.sakuraVelvet.opacity(0.45),
                                            IslandColors.hairlineSubtle
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 0.9
                                )
                        )
                        .shadow(color: IslandColors.deepBerryGlow.opacity(0.32), radius: 14, x: 0, y: 4)

                    Image(systemName: "music.note")
                        .font(.system(size: isNotched ? 24 : 20, weight: .semibold))
                        .foregroundStyle(theme.accentGradient)
                        .shadow(color: theme.primaryAccent.opacity(0.45), radius: 6, x: 0, y: 0)
                }

                VStack(alignment: .leading, spacing: isNotched ? 10 : 7) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text("当前未播放媒体")
                                .font(isNotched ? .system(size: 16, weight: .semibold) : IslandTypography.heroTitle)
                                .foregroundStyle(theme.textPrimary)

                            HStack(spacing: 4) {
                                Circle()
                                    .fill(IslandColors.statusSuccess.opacity(0.90))
                                    .frame(width: 5, height: 5)
                                Text("自动监听中")
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(theme.textTertiary)
                            }
                            .padding(.horizontal, 8)
                            .frame(height: 20)
                            .islandPillSurface(isActive: false)
                        }

                        Text("打开任意音乐播放器后将自动同步专辑封面与进度")
                            .font(IslandTypography.caption)
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                    }

                    // One-tap launchers for real installed music apps on this Mac
                    HStack(spacing: 8) {
                        if installedApps.isEmpty {
                            Button {
                                store.media.refreshInstalledMusicApps()
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(theme.secondaryAccent)
                                    Text("刷新播放器列表")
                                        .font(IslandTypography.caption)
                                        .foregroundStyle(theme.textPrimary)
                                }
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                                .islandPillSurface(isActive: true)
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
                                            .foregroundStyle(index == 0 ? theme.secondaryAccent : theme.primaryAccent)
                                        Text("打开 \(app.displayName)")
                                            .font(IslandTypography.caption)
                                            .foregroundStyle(theme.textPrimary)
                                            .lineLimit(1)
                                    }
                                    .padding(.horizontal, 12)
                                    .frame(height: 30)
                                    .islandPillSurface(isActive: index == 0)
                                }
                                .buttonStyle(IslandPressButtonStyle())
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, isNotched ? 12 : 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }

    // MARK: - Active Media Player Console

    private var activePlayerBody: some View {
        ZStack {
            // Restrained velvet-rose ambient artwork spill
            RadialGradient(
                colors: [
                    IslandColors.deepBerryGlow.opacity(store.media.isPlaying ? 0.24 : 0.09),
                    IslandColors.roseQuartz.opacity(store.media.isPlaying ? 0.11 : 0.03),
                    Color.clear
                ],
                center: UnitPoint(x: 0.14, y: 0.42),
                startRadius: 8,
                endRadius: isNotched ? 190 : 155
            )
            .allowsHitTesting(false)

            VStack(spacing: isNotched ? 20 : 15) {
                HStack(alignment: .center, spacing: isNotched ? 18 : 14) {
                    ProceduralArtworkView(
                        track: track,
                        size: isNotched ? IslandLayout.expandedArtworkSize : 78,
                        cornerRadius: IslandRadius.artwork,
                        isPlaying: store.media.isPlaying,
                        showGloss: true
                    )

                    VStack(alignment: .leading, spacing: isNotched ? 11 : 8) {
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(track.title)
                                    .font(isNotched ? .system(size: 16, weight: .semibold) : IslandTypography.heroTitle)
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
                                staticPhase: store.isSnapshotMode ? 1.85 : nil
                            )
                            .frame(width: isNotched ? 72 : 62, height: isNotched ? 28 : 26)
                            .padding(.top, 1)
                        }

                        scrubberBar
                    }
                }

                transportRow
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }

    private var scrubberBar: some View {
        let canScrub = track.source.supportsAppleScriptMetadata && track.duration > 1

        return VStack(spacing: 4.5) {
            GeometryReader { proxy in
                let width = max(1, proxy.size.width)
                let fillWidth = max(6, width * (canScrub ? displayedProgress : 0.38))
                let trackHeight: CGFloat = (timelineState.isHoveringTimeline || timelineState.dragScrubProgress != nil) ? 6.0 : 4.5

                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(IslandColors.obsidianControlTrack)
                        .frame(height: trackHeight)

                    Capsule(style: .continuous)
                        .fill(theme.horizontalAccentGradient)
                        .frame(width: fillWidth, height: trackHeight)
                        .shadow(color: theme.primaryAccent.opacity(0.45), radius: 5, x: 0, y: 0)

                    if canScrub {
                        Circle()
                            .fill(IslandColors.textPrimary)
                            .frame(
                                width: (timelineState.isHoveringTimeline || timelineState.dragScrubProgress != nil) ? 10 : 7.5,
                                height: (timelineState.isHoveringTimeline || timelineState.dragScrubProgress != nil) ? 10 : 7.5
                            )
                            .shadow(color: theme.secondaryAccent.opacity(0.85), radius: 4, x: 0, y: 0)
                            .offset(x: min(width - 8, max(0, fillWidth - 4)))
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
                Text(canScrub ? store.media.formattedElapsed : "正在播放")
                    .font(IslandTypography.monoMicro)
                    .foregroundStyle(theme.textSecondary)
                    .islandTabularNumbers()

                Spacer()

                Text(canScrub ? store.media.formattedRemaining : track.source.rawValue)
                    .font(IslandTypography.monoMicro)
                    .foregroundStyle(theme.textTertiary)
                    .islandTabularNumbers()
            }
        }
    }

    private var transportRow: some View {
        HStack(spacing: 0) {
            // Left: Active player source pill (click opens/focuses player app)
            Button {
                if let app = store.media.installedMusicApps.first(where: { $0.source == track.source }) {
                    store.media.openMusicApp(app)
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: track.source.symbolName)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(theme.secondaryAccent)
                    Text(track.source.rawValue)
                        .font(IslandTypography.micro)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .frame(height: 26)
                .islandPillSurface(isActive: false)
            }
            .buttonStyle(IslandPressButtonStyle())
            .frame(width: 138, alignment: .leading)
            .help("切换到 \(track.source.rawValue)")

            Spacer(minLength: 0)

            // Center: Precision transport controls
            HStack(spacing: isNotched ? 18 : 14) {
                Button {
                    store.media.previousTrack()
                } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(theme.textPrimary.opacity(0.90))
                        .frame(width: 32, height: 32)
                        .background(
                            Circle()
                                .fill(IslandColors.obsidianElevated)
                                .overlay(
                                    Circle()
                                        .strokeBorder(IslandColors.hairlineSubtle, lineWidth: 0.75)
                                )
                        )
                }
                .buttonStyle(IslandPressButtonStyle())
                .help("上一曲")

                Button {
                    store.media.togglePlayPause()
                } label: {
                    Image(systemName: store.media.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundStyle(Color(hex: 0x0A0509))
                        .offset(x: store.media.isPlaying ? 0 : 1)
                        .frame(width: isNotched ? 40 : 36, height: isNotched ? 40 : 36)
                        .background(
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [IslandColors.textPrimary, IslandColors.champagneBlush],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.white.opacity(0.65), lineWidth: 0.75)
                                )
                        )
                        .shadow(color: theme.primaryAccent.opacity(0.28), radius: 8, x: 0, y: 2)
                }
                .buttonStyle(IslandPressButtonStyle(pressScaleIntensity: 0.06))
                .help(store.media.isPlaying ? "暂停" : "播放")

                Button {
                    store.media.nextTrack()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(theme.textPrimary.opacity(0.90))
                        .frame(width: 32, height: 32)
                        .background(
                            Circle()
                                .fill(IslandColors.obsidianElevated)
                                .overlay(
                                    Circle()
                                        .strokeBorder(IslandColors.hairlineSubtle, lineWidth: 0.75)
                                )
                        )
                }
                .buttonStyle(IslandPressButtonStyle())
                .help("下一曲")
            }

            Spacer(minLength: 0)

            // Right: Subtle sync status badge for symmetric balance
            HStack(spacing: 5) {
                Circle()
                    .fill(store.media.isPlaying ? theme.primaryAccent : theme.textTertiary)
                    .frame(width: 5.5, height: 5.5)
                    .shadow(color: store.media.isPlaying ? theme.primaryAccent.opacity(0.8) : .clear, radius: 3)
                Text(track.source.supportsAppleScriptMetadata ? "实时同步" : "媒体键控制")
                    .font(IslandTypography.micro)
                    .foregroundStyle(theme.textTertiary)
                    .lineLimit(1)
            }
            .frame(width: 138, alignment: .trailing)
        }
    }
}

@MainActor
private final class MediaTimelineState: ObservableObject {
    @Published var isHoveringTimeline: Bool = false
    @Published var dragScrubProgress: Double? = nil
}
