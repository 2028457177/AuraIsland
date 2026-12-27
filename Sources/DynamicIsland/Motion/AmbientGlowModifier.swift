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

// MARK: - Rotating Aurora Rim Border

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
        if let staticAngleDegrees {
            strokeLayer(angleDegrees: staticAngleDegrees)
        } else if !isActive || opacity <= 0.001 {
            // Zero-idle-burn: render static angle with no TimelineView schedule when inactive or hidden.
            strokeLayer(angleDegrees: 28)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                if let start = highlightStart {
                    let t = min(1, max(0, context.date.timeIntervalSince(start) / IslandHighlight.duration))
                    strokeLayer(angleDegrees: 28 + speed * sin(.pi * t))
                } else {
                    strokeLayer(angleDegrees: (context.date.timeIntervalSinceReferenceDate * speed)
                        .truncatingRemainder(dividingBy: 360))
                }
            }
        }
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
            .strokeBorderIfPossible(lineWidth: lineWidth) {
                AngularGradient(
                    colors: rimStops,
                    center: .center,
                    angle: .degrees(angleDegrees)
                )
            }
            .opacity(opacity)
            .allowsHitTesting(false)
    }
}

private extension Shape {
    @ViewBuilder
    func strokeBorderIfPossible<S: ShapeStyle>(lineWidth: CGFloat, style: () -> S) -> some View {
        self.stroke(
            style(),
            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
        )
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
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                    if let start = highlightStart {
                        shimmerLayer(progress: min(1, max(0, context.date.timeIntervalSince(start) / duration)))
                    } else {
                        let t = context.date.timeIntervalSinceReferenceDate
                        shimmerLayer(progress: t.truncatingRemainder(dividingBy: duration) / duration)
                    }
                }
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
        let normalizedVisibility = min(1.0, max(0.0, opacity / 0.22))

        content
            .background {
                ZStack {
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [primary.opacity(opacity), secondary.opacity(opacity * 0.85)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .blur(radius: radius)
                        .offset(y: yOffset)
                        .scaleEffect(x: 0.92, y: 0.78)

                    Capsule(style: .continuous)
                        .fill(Color.black.opacity(0.50 * normalizedVisibility))
                        .blur(radius: radius * 0.75)
                        .offset(y: yOffset + 4)
                        .scaleEffect(x: 0.96, y: 0.88)
                }
                .opacity(opacity > 0.001 ? 1.0 : 0.0)
                .allowsHitTesting(false)
            }
    }
}

// MARK: - View Extension API

public extension View {
    /// Applies a smoothly rotating aurora rim glow over a specific Shape (such as `NotchIslandShape`).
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

    /// Adds a refined, restrained multi-layered ambient OLED halo behind the island.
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

// MARK: - Jelly Morph & Content Blur Transitions

private struct IslandMorphTransitionModifier: ViewModifier {
    let scaleX: CGFloat
    let scaleY: CGFloat
    let offsetY: CGFloat
    let blurRadius: CGFloat
    let opacity: Double

    func body(content: Content) -> some View {
        content
            .scaleEffect(x: scaleX, y: scaleY, anchor: .top)
            .offset(y: offsetY)
            .blur(radius: blurRadius)
            .opacity(opacity)
    }
}

public extension AnyTransition {
    /// Signature Dynamic Island jelly-elastic morph transition anchored at the notch top.
    static var islandMorph: AnyTransition {
        .modifier(
            active: IslandMorphTransitionModifier(
                scaleX: 0.90,
                scaleY: 0.84,
                offsetY: -6,
                blurRadius: 7,
                opacity: 0.0
            ),
            identity: IslandMorphTransitionModifier(
                scaleX: 1.0,
                scaleY: 1.0,
                offsetY: 0,
                blurRadius: 0,
                opacity: 1.0
            )
        )
    }

    /// Clean Apple-style blur + subtle scale crossfade for internal tab/mode content swaps.
    static var islandContentBlur: AnyTransition {
        .modifier(
            active: IslandMorphTransitionModifier(
                scaleX: 0.95,
                scaleY: 0.95,
                offsetY: -2,
                blurRadius: 5,
                opacity: 0.0
            ),
            identity: IslandMorphTransitionModifier(
                scaleX: 1.0,
                scaleY: 1.0,
                offsetY: 0,
                blurRadius: 0,
                opacity: 1.0
            )
        )
    }

    /// Bouncy drop-in transition for transient HUD notifications.
    static var islandHUDPop: AnyTransition {
        .modifier(
            active: IslandMorphTransitionModifier(
                scaleX: 0.86,
                scaleY: 0.78,
                offsetY: -10,
                blurRadius: 6,
                opacity: 0.0
            ),
            identity: IslandMorphTransitionModifier(
                scaleX: 1.0,
                scaleY: 1.0,
                offsetY: 0,
                blurRadius: 0,
                opacity: 1.0
            )
        )
    }
}
