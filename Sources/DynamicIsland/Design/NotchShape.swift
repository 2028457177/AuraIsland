import SwiftUI

// MARK: - Core Notch Island Shape

/// Precision macOS Dynamic Island silhouette anchored flush to the top screen edge (`y = 0`).
///
/// Geometry highlights:
/// - **Top concave ears** (`topEarRadius`): Smoothly flare horizontally into the top screen bezel
///   with G2-inspired Bézier curvature (`earK = 0.58`), eliminating any sharp seam.
/// - **Bottom continuous corners** (`bottomCornerRadius`): Apple-style continuous superellipse feel
///   using extended lead-in tangents (`1.16 * r`, `c = 0.64`) safely clamped for spring overshoots
///   and compact `33.5pt` MacBook hardware notch heights.
/// - **Full morph animation**: Conforms to `Animatable` via `AnimatablePair<CGFloat, CGFloat>`,
///   enabling silky transitions across Collapsed, Peek, Expanded, and TransientHUD states.
public struct NotchIslandShape: Shape, Sendable {
    public var bottomCornerRadius: CGFloat
    public var topEarRadius: CGFloat
    public var liquidSkewX: CGFloat

    public init(
        bottomCornerRadius: CGFloat = IslandLayout.hardwareNotchBottomRadius,
        topEarRadius: CGFloat = IslandLayout.hardwareNotchTopEarRadius,
        liquidSkewX: CGFloat = 0
    ) {
        self.bottomCornerRadius = bottomCornerRadius
        self.topEarRadius = topEarRadius
        self.liquidSkewX = liquidSkewX
    }

    /// Convenience initializer accepting an `IslandDimensions` preset directly.
    public init(dimensions: IslandDimensions, liquidSkewX: CGFloat = 0) {
        self.bottomCornerRadius = dimensions.bottomCornerRadius
        self.topEarRadius = dimensions.topEarRadius
        self.liquidSkewX = liquidSkewX
    }

    public var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat> {
        get { AnimatablePair(AnimatablePair(bottomCornerRadius, topEarRadius), liquidSkewX) }
        set {
            bottomCornerRadius = newValue.first.first
            topEarRadius = newValue.first.second
            liquidSkewX = newValue.second
        }
    }

