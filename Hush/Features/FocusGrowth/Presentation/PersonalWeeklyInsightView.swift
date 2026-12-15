import SwiftUI

/// 【职责说明】：渲染基于确定性规则引擎生成的「个人洞察周报」完整阅读与分析页面，支持点击直达 Core Graphics 三页高清 PDF 导出工坊。
/// 【设计模式】：纯表现层洞察报告视图（Presentational Insight Report View）。
/// 【设计原则】：遵循单一职责原则(SRP)与四主题双语自适应原则。
public struct PersonalWeeklyInsightView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.dismiss) private var dismiss

    private let report: PersonalWeeklyInsightReport
    private let onExportPDF: (() -> Void)?

    /// 【业务意图】：构建个人每周定性与定量结合的专注洞察页。
    /// 【边界条件】：当 `onExportPDF == nil` 时安全隐藏外部 PDF 弹窗按钮。
    /// 【副作用】：纯声明式渲染，PDF 触发经外部闭包回调。
    public init(report: PersonalWeeklyInsightReport, onExportPDF: (() -> Void)? = nil) {
        self.report = report
        self.onExportPDF = onExportPDF
    }

    public var body: some View {
        let isEn = language.effectiveLanguage() == .en
        let scoreDelta = report.focusScore.overallScore - report.previousWeekScore.overallScore
        let deltaPrefix = scoreDelta > 0 ? "+" : ""

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(isEn ? "PERSONAL WEEKLY INSIGHT" : "个人专注洞察周报")
                            .font(theme.typography.eyebrow)
                            .foregroundStyle(theme.colors.accentMist)
                            .tracking(1.4)
                        Text(report.weekIdentifier)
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

                // 定调大标题 + 评分速览
                VStack(alignment: .leading, spacing: theme.spacing.sm) {
                    HStack {
                        AcousticBadge(
                            text: isEn
                            ? "Score \(report.focusScore.overallScore) (\(deltaPrefix)\(scoreDelta) WoW)"
                            : "专注评分 \(report.focusScore.overallScore) 分（环比 \(deltaPrefix)\(scoreDelta)）",
                            tone: scoreDelta >= 0 ? .amber : .mist,
                            showsIndicatorDot: true
                        )
                        Spacer()
                        Text(report.peakTimeBandLabel)
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(theme.colors.textSecondary)
                    }

                    Text(report.headline)
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(theme.spacing.md)
                .acousticPanel(isHighlighted: true)

                // 本周量化亮点
                VStack(alignment: .leading, spacing: theme.spacing.sm) {
                    Text(isEn ? "WEEKLY HIGHLIGHTS" : "本周核心亮点")
                        .font(theme.typography.eyebrow)
                        .foregroundStyle(theme.colors.accentAmber)

                    ForEach(Array(report.highlights.enumerated()), id: \.offset) { idx, item in
                        HStack(alignment: .top, spacing: 10) {
                            Text("0\(idx + 1)")
                                .font(theme.typography.telemetryMono.weight(.bold))
                                .foregroundStyle(theme.colors.accentAmber)
                            Text(item)
                                .font(theme.typography.body)
                                .foregroundStyle(theme.colors.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(theme.spacing.sm)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .acousticRecessedWell()
                    }
                }
                .padding(theme.spacing.md)
                .acousticPanel(isHighlighted: false)

                // 双周趋势解读
                VStack(alignment: .leading, spacing: theme.spacing.xs) {
                    Text(isEn ? "TREND & RHYTHM ANALYSIS" : "趋势与节律解读")
                        .font(theme.typography.eyebrow)
                        .foregroundStyle(theme.colors.accentMist)
                    Text(report.trendInterpretation)
                        .font(theme.typography.body)
                        .foregroundStyle(theme.colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(theme.spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .acousticPanel(isHighlighted: false)

                // 靶向改善建议
                VStack(alignment: .leading, spacing: theme.spacing.sm) {
                    Text(isEn ? "NEXT-WEEK CALIBRATION" : "下周靶向建议")
                        .font(theme.typography.eyebrow)
                        .foregroundStyle(theme.colors.accentBotanical)

                    ForEach(Array(report.growthSuggestions.enumerated()), id: \.offset) { _, suggestion in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "arrow.up.right.circle.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(theme.colors.accentBotanical)
                            Text(suggestion)
                                .font(theme.typography.body)
                                .foregroundStyle(theme.colors.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(theme.spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .acousticPanel(isHighlighted: false)

                if let onExportPDF {
                    Button(action: onExportPDF) {
                        HStack(spacing: 8) {
                            Image(systemName: "doc.richtext")
                                .font(.system(size: 16, weight: .semibold))
                            Text(isEn ? "Open Full 3-Page PDF Report" : "生成并预览三页高清 PDF 专注报告")
                                .font(theme.typography.sectionTitle)
                        }
                        .foregroundStyle(theme.colors.onAccentText)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(
                            RoundedRectangle(cornerRadius: theme.spacing.panelRadius, style: .continuous)
                                .fill(theme.colors.accentAmber)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(theme.spacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
    }
}
