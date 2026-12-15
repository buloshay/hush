import SwiftUI

/// 【职责说明】：新成就即时解锁时浮现于屏幕顶部的仪式感祝贺横幅，内嵌程序化矢量徽章及 Reduce Motion 适配过渡。
/// 【设计模式】：纯渲染悬浮通知组件（Celebration Banner Overlay）。
/// 【设计原则】：遵循单一职责原则(SRP)与高对比无障碍可读性原则。
public struct AchievementUnlockBannerView: View {
    @Environment(\.hushTheme) private var theme

    private let achievement: AchievementDefinition
    private let onDismiss: () -> Void

    /// 【业务意图】：展示刚刚点亮的新成就祝贺横幅。
    /// 【边界条件】：点击卡片任意区域或关闭钮立即收起。
    /// 【副作用】：纯声明式渲染。
    public init(
        achievement: AchievementDefinition,
        onDismiss: @escaping () -> Void
    ) {
        self.achievement = achievement
        self.onDismiss = onDismiss
    }

    public var body: some View {
        Button(action: onDismiss) {
            HStack(spacing: theme.spacing.md) {
                ProceduralAchievementBadgeView(
                    definition: achievement,
                    isUnlocked: true,
                    progressRatio: 1.0,
                    size: 52
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text("UNLOCKED · 新成就点亮")
                        .font(theme.typography.eyebrow)
                        .foregroundStyle(theme.colors.accentAmber)
                        .tracking(1.3)
                    Text(achievement.title)
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text(achievement.subtitle)
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.colors.textMuted)
            }
            .padding(.horizontal, theme.spacing.md)
            .padding(.vertical, 10)
            .acousticPanel(isHighlighted: true)
            .shadow(color: Color.black.opacity(0.55), radius: 16, y: 8)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, theme.spacing.md)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("新成就点亮：\(achievement.title)，\(achievement.subtitle)，轻点关闭")
    }
}
