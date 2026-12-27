import SwiftUI

/// On a notched display the camera gap stays empty. External displays
/// can use that space for a track title or an activity label.
public struct CollapsedIslandView: View {
    @ObservedObject public var store: IslandStateStore
    public let dimensions: IslandDimensions

    public init(store: IslandStateStore, dimensions: IslandDimensions? = nil) {
        self.store = store
        self.dimensions = dimensions ?? store.currentDimensions
    }

    private var theme: IslandTheme { store.currentTheme }
    private var isMediaPlaying: Bool { store.media.hasActiveTrack && store.media.isPlaying }

    public var body: some View {
        if store.notchMetrics.hasNotch {
            notchedBody
        } else {
            nonNotchedBody
        }
    }

    @ViewBuilder
    private var notchedBody: some View {
        if !store.hasCollapsedActivity {
            Color.clear
                .frame(width: dimensions.width, height: dimensions.height)
        } else {
            let safeCameraW = max(store.notchMetrics.cameraSafeWidth, dimensions.cameraSafeWidth)
            let ear = dimensions.topEarRadius
            let sideWingW = max(36, (dimensions.width - ear * 2 - safeCameraW) * 0.5)

            HStack(spacing: 0) {
                leadingWing
                    .frame(width: sideWingW, height: dimensions.height, alignment: .center)

                // Strict pure-black hardware camera safe zone (`205pt` on MBA M5)
                Color.clear
                    .frame(width: safeCameraW, height: dimensions.height)

                trailingWing
                    .frame(width: sideWingW, height: dimensions.height, alignment: .center)
            }
            .padding(.horizontal, ear)
            .frame(width: dimensions.width, height: dimensions.height, alignment: .center)
        }
    }

    private var nonNotchedBody: some View {
        HStack(spacing: 0) {
            leadingWing
            if store.hasCollapsedActivity {
                Text(isMediaPlaying ? store.media.currentTrack.title : "暂存台")
                    .font(IslandTypography.caption)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
            } else {
                Spacer(minLength: 0)
            }
            trailingWing
        }
        .padding(dimensions.contentPadding)
        .frame(width: dimensions.width, height: dimensions.height)
    }

    @ViewBuilder
    private var leadingWing: some View {
        if isMediaPlaying {
            ProceduralArtworkView(
                track: store.media.currentTrack,
                size: IslandLayout.collapsedArtworkSize,
                cornerRadius: IslandRadius.micro,
                isPlaying: true,
                showGloss: true,
                theme: theme
            )
            .equatable()
        } else if !store.shelf.isEmpty {
            Image(systemName: "tray.full.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(theme.accentGradient)
                .frame(width: 25, height: 21)
                .background(theme.surfaceTint, in: RoundedRectangle(cornerRadius: 7))
        } else if store.systemControl.isKeepAwakeEnabled {
            Image(systemName: "cup.and.saucer.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(theme.secondaryAccent)
        } else {
            Image(systemName: theme.iconName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(theme.secondaryAccent.opacity(0.85))
        }
    }

    @ViewBuilder
    private var trailingWing: some View {
        if isMediaPlaying {
            AudioVisualizerView(
                isPlaying: true,
                colors: theme.accentColors,
                player: store.media.currentTrack.source.bundleIdentifier,
                style: .notch,
                bpm: store.media.currentTrack.bpmHint,
                seed: store.media.currentTrack.palette.seed,
                isPausedTimeline: store.isSnapshotMode || store.mode != .collapsed,
                staticPhase: store.isSnapshotMode ? 2.35 : nil,
                usesSegmentedBars: theme.usesSegmentedBars
            )
            .frame(width: 35, height: min(26, dimensions.height - 7))
        } else if !store.shelf.isEmpty {
            Text(store.shelf.count > 99 ? "99+" : String(store.shelf.count))
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(theme.primaryButtonForeground)
                .islandTabularNumbers()
                .padding(.horizontal, 5)
                .frame(minWidth: 20, minHeight: 20)
                .background(theme.primaryButtonGradient, in: Capsule())
                .accessibilityLabel("已暂存 \(store.shelf.count) 项")
        } else if store.systemControl.isKeepAwakeEnabled {
            Text("常亮")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(theme.secondaryAccent)
        } else {
            Circle()
                .fill(theme.primaryAccent.opacity(0.55))
                .frame(width: 5, height: 5)
        }
    }
}
