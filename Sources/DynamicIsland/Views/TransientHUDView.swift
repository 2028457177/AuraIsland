import SwiftUI

/// Elastic transient notification pill for charging state, focus completion,
/// file stashed confirmation, and theme switches.
/// Supports both notch-anchored presentation (content sits cleanly below `topSafeInset`
/// so the physical camera never occludes text) and floating toast presentation beneath the expanded island.
public struct TransientHUDView: View {
    public let item: TransientHUDItem
    public let theme: IslandTheme
    public let dimensions: IslandDimensions
    public let isFloatingPill: Bool
    public let onDismiss: (() -> Void)?

    public init(
        item: TransientHUDItem,
        theme: IslandTheme,
        dimensions: IslandDimensions = IslandLayout.transientHUD,
        isFloatingPill: Bool = false,
        onDismiss: (() -> Void)? = nil
    ) {
        self.item = item
        self.theme = theme
        self.dimensions = dimensions
        self.isFloatingPill = isFloatingPill
        self.onDismiss = onDismiss
    }

    private var accent: Color {
        item.accentColor ?? theme.primaryAccent
    }

    public var body: some View {
        let content = HStack(spacing: IslandSpacing.md) {
            ZStack {
                Circle()
                    .fill(accent.opacity(0.18))
                    .frame(width: 30, height: 30)
                    .overlay(
                        Circle()
                            .strokeBorder(accent.opacity(0.42), lineWidth: 0.75)
                    )

                Image(systemName: item.symbolName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(accent)
                    .shadow(color: accent.opacity(0.55), radius: 5, x: 0, y: 0)
            }

            VStack(alignment: .leading, spacing: 1.5) {
                Text(item.title)
                    .font(IslandTypography.sectionTitle)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)

                if let subtitle = item.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(IslandTypography.micro)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            trailingAccessory
        }

        if isFloatingPill {
            let pillShape = CapsulePillShape()
            content
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .frame(width: 332, height: 48)
                .background(
                    ZStack {
                        pillShape.fill(IslandColors.obsidianBodyGradient)
                        pillShape.fill(
                            LinearGradient(
                                colors: [accent.opacity(0.10), Color.clear],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                    }
                )
                .overlay(
                    pillShape.strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.22),
                                accent.opacity(0.42),
                                Color.white.opacity(0.08)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.75
                    )
                )
                .shadow(color: accent.opacity(0.20), radius: 16, x: 0, y: 6)
                .shadow(color: Color.black.opacity(0.48), radius: 14, x: 0, y: 6)
                .contentShape(pillShape)
                .onTapGesture {
                    onDismiss?()
                }
        } else if dimensions.hasHardwareNotch {
            horizontalNotchHUD
        } else {
            content
                .padding(dimensions.contentPadding)
                .frame(
                    width: dimensions.width,
                    height: dimensions.height,
                    alignment: .bottom
                )
                .contentShape(Rectangle())
                .onTapGesture {
                    onDismiss?()
                }
        }
    }

    /// Pure horizontal notch-height split-wing notification (`508 × 33.5 pt` on MBA M5):
    /// - Left wing: glowing icon badge + crisp title
    /// - Center (`205pt`): pure `#000000` physical camera void
    /// - Right wing: concise detail / filename / progress ring + luminous status dot
    /// Zero vertical overhang below the menu bar!
    private var horizontalNotchHUD: some View {
        let ear = dimensions.topEarRadius
        let safeCameraW = dimensions.cameraSafeWidth
        let wingW = max(96, (dimensions.width - ear * 2 - safeCameraW) * 0.5)

        return HStack(spacing: 0) {
            // Left Wing: Icon + Title
            HStack(spacing: 6.5) {
                ZStack {
                    Circle()
                        .fill(accent.opacity(0.20))
                        .frame(width: 20, height: 20)
                        .overlay(
                            Circle()
                                .strokeBorder(accent.opacity(0.46), lineWidth: 0.7)
                        )

                    Image(systemName: item.symbolName)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(accent)
                        .shadow(color: accent.opacity(0.65), radius: 3.5, x: 0, y: 0)
                }

                Text(item.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.leading, 10)
            .padding(.trailing, 4)
            .frame(width: wingW, height: dimensions.height, alignment: .leading)

            // Center Physical Camera Void (100% empty pure #000000)
            Color.clear
                .frame(width: safeCameraW, height: dimensions.height)

            // Right Wing: Concise Subtitle / Filename + Progress Ring or Glowing Dot
            HStack(spacing: 6) {
                if let subtitle = item.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                compactHorizontalAccessory
            }
            .padding(.leading, 4)
            .padding(.trailing, 10)
            .frame(width: wingW, height: dimensions.height, alignment: .trailing)
        }
        .padding(.horizontal, ear)
        .frame(width: dimensions.width, height: dimensions.height, alignment: .center)
        .contentShape(Rectangle())
        .onTapGesture {
            onDismiss?()
        }
    }

    @ViewBuilder
    private var compactHorizontalAccessory: some View {
        if let progress = item.progress {
            ZStack {
                Circle()
                    .stroke(IslandColors.obsidianControlTrack, lineWidth: 2.0)
                    .frame(width: 19, height: 19)

                Circle()
                    .trim(from: 0, to: max(0.05, progress))
                    .stroke(
                        LinearGradient(
                            colors: [accent, theme.secondaryAccent],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 2.0, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: 19, height: 19)

                Text("\(Int((progress * 100).rounded()))")
                    .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
                    .islandTabularNumbers()
            }
        } else {
            Circle()
                .fill(accent)
                .frame(width: 5.5, height: 5.5)
                .shadow(color: accent.opacity(0.80), radius: 3.5, x: 0, y: 0)
        }
    }

    @ViewBuilder
    private var trailingAccessory: some View {
        if let progress = item.progress {
            ZStack {
                Circle()
                    .stroke(IslandColors.obsidianControlTrack, lineWidth: 2.5)
                    .frame(width: 26, height: 26)

                Circle()
                    .trim(from: 0, to: max(0.05, progress))
                    .stroke(
                        LinearGradient(
                            colors: [accent, theme.secondaryAccent],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: 26, height: 26)

                Text("\(Int((progress * 100).rounded()))")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
                    .islandTabularNumbers()
            }
        } else {
            HStack(spacing: 4) {
                Circle()
                    .fill(accent)
                    .frame(width: 6, height: 6)
                    .shadow(color: accent.opacity(0.75), radius: 4, x: 0, y: 0)
            }
            .padding(.horizontal, 6)
        }
    }
}
