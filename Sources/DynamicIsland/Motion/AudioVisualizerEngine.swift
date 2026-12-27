import SwiftUI

// MARK: - Visualizer Style Presets

public struct VisualizerStyle: Sendable, Equatable {
    public let barCount: Int
    public let minHeightRatio: CGFloat
    public let maxHeightRatio: CGFloat
    public let barSpacing: CGFloat
    public let barWidth: CGFloat?
    public let symmetry: Double
    public let glowRadius: CGFloat

    public init(
        barCount: Int,
        minHeightRatio: CGFloat = 0.18,
        maxHeightRatio: CGFloat = 1.0,
        barSpacing: CGFloat = 2.5,
        barWidth: CGFloat? = nil,
        symmetry: Double = 0.55,
        glowRadius: CGFloat = 3.0
    ) {
        self.barCount = max(3, barCount)
        self.minHeightRatio = min(0.6, max(0.08, minHeightRatio))
        self.maxHeightRatio = min(1.0, max(self.minHeightRatio, maxHeightRatio))
        self.barSpacing = max(1, barSpacing)
        self.barWidth = barWidth
        self.symmetry = min(1.0, max(0.0, symmetry))
        self.glowRadius = max(0, glowRadius)
    }

    /// Seven rounded bars span 33 pt in the 54.5 pt notch wing.
    public static let notch = VisualizerStyle(
        barCount: 7,
        minHeightRatio: 0.12,
        barSpacing: 2,
        barWidth: 3,
        glowRadius: 0
    )

    /// Smaller waveform next to the peek label.
    public static let compact = VisualizerStyle(
        barCount: 5,
        minHeightRatio: 0.20,
        maxHeightRatio: 1.0,
        barSpacing: 2.0,
        barWidth: 2.5,
        symmetry: 0.60,
        glowRadius: 2.5
    )

    /// Fine 17-bar harmonic spectrum for the expanded media console.
    public static let expanded = VisualizerStyle(
        barCount: 17,
        minHeightRatio: 0.12,
        maxHeightRatio: 1.0,
        barSpacing: 1.8,
        barWidth: 1.9,
        symmetry: 0.42,
        glowRadius: 2.0
    )
}

// MARK: - Multi-Harmonic Synthesis Engine

public enum AudioVisualizerMath {
    /// Generates normalized organic bar heights (`minHeightRatio ... maxHeightRatio`) for a given timestamp.
    public static func barLevels(
        at time: TimeInterval,
        style: VisualizerStyle,
        isPlaying: Bool,
        bpm: Double = 108,
        seed: Int = 17
    ) -> [CGFloat] {
        let count = style.barCount
        let safeBPM = min(180, max(60, bpm))
        let beatRate = safeBPM / 60.0
        let seedPhase = Double(seed % 97) * 0.37

        var levels: [CGFloat] = []
        levels.reserveCapacity(count)

        for idx in 0..<count {
            let normX = count > 1 ? Double(idx) / Double(count - 1) : 0.5
            let centered = abs(normX - 0.5) * 2.0 // 0 at center, 1 at edges
            let bellEnvelope = 1.0 - (centered * centered * (0.45 * style.symmetry + 0.15))

            if !isPlaying {
                // Calm resting breathing wave when paused
                let breath = 0.5 + 0.5 * sin(time * 1.45 + Double(idx) * 0.55 + seedPhase)
                let resting = Double(style.minHeightRatio) + breath * 0.10 * bellEnvelope
                levels.append(CGFloat(min(Double(style.maxHeightRatio), max(Double(style.minHeightRatio), resting))))
                continue
            }

            let i = Double(idx + 1)
            // Three non-commensurate harmonics with wider per-band phase separation for crisp peak/valley musical contrast
            let primary = sin(time * beatRate * .pi * 1.65 + i * 1.48 + seedPhase)
            let secondary = cos(time * beatRate * .pi * 2.71 - i * 2.35 + seedPhase * 0.6)
            let shimmer = sin(time * 5.8 + i * 3.17 + seedPhase * 1.3)
            let bandPulse = 0.5 + 0.5 * sin(time * beatRate * .pi * 2.0 + i * 1.15 + seedPhase * 0.4)

            let combined = primary * 0.46 + secondary * 0.34 + shimmer * 0.20
            let rawWave = min(1.0, max(0.0, (combined + 0.85) / 1.70))
            let sculpted = pow(rawWave, 1.45)
            let dynamicEnergy = min(1.0, (sculpted * 0.84 + bandPulse * 0.22) * (0.28 + 0.72 * bellEnvelope))

            let range = Double(style.maxHeightRatio - style.minHeightRatio)
            let level = Double(style.minHeightRatio) + dynamicEnergy * range
            levels.append(CGFloat(min(Double(style.maxHeightRatio), max(Double(style.minHeightRatio), level))))
        }

        return levels
    }
}

// MARK: - Audio Visualizer View

public struct AudioVisualizerView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    public let player: String
    public let isPlaying: Bool
    public let colors: [Color]
    public let style: VisualizerStyle
    public let bpm: Double
    public let seed: Int
    public let isPausedTimeline: Bool
    public let staticPhase: TimeInterval?
    public let usesSegmentedBars: Bool

    public init(
        isPlaying: Bool,
        colors: [Color],
        player: String,
        style: VisualizerStyle = .compact,
        bpm: Double = 108,
        seed: Int = 17,
        isPausedTimeline: Bool = false,
        staticPhase: TimeInterval? = nil,
        usesSegmentedBars: Bool = false
    ) {
        self.player = player
        self.isPlaying = isPlaying
        self.colors = colors.isEmpty ? IslandTheme.defaultTheme.swatchColors : colors
        self.style = style
        self.bpm = bpm
        self.seed = seed
        self.isPausedTimeline = isPausedTimeline
        self.staticPhase = staticPhase
        self.usesSegmentedBars = usesSegmentedBars
    }

    public var body: some View {
        if let staticPhase {
            barsBody(at: staticPhase)
        } else if !isPlaying || isPausedTimeline || reduceMotion {
            // Zero-idle-burn: never spin a TimelineView when paused/silent.
            barsBody(at: 0)
        } else {
            PlaybackSpectrum(style: style, colors: colors, player: player, segmented: usesSegmentedBars)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func barsBody(at time: TimeInterval) -> some View {
        let levels = AudioVisualizerMath.barLevels(
            at: time,
            style: style,
            isPlaying: isPlaying,
            bpm: bpm,
            seed: seed
        )
        let gradient = LinearGradient(
            colors: colors,
            startPoint: .bottom,
            endPoint: .top
        )

        GeometryReader { proxy in
            let maxH = max(4, proxy.size.height)
            HStack(alignment: .center, spacing: style.barSpacing) {
                ForEach(0..<levels.count, id: \.self) { index in
                    let height = max(2.5, maxH * levels[index])
                    RoundedRectangle(
                        cornerRadius: usesSegmentedBars ? 1.0 : (style.barWidth ?? 3.0) * 0.5,
                        style: .continuous
                    )
                    .fill(gradient)
                    .frame(width: style.barWidth, height: height)
                    .opacity(isPlaying ? (0.78 + Double(levels[index]) * 0.22) : 0.42)
                    .shadow(
                        color: (colors.first ?? .white).opacity(isPlaying ? (usesSegmentedBars ? 0.18 : 0.32) : 0.0),
                        radius: style.glowRadius,
                        x: 0,
                        y: 0
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .animation(.easeOut(duration: 0.22), value: isPlaying)
    }
}
