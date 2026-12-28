import AppKit
import SwiftUI
import QuartzCore

struct PlaybackSpectrum: NSViewRepresentable {
    let style: VisualizerStyle
    let colors: [Color]
    let player: String
    let segmented: Bool

    func makeNSView(context: Context) -> SpectrumView { SpectrumView() }

    func updateNSView(_ view: SpectrumView, context: Context) {
        view.configure(style: style, colors: colors, player: player, segmented: segmented)
    }

    static func dismantleNSView(_ view: SpectrumView, coordinator: ()) {
        view.stop()
    }
}

final class SpectrumView: NSView {
    private struct Configuration: Equatable {
        let style: VisualizerStyle
        let colors: [Color]
        let segmented: Bool
    }

    private var configuration: Configuration?
    private var renderedSize: CGSize = .zero
    private var bars: [CAGradientLayer] = []
    private var barHeights: [CGFloat] = []
    private var tapers: [CGFloat] = []
    private var layerHasShadow: Bool = false
    private let easing = CAMediaTimingFunction(name: .easeOut)
    private var subscription: UUID?
    private var player: String?
    private var subscribedHighDetail: Bool?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func configure(style: VisualizerStyle, colors: [Color], player: String, segmented: Bool) {
        let highDetail = style != .notch
        if self.player != player || self.subscribedHighDetail != highDetail {
            stop()
            self.player = player
            self.subscribedHighDetail = highDetail
            subscription = AudioSpectrumEngine.shared.subscribe(player: player, highDetail: highDetail) { [weak self] in
                self?.render($0)
            }
        }
        let next = Configuration(style: style, colors: colors, segmented: segmented)
        guard next != configuration else { return }
        configuration = next
        renderedSize = .zero
        wantsLayer = true
        needsLayout = true
    }

    func stop() {
        if let subscription { AudioSpectrumEngine.shared.unsubscribe(subscription) }
        subscription = nil
        player = nil
        subscribedHighDetail = nil
        configuration = nil
        clearBars()
    }

    private func clearBars() {
        for bar in bars { bar.removeFromSuperlayer() }
        bars.removeAll(keepingCapacity: true)
        barHeights.removeAll(keepingCapacity: true)
    }

    override func layout() {
        super.layout()
        guard let config = configuration, let layer, !bounds.isEmpty, renderedSize != bounds.size else { return }
        renderedSize = bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        clearBars()
        let style = config.style
        let n = style.barCount
        let width = style.barWidth ?? 3
        let step = width + style.barSpacing
        let colors = config.colors.map { NSColor($0).cgColor }
        let cornerRadius = config.segmented ? 1 : width / 2
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        let hasShadow = style.glowRadius > 0 && !ProcessInfo.processInfo.isLowPowerModeEnabled
        layerHasShadow = hasShadow
        let initialHeight = max(width, bounds.height * style.minHeightRatio)
        let initialBounds = CGRect(x: 0, y: 0, width: width, height: initialHeight)
        let initialShadowPath = hasShadow
            ? CGPath(roundedRect: initialBounds, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
            : nil
        let nonAnimatedActions: [String: CAAction] = [
            "shadowPath": NSNull(),
            "position": NSNull(),
            "contentsScale": NSNull()
        ]
        tapers = (0..<n).map { i in
            let offset = 2 * CGFloat(i) / CGFloat(n - 1) - 1
            return 1 - 0.52 * style.symmetry * offset * offset
        }
        for i in 0..<n {
            let bar = CAGradientLayer()
            bar.contentsScale = scale
            bar.actions = nonAnimatedActions
            bar.colors = colors
            bar.startPoint = CGPoint(x: 0.5, y: 0)
            bar.endPoint = CGPoint(x: 0.5, y: 1)
            bar.cornerRadius = cornerRadius
            if hasShadow {
                bar.shadowColor = colors.first
                bar.shadowOpacity = config.segmented ? 0.18 : 0.32
                bar.shadowOffset = .zero
                bar.shadowRadius = style.glowRadius
                bar.shadowPath = initialShadowPath
            }
            bar.position = CGPoint(x: bounds.midX + (CGFloat(i) - CGFloat(n - 1) / 2) * step, y: bounds.midY)
            bar.bounds = initialBounds
            layer.addSublayer(bar)
            bars.append(bar)
            barHeights.append(initialHeight)
        }
    }

    /// Keep neighboring bands distinct with a gentle taper toward the edges.
    /// Only changed heights reach Core Animation. Silence has no animation loop.
    private func render(_ levels: [CGFloat]) {
        guard let config = configuration, !bars.isEmpty else { return }
        let style = config.style
        let heightScale = renderedSize.height
        let barWidth = style.barWidth ?? 3
        let cornerRadius = config.segmented ? 1 : barWidth / 2
        let hasShadow = layerHasShadow

        var rising: [(CAGradientLayer, CGRect)] = []
        var falling: [(CAGradientLayer, CGRect)] = []
        rising.reserveCapacity(bars.count)
        falling.reserveCapacity(bars.count)

        for (i, bar) in bars.enumerated() {
            let level: CGFloat
            if levels.count == bars.count {
                level = levels[i]
            } else {
                let start = i * levels.count / bars.count
                let end = (i + 1) * levels.count / bars.count
                var peak: CGFloat = 0, sum: CGFloat = 0
                for j in start..<end {
                    peak = max(peak, levels[j])
                    sum += levels[j]
                }
                level = peak * 0.65 + (sum / CGFloat(max(1, end - start))) * 0.35
            }
            let strength = level * tapers[i]
            let ratio = style.minHeightRatio + strength * (style.maxHeightRatio - style.minHeightRatio)
            let height = max(barWidth, (heightScale * ratio * 2).rounded() / 2)
            let oldHeight = barHeights[i]
            guard oldHeight != height else { continue }
            barHeights[i] = height
            let nextBounds = CGRect(x: 0, y: 0, width: barWidth, height: height)
            if height > oldHeight {
                rising.append((bar, nextBounds))
            } else {
                falling.append((bar, nextBounds))
            }
        }

        if !rising.isEmpty {
            CATransaction.begin()
            CATransaction.setAnimationTimingFunction(easing)
            CATransaction.setAnimationDuration(0.030)
            for (bar, nextBounds) in rising {
                bar.bounds = nextBounds
                if hasShadow {
                    bar.shadowPath = CGPath(roundedRect: nextBounds, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
                }
            }
            CATransaction.commit()
        }

        if !falling.isEmpty {
            CATransaction.begin()
            CATransaction.setAnimationTimingFunction(easing)
            CATransaction.setAnimationDuration(0.085)
            for (bar, nextBounds) in falling {
                bar.bounds = nextBounds
                if hasShadow {
                    bar.shadowPath = CGPath(roundedRect: nextBounds, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
                }
            }
            CATransaction.commit()
        }
    }
}
