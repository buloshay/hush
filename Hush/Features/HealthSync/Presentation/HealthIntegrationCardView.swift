import SwiftUI

/// 【职责说明】：呈现于「我的声屿」页面的 Apple 健康正念汇总卡片，支持实时展示本月正念分钟数、授权引导触发及一键跳转系统「健康」App。
/// 【设计模式】：纯表现层健康摘要卡片（Presentational Health Card）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题动态适配与拒权后零打扰降级原则。
public struct HealthIntegrationCardView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.locale) private var locale

    private let coordinator: HealthSyncCoordinator
    private let onOpenPermissionGuide: () -> Void

    /// 【业务意图】：装配我的页面内嵌健康同步状态与本月正念分钟回显卡片。
    /// 【边界条件】：未授权或拒绝时优雅显示本地提醒或引导按钮。
    /// 【副作用】：点击「打开健康」呼起系统健康App，点击连接呼出权限说明弹窗。
    public init(
        coordinator: HealthSyncCoordinator,
        onOpenPermissionGuide: @escaping () -> Void
    ) {
        self.coordinator = coordinator
        self.onOpenPermissionGuide = onOpenPermissionGuide
    }

    public var body: some View {
        let isAuthorizedAndActive = coordinator.authorizationState == .authorized && coordinator.isSyncEnabled

        VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack(alignment: .center, spacing: theme.spacing.sm) {
                Image(systemName: "heart.text.square.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(isAuthorizedAndActive ? theme.colors.accentMist : theme.colors.accentAmber)

                VStack(alignment: .leading, spacing: 2) {
                    Text(HushL10n.text(.healthTitle, language: language))
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text(statusSubtitle)
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 6)

                if isAuthorizedAndActive {
                    Button {
                        coordinator.openAppleHealthApp()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.forward.app")
                                .font(.system(size: 11, weight: .semibold))
                            Text(HushL10n.text(.healthOpenApp, language: language))
                                .font(theme.typography.caption.weight(.semibold))
                        }
                        .foregroundStyle(theme.colors.onAccentText)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 34)
                        .background(Capsule(style: .continuous).fill(theme.colors.accentMist))
                    }
                    .buttonStyle(.plain)
                    .hushPillHoverEffect()
                } else {
                    Button(action: onOpenPermissionGuide) {
                        Text(HushL10n.text(.healthGuideAllow, language: language))
                            .font(theme.typography.caption.weight(.semibold))
                            .foregroundStyle(theme.colors.onAccentText)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 34)
                            .background(Capsule(style: .continuous).fill(theme.colors.accentAmber))
                    }
                    .buttonStyle(.plain)
                    .hushPillHoverEffect()
                }
            }

            if isAuthorizedAndActive {
                HStack(spacing: theme.spacing.md) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(HushL10n.text(.healthMonthlyMinutes, language: language))
                            .font(theme.typography.caption)
                            .foregroundStyle(theme.colors.textMuted)
                        Text(
                            HushLocaleFormatter.formatMinutes(
                                coordinator.monthlySummary.mindfulMinutesThisMonth,
                                locale: locale
                            )
                        )
                        .font(theme.typography.displayTitle)
                        .foregroundStyle(theme.colors.accentAmber)
                    }
                    Spacer()
                    AcousticBadge(text: "Source · Hush", tone: .mist, showsIndicatorDot: true)
                }
                .padding(theme.spacing.sm)
                .acousticRecessedWell()
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: isAuthorizedAndActive)
        .hushPointerHoverEffect(hoverScale: 1.006, cornerRadius: theme.spacing.panelRadius)
    }

    private var statusSubtitle: String {
        switch coordinator.authorizationState {
        case .authorized:
            return coordinator.isSyncEnabled
                ? HushL10n.text(.healthStatusAuthorized, language: language)
                : HushL10n.text(.healthStatusNotRequested, language: language)
        case .notDetermined:
            return HushL10n.text(.healthStatusNotRequested, language: language)
        case .denied:
            return HushL10n.text(.healthStatusDenied, language: language)
        case .unavailable:
            return HushL10n.text(.healthStatusUnavailable, language: language)
        }
    }
}
