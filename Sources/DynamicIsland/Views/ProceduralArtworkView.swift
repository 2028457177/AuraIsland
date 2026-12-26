import AppKit
import SwiftUI

/// Renders real album artwork (`NSImage` from Apple Music / Spotify) when available,
/// or a theme-harmonized studio vinyl cover when a track has no embedded art.
public struct ProceduralArtworkView: View {
    public let track: MediaTrack
    public let size: CGFloat
    public let cornerRadius: CGFloat
    public let isPlaying: Bool
    public let showGloss: Bool
    public let theme: IslandTheme

    public init(
        track: MediaTrack,
        size: CGFloat,
        cornerRadius: CGFloat = IslandRadius.artwork,
        isPlaying: Bool = true,
        showGloss: Bool = true,
        theme: IslandTheme = .defaultTheme
    ) {
        self.track = track
        self.size = size
        self.cornerRadius = cornerRadius
        self.isPlaying = isPlaying
        self.showGloss = showGloss
        self.theme = theme
    }

    public var body: some View {
        let effectiveRadius = cornerRadius * theme.cardRadiusScale
        let shape = SquircleCardShape(cornerRadius: effectiveRadius)

        ZStack {
            if let image = track.nsImage {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                themedVinylArtwork
            }

            if showGloss {
                LinearGradient(
                    colors: [
                        theme.tertiaryAccent.opacity(0.16),
                        Color.white.opacity(0.03),
                        Color.clear,
                        Color.black.opacity(0.28)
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
                        theme.hairlineBright.opacity(0.85),
                        theme.hairlineSubtle
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 0.7
            )
        )
        .shadow(
            color: theme.glowColor.opacity(isPlaying ? (0.30 * theme.haloOpacityScale) : 0.10),
            radius: size > 48 ? 12 : 5,
            x: 0,
            y: size > 48 ? 5 : 2
        )
    }

    @ViewBuilder
    private var themedVinylArtwork: some View {
        ZStack {
            LinearGradient(
                colors: [
                    theme.bodyDeepColor,
                    theme.bodyMidColor,
                    Color(hex: 0x050507)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [
                    theme.primaryAccent.opacity(0.45),
                    theme.deepAccent.opacity(0.22),
                    Color.clear
                ],
                center: UnitPoint(x: 0.28, y: 0.26),
                startRadius: size * 0.04,
                endRadius: size * 0.78
            )

            ForEach(0..<3, id: \.self) { idx in
                let ratio = 0.44 + CGFloat(idx) * 0.20
                Circle()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                theme.tertiaryAccent.opacity(0.28 - Double(idx) * 0.07),
                                theme.primaryAccent.opacity(0.08),
                                theme.secondaryAccent.opacity(0.18 - Double(idx) * 0.04)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: max(0.55, size * 0.012)
                    )
                    .frame(width: size * ratio, height: size * ratio)
            }

            ZStack {
                Circle()
                    .fill(theme.primaryButtonGradient)
                    .frame(width: max(8, size * 0.34), height: max(8, size * 0.34))
                    .shadow(color: theme.primaryAccent.opacity(0.38), radius: size > 48 ? 7 : 2.5)

                if size >= 30 {
                    Image(systemName: "music.note")
                        .font(.system(size: max(9, size * 0.16), weight: .bold))
                        .foregroundStyle(theme.primaryButtonForeground)
                }
            }
        }
    }
}
