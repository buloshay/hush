import SwiftUI

/// 【职责说明】：Apple 健康数据授权前的情境引导页面，清晰说明写入种类（正念分钟 / 卧床时间）、纯本地隐私承诺与拒绝降级保障。
/// 【设计模式】：纯表现层授权引导抽屉（Pre-Permission Guide Sheet）。
/// 【设计原则】：遵循单一职责原则(SRP)与透明度优先隐私原则。
public struct HealthPermissionGuideSheet: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.dismiss) private var dismiss

    private let coordinator: HealthSyncCoordinator

    /// 【业务意图】：构建绑定健康同步协调器的授权引导抽屉。
    /// 【边界条件】：用户允许或拒绝均能安全关闭，拒绝后仍维持全量离线统计体验。
    /// 【副作用】：触发 `coordinator.requestAuthorizationAndEnable()`。
    public init(coordinator: HealthSyncCoordinator) {
        self.coordinator = coordinator
    }

    public var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                HStack {
                    AcousticBadge(
                        text: HushL10n.text(.healthEyebrow, language: language),
                        tone: .mist,
                        showsIndicatorDot: true
                    )
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(theme.colors.textSecondary)
                            .frame(width: 36, height: 36)
                            .acousticRecessedWell()
                    }
                    .buttonStyle(.plain)
                    .hushPillHoverEffect()
                    .accessibilityLabel(HushL10n.text(.commonClose, language: language))
                }

                VStack(alignment: .leading, spacing: theme.spacing.sm) {
                    Image(systemName: "heart.text.square.fill")
                        .font(.system(size: 42))
                        .foregroundStyle(theme.colors.accentMist)

                    Text(HushL10n.text(.healthGuideTitle, language: language))
                        .font(theme.typography.displayTitle)
                        .foregroundStyle(theme.colors.textPrimary)

                    Text(HushL10n.text(.healthGuideBody, language: language))
                        .font(theme.typography.body)
                        .foregroundStyle(theme.colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(spacing: theme.spacing.sm) {
                    Button {
                        Task {
                            _ = await coordinator.requestAuthorizationAndEnable()
                            dismiss()
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if coordinator.isWorking {
                                ProgressView()
                                    .tint(theme.colors.onAccentText)
                            } else {
                                Image(systemName: "checkmark.shield.fill")
                            }
                            Text(HushL10n.text(.healthGuideAllow, language: language))
                                .font(theme.typography.sectionTitle)
                        }
                        .foregroundStyle(theme.colors.onAccentText)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 50)
                        .background(RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous).fill(theme.colors.accentAmber))
                    }
                    .buttonStyle(.plain)
                    .disabled(coordinator.isWorking)
                    .hushPillHoverEffect()

                    Button {
                        dismiss()
                    } label: {
                        Text(HushL10n.text(.healthGuideLater, language: language))
                            .font(theme.typography.caption.weight(.semibold))
                            .foregroundStyle(theme.colors.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 44)
                            .acousticRecessedWell()
                    }
                    .buttonStyle(.plain)
                    .hushPillHoverEffect()
                }
            }
            .padding(theme.spacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
    }
}