    public func path(in rect: CGRect) -> Path {
        let metrics = NotchGeometryMetrics(
            rect: rect,
            bottomCornerRadius: bottomCornerRadius,
            topEarRadius: topEarRadius,
            inset: 0,
            liquidSkewX: liquidSkewX
        )
        guard metrics.isValid else { return Path() }

        var path = Path()

        // Top bezel edge: left outer ear tip -> right outer ear tip (strictly welded to y = 0)
        path.move(to: CGPoint(x: metrics.minX, y: metrics.minY))
        path.addLine(to: CGPoint(x: metrics.maxX, y: metrics.minY))

        // Top-right concave ear: curves smoothly from top bezel into right wall
        if metrics.ear > 0.001 {
            path.addCurve(
                to: CGPoint(x: metrics.rightWallX, y: metrics.minY + metrics.ear),
                control1: CGPoint(x: metrics.maxX - metrics.ear * metrics.earK, y: metrics.minY),
                control2: CGPoint(x: metrics.rightWallX, y: metrics.minY + metrics.ear * (1 - metrics.earK))
            )
        }

        // Right wall: vertical or smooth liquid S-curve down to skewed bottom-right corner entry
        let rightWallTopY = metrics.minY + metrics.ear
        let rightWallBotY = metrics.maxY - metrics.dVert
        if abs(metrics.skewX) > 0.01 && rightWallBotY > rightWallTopY + 1 {
            let midY = (rightWallTopY + rightWallBotY) * 0.5
            path.addCurve(
                to: CGPoint(x: metrics.bottomRightWallX, y: rightWallBotY),
                control1: CGPoint(x: metrics.rightWallX, y: midY),
                control2: CGPoint(x: metrics.bottomRightWallX, y: midY)
            )
        } else {
            path.addLine(to: CGPoint(x: metrics.bottomRightWallX, y: rightWallBotY))
        }

        // Bottom-right Apple-style continuous corner
        if metrics.bottomRadius > 0.001 {
            path.addCurve(
                to: CGPoint(x: metrics.bottomRightWallX - metrics.dHoriz, y: metrics.maxY),
                control1: CGPoint(x: metrics.bottomRightWallX, y: metrics.maxY - metrics.dVert * (1 - metrics.cornerC)),
                control2: CGPoint(x: metrics.bottomRightWallX - metrics.dHoriz * (1 - metrics.cornerC), y: metrics.maxY)
            )
        }

        // Bottom horizontal edge
        path.addLine(to: CGPoint(x: metrics.bottomLeftWallX + metrics.dHoriz, y: metrics.maxY))

        // Bottom-left Apple-style continuous corner
        if metrics.bottomRadius > 0.001 {
            path.addCurve(
                to: CGPoint(x: metrics.bottomLeftWallX, y: metrics.maxY - metrics.dVert),
                control1: CGPoint(x: metrics.bottomLeftWallX + metrics.dHoriz * (1 - metrics.cornerC), y: metrics.maxY),
                control2: CGPoint(x: metrics.bottomLeftWallX, y: metrics.maxY - metrics.dVert * (1 - metrics.cornerC))
            )
        }

        // Left wall: vertical or smooth liquid S-curve up to top-left concave ear start
        let leftWallTopY = metrics.minY + metrics.ear
        let leftWallBotY = metrics.maxY - metrics.dVert
        if abs(metrics.skewX) > 0.01 && leftWallBotY > leftWallTopY + 1 {
            let midY = (leftWallTopY + leftWallBotY) * 0.5
            path.addCurve(
                to: CGPoint(x: metrics.leftWallX, y: leftWallTopY),
                control1: CGPoint(x: metrics.bottomLeftWallX, y: midY),
                control2: CGPoint(x: metrics.leftWallX, y: midY)
            )
        } else {
            path.addLine(to: CGPoint(x: metrics.leftWallX, y: leftWallTopY))
        }

        // Top-left concave ear: curves smoothly from left wall into top bezel
        if metrics.ear > 0.001 {
            path.addCurve(
                to: CGPoint(x: metrics.minX, y: metrics.minY),
                control1: CGPoint(x: metrics.leftWallX, y: metrics.minY + metrics.ear * (1 - metrics.earK)),
                control2: CGPoint(x: metrics.minX + metrics.ear * metrics.earK, y: metrics.minY)
            )
        }

        path.closeSubpath()
        return path
    }
}

// MARK: - Open Specular Rim Shape (Bezel-Free Stroke)

/// Open U-shaped contour tracing ONLY the visible edge of `NotchIslandShape`
/// (left ear -> left wall -> bottom corners -> right wall -> right ear).
///
/// Deliberately omits the top bezel edge (`y = 0`) so stroking with a `0.75pt`
/// hardware-fused specular gradient (`theme.specularBorderGradient` / `theme.collapsedRimGradient`)
/// creates crisp edge lighting without any line across the top screen bezel or hardware notch seam.
public struct NotchIslandRimShape: Shape, Sendable {
    public var bottomCornerRadius: CGFloat
    public var topEarRadius: CGFloat
    public var inset: CGFloat
    public var liquidSkewX: CGFloat

    public init(
        bottomCornerRadius: CGFloat = IslandLayout.hardwareNotchBottomRadius,
        topEarRadius: CGFloat = IslandLayout.hardwareNotchTopEarRadius,
        inset: CGFloat = 0.5,
        liquidSkewX: CGFloat = 0
    ) {
        self.bottomCornerRadius = bottomCornerRadius
        self.topEarRadius = topEarRadius
        self.inset = inset
        self.liquidSkewX = liquidSkewX
    }

    public init(dimensions: IslandDimensions, inset: CGFloat = 0.5, liquidSkewX: CGFloat = 0) {
        self.bottomCornerRadius = dimensions.bottomCornerRadius
        self.topEarRadius = dimensions.topEarRadius
        self.inset = inset
        self.liquidSkewX = liquidSkewX
    }

