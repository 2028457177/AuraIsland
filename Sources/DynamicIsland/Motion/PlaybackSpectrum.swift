import AppKit
import SwiftUI
import QuartzCore

/// The waveform is procedural, not sampled audio. Send one loop to Core
/// Animation instead of rebuilding a SwiftUI layout on every display tick.
struct PlaybackSpectrum: NSViewRepresentable {
    let style: VisualizerStyle
    let colors: [Color]
    let bpm: Double
    let seed: Int
    let segmented: Bool

    func makeNSView(context: Context) -> SpectrumView { SpectrumView() }

    func updateNSView(_ view: SpectrumView, context: Context) {
        view.configure(style: style, colors: colors, bpm: bpm, seed: seed, segmented: segmented)
    }

    static func dismantleNSView(_ view: SpectrumView, coordinator: ()) {
        view.stop()
    }
}

final class SpectrumView: NSView {
    private struct Configuration: Equatable {
        let style: VisualizerStyle
        let colors: [Color]
        let bpm: Double
        let seed: Int
        let segmented: Bool
    }

    private var configuration: Configuration?
    private var renderedSize: CGSize = .zero
    private var bars: [CAGradientLayer] = []

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func configure(style: VisualizerStyle, colors: [Color], bpm: Double, seed: Int, segmented: Bool) {
        let next = Configuration(style: style, colors: colors, bpm: bpm, seed: seed, segmented: segmented)
        guard next != configuration else { return }
        configuration = next
        renderedSize = .zero
        wantsLayer = true
        needsLayout = true
    }

    func stop() {
        for bar in bars {
            bar.removeAllAnimations()
            bar.removeFromSuperlayer()
        }
        bars.removeAll(keepingCapacity: true)
    }

    override func layout() {
        super.layout()
        guard let config = configuration, let layer, !bounds.isEmpty, renderedSize != bounds.size else { return }
        renderedSize = bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        stop()
        let style = config.style
        let n = style.barCount
        let width = style.barWidth ?? 3
        let step = width + style.barSpacing
        let colors = config.colors.map { NSColor($0).cgColor }
        let duration = 6.0
        let samples = 120
        let frames = (0..<samples).map {
            AudioVisualizerMath.barLevels(at: Double($0) * duration / Double(samples),
                style: style, isPlaying: true, bpm: config.bpm, seed: config.seed)
        }
        for i in 0..<n {
            let bar = CAGradientLayer()
            bar.colors = colors
            bar.startPoint = CGPoint(x: 0.5, y: 0)
            bar.endPoint = CGPoint(x: 0.5, y: 1)
            bar.cornerRadius = config.segmented ? 1 : width / 2
            bar.shadowColor = colors.first
            bar.shadowOpacity = config.segmented ? 0.18 : 0.32
            bar.shadowOffset = .zero
            bar.shadowRadius = style.glowRadius
            bar.position = CGPoint(x: bounds.midX + (CGFloat(i) - CGFloat(n - 1) / 2) * step, y: bounds.midY)
            var heights = frames.map { max(2.5, bounds.height * $0[i]) }
            // Blend the tail back into the first sample to avoid a jump at the seam.
            for j in 1...4 {
                let mix = CGFloat(j) / 5
                heights[samples - j] = heights[samples - j] * mix + heights[0] * (1 - mix)
            }
            heights.append(heights[0])
            bar.bounds.size = CGSize(width: width, height: heights[0])
            layer.addSublayer(bar)
            let motion = CAKeyframeAnimation(keyPath: "bounds.size.height")
            motion.values = heights
            motion.duration = duration
            motion.repeatCount = .infinity
            bar.add(motion, forKey: "beat")
            bars.append(bar)
        }
    }
}
