import AppKit
import SwiftUI

/// Renders real album artwork (`NSImage` from Apple Music / Spotify) when available,
/// or a refined Midnight Rose velvet-vinyl procedural cover when a track has no embedded art.
public struct ProceduralArtworkView: View {
    public let track: MediaTrack
    public let size: CGFloat
    public let cornerRadius: CGFloat
    public let isPlaying: Bool
    public let showGloss: Bool

    public init(
        track: MediaTrack,
        size: CGFloat,
        cornerRadius: CGFloat = IslandRadius.artwork,
        isPlaying: Bool = true,
        showGloss: Bool = true
    ) {
        self.track = track
        self.size = size
        self.cornerRadius = cornerRadius
        self.isPlaying = isPlaying
        self.showGloss = showGloss
    }

    public var body: some View {
        let shape = SquircleCardShape(cornerRadius: cornerRadius)

        ZStack {
            if let image = track.nsImage {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                velvetVinylArtwork
            }

            if showGloss {
                LinearGradient(
                    colors: [
                        IslandColors.champagneBlush.opacity(0.20),
                        Color.white.opacity(0.04),
                        Color.clear,
                        Color.black.opacity(0.26)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                LinearGradient(
                    colors: [
                        IslandColors.champagneBlush.opacity(0.32),
                        IslandColors.roseQuartz.opacity(0.14)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 0.75
            )
        )
        .shadow(
            color: IslandColors.deepBerryGlow.opacity(isPlaying ? 0.42 : 0.16),
            radius: size > 48 ? 14 : 6,
            x: 0,
            y: size > 48 ? 6 : 2
        )
    }

    @ViewBuilder
    private var velvetVinylArtwork: some View {
        let palette = track.palette

        ZStack {
            // Deep velvet rose-obsidian sleeve backdrop
            LinearGradient(
                colors: [
                    palette.tertiaryColor,
                    Color(hex: 0x1A0A14),
                    Color(hex: 0x0A0509)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Soft rose quartz ambient bloom
            RadialGradient(
                colors: [
                    palette.primaryColor.opacity(0.68),
                    palette.secondaryColor.opacity(0.28),
                    Color.clear
                ],
                center: UnitPoint(x: 0.28, y: 0.26),
                startRadius: size * 0.04,
                endRadius: size * 0.76
            )

            // Subtle luxury vinyl record grooves
            ForEach(0..<3, id: \.self) { idx in
                let ratio = 0.44 + CGFloat(idx) * 0.20
                Circle()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                IslandColors.champagneBlush.opacity(0.36 - Double(idx) * 0.09),
                                palette.primaryColor.opacity(0.10),
                                IslandColors.sakuraVelvet.opacity(0.22 - Double(idx) * 0.05)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: max(0.6, size * 0.014)
                    )
                    .frame(width: size * ratio, height: size * ratio)
            }

            // Center rose-quartz vinyl label with crisp music note glyph
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                palette.secondaryColor,
                                palette.primaryColor,
                                IslandColors.deepBerryGlow
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: max(8, size * 0.34), height: max(8, size * 0.34))
                    .shadow(color: palette.primaryColor.opacity(0.55), radius: size > 48 ? 8 : 3)

                if size >= 30 {
                    Image(systemName: "music.note")
                        .font(.system(size: max(9, size * 0.16), weight: .bold))
                        .foregroundStyle(IslandColors.textPrimary)
                }
            }
        }
    }
}