    public var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat> {
        get { AnimatablePair(AnimatablePair(bottomCornerRadius, topEarRadius), liquidSkewX) }
        set {
            bottomCornerRadius = newValue.first.first
            topEarRadius = newValue.first.second
            liquidSkewX = newValue.second
        }
    }

    public func path(in rect: CGRect) -> Path {
        let metrics = NotchGeometryMetrics(
            rect: rect,
            bottomCornerRadius: bottomCornerRadius,
            topEarRadius: topEarRadius,
            inset: inset,
            liquidSkewX: liquidSkewX
        )
        guard metrics.isValid else { return Path() }

        var path = Path()

        // Start at top-left flare tip, tucked slightly inward so the stroke stays inside the obsidian body
        let topStartY = metrics.minY + min(0.35, metrics.inset * 0.5)
        path.move(to: CGPoint(x: metrics.minX + metrics.inset, y: topStartY))

        // Left concave ear descending into left wall
        if metrics.ear > 0.001 {
            path.addCurve(
                to: CGPoint(x: metrics.leftWallX, y: metrics.minY + metrics.ear),
                control1: CGPoint(x: metrics.minX + metrics.inset + metrics.ear * metrics.earK, y: topStartY),
                control2: CGPoint(x: metrics.leftWallX, y: metrics.minY + metrics.ear * (1 - metrics.earK))
            )
        } else {
            path.addLine(to: CGPoint(x: metrics.leftWallX, y: metrics.minY + metrics.ear))
        }

        // Left wall down to bottom-left continuous corner (liquid S-curve when skewed)
        let wallTopY = metrics.minY + metrics.ear
        let wallBotY = metrics.maxY - metrics.dVert
        if abs(metrics.skewX) > 0.01 && wallBotY > wallTopY + 1 {
            let midY = (wallTopY + wallBotY) * 0.5
            path.addCurve(
                to: CGPoint(x: metrics.bottomLeftWallX, y: wallBotY),
                control1: CGPoint(x: metrics.leftWallX, y: midY),
                control2: CGPoint(x: metrics.bottomLeftWallX, y: midY)
            )
        } else {
            path.addLine(to: CGPoint(x: metrics.bottomLeftWallX, y: wallBotY))
        }

        // Bottom-left continuous corner
        if metrics.bottomRadius > 0.001 {
            path.addCurve(
                to: CGPoint(x: metrics.bottomLeftWallX + metrics.dHoriz, y: metrics.maxY),
                control1: CGPoint(x: metrics.bottomLeftWallX, y: metrics.maxY - metrics.dVert * (1 - metrics.cornerC)),
                control2: CGPoint(x: metrics.bottomLeftWallX + metrics.dHoriz * (1 - metrics.cornerC), y: metrics.maxY)
            )
        }

        // Bottom horizontal edge
        path.addLine(to: CGPoint(x: metrics.bottomRightWallX - metrics.dHoriz, y: metrics.maxY))

        // Bottom-right continuous corner
        if metrics.bottomRadius > 0.001 {
            path.addCurve(
                to: CGPoint(x: metrics.bottomRightWallX, y: metrics.maxY - metrics.dVert),
                control1: CGPoint(x: metrics.bottomRightWallX - metrics.dHoriz * (1 - metrics.cornerC), y: metrics.maxY),
                control2: CGPoint(x: metrics.bottomRightWallX, y: metrics.maxY - metrics.dVert * (1 - metrics.cornerC))
            )
        }

        // Right wall up to top-right concave ear (liquid S-curve when skewed)
        if abs(metrics.skewX) > 0.01 && wallBotY > wallTopY + 1 {
            let midY = (wallTopY + wallBotY) * 0.5
            path.addCurve(
                to: CGPoint(x: metrics.rightWallX, y: wallTopY),
                control1: CGPoint(x: metrics.bottomRightWallX, y: midY),
                control2: CGPoint(x: metrics.rightWallX, y: midY)
            )
        } else {
            path.addLine(to: CGPoint(x: metrics.rightWallX, y: wallTopY))
        }

        // Right concave ear flaring out to top-right tip
        if metrics.ear > 0.001 {
            path.addCurve(
                to: CGPoint(x: metrics.maxX - metrics.inset, y: topStartY),
                control1: CGPoint(x: metrics.rightWallX, y: metrics.minY + metrics.ear * (1 - metrics.earK)),
                control2: CGPoint(x: metrics.maxX - metrics.inset - metrics.ear * metrics.earK, y: topStartY)
            )
        } else {
            path.addLine(to: CGPoint(x: metrics.maxX - metrics.inset, y: topStartY))
        }

        return path
    }
}

