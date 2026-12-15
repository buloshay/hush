import SwiftUI

/// 【职责说明】：渲染每周专注目标卡片（三环目标进度环 Canvas、当前周目标数值对比、目标达成庆祝标语及最近 8 周历史档案），含内嵌目标编辑 Sheet。
/// 【设计模式】：复合展示卡片组件（Weekly Goal Dashboard Card）。
/// 【设计原则】：遵循单一职责原则(SRP)与四主题视觉一致准则。
public struct WeeklyGoalProgressCard: View {
    @Environment(\.hushTheme) private var theme

    private let progress: WeeklyGoalProgress
    private let archive: [WeeklyGoalArchiveEntry]
    private let isEnglish: Bool
    private let onEditGoal: () -> Void

    /// 【业务意图】：展示当前自然周专注目标完成情况与最近多周达标档案。
    /// 【边界条件】：百分比自动钳位至 0~100%。
    /// 【副作用】：纯视图展示与弹窗编辑按钮回调。
    public init(
        progress: WeeklyGoalProgress,
        archive: [WeeklyGoalArchiveEntry],
        isEnglish: Bool,
        onEditGoal: @escaping () -> Void
    ) {
        self.progress = progress
        self.archive = archive
        self.isEnglish = isEnglish
        self.onEditGoal = onEditGoal
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(isEnglish ? "WEEKLY FOCUS GOAL · \(progress.weekIdentifier)" : "本周专注目标 · \(progress.weekIdentifier)")
                        .font(theme.typography.eyebrow)
                        .foregroundStyle(theme.colors.accentMist)
                    Text(
                        progress.isGoalAchieved
                        ? (isEnglish ? "Weekly Milestone Achieved" : "本周专注目标已顺利达标")
                        : (isEnglish ? "Keep Steadily Building" : "按你的节律稳步推进本周目标")
                    )
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                }

                Spacer()

