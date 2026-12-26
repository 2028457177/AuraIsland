import SwiftUI

/// Midnight Rose Pomodoro focus timer featuring a watch-grade glowing circular ring,
/// 4 duration presets (5 / 15 / 25 / 45 分钟), daily persisted focus stats, and completion sound toggle.
public struct TimerTabView: View {
    @ObservedObject public var store: IslandStateStore
    @Namespace private var presetNamespace

    public init(store: IslandStateStore) {
        self.store = store
    }

    private var theme: IslandTheme { .midnightRose }
    private var timer: FocusTimerEngine { store.timer }
    private var isNotched: Bool { store.notchMetrics.hasNotch }

    private var statusBadgeText: String {
        switch timer.state {
        case .idle: return "准备就绪"
        case .running: return "专注中"
        case .paused: return "已暂停"
        case .completed: return "已完成"
        }
    }

    public var body: some View {
        HStack(spacing: isNotched ? 26 : 20) {
            focusRingView
            controlsColumn
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private var focusRingView: some View {
        let diameter: CGFloat = isNotched ? IslandLayout.timerRingDiameter : 108
        let fraction = max(0.02, timer.remainingFraction)
        let endAngleRadians = (fraction * 360.0 - 90.0) * .pi / 180.0
        let ringRadius = diameter * 0.5

        return ZStack {
            // Soft deep-berry ambient aura behind the dial
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            IslandColors.roseQuartz.opacity(timer.isRunning ? 0.22 : 0.10),
                            IslandColors.deepBerryGlow.opacity(0.06),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 8,
                        endRadius: diameter * 0.68
                    )
                )
                .frame(width: diameter + 22, height: diameter + 22)

            // 24 watch-dial tick marks inside the ring
            ForEach(0..<24, id: \.self) { tick in
                let isMajor = tick % 6 == 0
                Capsule(style: .continuous)
                    .fill(IslandColors.champagneBlush.opacity(isMajor ? 0.22 : 0.09))
                    .frame(width: isMajor ? 1.5 : 1.0, height: isMajor ? 5.5 : 3.0)
                    .offset(y: -(ringRadius - 10))
                    .rotationEffect(.degrees(Double(tick) * 15.0))
            }

            Circle()
                .stroke(IslandColors.obsidianControlTrack, lineWidth: IslandStroke.progressRingWidth)
                .frame(width: diameter, height: diameter)

            // Active luminous Midnight Rose arc
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(
                    AngularGradient(
                        colors: [
                            IslandColors.deepBerryGlow,
                            IslandColors.roseQuartz,
                            IslandColors.sakuraVelvet,
                            IslandColors.champagneBlush,
                            IslandColors.deepBerryGlow
                        ],
                        center: .center,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(270)
                    ),
                    style: StrokeStyle(lineWidth: IslandStroke.progressRingWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .frame(width: diameter, height: diameter)
                .shadow(color: theme.primaryAccent.opacity(0.55), radius: 7, x: 0, y: 0)

            // Leading luminous pearl-rose orb
            Circle()
                .fill(IslandColors.textPrimary)
                .frame(width: 7, height: 7)
                .shadow(color: theme.secondaryAccent.opacity(0.95), radius: 5, x: 0, y: 0)
                .offset(
                    x: cos(endAngleRadians) * ringRadius,
                    y: sin(endAngleRadians) * ringRadius
                )

            // Central crisp tabular readout
            VStack(spacing: 2) {
                Text(timer.formattedRemaining)
                    .font(.system(size: isNotched ? 27 : 25, weight: .semibold, design: .rounded))
                    .foregroundStyle(theme.textPrimary)
                    .islandTabularNumbers()

                HStack(spacing: 4) {
                    Circle()
                        .fill(timer.isRunning ? theme.primaryAccent : theme.textTertiary)
                        .frame(width: 4.5, height: 4.5)
                        .shadow(color: timer.isRunning ? theme.primaryAccent : .clear, radius: 3)

                    Text(statusBadgeText)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(timer.isRunning ? theme.secondaryAccent : theme.textSecondary)
                }
            }
        }
        .frame(width: diameter + 16, height: diameter + 16)
    }

    private var controlsColumn: some View {
        VStack(alignment: .leading, spacing: isNotched ? 13 : 10) {
            // Header: Preset title + Today's focus summary + completion sound toggle
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(timer.selectedPreset.title)
                        .font(isNotched ? .system(size: 16, weight: .semibold) : IslandTypography.heroTitle)
                        .foregroundStyle(theme.textPrimary)

                    Text("专注时段 · \(timer.selectedPreset.label)")
                        .font(IslandTypography.micro)
                        .foregroundStyle(theme.textSecondary)
                }

                Spacer(minLength: 4)

                HStack(spacing: 5) {
                    HStack(spacing: 4) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(theme.primaryAccent)
                        Text(timer.todaySummaryText)
                            .font(IslandTypography.micro)
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                            .islandTabularNumbers()
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 24)
                    .islandPillSurface(isActive: false)

                    Button {
                        timer.toggleSoundEnabled()
                    } label: {
                        Image(systemName: timer.soundEnabled ? "bell.fill" : "bell.slash")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(timer.soundEnabled ? theme.secondaryAccent : theme.textTertiary)
                            .frame(width: 24, height: 24)
                            .background(
                                Circle()
                                    .fill(timer.soundEnabled ? theme.surfaceTint : IslandColors.obsidianElevated)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(
                                                timer.soundEnabled ? theme.pillBorder : IslandColors.hairlineSubtle,
                                                lineWidth: 0.75
                                            )
                                    )
                            )
                    }
                    .buttonStyle(IslandPressButtonStyle())
                    .help(timer.soundEnabled ? "已开启完成提示音" : "已静音完成提示音")
                }
            }