// MARK: - 1:1 Physical MacBook Hardware Notch Silhouette (For Snapshot Overlay Verification)

/// Exact silhouette of a physical MacBook display notch (flat top flush with `y = 0`,
/// vertical side walls, and Apple-continuous bottom corners matching `10.5pt` curvature).
/// Ideal for rendering a 1:1 `185 × 33.5 pt` hardware camera notch overlay in `SnapshotGalleryView`.
public struct HardwareNotchSilhouetteShape: Shape, Sendable {
    public var bottomCornerRadius: CGFloat

    public init(bottomCornerRadius: CGFloat = IslandLayout.hardwareNotchBottomRadius) {
        self.bottomCornerRadius = bottomCornerRadius
    }

    public func path(in rect: CGRect) -> Path {
        let metrics = NotchGeometryMetrics(
            rect: rect,
            bottomCornerRadius: bottomCornerRadius,
            topEarRadius: 0,
            inset: 0
        )
        guard metrics.isValid else { return Path() }

        var path = Path()
        path.move(to: CGPoint(x: metrics.minX, y: metrics.minY))
        path.addLine(to: CGPoint(x: metrics.maxX, y: metrics.minY))
        path.addLine(to: CGPoint(x: metrics.rightWallX, y: metrics.maxY - metrics.dVert))

        if metrics.bottomRadius > 0.001 {
            path.addCurve(
                to: CGPoint(x: metrics.rightWallX - metrics.dHoriz, y: metrics.maxY),
                control1: CGPoint(x: metrics.rightWallX, y: metrics.maxY - metrics.dVert * (1 - metrics.cornerC)),
                control2: CGPoint(x: metrics.rightWallX - metrics.dHoriz * (1 - metrics.cornerC), y: metrics.maxY)
            )
        }

        path.addLine(to: CGPoint(x: metrics.leftWallX + metrics.dHoriz, y: metrics.maxY))

        if metrics.bottomRadius > 0.001 {
            path.addCurve(
                to: CGPoint(x: metrics.leftWallX, y: metrics.maxY - metrics.dVert),
                control1: CGPoint(x: metrics.leftWallX + metrics.dHoriz * (1 - metrics.cornerC), y: metrics.maxY),
                control2: CGPoint(x: metrics.leftWallX, y: metrics.maxY - metrics.dVert * (1 - metrics.cornerC))
            )
        }

        path.closeSubpath()
        return path
    }
}

// MARK: - Internal Shared Geometry Solver

private struct NotchGeometryMetrics: Sendable {
    let isValid: Bool
    let minX: CGFloat
    let maxX: CGFloat
    let minY: CGFloat
    let maxY: CGFloat
    let inset: CGFloat
    let ear: CGFloat
    let leftWallX: CGFloat
    let rightWallX: CGFloat
    let bottomLeftWallX: CGFloat
    let bottomRightWallX: CGFloat
    let skewX: CGFloat
    let bottomRadius: CGFloat
    let dVert: CGFloat
    let dHoriz: CGFloat
    let cornerC: CGFloat = 0.64
    let earK: CGFloat = 0.58

