import SwiftUI

/// 【职责说明】：读谱式节奏训练交互卡片，绘制单小节音符网格光标、敲击/麦克风输入切换、毫秒级偏差仪表与评分结算成绩单。
/// 【设计模式】：纯表现层节奏教练组件（Presentational Rhythm Trainer View）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题适配与中英双语一致原则。
public struct RhythmNotationGridView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language

    private let lessons: [RhythmTrainingLesson]
    private let selectedLesson: RhythmTrainingLesson
    private let isTrainingActive: Bool
    private let activeStepInBar: Int
    private let completedBars: Int
    private let stepJudgments: [Int: RhythmHitJudgment]
    private let inputSourceMode: RhythmInputSourceMode
    private let micPermissionStatus: MicrophonePermissionStatus
    private let micInputLevel: Float
    private let liveLastJudgment: RhythmHitJudgment?
    private let liveLastOffsetMs: Double?
    private let liveCombo: Int
    private let scoreSummary: RhythmSessionScoreSummary?

    private let onSelectLesson: (RhythmTrainingLesson) -> Void
    private let onSwitchInputMode: (RhythmInputSourceMode) -> Void
    private let onStartTraining: () -> Void
    private let onStopTraining: () -> Void
    private let onTapPadHit: () -> Void

    public init(
        lessons: [RhythmTrainingLesson] = BuiltInRhythmLessonCatalog.allLessons,
        selectedLesson: RhythmTrainingLesson,
        isTrainingActive: Bool,
        activeStepInBar: Int,
        completedBars: Int,
        stepJudgments: [Int: RhythmHitJudgment],
        inputSourceMode: RhythmInputSourceMode,
        micPermissionStatus: MicrophonePermissionStatus,
        micInputLevel: Float,
        liveLastJudgment: RhythmHitJudgment?,
        liveLastOffsetMs: Double?,
        liveCombo: Int,
        scoreSummary: RhythmSessionScoreSummary?,
        onSelectLesson: @escaping (RhythmTrainingLesson) -> Void,
        onSwitchInputMode: @escaping (RhythmInputSourceMode) -> Void,
        onStartTraining: @escaping () -> Void,
        onStopTraining: @escaping () -> Void,
        onTapPadHit: @escaping () -> Void
    ) {
        self.lessons = lessons
        self.selectedLesson = selectedLesson
        self.isTrainingActive = isTrainingActive
        self.activeStepInBar = activeStepInBar
        self.completedBars = completedBars
        self.stepJudgments = stepJudgments
        self.inputSourceMode = inputSourceMode
        self.micPermissionStatus = micPermissionStatus
        self.micInputLevel = micInputLevel
        self.liveLastJudgment = liveLastJudgment
        self.liveLastOffsetMs = liveLastOffsetMs
        self.liveCombo = liveCombo
        self.scoreSummary = scoreSummary
        self.onSelectLesson = onSelectLesson
        self.onSwitchInputMode = onSwitchInputMode
        self.onStartTraining = onStartTraining
        self.onStopTraining = onStopTraining
        self.onTapPadHit = onTapPadHit
    }

    public var body: some View {
        let isEn = language.effectiveLanguage() == .en

        VStack(alignment: .leading, spacing: theme.spacing.md) {
            // 1. 读谱训练课程横向选择器
            VStack(alignment: .leading, spacing: 6) {
                Text(isEn ? "SIGHT-READING CURRICULUM (8 LESSONS)" : "读谱式节奏跟练课程（8 套系统训练）")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: theme.spacing.xs) {
                        ForEach(lessons) { lesson in
                            let selected = lesson.id == selectedLesson.id
                            Button {
                                onSelectLesson(lesson)
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(lesson.timeSignature.label)
                                            .font(theme.typography.telemetryMono.weight(.bold))
                                            .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.accentAmber)
                                        Text(lesson.difficulty.displayTitle(isEnglish: isEn))
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(selected ? theme.colors.onAccentText.opacity(0.85) : theme.colors.textMuted)
                                    }
                                    Text(lesson.title(isEnglish: isEn))
                                        .font(theme.typography.caption.weight(.semibold))
                                        .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.textPrimary)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background {
                                    RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                        .fill(selected ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                                        .overlay {
                                            if !selected {
                                                RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                                    .strokeBorder(theme.colors.borderSubtle, lineWidth: 1)
                                            }
                                        }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            // 2. 乐理解说与课程规格横幅
            VStack(alignment: .leading, spacing: 6) {
                Text(selectedLesson.subtitle(isEnglish: isEn))
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Text(selectedLesson.coachingTip(isEnglish: isEn))
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(theme.spacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .acousticRecessedWell()

            // 3. 实时读谱网格（每步音符/休止 + 扫描光标 + 敲击即时落点色标）
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(isEn
                        ? "BAR \(min(completedBars + 1, selectedLesson.barsCount)) / \(selectedLesson.barsCount) · \(selectedLesson.subdivision.displayName(isEnglish: true))"
                        : "第 \(min(completedBars + 1, selectedLesson.barsCount)) / \(selectedLesson.barsCount) 小节 · \(selectedLesson.subdivision.displayName(isEnglish: false))")
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(theme.colors.accentMist)
                    Spacer()
                    if liveCombo > 1 {
                        Text("\(liveCombo) COMBO")
                            .font(theme.typography.telemetryMono.weight(.bold))
                            .foregroundStyle(theme.colors.accentAmber)
                    }
                }

                let columns = Array(
                    repeating: GridItem(.flexible(), spacing: 6),
                    count: min(8, max(2, selectedLesson.barPattern.count))
                )
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(selectedLesson.barPattern) { step in
                        let isCursor = isTrainingActive && step.stepIndex == activeStepInBar
                        let judged = stepJudgments[step.stepIndex]
                        stepNotationCell(step: step, isCursor: isCursor, judgment: judged)
                    }
                }
            }

            // 4. 输入模式切换（按键敲击垫 / 麦克风收音含明确权限与降级提示）
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: theme.spacing.xs) {
                    ForEach(RhythmInputSourceMode.allCases) { mode in
                        let active = mode == inputSourceMode
                        Button {
                            onSwitchInputMode(mode)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: mode.symbolName)
                                    .font(.system(size: 12, weight: .semibold))
                                Text(mode.displayName(isEnglish: isEn))
                                    .font(theme.typography.caption.weight(.semibold))
                            }
                            .foregroundStyle(active ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 36)
                            .background {
                                Capsule(style: .continuous)
                                    .fill(active ? theme.colors.accentMist : theme.colors.surfacePrimary)
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()

                    if inputSourceMode == .microphone {
                        // 本地电平实时指示条
                        HStack(spacing: 3) {
                            ForEach(0..<8, id: \.self) { idx in
                                let lit = micInputLevel >= Float(idx + 1) / 8.0
                                RoundedRectangle(cornerRadius: 1.5)
                                    .fill(lit ? theme.colors.accentBotanical : theme.colors.borderSubtle)
                                    .frame(width: 3, height: 14)
                            }
                        }
                    }
                }

                Text(inputSourceMode == .microphone
                    ? (isEn
                        ? "Audio is analyzed locally in RAM for onset timing only — zero recording or upload."
                        : "麦克风仅用于本地实时拍手/乐器起音时值检测，绝不录存或上传音频；拒绝权限可随时用按键。")
                    : (isEn
                        ? "Tap the strike pad below (or press Return / J on keyboard) in sync with each note."
                        : "在节拍运行中点击下方打击垫（或按外接键盘 Return / J 键），实时测量毫秒偏移。"))
                    .font(.system(size: 11))
                    .foregroundStyle(theme.colors.textMuted)

                if micPermissionStatus == .denied {
                    Text(micPermissionStatus.displayText(isEnglish: isEn))
                        .font(theme.typography.caption.weight(.medium))
                        .foregroundStyle(theme.colors.accentEmber)
                }
            }

            // 5. 控制与大面积打击垫 + 毫秒偏差指示仪
            HStack(spacing: theme.spacing.sm) {
                Button(action: isTrainingActive ? onStopTraining : onStartTraining) {
                    HStack(spacing: 6) {
                        Image(systemName: isTrainingActive ? "stop.fill" : "play.circle.fill")
                        Text(isTrainingActive
                            ? (isEn ? "Finish" : "结束评分")
                            : (isEn ? "Start Drill" : "开始跟练"))
                            .font(theme.typography.sectionTitle)
                    }
                    .foregroundStyle(theme.colors.onAccentText)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 54)
                    .background(
                        RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                            .fill(isTrainingActive ? theme.colors.accentEmber : theme.colors.accentAmber)
                    )
                }
                .buttonStyle(.plain)

                Button(action: onTapPadHit) {
                    HStack(spacing: 10) {
                        Image(systemName: "hand.tap.fill")
                            .font(.system(size: 18, weight: .bold))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(isEn ? "STRIKE PAD (J / RETURN)" : "跟练敲击区（快捷键 J / 回车）")
                                .font(theme.typography.caption.weight(.bold))
                            if let judgment = liveLastJudgment, let ms = liveLastOffsetMs {
                                let sign = ms >= 0 ? "+" : ""
                                Text("\(judgment.displayLabel(isEnglish: isEn)) · \(sign)\(Int(ms.rounded())) ms")
                                    .font(theme.typography.telemetryMono)
                            } else {
                                Text(isEn ? "Hit squarely on active grid notes" : "跟随光柱落点敲击得分")
                                    .font(.system(size: 11))
                                    .opacity(0.8)
                            }
                        }
                        Spacer()
                    }
                    .foregroundStyle(isTrainingActive ? theme.colors.textPrimary : theme.colors.textMuted)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .acousticRecessedWell()
                    .overlay {
                        if let j = liveLastJudgment, isTrainingActive {
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .strokeBorder(color(for: j), lineWidth: 1.8)
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(!isTrainingActive)
            }

            // 6. 结算成绩单（S/A/B/C + 均值/标准差/抢拖拍诊断）
            if let summary = scoreSummary {
                scoreSummaryCard(summary, isEn: isEn)
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: isTrainingActive)
    }

    private func stepNotationCell(
        step: RhythmGridStep,
        isCursor: Bool,
        judgment: RhythmHitJudgment?
    ) -> some View {
        let cellColor: Color = {
            if let judgment { return color(for: judgment) }
            if !step.expectsHit { return theme.colors.textMuted.opacity(0.45) }
            return step.accentLevel == .accent ? theme.colors.accentAmber : theme.colors.textPrimary
        }()

        return VStack(spacing: 2) {
            Text(step.notationGlyph)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(cellColor)
            Text(step.expectsHit ? "\(step.beatIndex + 1)" : "—")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(theme.colors.textMuted)
        }
        .frame(maxWidth: .infinity, minHeight: 46)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isCursor ? theme.colors.accentAmber.opacity(0.22) : theme.colors.surfacePrimary)
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            isCursor ? theme.colors.accentAmber : theme.colors.borderSubtle,
                            lineWidth: isCursor ? 2.0 : 1.0
                        )
                }
        }
    }

    private func scoreSummaryCard(_ summary: RhythmSessionScoreSummary, isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.xs) {
            HStack(spacing: theme.spacing.md) {
                Text(summary.grade)
                    .font(.system(size: 32, weight: .black, design: .serif))
                    .foregroundStyle(theme.colors.accentAmber)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(theme.colors.accentAmber.opacity(0.16)))

                VStack(alignment: .leading, spacing: 3) {
                    Text(isEn
                        ? "Accuracy \(summary.accuracyScore)% · Max Combo \(summary.maxCombo)"
                        : "节奏精准度 \(summary.accuracyScore)% · 最高连击 \(summary.maxCombo)")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text("\(summary.tendency.displayTitle(isEnglish: isEn)) · \(isEn ? "Mean" : "均值") \(summary.meanOffsetMs >= 0 ? "+" : "")\(summary.meanOffsetMs)ms · σ \(summary.stdDevMs)ms")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                }
                Spacer()
            }

            HStack(spacing: theme.spacing.sm) {
                statPill(label: "P", count: summary.perfectCount, tint: theme.colors.accentBotanical)
                statPill(label: "G+", count: summary.greatCount, tint: theme.colors.accentMist)
                statPill(label: "G", count: summary.goodCount, tint: theme.colors.accentAmber)
                statPill(label: "M", count: summary.missCount, tint: theme.colors.accentEmber)
            }
        }
        .padding(theme.spacing.sm)
        .acousticRecessedWell()
    }

    private func statPill(label: String, count: Int, tint: Color) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(tint)
            Text("\(count)")
                .font(theme.typography.telemetryMono)
                .foregroundStyle(theme.colors.textPrimary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(tint.opacity(0.12)))
    }

    private func color(for judgment: RhythmHitJudgment) -> Color {
        switch judgment {
        case .perfect: return theme.colors.accentBotanical
        case .great: return theme.colors.accentMist
        case .good: return theme.colors.accentAmber
        case .miss: return theme.colors.accentEmber
        }
    }
}
