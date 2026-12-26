import SwiftUI

/// A time-sampled illustration for the player launcher. All geometry uses the same
/// scale on both axes so the sun stays round on the shorter external layout.
struct CoastalScene: View, Equatable {
    let theme: IslandTheme
    let isDay: Bool
    var time: TimeInterval = 0
    var beamSlope: CGFloat = 0.125
    var pulseAge: TimeInterval = .infinity

    var body: some View {
        Canvas { context, size in
            // Anchor a 300 × 180 view of the coast at the right of the island.
            let scale = min(size.height / 180, size.width / 420)
            guard scale > 0 else { return }
            context.translateBy(x: size.width - 300 * scale, y: (size.height - 180 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            let sky = theme.landscapeColors
            let ink = theme.bodyMidColor
            let light = Color(hex: 0xFFF1C8)
            let sun = CGPoint(x: 151, y: isDay ? 65 : 59)
            let horizon: CGFloat = 117
            let backdrop = Path(CGRect(x: -150, y: -64, width: 450, height: 310))

            func glow(_ center: CGPoint, radius: CGFloat, color: Color) {
                context.fill(backdrop, with: .radialGradient(
                    Gradient(colors: [color, color.opacity(0.30), .clear]),
                    center: center, startRadius: 0, endRadius: radius
                ))
            }
            func disc(_ center: CGPoint, radius: CGFloat, color: Color) {
                let box = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: box), with: .color(color))
            }
            func silhouette(_ points: [CGPoint], color: Color) {
                var path = Path()
                path.addLines(points)
                path.closeSubpath()
                context.fill(path, with: .color(color))
            }
            context.fill(backdrop, with: .linearGradient(
                Gradient(stops: [
                    .init(color: isDay ? sky[0] : ink, location: 0),
                    .init(color: isDay ? sky[1] : sky[0], location: 0.46),
                    .init(color: isDay ? sky[2] : sky[1], location: 1)
                ]), startPoint: .zero, endPoint: CGPoint(x: 0, y: horizon)
            ))

            let pulse = pulseAge >= 0 && pulseAge < 1.4 ? sin(.pi * pulseAge / 1.4) : 0
            if isDay {
                // Give each gull a distinct glide and wingbeat.
                for p in [CGPoint(x: 97, y: 67), CGPoint(x: 112, y: 58), CGPoint(x: 121, y: 71)] {
                    let phase = time * 1.1 + p.x * 0.4
                    let lift = sin(phase * 3) * 1.6
                    let p = CGPoint(x: p.x + 12 * sin(time * 0.6) + pulse * (p.x - 110) * 0.7,
                                    y: p.y + 3 * sin(phase) - pulse * 11)
                    var bird = Path()
                    bird.move(to: CGPoint(x: p.x - 6, y: p.y - 2 + lift))
                    bird.addQuadCurve(to: p, control: CGPoint(x: p.x - 2, y: p.y - 2))
                    bird.addQuadCurve(to: CGPoint(x: p.x + 5, y: p.y - 3 + lift), control: CGPoint(x: p.x + 2, y: p.y - 3))
                    context.stroke(bird, with: .color(ink.opacity(0.75)), lineWidth: 0.9)
                }
            } else {
                for i in 0..<78 {
                    let point = CGPoint(x: (i * 113) % 291, y: (i * 37 + i * i * 3) % 91)
                    let bright = i.isMultiple(of: 11)
                    if bright { glow(point, radius: 4, color: .white.opacity(0.36)) }
                    disc(point, radius: bright ? 0.84 : 0.46, color: .white.opacity(0.64 + 0.30 * sin(time * 1.9 + Double(i))))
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
                    glow(head, radius: 9, color: light.opacity(0.88 * pulse))
                    disc(head, radius: 1.35 * pulse, color: .white)
                }
            }

            glow(sun, radius: 91, color: (isDay ? sky[2] : theme.secondaryAccent).opacity(0.8))
            glow(sun, radius: 44, color: light.opacity(0.52))
            disc(sun, radius: isDay ? 19 : 14, color: isDay ? light : .white)
            glow(CGPoint(x: sun.x, y: horizon), radius: 98, color: sky[2].opacity(isDay ? 0.85 : 0.42))

            // Successive headlands, with irregular silhouettes and mist in between.
            func coast(_ heights: [CGFloat], color: Color, roughness: CGFloat) {
                guard heights.count > 1, let end = heights.last else { return }
                var points = [CGPoint(x: -150, y: 250)]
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
                silhouette(points, color: color)
            }
            coast([64, 75, 58, 79, 67, 83, 96, 80, 94, 90, 109, 103, 96, 84, 77, 69],
                  color: sky[0].opacity(0.44), roughness: 1.25)
            coast([65, 90, 73, 68, 85, 92, 84, 95, 105, 111, 116, 114, 109, 94, 98, 77],
                  color: sky[0].opacity(0.76), roughness: 0.85)
            context.fill(Path(CGRect(x: -150, y: horizon, width: 450, height: 130)), with: .linearGradient(
                Gradient(colors: [sky[1].opacity(0.75), sky[0], ink]),
                startPoint: CGPoint(x: 0, y: horizon), endPoint: CGPoint(x: 0, y: 193)
            ))
            glow(CGPoint(x: sun.x, y: horizon), radius: 48, color: sky[2].opacity(0.43))
            for i in 0..<96 {
                let y = CGFloat(i) * 0.67
                let x = sun.x + sin(y * 3.1 + 0.48 * sin(y * 0.22 - time * 2.1)) * (8 + y * 0.27)
                let w = 2 + (cos(y * 4 + time * 1.45) + 1) * 10
                let ripple = CGRect(x: x - w / 2, y: horizon + y, width: w, height: 0.5)
                context.fill(Path(ripple), with: .color(light.opacity((1 - y / 65) * 0.75)))
            }

            if pulse > 0 {
                for delay in [0.0, 0.22] where pulseAge > delay {
                    let age = (pulseAge - delay) / (1.4 - delay)
                    let radius = 52 * sqrt(age)
                    let ring = CGRect(x: sun.x - radius, y: horizon + 20 - radius * 0.16,
                                      width: radius * 2, height: radius * 0.32)
                    context.stroke(Path(ellipseIn: ring), with: .color(light.opacity(0.72 * (1 - age))), lineWidth: 0.85)
                }
            }

            // Lighthouse on the near cliff, including the gallery, lantern and roof.
            let tower = CGPoint(x: 223, y: 83)
            context.translateBy(x: tower.x, y: tower.y)
            if !isDay {
                let endY = 124 * beamSlope
                var beam = Path()
                beam.addLines([.zero, CGPoint(x: -124, y: endY - 14), CGPoint(x: -124, y: endY + 14)])
                beam.closeSubpath()
                context.fill(beam, with: .linearGradient(
                    Gradient(colors: [light.opacity(0.61), .clear]), startPoint: .zero, endPoint: CGPoint(x: -124, y: endY)
                ))
            }
            silhouette([.init(x: -5, y: 4), .init(x: 5, y: 4), .init(x: 9, y: 36), .init(x: -9, y: 36)], color: ink)
            silhouette([.init(x: -4, y: 6), .init(x: 0, y: 6), .init(x: -1, y: 36), .init(x: -8, y: 36)],
                       color: light.opacity(isDay ? 0.85 : 0.43))
            for box in [CGRect(x: -7, y: 3, width: 14, height: 2.5), CGRect(x: -4.5, y: -4, width: 9, height: 7),
                        CGRect(x: -0.5, y: -12, width: 1, height: 6)] {
                context.fill(Path(box), with: .color(ink))
            }
            silhouette([.init(x: -6, y: -4), .init(x: 0, y: -9), .init(x: 6, y: -4)], color: ink)
            context.fill(Path(CGRect(x: -3.5, y: -3, width: 7, height: 5)), with: .color(light))
            for i in 0..<3 {
                context.fill(Path(CGRect(x: 1, y: 11 + 9 * i, width: 1, height: 3)), with: .color(light))
            }
            if !isDay { glow(.zero, radius: 14 + 2 * sin(time * 2.5), color: light.opacity(0.86)) }
            context.translateBy(x: -tower.x, y: -tower.y)
            coast([50, 78, 94, 107, 114, 121, 130, 139, 155, 165, 182, 150, 117, 120, 108, 99],
                  color: ink.opacity(0.91), roughness: 1.45)
            coast([92, 110, 111, 119, 122, 139, 140, 156, 166, 181, 195, 175, 166, 140, 131, 114],
                  color: .black.opacity(0.60), roughness: 1.6)
        }
        .mask {
            LinearGradient(stops: [
                .init(color: .clear, location: 0.32),
                .init(color: .white.opacity(0.16), location: 0.48),
                .init(color: .white, location: 0.70)
            ], startPoint: .leading, endPoint: .trailing)
            .mask {
                LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .white, location: 0.26),
                    .init(color: .white, location: 0.78),
                    .init(color: .white.opacity(0.35), location: 1)
                ], startPoint: .top, endPoint: .bottom)
            }
        }
        .accessibilityHidden(true)
    }
}
