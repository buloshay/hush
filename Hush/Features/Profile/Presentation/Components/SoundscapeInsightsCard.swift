import SwiftUI

/// 【职责说明】：声景偏好洞察面板卡片，展示最常使用的声景排行与各程序化声层（雨声、海浪、篝火等）频次占比分布。
/// 【设计模式】：纯渲染展示组件（Presentational Card Component）。
/// 【设计原则】：遵循单一职责原则(SRP)与夜幕声屿设计语言一致。
public struct SoundscapeInsightsCard: View {
    @Environment(\.hushTheme) private var theme

    private let insights: SoundscapePreferenceInsights

    /// 【业务意图】：构建声景偏好洞察卡片。
    /// 【边界条件】：无数据时呈现简洁的引导空态。
    /// 【副作用】：纯声明式渲染。
    public init(insights: SoundscapePreferenceInsights) {
        self.insights = insights
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack {
                Text("声景偏好洞察")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                Text("声学画像")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
            }

            if insights.topSoundscapes.isEmpty && insights.layerStats.isEmpty {
                HStack(spacing: theme.spacing.sm) {
                    ZStack {
                        Circle()
                            .fill(theme.colors.accentMist.opacity(0.14))
                            .frame(width: 40, height: 40)
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(theme.colors.accentMist)
                    }
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("声学画像尚未生成")
                            .font(theme.typography.body)
                            .foregroundStyle(theme.colors.textPrimary)
                        Text("完成几次专注或睡眠陪伴后，这里会为你绘制常听声景与声层偏好分布。")
                            .font(theme.typography.caption)
                            .foregroundStyle(theme.colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(theme.spacing.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
                .acousticRecessedWell()
            } else {
                if !insights.topSoundscapes.isEmpty {
                    topSoundscapesSection
                }
                if !insights.layerStats.isEmpty {
                    layerDistributionSection
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    /// 【业务意图】：渲染最常使用声景排行（最多前 5 组）。
    /// 【边界条件】：首名使用暖琥珀排名徽章高亮。
    /// 【副作用】：纯视图拼装。
    private var topSoundscapesSection: some View {
        VStack(alignment: .leading, spacing: theme.spacing.xs) {
            Text("最常陪伴声景")
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)

            ForEach(Array(insights.topSoundscapes.enumerated()), id: \.element.id) { index, rank in
                HStack(spacing: theme.spacing.sm) {
                    Text(String(format: "0%d", index + 1))
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(index == 0 ? theme.colors.accentAmber : theme.colors.textMuted)
                        .frame(width: 24, alignment: .leading)

                    Text(rank.soundscapeName)
                        .font(theme.typography.body)
                        .foregroundStyle(theme.colors.textPrimary)
                        .lineLimit(1)

                    Spacer()

                    Text("\(rank.sessionCount) 次 · \(ProfileAnalyticsService.formatDuration(seconds: rank.totalSeconds))")
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(theme.colors.textSecondary)
                }
                .padding(.horizontal, theme.spacing.sm)
                .padding(.vertical, 9)
                .acousticRecessedWell()
            }
        }
    }

    /// 【业务意图】：渲染各程序化声层的使用频次横向能量占比条。
    /// 【边界条件】：最多展示前 6 个常用声层，保持卡片视觉节奏舒展。
    /// 【副作用】：纯视图拼装。
    private var layerDistributionSection: some View {
        VStack(alignment: .leading, spacing: theme.spacing.xs) {
            Text("声层偏好分布")
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)
                .padding(.top, 4)

            ForEach(Array(insights.layerStats.prefix(6))) { stat in
                HStack(spacing: theme.spacing.sm) {
                    Image(systemName: stat.kind.semanticSymbolName)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(theme.colors.accentMist)
                        .frame(width: 18)

                    Text(stat.kind.displayName)
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(width: 68, alignment: .leading)

                    GeometryReader { proxy in
                        let fullWidth = max(1.0, proxy.size.width)
                        ZStack(alignment: .leading) {
                            Capsule(style: .continuous)
                                .fill(theme.colors.canvasDeep)
                            Capsule(style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            theme.colors.accentMist.opacity(0.65),
                                            theme.colors.accentMist
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(8.0, fullWidth * stat.shareRatio))
                        }
                    }
                    .frame(height: 7)

                    Text("\(Int((stat.shareRatio * 100).rounded()))%")
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(theme.colors.textSecondary)
                        .frame(width: 40, alignment: .trailing)
                }
                .padding(.vertical, 3)
            }
        }
    }
}