    init(
        rect: CGRect,
        bottomCornerRadius: CGFloat,
        topEarRadius: CGFloat,
        inset: CGFloat,
        liquidSkewX: CGFloat = 0
    ) {
        let clampedInset = max(0, inset)
        let w = rect.width
        let h = rect.height - clampedInset

        guard w > clampedInset * 2 + 2, h > 2 else {
            self.isValid = false
            self.minX = 0
            self.maxX = 0
            self.minY = 0
            self.maxY = 0
            self.inset = 0
            self.ear = 0
            self.leftWallX = 0
            self.rightWallX = 0
            self.bottomLeftWallX = 0
            self.bottomRightWallX = 0
            self.skewX = 0
            self.bottomRadius = 0
            self.dVert = 0
            self.dHoriz = 0
            return
        }

        let safeEar = max(0, min(topEarRadius, min(w * 0.25, h * 0.45)))
        let innerBodyWidth = max(0, w - 2 * safeEar - 2 * clampedInset)
        let maxBottomR = min(innerBodyWidth * 0.5, max(0, h - safeEar))
        let safeBottomR = max(0, min(max(0, bottomCornerRadius - clampedInset * 0.5), maxBottomR))

        let leadFactor: CGFloat = 1.16
        let availableVert = max(0, h - safeEar)
        let availableHoriz = innerBodyWidth * 0.5
        let resolvedDVert = min(safeBottomR * leadFactor, availableVert)
        let wallSpan = max(0, availableVert - resolvedDVert)
        let maxSafeSkew = min(20.0, wallSpan * 0.42)
        let resolvedSkew = max(-maxSafeSkew, min(maxSafeSkew, liquidSkewX))

        self.isValid = true
        self.minX = rect.minX
        self.maxX = rect.maxX
        self.minY = rect.minY
        self.maxY = rect.maxY - clampedInset
        self.inset = clampedInset
        self.ear = safeEar
        let lWall = rect.minX + safeEar + clampedInset
        let rWall = rect.maxX - safeEar - clampedInset
        self.leftWallX = lWall
        self.rightWallX = rWall
        self.bottomLeftWallX = lWall + resolvedSkew
        self.bottomRightWallX = rWall + resolvedSkew
        self.skewX = resolvedSkew
        self.bottomRadius = safeBottomR
        self.dVert = resolvedDVert
        self.dHoriz = min(safeBottomR * leadFactor, availableHoriz)
    }
}

// MARK: - Micro-Component Continuous Shapes

/// Apple-style continuous superellipse card shape supporting `.strokeBorder(...)`.
/// Ideal for inner obsidian glass cards, album artwork frames, file cards, and drop zones.
public struct SquircleCardShape: Shape, InsettableShape, Sendable {
    public var cornerRadius: CGFloat
    public var insetAmount: CGFloat

    public init(cornerRadius: CGFloat = IslandRadius.card, insetAmount: CGFloat = 0) {
        self.cornerRadius = cornerRadius
        self.insetAmount = insetAmount
    }

    public var animatableData: CGFloat {
        get { cornerRadius }
        set { cornerRadius = newValue }
    }

    public func inset(by amount: CGFloat) -> SquircleCardShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    public func path(in rect: CGRect) -> Path {
        let insetRect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard insetRect.width > 0, insetRect.height > 0 else { return Path() }
        let maxR = min(insetRect.width, insetRect.height) * 0.5
        let effectiveRadius = min(max(0, cornerRadius - insetAmount), maxR)
        return Path(roundedRect: insetRect, cornerRadius: effectiveRadius, style: .continuous)
    }
}

/// Smooth continuous capsule pill shape supporting `.strokeBorder(...)`.
/// Ideal for segmented tab bars, timer preset chips, status badges, and theme switchers.
public struct CapsulePillShape: Shape, InsettableShape, Sendable {
    public var insetAmount: CGFloat

    public init(insetAmount: CGFloat = 0) {
        self.insetAmount = insetAmount
    }

    public func inset(by amount: CGFloat) -> CapsulePillShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    public func path(in rect: CGRect) -> Path {
        let insetRect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard insetRect.width > 0, insetRect.height > 0 else { return Path() }
        let radius = min(insetRect.width, insetRect.height) * 0.5
        return Path(roundedRect: insetRect, cornerRadius: radius, style: .continuous)
    }
}
