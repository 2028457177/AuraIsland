import AppKit
import SwiftUI

/// Renders real album artwork (`NSImage` from Apple Music / Spotify) when available,
/// or a theme-harmonized moonlit landscape when a track has no embedded art.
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
                IslandLandscape(theme: theme, seed: track.palette.seed)
                    .equatable()
            }

            if showGloss {
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.085),
                        Color.white.opacity(0.03),
                        Color.clear,
                        Color.black.opacity(0.10)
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
}
