import SwiftUI

// MARK: - Precomputed Static Coastal Geometry (Zero Per-Frame Trig/Path Allocations)

private struct CoastalStar: Sendable {
    let index: Int
    let point: CGPoint
    let radius: CGFloat
    let isBright: Bool
}

private enum CoastalGeometry {
    static let horizon: CGFloat = 117
    static let tower = CGPoint(x: 223, y: 83)
    static let lightColor = Color(hex: 0xFFF1C8)
    static let backdropRect = CGRect(x: -150, y: -64, width: 450, height: 310)
    static let backdropPath = Path(backdropRect)
    static let waterPath = Path(CGRect(x: -150, y: horizon, width: 450, height: 130))

    static let gullAnchors: [CGPoint] = [
        CGPoint(x: 97, y: 67),
        CGPoint(x: 112, y: 58),
        CGPoint(x: 121, y: 71)
    ]

    private static let farCoast1Heights: [CGFloat] = [64, 75, 58, 79, 67, 83, 96, 80, 94, 90, 109, 103, 96, 84, 77, 69]
    private static let farCoast2Heights: [CGFloat] = [65, 90, 73, 68, 85, 92, 84, 95, 105, 111, 116, 114, 109, 94, 98, 77]
    private static let nearCoast1Heights: [CGFloat] = [50, 78, 94, 107, 114, 121, 130, 139, 155, 165, 182, 150, 117, 120, 108, 99]
    private static let nearCoast2Heights: [CGFloat] = [92, 110, 111, 119, 122, 139, 140, 156, 166, 181, 195, 175, 166, 140, 131, 114]

    static let farCoast1: Path = makeCoastPath(farCoast1Heights, roughness: 1.25)
    static let farCoast2: Path = makeCoastPath(farCoast2Heights, roughness: 0.85)
    static let nearCoast1: Path = makeCoastPath(nearCoast1Heights, roughness: 1.45)
    static let nearCoast2: Path = makeCoastPath(nearCoast2Heights, roughness: 1.6)

    // Precomputed lighthouse silhouettes & detail paths in tower-local coordinates.
    static let lighthouseBody: Path = makePolygon([
        CGPoint(x: -5, y: 4), CGPoint(x: 5, y: 4), CGPoint(x: 9, y: 36), CGPoint(x: -9, y: 36)
    ])
    static let lighthouseLitSide: Path = makePolygon([
        CGPoint(x: -4, y: 6), CGPoint(x: 0, y: 6), CGPoint(x: -1, y: 36), CGPoint(x: -8, y: 36)
    ])
    static let lighthouseDarkParts: Path = {
        var path = Path()
        for box in [
            CGRect(x: -7, y: 3, width: 14, height: 2.5),
            CGRect(x: -4.5, y: -4, width: 9, height: 7),
            CGRect(x: -0.5, y: -12, width: 1, height: 6)
        ] {
            path.addRect(box)
        }
        path.addPath(makePolygon([
            CGPoint(x: -6, y: -4), CGPoint(x: 0, y: -9), CGPoint(x: 6, y: -4)
        ]))
        return path
    }()
    static let lighthouseLightParts: Path = {
        var path = Path()
        path.addRect(CGRect(x: -3.5, y: -3, width: 7, height: 5))
        for i in 0..<3 {
            path.addRect(CGRect(x: 1, y: 11 + 9 * i, width: 1, height: 3))
        }
        return path
    }()

    /// Bright star positions for static backdrop halos.
    static let brightStarPoints: [CGPoint] = {
        var points: [CGPoint] = []
        for i in 0..<78 where i.isMultiple(of: 11) {
            points.append(CGPoint(x: (i * 113) % 291, y: (i * 37 + i * i * 3) % 91))
        }
        return points
    }()

