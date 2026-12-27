import SwiftUI

enum IslandHighlight: EnvironmentKey {
    static let defaultValue: Date? = nil
    static let duration: TimeInterval = 1.2
}

extension EnvironmentValues {
    var islandHighlightStart: Date? {
        get { self[IslandHighlight.self] }
        set { self[IslandHighlight.self] = newValue }
    }
}

// MARK: - Aurora Rim Border

public struct IslandAuroraBorderOverlay<S: Shape>: View {
    public let shape: S
    public let colors: [Color]
    public let lineWidth: CGFloat
    public let opacity: Double
    public let speed: Double
    @Environment(\.islandHighlightStart) private var highlightStart
    public let isActive: Bool
    public let staticAngleDegrees: Double?

    public init(
        shape: S,
        colors: [Color],
        lineWidth: CGFloat = 0.9,
        opacity: Double = 0.55,
        speed: Double = 24,
        isActive: Bool = true,
        staticAngleDegrees: Double? = nil
    ) {
        self.shape = shape
        self.colors = colors
        self.lineWidth = lineWidth
        self.opacity = opacity
        self.speed = speed
        self.isActive = isActive
        self.staticAngleDegrees = staticAngleDegrees
    }

    public var body: some View {
        // A conic stroke forces Core Graphics to shade the entire bounding
        // rectangle while it resizes. Composite a fixed gradient through the
        // thin outline and pulse just its opacity during a highlight.
        let pulse = isActive && staticAngleDegrees == nil && highlightStart != nil
        strokeLayer(angleDegrees: staticAngleDegrees ?? 28)
            .opacity(pulse ? 1 : 0.85)
            .animation(.easeOut(duration: 6 / max(1, speed)), value: pulse)
    }

    @ViewBuilder
    private func strokeLayer(angleDegrees: Double) -> some View {
        let baseColors: [Color] = colors.isEmpty ? IslandTheme.defaultTheme.swatchColors : colors
        let rimStops: [Color] = [
            Color.white.opacity(0.28),
            baseColors[0].opacity(0.75),
            Color.white.opacity(0.08),
            baseColors[min(1, baseColors.count - 1)].opacity(0.65),
            Color.white.opacity(0.05),
            baseColors.last?.opacity(0.45) ?? Color.white.opacity(0.25),
            Color.white.opacity(0.28)
        ]

        shape
            .stroke(
                LinearGradient(
                    colors: rimStops,
                    startPoint: .bottomLeading,
                    endPoint: UnitPoint(x: 1, y: angleDegrees / 90)
                ),
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
            )
            .opacity(opacity)
            .allowsHitTesting(false)
    }
}

// MARK: - Specular Glass Shimmer Sweep

public struct SpecularShimmerModifier: ViewModifier {
    @Environment(\.islandHighlightStart) private var highlightStart
    public let isActive: Bool
    public let tint: Color
    public let opacity: Double
    public let duration: TimeInterval
    public let staticProgress: Double?

    public init(
        isActive: Bool = true,
        tint: Color = .white,
        opacity: Double = 0.14,
        duration: TimeInterval = 5.5,
        staticProgress: Double? = nil
    ) {
        self.isActive = isActive
        self.tint = tint
        self.opacity = opacity
        self.duration = max(1.0, duration)
        self.staticProgress = staticProgress
    }

    public func body(content: Content) -> some View {
        content.overlay {
            if let staticProgress {
                shimmerLayer(progress: staticProgress)
            } else if isActive && opacity > 0.001 {
                ShimmerSweep(duration: duration, repeats: highlightStart == nil) { progress in
                    shimmerLayer(progress: progress)
                }
                .id(highlightStart)
            }
        }
    }