                Button(action: onEditGoal) {
                    HStack(spacing: 4) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 11, weight: .semibold))
                        Text(isEnglish ? "Customize" : "设定目标")
                            .font(theme.typography.caption.weight(.semibold))
                    }
                    .foregroundStyle(theme.colors.accentAmber)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 32)
                    .background(Capsule(style: .continuous).fill(theme.colors.accentAmber.opacity(0.14)))
                }
                .buttonStyle(.plain)
            }

            if progress.isGoalAchieved {
                AcousticBadge(
                    text: isEnglish ? "GOAL ACHIEVED · BONUS XP EARNED" : "本周达标里程碑 · 已解锁经验奖励",
                    tone: .amber,
                    showsIndicatorDot: true
                )
            }

            HStack(spacing: theme.spacing.lg) {
                concentricRingsCanvas
                    .frame(width: 112, height: 112)

                VStack(alignment: .leading, spacing: 8) {
                    goalMetricRow(
                        label: isEnglish ? "Focus Time" : "本周时长",
                        value: "\(progress.achievedFocusMinutes) / \(progress.target.targetFocusMinutes) m",
                        color: theme.colors.accentAmber
                    )
                    goalMetricRow(
                        label: isEnglish ? "Active Days" : "活跃天数",
                        value: "\(progress.achievedActiveDays) / \(progress.target.targetActiveDays) d",
                        color: theme.colors.accentMist
                    )
                    goalMetricRow(
                        label: isEnglish ? "Sessions" : "完成轮次",
                        value: "\(progress.achievedSessionsCount) / \(progress.target.targetSessionsCount)",
                        color: theme.colors.accentBotanical
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !archive.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(isEnglish ? "RECENT WEEKS ARCHIVE" : "历史周目标归档")
                        .font(theme.typography.eyebrow)
                        .foregroundStyle(theme.colors.textMuted)

                    ForEach(Array(archive.prefix(5))) { entry in
                        HStack(spacing: 8) {
                            Image(systemName: entry.isAchieved ? "checkmark.seal.fill" : "circle.dashed")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(entry.isAchieved ? theme.colors.accentAmber : theme.colors.textMuted)

                            Text(entry.weekIdentifier)
                                .font(theme.typography.telemetryMono)
                                .foregroundStyle(theme.colors.textPrimary)

                            Spacer()

                            Text("\(entry.achievedFocusMinutes) / \(entry.targetFocusMinutes)m · \(entry.achievedActiveDays)d")
                                .font(theme.typography.telemetryMono)
                                .foregroundStyle(theme.colors.textSecondary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .acousticRecessedWell()
                    }
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: progress.isGoalAchieved)
    }

    private var concentricRingsCanvas: some View {
        let pct = Int((progress.overallProgress * 100).rounded())

        return ZStack {
            Canvas { context, canvasSize in
                let center = CGPoint(x: canvasSize.width * 0.5, y: canvasSize.height * 0.5)
                let specs: [(CGFloat, Double, Color)] = [
                    (46, progress.minutesProgress, theme.colors.accentAmber),
                    (35, progress.activeDaysProgress, theme.colors.accentMist),
                    (24, progress.sessionsProgress, theme.colors.accentBotanical)
                ]
                for (r, frac, color) in specs {
                    var bg = Path()
                    bg.addArc(center: center, radius: r, startAngle: .degrees(-90), endAngle: .degrees(270), clockwise: false)
                    context.stroke(bg, with: .color(theme.colors.borderSubtle.opacity(0.45)), style: StrokeStyle(lineWidth: 7, lineCap: .round))

                    if frac > 0.005 {
                        var fg = Path()
                        fg.addArc(
                            center: center,
                            radius: r,
                            startAngle: .degrees(-90),
                            endAngle: .degrees(-90 + 360 * min(1.0, max(0.0, frac))),
                            clockwise: false
                        )
                        context.stroke(fg, with: .color(color), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    }
                }
            }

            Text("\(pct)%")
                .font(theme.typography.telemetryMono.weight(.bold))
                .foregroundStyle(theme.colors.textPrimary)
        }
    }

    private func goalMetricRow(label: String, value: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(label)
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)
            Spacer()
            Text(value)
                .font(theme.typography.telemetryMono.weight(.semibold))
                .foregroundStyle(theme.colors.textPrimary)
        }
    }
}

/// 【职责说明】：提供用户可视化调校每周专注分钟数、活跃天数与完成轮次目标的自定义表单 Sheet，含官方推荐档位一键填入。
/// 【设计模式】：受控目标设置抽屉视图（Weekly Goal Editor Sheet）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct WeeklyGoalEditorSheet: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.dismiss) private var dismiss

    @State private var targetMinutes: Double
    @State private var targetDays: Double
    @State private var targetSessions: Double

    private let onSave: (WeeklyGoalTarget) -> Void

    /// 【业务意图】：编辑当前每周专注目标并回传新参数。
    /// 【边界条件】：自动钳位步进范围，支持快速套用预设。
    /// 【副作用】：点击保存时调用 `onSave` 写入持久化偏好。
    public init(initialTarget: WeeklyGoalTarget, onSave: @escaping (WeeklyGoalTarget) -> Void) {
        self._targetMinutes = State(initialValue: Double(initialTarget.targetFocusMinutes))
        self._targetDays = State(initialValue: Double(initialTarget.targetActiveDays))
        self._targetSessions = State(initialValue: Double(initialTarget.targetSessionsCount))
        self.onSave = onSave
    }

    public var body: some View {
        let isEn = language.effectiveLanguage() == .en

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(isEn ? "GOAL CALIBRATION" : "每周专注目标设定")
                            .font(theme.typography.eyebrow)
                            .foregroundStyle(theme.colors.accentMist)
                        Text(isEn ? "Weekly Sanctuary Target" : "定制你的周度声屿节奏")
                            .font(theme.typography.displayTitle)
                            .foregroundStyle(theme.colors.textPrimary)
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(theme.colors.textPrimary)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(theme.colors.surfacePrimary))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(HushL10n.text(.commonClose, language: language))
                }

            // 预设速填档位
            HStack(spacing: theme.spacing.xs) {
                presetChip(isEn ? "Gentle (150m)" : "轻量 (150分)", target: .gentle)
                presetChip(isEn ? "Standard (300m)" : "标准 (300分)", target: .standard)
                presetChip(isEn ? "Intensive (500m)" : "深潜 (500分)", target: .intensive)
            }

            VStack(spacing: theme.spacing.md) {
                sliderRow(
                    title: isEn ? "Weekly Focus Minutes" : "每周累计专注时长",
                    valueText: "\(Int(targetMinutes)) " + (isEn ? "min" : "分钟"),
                    value: $targetMinutes,
                    range: 60...1_800,
                    step: 30
                )
                sliderRow(
                    title: isEn ? "Active Days per Week" : "每周活跃专注天数",
                    valueText: "\(Int(targetDays)) " + (isEn ? "days" : "天"),
                    value: $targetDays,
                    range: 1...7,
                    step: 1
                )
                sliderRow(
                    title: isEn ? "Completed Sessions" : "每周完成专注轮数",
                    valueText: "\(Int(targetSessions)) " + (isEn ? "rounds" : "轮"),
                    value: $targetSessions,
                    range: 1...40,
                    step: 1
                )
            }
            .padding(theme.spacing.md)
            .acousticPanel(isHighlighted: false)

            Button {
                let target = WeeklyGoalTarget(
                    targetFocusMinutes: Int(targetMinutes),
                    targetActiveDays: Int(targetDays),
                    targetSessionsCount: Int(targetSessions)
                )
                onSave(target)
                dismiss()
            } label: {
                Text(isEn ? "Save Weekly Goal" : "保存并应用本周目标")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.onAccentText)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(RoundedRectangle(cornerRadius: theme.spacing.panelRadius, style: .continuous).fill(theme.colors.accentAmber))
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)
            }
            .padding(theme.spacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func presetChip(_ title: String, target: WeeklyGoalTarget) -> some View {
        Button {
            targetMinutes = Double(target.targetFocusMinutes)
            targetDays = Double(target.targetActiveDays)
            targetSessions = Double(target.targetSessionsCount)
        } label: {
            Text(title)
                .font(theme.typography.caption.weight(.semibold))
                .foregroundStyle(theme.colors.textPrimary)
                .padding(.horizontal, 12)
                .frame(minHeight: 34)
                .acousticRecessedWell()
        }
        .buttonStyle(.plain)
    }

    private func sliderRow(
        title: String,
        valueText: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
                Spacer()
                Text(valueText)
                    .font(theme.typography.telemetryMono.weight(.bold))
                    .foregroundStyle(theme.colors.accentAmber)
            }
            Slider(value: value, in: range, step: step)
                .tint(theme.colors.accentAmber)
        }
    }
}
