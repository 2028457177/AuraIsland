import SwiftUI

/// Graceful Midnight Rose hover quick-preview revealing active real playback,
/// live mini rose spectrum, one-tap playback control, and expand affordance.
/// Positioned cleanly below the physical hardware notch (`y >= 38pt`) with zero occlusion.
public struct PeekIslandView: View {
    @ObservedObject public var store: IslandStateStore
    public let dimensions: IslandDimensions

    public init(store: IslandStateStore, dimensions: IslandDimensions? = nil) {
        self.store = store
        self.dimensions = dimensions ?? store.currentDimensions
    }

    private var theme: IslandTheme { .midnightRose }
    private var track: MediaTrack { store.media.currentTrack }
    private var hasActiveMedia: Bool { store.media.hasActiveTrack }

    public var body: some View {
        if store.notchMetrics.hasNotch {
            notchedPeekBody
        } else {
            peekRow
                .padding(dimensions.contentPadding)
                .frame(width: dimensions.width, height: dimensions.height)
        }
    }

    private var notchedPeekBody: some View {
        let notchH = store.notchMetrics.height
        let safeCameraW = max(store.notchMetrics.cameraSafeWidth, dimensions.cameraSafeWidth)
        let ear = dimensions.topEarRadius
        let wingW = max(40, (dimensions.width - ear * 2 - safeCameraW) * 0.5)

        return VStack(spacing: 0) {
            // Top hardware-notch flanking wings (`0 ..< 33.5pt`) — middle `205pt` strictly pure black
            HStack(spacing: 0) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(hasActiveMedia && store.media.isPlaying ? theme.primaryAccent : theme.secondaryAccent.opacity(0.65))
                        .frame(width: 5, height: 5)
                        .shadow(color: theme.primaryAccent.opacity(0.75), radius: 3, x: 0, y: 0)
                    Text(hasActiveMedia ? (store.media.isPlaying ? "正在播放" : "已暂停") : "静默待机")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                }
                .padding(.leading, 14)
                .frame(width: wingW, height: notchH, alignment: .leading)

                Color.clear
                    .frame(width: safeCameraW, height: notchH)

                HStack(spacing: 4) {
                    Image(systemName: hasActiveMedia ? track.source.symbolName : theme.iconName)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(theme.secondaryAccent.opacity(0.88))
                    Text(hasActiveMedia ? track.source.rawValue : "AuraIsland")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                }
                .padding(.trailing, 14)
                .frame(width: wingW, height: notchH, alignment: .trailing)
            }
            .padding(.horizontal, ear)
            .frame(height: notchH)

            // Below-notch primary preview row (`y >= 38pt`) — 100% unobstructed
            peekRow
                .padding(.top, 5)
                .padding(.horizontal, ear + 14)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .frame(width: dimensions.width, height: dimensions.height, alignment: .top)
    }

    @ViewBuilder
    private var peekRow: some View {
        if hasActiveMedia {
            activeMediaRow
        } else {
            silentIdleRow
        }
    }

    private var silentIdleRow: some View {
        HStack(spacing: IslandSpacing.md) {
            ZStack {
                Circle()
                    .fill(theme.surfaceTint)
                    .frame(width: 36, height: 36)
                    .overlay(
                        Circle()
                            .strokeBorder(theme.pillBorder, lineWidth: 0.75)
                    )
                Image(systemName: theme.iconName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.accentGradient)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("AuraIsland · 静默待机")
                    .font(IslandTypography.sectionTitle)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Text(store.todo.pendingCount > 0 ? "今日还有 \(store.todo.pendingCount) 项待办 · 点击展开" : "点击展开控制舱 · 待办 / 暂存 / 系统控制")
                    .font(IslandTypography.micro)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                store.expand()
            } label: {
                HStack(spacing: 4) {
                    Text("展开")
                        .font(IslandTypography.caption)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .foregroundStyle(theme.textPrimary)
                .padding(.horizontal, 11)
                .frame(height: 26)
                .islandPillSurface(isActive: true)
            }
            .buttonStyle(IslandPressButtonStyle())
        }
    }

    private var activeMediaRow: some View {
        let artSize = store.notchMetrics.hasNotch ? IslandLayout.peekArtworkSize : 36

        return HStack(spacing: IslandSpacing.md) {
            ProceduralArtworkView(
                track: track,
                size: artSize,
                cornerRadius: IslandRadius.small,
                isPlaying: store.media.isPlaying,
                showGloss: true
            )

            VStack(alignment: .leading, spacing: 2.5) {
                Text(track.title)
                    .font(store.notchMetrics.hasNotch ? IslandTypography.heroTitle : IslandTypography.sectionTitle)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)

                HStack(spacing: 5) {
                    Text(track.artist)
                        .font(IslandTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)

                    if store.todo.pendingCount > 0 {
                        Text("·")
                            .font(IslandTypography.micro)
                            .foregroundStyle(theme.textTertiary)
                        Text("待办 \(store.todo.pendingCount)")
                            .font(IslandTypography.monoMicro)
                            .foregroundStyle(theme.secondaryAccent)
                            .islandTabularNumbers()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: IslandSpacing.sm) {
                AudioVisualizerView(
                    isPlaying: store.media.isPlaying,
                    colors: theme.accentColors,
                    style: .compact,
                    bpm: track.bpmHint,
                    seed: track.palette.seed,
                    isPausedTimeline: store.isSnapshotMode || store.mode != .peek,
                    staticPhase: store.isSnapshotMode ? 2.85 : nil
                )
                .frame(width: 24, height: 16)

                Button {
                    store.media.togglePlayPause()
                } label: {
                    Image(systemName: store.media.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .frame(width: 28, height: 28)
                        .background(
                            Circle()
                                .fill(IslandColors.obsidianElevatedHover)
                                .overlay(
                                    Circle()
                                        .strokeBorder(IslandColors.hairlineMedium, lineWidth: 0.75)
                                )
                        )
                }
                .buttonStyle(IslandPressButtonStyle())
                .help(store.media.isPlaying ? "暂停" : "播放")

                Button {
                    store.expand()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 24, height: 24)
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
                .help("展开灵动岛")
            }
        }
    }
}
