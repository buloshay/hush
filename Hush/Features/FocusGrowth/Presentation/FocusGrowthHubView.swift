import SwiftUI

/// 【职责说明】：「专注评分与个人成长中心」主工作台视图，融合 0~100 专注评分仪表、7D/30D 评分曲线、10 阶成长段位矩阵、每周专注目标三环及个人周报洞察与 PDF 一键生成。
/// 【设计模式】：复合声明式表现层视图（Focus Growth Hub View）。
/// 【设计原则】：遵循单一职责原则(SRP)与 iPhone / iPad / Mac Catalyst 全尺寸自适应准则。
public struct FocusGrowthHubView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.dismiss) private var dismiss

    @Bindable private var viewModel: FocusGrowthViewModel
    private let showsDismissButton: Bool

    /// 【业务意图】：组装专注成长中心全视图。
    /// 【边界条件】：支持外层模态 Sheet 与 iPad 侧栏详情列双形态；首次出现自动触发全量计算并校验升阶奖励。
    /// 【副作用】：绑定子 Sheet 及升阶庆贺遮罩展示。
    public init(viewModel: FocusGrowthViewModel, showsDismissButton: Bool = true) {
        self.viewModel = viewModel
        self.showsDismissButton = showsDismissButton
    }

    public var body: some View {
        let isEn = language.effectiveLanguage() == .en
        @Bindable var bindableVM = viewModel

        ZStack(alignment: .top) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: theme.spacing.lg) {
                    headerBar(isEn: isEn)

                    if layoutMetrics.usesTwoColumnDashboard {
                        HStack(alignment: .top, spacing: theme.spacing.md) {
                            scoreHeroPanel(isEn: isEn)
                                .frame(maxWidth: .infinity)
                            growthLevelPanel(isEn: isEn)
                                .frame(maxWidth: .infinity)
                        }
                    } else {
                        scoreHeroPanel(isEn: isEn)
                        growthLevelPanel(isEn: isEn)
                    }

                    scoreTrendSection(isEn: isEn)

                    WeeklyGoalProgressCard(
                        progress: viewModel.weeklyGoalProgress,
                        archive: viewModel.weeklyGoalArchive,
                        isEnglish: isEn,
                        onEditGoal: { viewModel.isWeeklyGoalEditorPresented = true }
                    )

                    weeklyInsightPreviewCard(isEn: isEn)

                    rankLadderSection(isEn: isEn)
                }
                .padding(.horizontal, theme.spacing.lg)
                .padding(.top, theme.spacing.lg)
                .padding(.bottom, showsDismissButton ? theme.spacing.xl : layoutMetrics.bottomClearance(theme: theme))
            }

            if let toast = viewModel.toastMessage {
                AcousticBadge(text: toast, tone: .amber, showsIndicatorDot: true)
                    .padding(.top, theme.spacing.xs)
                    .shadow(color: theme.colors.shadowColor, radius: 10, y: 4)
                    .allowsHitTesting(false)
            }

            if let levelUp = viewModel.pendingLevelUpEvent {
                LevelUpCelebrationOverlay(
                    event: levelUp,
                    isEnglish: isEn,
                    onDismiss: { viewModel.dismissLevelUpCelebration() }
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
        .task {
            await viewModel.refresh(isEnglish: isEn)
        }
        .sheet(isPresented: $bindableVM.isWeeklyGoalEditorPresented) {
            WeeklyGoalEditorSheet(initialTarget: viewModel.weeklyGoalTarget) { updatedTarget in
                viewModel.updateWeeklyGoalTarget(updatedTarget, isEnglish: isEn)
            }
            .environment(\.hushTheme, theme)
            .environment(\.hushLanguage, language)
        }
        .sheet(isPresented: $bindableVM.isInsightSheetPresented) {
            PersonalWeeklyInsightView(
                report: viewModel.weeklyInsight,
                onExportPDF: { viewModel.openPDFReport() }
            )
            .environment(\.hushTheme, theme)
            .environment(\.hushLanguage, language)
        }
        .sheet(
            isPresented: $bindableVM.isPDFReportPresented,
            onDismiss: { viewModel.handlePDFReportDismissed() }
        ) {
            if let pdfVM = viewModel.activePDFReportViewModel {
                PDFReportSheetView(viewModel: pdfVM)
                    .environment(\.hushTheme, theme)
                    .environment(\.hushLanguage, language)
                    .preferredColorScheme(theme.preferredColorScheme)
            }
        }
    }

    private func headerBar(isEn: Bool) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(isEn ? "FOCUS SCORE & SANCTUARY GROWTH" : "专注评分 · 个人成长系统")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.4)

                Text(HushL10n.text(.growthHubTitle, language: language))
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)

                Text(HushL10n.text(.growthHubSubtitle, language: language))
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
            }
            Spacer()
            HelpContextualButton(
                action: {
                    NotificationCenter.default.post(
                        name: .hushOpenContextualHelpTopic,
                        object: HelpTopicAnchor.focusScoreGrowth.rawValue
                    )
                },
                isEnglish: isEn,
                accessibilityIdentifier: "hush.growth.helpButton"
            )
            if showsDismissButton {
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
        }
    }

    private func scoreHeroPanel(isEn: Bool) -> some View {
        VStack(spacing: theme.spacing.md) {
            HStack(spacing: theme.spacing.md) {
                FocusScoreGaugeCanvas(breakdown: viewModel.focusScoreBreakdown, isEnglish: isEn, size: 158)

                VStack(alignment: .leading, spacing: 8) {
                    statMetric(
                        label: isEn ? "7D MINUTES" : "近 7 日专注",
                        value: "\(viewModel.focusScoreBreakdown.totalFocusMinutes)m",
                        accent: theme.colors.accentAmber
                    )
                    statMetric(
                        label: isEn ? "COMPLETION" : "会话完成率",
                        value: "\(viewModel.focusScoreBreakdown.completionRatePercent)%",
                        accent: theme.colors.accentBotanical
                    )
                    statMetric(
                        label: isEn ? "SOUNDSCAPES" : "探索声景数",
                        value: "\(viewModel.focusScoreBreakdown.uniqueSoundscapesCount)",
                        accent: theme.colors.accentMist
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            FocusScoreDimensionsCard(
                breakdown: viewModel.focusScoreBreakdown,
                activePreset: viewModel.activeWeightPreset,
                isEnglish: isEn,
                onSelectPreset: { preset in
                    viewModel.selectWeightPreset(preset, isEnglish: isEn)
                }
            )
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: true)
    }

    private func statMetric(label: String, value: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.textMuted)
            Text(value)
                .font(theme.typography.telemetryMono.weight(.bold))
                .foregroundStyle(accent)
        }
    }

    private func growthLevelPanel(isEn: Bool) -> some View {
        let snap = viewModel.growthSnapshot

        return VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack(spacing: theme.spacing.md) {
                GrowthRankBadgeCanvas(tier: snap.currentTier, isUnlocked: true, size: 78)

                VStack(alignment: .leading, spacing: 4) {
                    AcousticBadge(
                        text: "LV.\(snap.currentTier.level) · \(snap.totalXP) XP",
                        tone: .amber,
                        showsIndicatorDot: true
                    )
                    Text(snap.currentTier.title(isEnglish: isEn))
                        .font(theme.typography.displayTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text(snap.currentTier.subtitle(isEnglish: isEn))
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                        .lineLimit(2)
                }
            }

            // 升级进度条
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    if let next = snap.nextTier {
                        Text(
                            isEn
                            ? "Next: Lv.\(next.level) \(next.title(isEnglish: true))"
                            : "下一段位：Lv.\(next.level) \(next.title(isEnglish: false))"
                        )
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                    } else {
                        Text(isEn ? "Maximum Rank Reached" : "已登顶最高成长段位")
                            .font(theme.typography.caption.weight(.semibold))
                            .foregroundStyle(theme.colors.accentAmber)
                    }
                    Spacer()
                    Text(
                        snap.nextTier == nil
                        ? "MAX"
                        : (isEn ? "\(snap.xpToNextLevel) XP left" : "还差 \(snap.xpToNextLevel) XP")
                    )
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(theme.colors.accentMist)
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule(style: .continuous)
                            .fill(theme.colors.surfaceRecessed)
                        Capsule(style: .continuous)
                            .fill(theme.colors.accentAmber)
                            .frame(width: max(8, proxy.size.width * snap.levelProgressFraction))
                    }
                }
                .frame(height: 8)
            }

            // XP 来源明细
            HStack(spacing: theme.spacing.xs) {
                xpChip(title: isEn ? "Focus" : "专注", xp: snap.breakdown.focusSessionsXP)
                xpChip(title: isEn ? "Wellness" : "疗愈", xp: snap.breakdown.wellnessAndSleepXP)
                xpChip(title: isEn ? "Streak" : "连胜", xp: snap.breakdown.streakBonusXP)
                xpChip(title: isEn ? "Craft" : "共创", xp: snap.breakdown.creatorSoundscapesXP + snap.breakdown.achievementsXP + snap.breakdown.weeklyGoalsXP)
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private func xpChip(title: String, xp: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textMuted)
            Text("+\(xp)")
                .font(theme.typography.telemetryMono.weight(.semibold))
                .foregroundStyle(theme.colors.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .acousticRecessedWell()
    }

    private func scoreTrendSection(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack {
                Text(isEn ? "SCORE TRAJECTORY" : "专注评分历史趋势")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                HStack(spacing: 6) {
                    ForEach(FocusScoreTrendWindow.allCases) { window in
                        let selected = window == viewModel.selectedTrendWindow
                        Button {
                            viewModel.selectTrendWindow(window)
                        } label: {
                            Text(window.title(isEnglish: isEn))
                                .font(theme.typography.caption.weight(selected ? .semibold : .regular))
                                .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.textSecondary)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 30)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(selected ? theme.colors.accentMist : theme.colors.surfaceRecessed)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            FocusScoreTrendCurveCanvas(points: viewModel.currentSeries, isEnglish: isEn)
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private func weeklyInsightPreviewCard(isEn: Bool) -> some View {
        Button {
            viewModel.isInsightSheetPresented = true
        } label: {
            VStack(alignment: .leading, spacing: theme.spacing.sm) {
                HStack {
                    AcousticBadge(
                        text: isEn ? "WEEKLY INSIGHT · \(viewModel.weeklyInsight.weekIdentifier)" : "个人洞察周报 · \(viewModel.weeklyInsight.weekIdentifier)",
                        tone: .mist,
                        showsIndicatorDot: true
                    )
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.colors.textMuted)
                }

                Text(viewModel.weeklyInsight.headline)
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                    .multilineTextAlignment(.leading)

                if let topHighlight = viewModel.weeklyInsight.highlights.first {
                    Text(topHighlight)
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            .padding(theme.spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .acousticPanel(isHighlighted: false)
            .hushPointerHoverEffect(cornerRadius: theme.spacing.panelRadius)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("hush.growth.weeklyInsightCard")
    }

    private func rankLadderSection(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            Text(isEn ? "10 SANCTUARY RANKS · LV.1–LV.10" : "十阶成长称号阶梯 · Lv.1–Lv.10")
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.accentAmber)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: theme.spacing.sm) {
                    ForEach(GrowthRankTier.allCases) { tier in
                        let unlocked = viewModel.growthSnapshot.totalXP >= tier.requiredXP
                        VStack(spacing: 6) {
                            GrowthRankBadgeCanvas(tier: tier, isUnlocked: unlocked, size: 64)
                            Text(tier.title(isEnglish: isEn))
                                .font(theme.typography.caption.weight(.semibold))
                                .foregroundStyle(unlocked ? theme.colors.textPrimary : theme.colors.textMuted)
                                .lineLimit(1)
                            Text("\(tier.requiredXP) XP")
                                .font(theme.typography.telemetryMono)
                                .foregroundStyle(theme.colors.textMuted)
                        }
                        .frame(width: 108)
                        .padding(.vertical, 12)
                        .padding(.horizontal, 8)
                        .acousticPanel(isHighlighted: tier == viewModel.growthSnapshot.currentTier)
                    }
                }
            }
        }
    }
}
