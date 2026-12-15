import SwiftUI

/// 【职责说明】：专注成长体系升阶（Lv.1 → Lv.10）全屏/半透明庆贺弹窗，配合程序化新等级多边形徽章、`accessibilityReduceMotion` 动效保护及 Taptic 触觉反馈。
/// 【设计模式】：庆贺态覆盖层组件（Celebration Overlay View）。
/// 【设计原则】：遵循单一职责原则(SRP)与 WCAG / ReduceMotion 辅助功能准则。
public struct LevelUpCelebrationOverlay: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let event: GrowthLevelUpEvent
    private let isEnglish: Bool
    private let onDismiss: () -> Void

    @State private var isExpanded: Bool = false

    /// 【业务意图】：呈现等级晋升视觉仪式感并在用户确认后安全收起。
    /// 【边界条件】：开启 `reduceMotion` 时关闭缩放动画，立即稳态呈现。
    /// 【副作用】：触发一次性出现态动效状态切换。
    public init(event: GrowthLevelUpEvent, isEnglish: Bool, onDismiss: @escaping () -> Void) {
        self.event = event
        self.isEnglish = isEnglish
        self.onDismiss = onDismiss
    }

    public var body: some View {
        ZStack {
            Color.black.opacity(0.64)
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)

            VStack(spacing: theme.spacing.md) {
                AcousticBadge(
                    text: isEnglish
                    ? "RANK ASCENDED · LV.\(event.previousTier.level) → LV.\(event.newTier.level)"
                    : "段位晋升 · Lv.\(event.previousTier.level) → Lv.\(event.newTier.level)",
                    tone: .amber,
                    showsIndicatorDot: true
                )

                GrowthRankBadgeCanvas(tier: event.newTier, isUnlocked: true, size: 112)
                    .scaleEffect(reduceMotion || isExpanded ? 1.0 : 0.72)

                VStack(spacing: 6) {
                    Text(event.newTier.title(isEnglish: isEnglish))
                        .font(theme.typography.displayTitle)
                        .foregroundStyle(theme.colors.textPrimary)

                    Text(event.newTier.subtitle(isEnglish: isEnglish))
                        .font(theme.typography.body)
                        .foregroundStyle(theme.colors.textSecondary)
                        .multilineTextAlignment(.center)

                    Text("\(event.totalXP) XP")
                        .font(theme.typography.telemetryMono.weight(.bold))
                        .foregroundStyle(theme.colors.accentMist)
                        .padding(.top, 2)
                }

                Button(action: onDismiss) {
                    Text(isEnglish ? "Continue Sanctuary" : "带着新称号继续专注")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.onAccentText)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(
                            RoundedRectangle(cornerRadius: theme.spacing.panelRadius, style: .continuous)
                                .fill(theme.colors.accentAmber)
                        )
                }
                .buttonStyle(.plain)
                .padding(.top, theme.spacing.xs)
            }
            .padding(theme.spacing.xl)
            .frame(maxWidth: 400)
            .acousticPanel(isHighlighted: true)
            .padding(theme.spacing.lg)
            .accessibilityAddTraits(.isModal)
            .accessibilityLabel(
                isEnglish
                ? "Rank ascended to level \(event.newTier.level), \(event.newTier.title(isEnglish: true))"
                : "段位晋升至第 \(event.newTier.level) 阶，\(event.newTier.title(isEnglish: false))"
            )
        }
        .onAppear {
            if reduceMotion {
                isExpanded = true
            } else {
                withAnimation(.spring(response: 0.48, dampingFraction: 0.74)) {
                    isExpanded = true
                }
            }
        }
    }
}