            // 4 Duration Presets with sliding matched-geometry rose capsule
            HStack(spacing: 6) {
                ForEach(FocusTimerPreset.allCases) { preset in
                    let isSelected = timer.selectedPreset == preset
                    Button {
                        withAnimation(IslandPhysics.tabSwitchSpring) {
                            timer.selectPreset(preset, autoStart: false)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            if isSelected {
                                Circle()
                                    .fill(theme.secondaryAccent)
                                    .frame(width: 4.5, height: 4.5)
                                    .shadow(color: theme.primaryAccent.opacity(0.75), radius: 3, x: 0, y: 0)
                            }
                            Text(preset.label)
                                .font(IslandTypography.caption)
                                .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                                .lineLimit(1)
                                .islandTabularNumbers()
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: isNotched ? 30 : 28)
                        .background {
                            if isSelected {
                                CapsulePillShape()
                                    .fill(theme.surfaceTint)
                                    .overlay(
                                        CapsulePillShape()
                                            .strokeBorder(theme.pillBorder, lineWidth: 0.8)
                                    )
                                    .matchedGeometryEffect(id: "focusPresetPill", in: presetNamespace)
                            } else {
                                CapsulePillShape()
                                    .fill(IslandColors.obsidianElevated)
                                    .overlay(
                                        CapsulePillShape()
                                            .strokeBorder(IslandColors.hairlineSubtle, lineWidth: 0.7)
                                    )
                            }
                        }
                    }
                    .buttonStyle(IslandPressButtonStyle())
                }
            }

            // Action buttons row
            HStack(spacing: 10) {
                Button {
                    withAnimation(IslandPhysics.microSpring) {
                        timer.toggleStartPause()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: timer.isRunning ? "pause.fill" : "play.fill")
                            .font(.system(size: 11.5, weight: .bold))
                        Text(timer.isRunning ? "暂停专注" : (timer.state == .paused ? "继续专注" : "开始专注"))
                            .font(IslandTypography.body)
                    }
                    .foregroundStyle(Color(hex: 0x0A0509))
                    .frame(maxWidth: .infinity)
                    .frame(height: isNotched ? 35 : 32)
                    .background(
                        CapsulePillShape()
                            .fill(
                                LinearGradient(
                                    colors: [IslandColors.roseQuartz, IslandColors.sakuraVelvet],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                    )
                    .shadow(color: theme.primaryAccent.opacity(0.30), radius: 8, x: 0, y: 2)
                }
                .buttonStyle(IslandPressButtonStyle(pressScaleIntensity: 0.04))

                Button {
                    withAnimation(IslandPhysics.microSpring) {
                        timer.reset()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 11, weight: .semibold))
                        Text("重置")
                            .font(IslandTypography.caption)
                    }
                    .foregroundStyle(theme.textSecondary)
                    .padding(.horizontal, 16)
                    .frame(height: isNotched ? 35 : 32)
                    .islandPillSurface(isActive: false)
                }
                .buttonStyle(IslandPressButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
