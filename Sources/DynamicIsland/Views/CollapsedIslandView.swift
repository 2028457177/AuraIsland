import SwiftUI

/// Hardware-notch-fused resting state in flagship Midnight Rose.
/// - Matches the exact physical notch height (`33.5pt` on MBA M5) and leaves a strict `cameraSafeWidth`
///   (`205pt`) pure-black center void for the hardware camera.
/// - When silent/idle: stays invisibly fused behind the physical notch.
/// - When active: displays album cover / focus ring / shelf icon in the left wing, and rose-quartz
///   5-bar harmonic waveform / live rose countdown / shelf badge in the right wing.
public struct CollapsedIslandView: View {
    @ObservedObject public var store: IslandStateStore
    public let dimensions: IslandDimensions

    public init(store: IslandStateStore, dimensions: IslandDimensions? = nil) {
        self.store = store
        self.dimensions = dimensions ?? store.currentDimensions
    }

    private var theme: IslandTheme { .midnightRose }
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
            Spacer(minLength: 0)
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
                showGloss: true
            )
        } else if store.timer.isActive {
            ZStack {
                Circle()
                    .fill(theme.primaryAccent.opacity(0.20))
                    .frame(width: IslandLayout.collapsedArtworkSize, height: IslandLayout.collapsedArtworkSize)

                Circle()
                    .trim(from: 0, to: max(0.08, store.timer.remainingFraction))
                    .stroke(theme.accentGradient, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 17, height: 17)

                Circle()
                    .fill(theme.secondaryAccent)
                    .frame(width: 4.5, height: 4.5)
            }
        } else if !store.shelf.isEmpty {
            Image(systemName: "tray.full.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(theme.secondaryAccent)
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
        if store.timer.isRunning {
            Text(store.timer.formattedRemaining)
                .font(IslandTypography.monoMicro)
                .foregroundStyle(theme.secondaryAccent)
                .shadow(color: theme.primaryAccent.opacity(0.45), radius: 3, x: 0, y: 0)
                .islandTabularNumbers()
        } else if isMediaPlaying {
            AudioVisualizerView(
                isPlaying: true,
                colors: theme.accentColors,
                style: .compact,
                bpm: store.media.currentTrack.bpmHint,
                seed: store.media.currentTrack.palette.seed,
                isPausedTimeline: store.isSnapshotMode || store.mode != .collapsed,
                staticPhase: store.isSnapshotMode ? 2.35 : nil
            )
            .frame(width: 24, height: 15)
        } else if store.timer.state == .paused {
            Text(store.timer.formattedRemaining)
                .font(IslandTypography.monoMicro)
                .foregroundStyle(theme.textSecondary)
                .islandTabularNumbers()
        } else if !store.shelf.isEmpty {
            Text("\(store.shelf.count)项")
                .font(IslandTypography.monoMicro)
                .foregroundStyle(theme.secondaryAccent)
                .islandTabularNumbers()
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
