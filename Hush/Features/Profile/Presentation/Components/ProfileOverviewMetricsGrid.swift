import SwiftUI

/// 【职责说明】：个人统计中心四宫格核心概览卡片（累计专注时长、连续专注天数 Streak、累计伴眠时长、完成/放弃次数）。
/// 【设计模式】：纯渲染展示网格（Presentational Grid Component）。
/// 【设计原则】：遵循单一职责原则(SRP)与夜幕声屿设计令牌一致性。
public struct ProfileOverviewMetricsGrid: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.locale) private var locale
    @Environment(\.hushLayoutMetrics) private var layoutMetrics

    private let overview: ProfileStatisticsOverview

    /// 【业务意图】：构建个人数据四维概览网格。
    /// 【边界条件】：零数据时依然整洁呈现初始基线读数；iPad 宽屏自动排开为 4 列单行仪表盘卡片。
    /// 【副作用】：纯声明式渲染。
    public init(overview: ProfileStatisticsOverview) {
        self.overview = overview
    }

    public var body: some View {
        let columns = Array(
            repeating: GridItem(.flexible(), spacing: theme.spacing.sm),
            count: layoutMetrics.overviewMetricColumns
        )

        VStack(spacing: theme.spacing.sm) {
            LazyVGrid(columns: columns, spacing: theme.spacing.sm) {
                metricCard(
                    symbol: "scope",
                    title: HushL10n.text(.profileOverviewFocusTime, language: language),
                    value: HushLocaleFormatter.formatDuration(seconds: overview.totalFocusSeconds, locale: locale),
                    footnote: "\(HushLocaleFormatter.formatPercent(Double(overview.focusCompletionRatePercent) / 100.0, locale: locale))",
                    accent: theme.colors.accentAmber
                )

                metricCard(
                    symbol: "flame.fill",
                    title: HushL10n.text(.profileOverviewStreak, language: language),
                    value: "\(HushLocaleFormatter.formatInteger(overview.currentStreakDays, locale: locale))",
                    footnote: "\(HushLocaleFormatter.formatInteger(overview.longestStreakDays, locale: locale)) max",
                    accent: theme.colors.accentAmber
                )

                metricCard(
                    symbol: "moon.stars.fill",
                    title: HushL10n.text(.profileOverviewSleepTime, language: language),
                    value: HushLocaleFormatter.formatDuration(seconds: overview.totalSleepSeconds, locale: locale),
                    footnote: "\(HushLocaleFormatter.formatInteger(overview.completedSleepCount, locale: locale))x",
                    accent: theme.colors.accentMist
                )

                metricCard(
                    symbol: "checkmark.seal",
                    title: HushL10n.text(.profileOverviewSessions, language: language),
                    value: "\(HushLocaleFormatter.formatInteger(overview.completedFocusCount, locale: locale))",
                    footnote: "\(HushLocaleFormatter.formatInteger(overview.cancelledFocusCount, locale: locale)) end",
                    accent: theme.colors.accentMist
                )
            }

            // 呼吸引导训练区分统计条
            HStack(spacing: theme.spacing.md) {
                Image(systemName: "wind")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(theme.colors.accentBotanical)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(theme.colors.accentBotanical.opacity(0.14)))

                VStack(alignment: .leading, spacing: 2) {
                    Text("呼吸引导修习")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                    Text("完成 \(overview.completedBreathingCount) 次 · 累计 \(overview.totalBreathingCycles) 轮呼吸")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                }
                Spacer()
                Text(HushLocaleFormatter.formatDuration(seconds: overview.totalBreathingSeconds, locale: locale))
                    .font(.system(.callout, design: .monospaced, weight: .semibold))
                    .foregroundStyle(theme.colors.accentBotanical)
            }
            .padding(.horizontal, theme.spacing.md)
            .padding(.vertical, 12)
            .acousticPanel(isHighlighted: false)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("呼吸引导修习，累计 \(ProfileAnalyticsService.formatDuration(seconds: overview.totalBreathingSeconds))，完成 \(overview.completedBreathingCount) 次共 \(overview.totalBreathingCycles) 轮")

            // 节拍器与节奏训练区分统计条
            let isEn = language.effectiveLanguage() == .en
            HStack(spacing: theme.spacing.md) {
                Image(systemName: "metronome.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(theme.colors.accentAmber)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(theme.colors.accentAmber.opacity(0.14)))

                VStack(alignment: .leading, spacing: 2) {
                    Text(isEn ? "Rhythm Training" : "节奏与拍感训练")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                    Text(isEn
                        ? "\(overview.completedRhythmCount) drills · Avg accuracy \(overview.averageRhythmAccuracy)%"
                        : "完成 \(overview.completedRhythmCount) 次跟练 · 平均精准 \(overview.averageRhythmAccuracy)%")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                }
                Spacer()
                Text(HushLocaleFormatter.formatDuration(seconds: overview.totalRhythmSeconds, locale: locale))
                    .font(.system(.callout, design: .monospaced, weight: .semibold))
                    .foregroundStyle(theme.colors.accentAmber)
            }
            .padding(.horizontal, theme.spacing.md)
            .padding(.vertical, 12)
            .acousticPanel(isHighlighted: false)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(isEn
                ? "Rhythm Training, \(overview.completedRhythmCount) drills, average accuracy \(overview.averageRhythmAccuracy) percent"
                : "节奏与拍感训练，累计 \(ProfileAnalyticsService.formatDuration(seconds: overview.totalRhythmSeconds))，完成 \(overview.completedRhythmCount) 次，平均精准度 \(overview.averageRhythmAccuracy)%")

            // 声浴与调音疗愈区分统计条
            HStack(spacing: theme.spacing.md) {
                Image(systemName: "tuningfork")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(theme.colors.accentMist)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(theme.colors.accentMist.opacity(0.14)))

                VStack(alignment: .leading, spacing: 2) {
                    Text(isEn ? "Sound Bath & Tuning" : "声浴与调音疗愈")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                    Text(isEn
                        ? "Completed \(overview.completedSoundBathCount) multi-stage immersions"
                        : "完成 \(overview.completedSoundBathCount) 次多阶段调音与共振声浴")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                }
                Spacer()
                Text(HushLocaleFormatter.formatDuration(seconds: overview.totalSoundBathSeconds, locale: locale))
                    .font(.system(.callout, design: .monospaced, weight: .semibold))
                    .foregroundStyle(theme.colors.accentMist)
            }
            .padding(.horizontal, theme.spacing.md)
            .padding(.vertical, 12)
            .acousticPanel(isHighlighted: false)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(isEn
                ? "Sound Bath Healing, \(overview.completedSoundBathCount) sessions"
                : "声浴与调音疗愈，累计 \(ProfileAnalyticsService.formatDuration(seconds: overview.totalSoundBathSeconds))，完成 \(overview.completedSoundBathCount) 次")
        }
    }

    /// 【业务意图】：渲染单个带金属凹槽图标徽章与等宽读数的指标面板卡片。
    /// 【边界条件】：长数字自动缩放适配窄屏 iPhone。
    /// 【副作用】：纯视图拼装。
    private func metricCard(
        symbol: String,
        title: String,
        value: String,
        footnote: String,
        accent: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.xs) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(accent)
                Text(title)
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
            }

            Text(value)
                .font(.system(.title3, design: .monospaced, weight: .semibold))
                .foregroundStyle(theme.colors.textPrimary)
                .minimumScaleFactor(0.75)
                .lineLimit(1)

            Text(footnote)
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textMuted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
        .hushPointerHoverEffect(hoverScale: 1.008, cornerRadius: theme.spacing.panelRadius)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title)，\(value)，\(footnote)")
    }
}