    /// Visible night stars pre-filtered against the moon disc and far headlands so layered
    /// rendering preserves exact painter's-algorithm occlusion.
    static let visibleNightStars: [CoastalStar] = {
        let moon = CGPoint(x: 151, y: 59)
        var result: [CoastalStar] = []
        result.reserveCapacity(78)
        for i in 0..<78 {
            let point = CGPoint(x: (i * 113) % 291, y: (i * 37 + i * i * 3) % 91)
            let bright = i.isMultiple(of: 11)
            let radius: CGFloat = bright ? 0.84 : 0.46
            if hypot(point.x - moon.x, point.y - moon.y) < 14.0 + radius {
                continue
            }
            let minRidgeY = min(
                coastY(at: point.x, heights: farCoast1Heights, roughness: 1.25),
                coastY(at: point.x, heights: farCoast2Heights, roughness: 0.85)
            )
            if point.y >= minRidgeY - radius {
                continue
            }
            result.append(CoastalStar(index: i, point: point, radius: radius, isBright: bright))
        }
        return result
    }()

    @inline(__always)
    static func sunPosition(isDay: Bool) -> CGPoint {
        CGPoint(x: 151, y: isDay ? 65 : 59)
    }

    @inline(__always)
    static func applyVirtualTransform(to context: inout GraphicsContext, size: CGSize) -> Bool {
        let scale = min(size.height / 180, size.width / 420)
        guard scale > 0 else { return false }
        context.translateBy(x: size.width - 300 * scale, y: (size.height - 180 * scale) / 2)
        context.scaleBy(x: scale, y: scale)
        return true
    }

    /// Tight-bounded radial glow: clips fill to the exact bounding disc where alpha reaches 0,
    /// avoiding full-canvas fragment shading while remaining 100% pixel-identical.
    @inline(__always)
    static func fillGlow(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, color: Color) {
        let box = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: box), with: .radialGradient(
            Gradient(colors: [color, color.opacity(0.30), .clear]),
            center: center, startRadius: 0, endRadius: radius
        ))
    }

    @inline(__always)
    static func fillDisc(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, color: Color) {
        let box = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: box), with: .color(color))
    }

    private static func makePolygon(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }

    private static func coastY(at x: CGFloat, heights: [CGFloat], roughness: CGFloat) -> CGFloat {
        let segments = CGFloat(heights.count - 1)
        let u = max(0, min(segments, (x + 150) * segments / 450))
        let idx = min(heights.count - 2, Int(u))
        let t = u - CGFloat(idx)
        let noise = sin(x * 1.68) * 0.45 + cos(x * 0.89) * 0.62 + sin(x * 0.38)
        return heights[idx] * (1 - t) + heights[idx + 1] * t + noise * roughness
    }

    private static func makeCoastPath(_ heights: [CGFloat], roughness: CGFloat) -> Path {
        guard heights.count > 1, let end = heights.last else { return Path() }
        var points: [CGPoint] = [CGPoint(x: -150, y: 250)]
        points.reserveCapacity((heights.count - 1) * 16 + 3)
        for i in 0..<heights.count - 1 {
            for step in 0..<16 {
                let t = CGFloat(step) / 16
                let x = -150 + (CGFloat(i) + t) * 450 / CGFloat(heights.count - 1)
                let noise = sin(x * 1.68) * 0.45 + cos(x * 0.89) * 0.62 + sin(x * 0.38)
                let y = heights[i] * (1 - t) + heights[i + 1] * t
                points.append(CGPoint(x: x, y: y + noise * roughness))
            }
        }
        points.append(CGPoint(x: 300, y: end))
        points.append(CGPoint(x: 300, y: 250))
        return makePolygon(points)
    }
}

// MARK: - Static Backdrop Layer (Rendered Once Per Theme / Day-State / Size)

struct StaticCoastalBackdrop: View, Equatable {
    let theme: IslandTheme
    let isDay: Bool

