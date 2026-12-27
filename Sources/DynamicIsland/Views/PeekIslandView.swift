import SwiftUI

/// Compact transport controls during playback and one-click tab shortcuts at rest.
public struct PeekIslandView: View {
    @ObservedObject public var store: IslandStateStore
    @ObservedObject private var media: MediaMonitor
    public let dimensions: IslandDimensions

    public init(store: IslandStateStore, dimensions: IslandDimensions? = nil) {
        self.store = store
        self.media = store.media
        self.dimensions = dimensions ?? store.currentDimensions
    }

    private var theme: IslandTheme { store.currentTheme }
    private var track: MediaTrack { media.currentTrack }
    private var hasActiveMedia: Bool { media.hasActiveTrack }
    private var notched: Bool { store.notchMetrics.hasNotch }
    private var hasDuration: Bool { track.source.supportsAppleScriptMetadata && track.duration > 1 }

    public var body: some View {
        VStack(spacing: 0) {
            if notched {
                header
            }
            Group {
                if hasActiveMedia {
                    activeMediaRow
                } else {
                    shortcuts
                }
            }
            .padding(.top, notched ? 5 : dimensions.topPadding)
            .padding(.horizontal, dimensions.leadingPadding)
            .padding(.bottom, dimensions.bottomPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: dimensions.width, height: dimensions.height, alignment: .top)
    }

    private var header: some View {
        let safeWidth = max(store.notchMetrics.cameraSafeWidth, dimensions.cameraSafeWidth)
        let wing = (dimensions.width - dimensions.topEarRadius * 2 - safeWidth) / 2

        return HStack(spacing: 0) {
            HStack(spacing: 5) {
                if hasActiveMedia {
                    AudioVisualizerView(
                        isPlaying: media.isPlaying, colors: theme.accentColors,
                        player: track.source.bundleIdentifier,
                        style: .compact, bpm: track.bpmHint, seed: track.palette.seed,
                        isPausedTimeline: store.isSnapshotMode || store.mode != .peek,
                        staticPhase: store.isSnapshotMode ? 2.85 : nil,
                        usesSegmentedBars: theme.usesSegmentedBars
                    )
                    .frame(width: 21, height: 14)
                    Text(media.isPlaying ? "播放中" : "已暂停")
                } else {
                    Image(systemName: "square.grid.2x2.fill")
                        .foregroundStyle(theme.primaryAccent)
                    Text("快捷打开")
                }
            }
            .padding(.leading, 14)
            .frame(width: wing, alignment: .leading)

            Color.clear.frame(width: safeWidth)

            HStack(spacing: 4) {
                Image(systemName: hasActiveMedia ? track.source.symbolName : theme.iconName)
                    .foregroundStyle(theme.secondaryAccent)
                Text(hasActiveMedia ? track.source.rawValue : theme.localizedName)
            }
            .padding(.trailing, 14)
            .frame(width: wing, alignment: .trailing)
        }
        .font(.system(size: 9.5, weight: .medium))
        .foregroundStyle(theme.textSecondary)
        .lineLimit(1)
        .frame(height: store.notchMetrics.height)
    }

    private var shortcuts: some View {
        HStack(spacing: 6) {
            ForEach(IslandTab.allCases) { tab in
                let count = tab == .shelf ? store.shelf.count : (tab == .todo ? store.todo.pendingCount : 0)
                Button {
                    store.expand(to: tab)
                } label: {
                    HStack(spacing: count >= 10 ? 2 : 4) {
                        Image(systemName: tab.iconName)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(theme.primaryAccent)
                        Text(tab.localizedTitle)
                            .font(IslandTypography.caption)
                        if count > 0 {
                            Text(count > 99 ? "99+" : String(count))
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundStyle(theme.primaryButtonForeground)
                                .padding(.horizontal, 3)
                                .frame(minWidth: 14, minHeight: 14)
                                .background(theme.primaryButtonGradient, in: Capsule())
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.86)
                    .padding(.horizontal, 4)
                    .foregroundStyle(theme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: notched ? 37 : 33)
                    .islandCardSurface(theme: theme, cornerRadius: 11, isHighlighted: tab == store.activeTab)
                    .contentShape(Rectangle())
                }
                .buttonStyle(IslandPressButtonStyle())
                .help("打开" + tab.localizedTitle)
            }
        }
    }

    private var activeMediaRow: some View {
        HStack(spacing: 10) {
            ProceduralArtworkView(
                track: track, size: notched ? 44 : 36, cornerRadius: IslandRadius.small,
                isPlaying: media.isPlaying, theme: theme
            )
            .equatable()
            VStack(alignment: .leading, spacing: 3) {
                Text(track.title)
                    .font(notched ? IslandTypography.heroTitle : IslandTypography.sectionTitle)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .help(track.title)
                HStack(spacing: 6) {
                    if !track.artist.isEmpty {
                        Text(track.artist)
                            .font(IslandTypography.caption)
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                    }
                    if hasDuration {
                        Text(media.formattedRemaining)
                            .font(IslandTypography.monoMicro)
                            .islandTabularNumbers()
                            .foregroundStyle(theme.secondaryAccent)
                            .fixedSize()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 5) {
                transportButton(symbol: "backward.fill", title: "上一曲") { media.previousTrack() }
                Button {
                    media.togglePlayPause()
                } label: {
                    ZStack {
                        if hasDuration {
                            Circle().strokeBorder(theme.controlTrackFill, lineWidth: 2)
                            Circle().inset(by: 1).trim(from: 0, to: media.progress)
                                .stroke(theme.accentGradient, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                        }
                        Image(systemName: media.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(theme.primaryButtonForeground)
                            .contentTransition(.symbolEffect(.replace))
                            .animation(IslandPhysics.microSpring, value: media.isPlaying)
                            .offset(x: media.isPlaying ? 0 : 0.8)
                            .frame(width: 28, height: 28)
                            .background(theme.primaryButtonGradient, in: Circle())
                    }
                    .frame(width: 36, height: 36)
                    .contentShape(Circle())
                }
                .buttonStyle(IslandPressButtonStyle())
                .accessibilityLabel(media.isPlaying ? "暂停" : "播放")
                .help(media.isPlaying ? "暂停" : "播放")
                transportButton(symbol: "forward.fill", title: "下一曲") { media.nextTrack() }
                transportButton(symbol: "chevron.down", title: "展开音乐") { store.expand(to: .media) }
            }
        }
    }

    private func transportButton(symbol: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .frame(width: 25, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(IslandPressButtonStyle())
        .accessibilityLabel(title)
        .help(title)
    }
}