    @ViewBuilder
    private func shimmerLayer(progress: Double) -> some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            let height = max(1, proxy.size.height)
            let travel = width * 1.7
            let offsetX = -width * 0.85 + CGFloat(progress) * travel

            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: .clear, location: 0.10),
                    .init(color: tint.opacity(opacity * 0.32), location: 0.34),
                    .init(color: tint.opacity(opacity), location: 0.50),
                    .init(color: tint.opacity(opacity * 0.32), location: 0.66),
                    .init(color: .clear, location: 0.90),
                    .init(color: .clear, location: 1.0)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: width * 0.42, height: max(height * 2.4, 240))
            .rotationEffect(.degrees(22))
            .position(x: width * 0.5 + offsetX, y: height * 0.5)
            .blendMode(.plusLighter)
        }
        .allowsHitTesting(false)
    }
}

// Animate the transform once per highlight. The gradient needs no frame timer.
private struct ShimmerSweep<Layer: View>: View {
    let duration: TimeInterval
    let repeats: Bool
    let layer: (Double) -> Layer
    private final class Sweep: ObservableObject { @Published var progress = 0.0 }
    @StateObject private var sweep = Sweep()

    var body: some View {
        layer(sweep.progress)
            .onAppear {
                let motion = Animation.linear(duration: duration)
                withAnimation(repeats ? motion.repeatForever(autoreverses: false) : motion) {
                    sweep.progress = 1
                }
            }
    }
}

// MARK: - Ambient Halo Glow

public struct AmbientHaloModifier: ViewModifier {
    public let colors: [Color]
    public let radius: CGFloat
    public let opacity: Double
    public let yOffset: CGFloat

    public init(
        colors: [Color],
        radius: CGFloat = 24,
        opacity: Double = 0.30,
        yOffset: CGFloat = 6
    ) {
        self.colors = colors
        self.radius = radius
        self.opacity = opacity
        self.yOffset = yOffset
    }

    public func body(content: Content) -> some View {
        let primary = colors.first ?? IslandTheme.defaultTheme.primaryAccent
        let secondary = colors.count > 1 ? colors[1] : IslandTheme.defaultTheme.secondaryAccent
        // The shell already casts a black contact shadow. Use one soft
        // tinted falloff instead of two overlapping offscreen Gaussian blurs.
        content.background {
            EllipticalGradient(
                colors: [primary.opacity(opacity), secondary.opacity(opacity * 0.7), .clear],
                center: .center, startRadiusFraction: 0.26, endRadiusFraction: 0.5
            )
            .padding(-radius)
            .offset(y: yOffset)
            .allowsHitTesting(false)
        }
    }
}

// MARK: - View Extension API

public extension View {
    /// Applies a softly pulsing aurora rim glow over a specific Shape (such as `NotchIslandShape`).
    func islandAuroraBorder<S: Shape>(
        shape: S,
        colors: [Color],
        lineWidth: CGFloat = 0.9,
        opacity: Double = 0.55,
        speed: Double = 24,
        isActive: Bool = true,
        staticAngleDegrees: Double? = nil
    ) -> some View {
        overlay {
            IslandAuroraBorderOverlay(
                shape: shape,
                colors: colors,
                lineWidth: lineWidth,
                opacity: opacity,
                speed: speed,
                isActive: isActive,
                staticAngleDegrees: staticAngleDegrees
            )
        }
    }

    /// Applies an ultra-subtle glass specular shimmer sweep across the view (best clipped by the island shape).
    func islandSpecularShimmer(
        isActive: Bool = true,
        tint: Color = .white,
        opacity: Double = 0.12,
        duration: TimeInterval = 5.5,
        staticProgress: Double? = nil
    ) -> some View {
        modifier(
            SpecularShimmerModifier(
                isActive: isActive,
                tint: tint,
                opacity: opacity,
                duration: duration,
                staticProgress: staticProgress
            )
        )
    }

    /// Adds a refined, restrained ambient halo behind the island.
    func islandAmbientHalo(
        colors: [Color],
        radius: CGFloat = 24,
        opacity: Double = 0.28,
        yOffset: CGFloat = 6
    ) -> some View {
        modifier(
            AmbientHaloModifier(
                colors: colors,
                radius: radius,
                opacity: opacity,
                yOffset: yOffset
            )
        )
    }
}