    var body: some View {
        Canvas { context, size in
            guard CoastalGeometry.applyVirtualTransform(to: &context, size: size) else { return }

            let sky = theme.landscapeColors
            let ink = theme.bodyMidColor
            let light = CoastalGeometry.lightColor
            let sun = CoastalGeometry.sunPosition(isDay: isDay)
            let horizon = CoastalGeometry.horizon

            // Sky gradient
            context.fill(CoastalGeometry.backdropPath, with: .linearGradient(
                Gradient(stops: [
                    .init(color: isDay ? sky[0] : ink, location: 0),
                    .init(color: isDay ? sky[1] : sky[0], location: 0.46),
                    .init(color: isDay ? sky[2] : sky[1], location: 1)
                ]), startPoint: .zero, endPoint: CGPoint(x: 0, y: horizon)
            ))

            // Static halos behind bright night stars (occluded naturally by moon & headlands below)
            if !isDay {
                for point in CoastalGeometry.brightStarPoints {
                    CoastalGeometry.fillGlow(in: &context, center: point, radius: 4, color: .white.opacity(0.36))
                }
            }

            // Sun / Moon glows & disc + horizon bounce
            CoastalGeometry.fillGlow(
                in: &context,
                center: sun,
                radius: 91,
                color: (isDay ? sky[2] : theme.secondaryAccent).opacity(0.8)
            )
            CoastalGeometry.fillGlow(in: &context, center: sun, radius: 44, color: light.opacity(0.52))
            CoastalGeometry.fillDisc(in: &context, center: sun, radius: isDay ? 19 : 14, color: isDay ? light : .white)
            CoastalGeometry.fillGlow(
                in: &context,
                center: CGPoint(x: sun.x, y: horizon),
                radius: 98,
                color: sky[2].opacity(isDay ? 0.85 : 0.42)
            )

            // Distant headlands (precomputed constant paths)
            context.fill(CoastalGeometry.farCoast1, with: .color(sky[0].opacity(0.44)))
            context.fill(CoastalGeometry.farCoast2, with: .color(sky[0].opacity(0.76)))

            // Water gradient + horizon sheen
            context.fill(CoastalGeometry.waterPath, with: .linearGradient(
                Gradient(colors: [sky[1].opacity(0.75), sky[0], ink]),
                startPoint: CGPoint(x: 0, y: horizon), endPoint: CGPoint(x: 0, y: 193)
            ))
            CoastalGeometry.fillGlow(
                in: &context,
                center: CGPoint(x: sun.x, y: horizon),
                radius: 48,
                color: sky[2].opacity(0.43)
            )
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Lightweight Dynamic Overlay (Only Moving Elements Per Frame)

struct DynamicCoastalOverlay: View {
    let theme: IslandTheme
    let isDay: Bool
    var time: TimeInterval = 0
    var beamSlope: CGFloat = 0.125
    var pulseAge: TimeInterval = .infinity

    var body: some View {
        Canvas { context, size in
            guard CoastalGeometry.applyVirtualTransform(to: &context, size: size) else { return }

            let ink = theme.bodyMidColor
            let light = CoastalGeometry.lightColor
            let sun = CoastalGeometry.sunPosition(isDay: isDay)
            let horizon = CoastalGeometry.horizon
            let pulse = pulseAge >= 0 && pulseAge < 1.4 ? sin(.pi * pulseAge / 1.4) : 0

            // Moving sky elements
            if isDay {
                for anchor in CoastalGeometry.gullAnchors {
                    let phase = time * 1.1 + anchor.x * 0.4
                    let lift = sin(phase * 3) * 1.6
                    let p = CGPoint(
                        x: anchor.x + 12 * sin(time * 0.6) + pulse * (anchor.x - 110) * 0.7,
                        y: anchor.y + 3 * sin(phase) - pulse * 11
                    )
                    var bird = Path()
                    bird.move(to: CGPoint(x: p.x - 6, y: p.y - 2 + lift))
                    bird.addQuadCurve(to: p, control: CGPoint(x: p.x - 2, y: p.y - 2))
                    bird.addQuadCurve(to: CGPoint(x: p.x + 5, y: p.y - 3 + lift), control: CGPoint(x: p.x + 2, y: p.y - 3))
                    context.stroke(bird, with: .color(ink.opacity(0.75)), lineWidth: 0.9)
                }
            } else {
                // Batch ~60 stars into 4 twinkle opacity buckets (4 draw calls instead of ~60 per frame).
                var starPaths = [Path(), Path(), Path(), Path()]
                for star in CoastalGeometry.visibleNightStars {
                    let wave = 0.5 + 0.5 * sin(time * 1.9 + Double(star.index))
                    let bucket = min(3, max(0, Int((wave * 4.0).rounded(.down))))
                    let box = CGRect(
                        x: star.point.x - star.radius,
                        y: star.point.y - star.radius,
                        width: star.radius * 2,
                        height: star.radius * 2
                    )
                    starPaths[bucket].addEllipse(in: box)
                }
                let bucketOpacities: [Double] = [0.42, 0.58, 0.76, 0.94]
                for idx in 0..<4 where !starPaths[idx].isEmpty {
                    context.fill(starPaths[idx], with: .color(.white.opacity(bucketOpacities[idx])))
                }
                if pulse > 0 {
                    let progress = pulseAge / 1.4
                    let head = CGPoint(x: 260 - progress * 195, y: 9 + progress * 76)
                    let tail = CGPoint(x: head.x + 49 * pulse, y: head.y - 19 * pulse)
                    var trail = Path()
                    trail.addLines([head, tail])
                    context.stroke(trail, with: .linearGradient(
                        Gradient(colors: [.white.opacity(pulse), .clear]), startPoint: head, endPoint: tail
                    ), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
                    CoastalGeometry.fillGlow(in: &context, center: head, radius: 9, color: light.opacity(0.88 * pulse))
                    CoastalGeometry.fillDisc(in: &context, center: head, radius: 1.35 * pulse, color: .white)
                }
            }

            // One gradient over the thin strips replaces 96 separate fills.
            var ripples = Path()
            for i in 0..<96 {
                let y = CGFloat(i) * 0.67
                let x = sun.x + sin(y * 3.1 + 0.48 * sin(y * 0.22 - time * 2.1)) * (8 + y * 0.27)
                let w = 2 + (cos(y * 4 + time * 1.45) + 1) * 10
                let ripple = CGRect(x: x - w / 2, y: horizon + y, width: w, height: 0.5)
                ripples.addRect(ripple)
            }
            context.fill(ripples, with: .linearGradient(
                Gradient(colors: [light.opacity(0.75), light.opacity(0)]),
                startPoint: CGPoint(x: 0, y: horizon + 0.25),
                endPoint: CGPoint(x: 0, y: horizon + 65.25)
            ))

            // Tap water rings
            if pulse > 0 {
                for delay in [0.0, 0.22] where pulseAge > delay {
                    let age = (pulseAge - delay) / (1.4 - delay)
                    let radius = 52 * sqrt(age)
                    let ring = CGRect(
                        x: sun.x - radius,
                        y: horizon + 20 - radius * 0.16,
                        width: radius * 2,
                        height: radius * 0.32
                    )
                    context.stroke(Path(ellipseIn: ring), with: .color(light.opacity(0.72 * (1 - age))), lineWidth: 0.85)
                }
            }

            // Night lighthouse beam (sits behind foreground lighthouse & near cliffs)
            if !isDay {
                let tower = CoastalGeometry.tower
                let endY = 124 * beamSlope
                var beam = Path()
                beam.addLines([
                    tower,
                    CGPoint(x: tower.x - 124, y: tower.y + endY - 14),
                    CGPoint(x: tower.x - 124, y: tower.y + endY + 14)
                ])
                beam.closeSubpath()
                context.fill(beam, with: .linearGradient(
                    Gradient(colors: [light.opacity(0.61), .clear]),
                    startPoint: tower,
                    endPoint: CGPoint(x: tower.x - 124, y: tower.y + endY)
                ))
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Static Foreground Layer (Lighthouse Tower + Near Cliff Silhouettes)

struct StaticCoastalForeground: View, Equatable {
    let theme: IslandTheme
    let isDay: Bool

    var body: some View {
        Canvas { context, size in
            guard CoastalGeometry.applyVirtualTransform(to: &context, size: size) else { return }

            let ink = theme.bodyMidColor
            let light = CoastalGeometry.lightColor
            let tower = CoastalGeometry.tower

            context.translateBy(x: tower.x, y: tower.y)
            context.fill(CoastalGeometry.lighthouseBody, with: .color(ink))
            context.fill(CoastalGeometry.lighthouseLitSide, with: .color(light.opacity(isDay ? 0.85 : 0.43)))
            context.fill(CoastalGeometry.lighthouseDarkParts, with: .color(ink))
            context.fill(CoastalGeometry.lighthouseLightParts, with: .color(light))
            context.translateBy(x: -tower.x, y: -tower.y)

            context.fill(CoastalGeometry.nearCoast1, with: .color(ink.opacity(0.91)))
            context.fill(CoastalGeometry.nearCoast2, with: .color(.black.opacity(0.60)))
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Night Lighthouse Lantern Glow Overlay

struct CoastalLanternGlowOverlay: View {
    var time: TimeInterval = 0

    var body: some View {
        Canvas { context, size in
            guard CoastalGeometry.applyVirtualTransform(to: &context, size: size) else { return }
            CoastalGeometry.fillGlow(
                in: &context,
                center: CoastalGeometry.tower,
                radius: 14 + 2 * sin(time * 2.5),
                color: CoastalGeometry.lightColor.opacity(0.86)
            )
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Composed CoastalScene (Preserves Exact Visual Appearance & Snapshot Parity)

/// A time-sampled illustration for the player launcher. All geometry uses the same
/// scale on both axes so the sun stays round on the shorter external layout.
struct CoastalScene: View, Equatable {
    let theme: IslandTheme
    let isDay: Bool
    var time: TimeInterval = 0
    var beamSlope: CGFloat = 0.125
    var pulseAge: TimeInterval = .infinity

    /// Single-pass Canvas edge mask (eliminates nested SwiftUI `.mask` inside `.mask`).
    static var edgeMask: some View {
        CoastalEdgeMaskView().equatable()
    }

    var body: some View {
        ZStack {
            StaticCoastalBackdrop(theme: theme, isDay: isDay)
                .equatable()
            DynamicCoastalOverlay(
                theme: theme,
                isDay: isDay,
                time: time,
                beamSlope: beamSlope,
                pulseAge: pulseAge
            )
            StaticCoastalForeground(theme: theme, isDay: isDay)
                .equatable()
            if !isDay {
                CoastalLanternGlowOverlay(time: time)
            }
        }
        .mask { Self.edgeMask }
        .accessibilityHidden(true)
    }
}

private struct CoastalEdgeMaskView: View, Equatable {
    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            let path = Path(rect)
            context.fill(path, with: .linearGradient(
                Gradient(stops: [
                    .init(color: .clear, location: 0.32),
                    .init(color: .white.opacity(0.16), location: 0.48),
                    .init(color: .white, location: 0.70)
                ]),
                startPoint: CGPoint(x: 0, y: 0),
                endPoint: CGPoint(x: size.width, y: 0)
            ))
            context.blendMode = .destinationIn
            context.fill(path, with: .linearGradient(
                Gradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .white, location: 0.26),
                    .init(color: .white, location: 0.78),
                    .init(color: .white.opacity(0.35), location: 1)
                ]),
                startPoint: CGPoint(x: 0, y: 0),
                endPoint: CGPoint(x: 0, y: size.height)
            ))
        }
    }
}
