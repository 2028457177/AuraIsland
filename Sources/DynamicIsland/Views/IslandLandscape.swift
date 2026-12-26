import SwiftUI

/// A small, static album sleeve drawn in a 100 × 100 coordinate space.
/// The track seed changes the moon and the coastline without a running timeline.
struct IslandLandscape: View, Equatable {
    let theme: IslandTheme
    let seed: Int

    var body: some View {
        Canvas { context, size in
            let detailed = size.width >= 36
            context.scaleBy(x: size.width / 100, y: size.height / 100)
            let bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
            let horizon = CGPoint(x: 0, y: 66)
            let moon = CGPoint(x: 53 + CGFloat(seed % 17) - 8, y: 34 + CGFloat(seed % 7))
            let colors = theme.landscapeColors
            context.fill(Path(bounds), with: .linearGradient(
                Gradient(colors: colors), startPoint: .zero, endPoint: horizon
            ))
            context.fill(Path(bounds), with: .radialGradient(
                Gradient(colors: [.white.opacity(0.64), .white.opacity(0.14), .clear]),
                center: moon, startRadius: 9, endRadius: 44
            ))
            if detailed {
                for i in 0..<24 {
                    let x = (i * 37 + seed % 97) % 97
                    let y = (i * i * 13 + i * 7 + seed % 31) % 31
                    let d: CGFloat = i.isMultiple(of: 5) ? 1.1 : 0.65
                    let star = CGRect(x: CGFloat(x), y: CGFloat(y), width: d, height: d)
                    context.fill(Path(ellipseIn: star), with: .color(.white.opacity(0.75)))
                }
            }

            if size.width >= 60 {
                let start = CGPoint(x: 16, y: 28)
                let end = CGPoint(x: 41, y: 10)
                var trail = Path()
                trail.move(to: start)
                trail.addLine(to: end)
                context.stroke(trail, with: .linearGradient(
                    Gradient(colors: [.white, .clear]), startPoint: start, endPoint: end
                ), style: StrokeStyle(lineWidth: 0.7, lineCap: .round))
            }

            let radius: CGFloat = detailed ? 13 : 16
            let disk = CGRect(x: moon.x - radius, y: moon.y - radius, width: 2 * radius, height: 2 * radius)
            context.fill(Path(ellipseIn: disk), with: .linearGradient(
                Gradient(colors: [.white, Color(hex: 0xFFF2D9)]),
                startPoint: .zero, endPoint: horizon
            ))

            func ridge(_ heights: [CGFloat], tint: Color, depth: Double) {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: 100))
                for (i, height) in heights.enumerated() {
                    let x = CGFloat(i) * 100 / CGFloat(heights.count - 1)
                    let wave = sin(CGFloat(seed % 37) + CGFloat(i) * 2.7) * 2
                    if detailed, i > 0, let previous = path.currentPoint {
                        // Break long slopes into smaller outcrops at sleeve size.
                        for step in 1...5 {
                            let t = CGFloat(step) / 6
                            let offset = sin(CGFloat(i * 6 + step) * 7.3 + wave) * 0.85
                            path.addLine(to: CGPoint(x: previous.x + (x - previous.x) * t,
                                                     y: previous.y + (height + wave - previous.y) * t + offset))
                        }
                    }
                    path.addLine(to: CGPoint(x: x, y: height + wave))
                }
                path.addLine(to: CGPoint(x: 100, y: 100))
                path.closeSubpath()
                context.fill(path, with: .linearGradient(
                    Gradient(colors: [tint.opacity(depth), theme.bodyDeepColor.opacity(depth)]),
                    startPoint: CGPoint(x: 0, y: 42), endPoint: CGPoint(x: 0, y: 98)
                ))
            }
            if detailed {
                ridge([47, 43, 36, 42, 48, 46, 51, 54, 59, 56, 52, 50, 44, 47, 39, 36, 32],
                      tint: colors[0], depth: 0.35)
            }
            ridge([37, 43, 50, 55, 58, 62, 62, 59, 56, 53, 45, 47, 40],
                  tint: colors[0], depth: 0.62)

            // Water and broken reflection. The ridges below overlap the shore.
            context.fill(Path(CGRect(x: 0, y: 65, width: 100, height: 35)), with: .linearGradient(
                Gradient(colors: [colors[2], colors[1], colors[0], theme.bodyDeepColor]),
                startPoint: horizon, endPoint: CGPoint(x: 0, y: 100)
            ))
            if detailed {
                for i in 0..<20 {
                    let y = CGFloat(i)
                    let w = (20 - y) * (0.74 + 0.39 * cos(y * 4))
                    let x = moon.x + sin(y * 4) * 4
                    let glint = CGRect(x: x - w / 2, y: 66 + y * 1.45, width: w, height: 0.65)
                    context.fill(Path(glint), with: .color(.white.opacity(0.9 - Double(i) * 0.04)))
                }
            }

            ridge([51, 54, 61, 66, 74, 77, 87, 84, 77, 66, 60, 58, 53],
                  tint: colors[0], depth: 0.86)
            ridge([62, 69, 74, 83, 87, 91, 100, 97, 93, 84, 82, 75, 71],
                  tint: theme.bodyMidColor, depth: 1)
        }
        .accessibilityHidden(true)
    }
}

extension IslandTheme {
    var landscapeColors: [Color] {
        switch self {
        case .titaniumGlass: return [Color(hex: 0x132847), Color(hex: 0x6897C7), Color(hex: 0xFFDFC0)]
        case .braunHardware: return [Color(hex: 0x301F29), Color(hex: 0xE65324), Color(hex: 0xFFD078)]
        case .glacierAurora: return [Color(hex: 0x092453), Color(hex: 0x078ABE), Color(hex: 0x92FFDC)]
        case .kyotoMatcha: return [Color(hex: 0x0B393F), Color(hex: 0x419085), Color(hex: 0xFFE3A9)]
        case .cyberCobalt: return [Color(hex: 0x1C155F), Color(hex: 0x635CEB), Color(hex: 0x87DCFF)]
        case .midnightRose: return [Color(hex: 0x321941), Color(hex: 0xCC578A), Color(hex: 0xFFC3A0)]
        }
    }
}
