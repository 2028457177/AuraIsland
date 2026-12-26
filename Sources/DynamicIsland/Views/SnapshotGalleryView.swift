import SwiftUI

/// High-fidelity MacBook Air M5 (`Mac17,4`) Midnight Rose studio desktop + 34pt menu bar
/// + 1:1 physical hardware camera notch (`185 × 33.5 pt`) canvas used by `--snapshot-dir`
/// offscreen Retina rendering to verify zero camera occlusion across every 1.0 state.
public struct SnapshotGalleryView: View {
    public let store: IslandStateStore
    public let canvasSize: CGSize

    public init(
        store: IslandStateStore,
        canvasSize: CGSize = CGSize(width: 1220, height: 480)
    ) {
        self.store = store
        self.canvasSize = canvasSize
    }

    private var theme: IslandTheme { store.currentTheme }
    private var notch: HardwareNotchMetrics { store.notchMetrics }

    public var body: some View {
        ZStack(alignment: .top) {
            themedWallpaper
            macOSMenuBar
            DynamicIslandRootView(store: store, usePanelCanvasFrame: false)

            // 1:1 physical MacBook Air M5 camera notch overlay rendered on TOP so any
            // accidental UI collision inside `185 × 33.5 pt` would be visibly clipped.
            if notch.hasNotch {
                HardwareCameraNotchOverlay(
                    width: notch.width,
                    height: notch.height
                )
            }
        }
        .frame(width: canvasSize.width, height: canvasSize.height, alignment: .top)
        .clipped()
    }

    private var themedWallpaper: some View {
        ZStack {
            LinearGradient(
                colors: theme.snapshotWallpaperColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [
                    theme.deepAccent.opacity(0.28),
                    theme.primaryAccent.opacity(0.09),
                    Color.clear
                ],
                center: UnitPoint(x: 0.16, y: 0.22),
                startRadius: 20,
                endRadius: 520
            )

            RadialGradient(
                colors: [
                    theme.primaryAccent.opacity(0.16),
                    theme.secondaryAccent.opacity(0.06),
                    Color.clear
                ],
                center: UnitPoint(x: 0.84, y: 0.86),
                startRadius: 30,
                endRadius: 540
            )

            LinearGradient(
                colors: [
                    Color.black.opacity(0.42),
                    Color.clear
                ],
                startPoint: .top,
                endPoint: UnitPoint(x: 0.5, y: 0.24)
            )

            RadialGradient(
                colors: [
                    Color.clear,
                    Color.black.opacity(0.36)
                ],
                center: .center,
                startRadius: canvasSize.width * 0.34,
                endRadius: canvasSize.width * 0.68
            )
        }
    }

    private var macOSMenuBar: some View {
        let barHeight = notch.hasNotch ? notch.menuBarHeight : 30

        return HStack(spacing: 0) {
            HStack(spacing: 14) {
                Image(systemName: "apple.logo")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(IslandColors.textPrimary.opacity(0.92))

                Text("AuraIsland")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(IslandColors.textPrimary.opacity(0.95))

                Group {
                    Text("文件")
                    Text("编辑")
                    Text("显示")
                    Text("帮助")
                }
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(IslandColors.textPrimary.opacity(0.76))
            }

            Spacer(minLength: 0)

            HStack(spacing: 11) {
                Image(systemName: theme.iconName)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(theme.secondaryAccent)

                HStack(spacing: 3.5) {
                    Text("88%")
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(IslandColors.textPrimary.opacity(0.84))
                        .monospacedDigit()
                    Image(systemName: "battery.100.bolt")
                        .font(.system(size: 12.5, weight: .regular))
                        .foregroundStyle(IslandColors.textPrimary.opacity(0.88))
                }

                Image(systemName: "wifi")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(IslandColors.textPrimary.opacity(0.86))

                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(IslandColors.textPrimary.opacity(0.86))

                Text("12月25日  " + String(format: "%02d:41", Calendar.current.component(.hour, from: store.metrics.current.timestamp)))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(IslandColors.textPrimary.opacity(0.90))
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, 20)
        .frame(width: canvasSize.width, height: barHeight)
        .background(
            Color.black.opacity(0.30)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(IslandColors.champagneBlush.opacity(0.08))
                        .frame(height: 0.5)
                }
        )
    }
}

// MARK: - 1:1 Physical MacBook Air M5 Hardware Notch & Camera Lens Overlay

private struct HardwareCameraNotchOverlay: View {
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        let shape = HardwareNotchSilhouetteShape(bottomCornerRadius: IslandLayout.hardwareNotchBottomRadius)

        ZStack {
            shape
                .fill(IslandColors.hardwareBlack)

            HStack(spacing: 14) {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(hex: 0x1A1D26), Color(hex: 0x07080B)],
                            center: .center,
                            startRadius: 0,
                            endRadius: 2.0
                        )
                    )
                    .frame(width: 3.2, height: 3.2)
                    .opacity(0.65)

                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color(hex: 0x191C26), Color(hex: 0x08090D)],
                                center: .center,
                                startRadius: 1.5,
                                endRadius: 5.2
                            )
                        )
                        .frame(width: 10.5, height: 10.5)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5)
                        )

                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    Color(hex: 0x1E2A4A).opacity(0.85),
                                    Color(hex: 0x0A0D18),
                                    Color(hex: 0x040508)
                                ],
                                center: UnitPoint(x: 0.36, y: 0.34),
                                startRadius: 0.3,
                                endRadius: 3.4
                            )
                        )
                        .frame(width: 6.2, height: 6.2)

                    Circle()
                        .fill(Color(hex: 0x7FA4FF).opacity(0.50))
                        .frame(width: 1.8, height: 1.8)
                        .offset(x: -1.1, y: -1.1)

                    Circle()
                        .fill(Color.white.opacity(0.55))
                        .frame(width: 0.9, height: 0.9)
                        .offset(x: 1.2, y: 1.1)
                }

                Color.clear
                    .frame(width: 3.2, height: 3.2)
            }
        }
        .frame(width: width, height: height)
        .allowsHitTesting(false)
    }
}
