import SwiftUI

/// 【职责说明】：创作者版升级付费墙页面（Paywall），基于「夜幕声屿」等全 4 套主题与 iPad 双栏自适应设计，展示核心解锁权益、一次性永恒包与年度试用订阅方案、恢复购买与合规条款入口。
/// 【设计模式】：纯表现层商业变现引导视图（Presentational Paywall Sheet）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题动态适配与「温和不强制打扰免费体验」原则。
public struct HushPaywallView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.dismiss) private var dismiss

    private let entitlementManager: StoreEntitlementManager
    private let onOpenTermsOrPrivacy: () -> Void

    @State private var selectedProductID: HushProductID = .creatorLifetime

    /// 【业务意图】：装配创作者付费墙视图并绑定实时购买状态机。
    /// 【边界条件】：未解锁用户与已购用户均可安全查看，购买成功后显示友好确认提示并允许一键关闭。
    /// 【副作用】：发起 App Store 商品查询或购买恢复任务。
    public init(
        entitlementManager: StoreEntitlementManager,
        onOpenTermsOrPrivacy: @escaping () -> Void = {}
    ) {
        self.entitlementManager = entitlementManager
        self.onOpenTermsOrPrivacy = onOpenTermsOrPrivacy
    }

    public var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                headerSection

                if layoutMetrics.containerWidth >= 700 {
                    HStack(alignment: .top, spacing: theme.spacing.lg) {
                        benefitsGrid
                            .frame(maxWidth: .infinity)
                        purchaseColumn
                            .frame(maxWidth: .infinity)
                    }
                } else {
                    benefitsGrid
                    purchaseColumn
                }
            }
            .padding(theme.spacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
        .task {
            await entitlementManager.refreshProducts()
        }
        .onDisappear {
            entitlementManager.clearTransientFeedback()
        }
    }

    private var headerSection: some View {
        HStack(alignment: .top, spacing: theme.spacing.md) {
            VStack(alignment: .leading, spacing: 6) {
                Text(HushL10n.text(.paywallEyebrow, language: language))
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)

                Text(HushL10n.text(.paywallTitle, language: language))
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)

                Text(HushL10n.text(.paywallSubtitle, language: language))
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.colors.textSecondary)
                    .frame(width: 40, height: 40)
                    .acousticRecessedWell()
            }
            .buttonStyle(.plain)
            .hushPillHoverEffect()
            .accessibilityLabel(HushL10n.text(.commonClose, language: language))
        }
    }

    private var benefitsGrid: some View {
        let items: [(String, HushStringKey, HushStringKey)] = [
            ("tuningfork", .paywallBenefit1Title, .paywallBenefit1Desc),
            ("waveform.badge.plus", .paywallBenefit2Title, .paywallBenefit2Desc),
            ("sparkles", .paywallBenefit3Title, .paywallBenefit3Desc),
            ("paintpalette.fill", .paywallBenefit4Title, .paywallBenefit4Desc)
        ]

        return VStack(alignment: .leading, spacing: theme.spacing.sm) {
            ForEach(items.indices, id: \.self) { idx in
                let item = items[idx]
                HStack(alignment: .top, spacing: theme.spacing.md) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(theme.colors.accentAmber.opacity(0.15))
                            .frame(width: 40, height: 40)
                        Image(systemName: item.0)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(theme.colors.accentAmber)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(HushL10n.text(item.1, language: language))
                            .font(theme.typography.sectionTitle)
                            .foregroundStyle(theme.colors.textPrimary)
                        Text(HushL10n.text(item.2, language: language))
                            .font(theme.typography.caption)
                            .foregroundStyle(theme.colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(theme.spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .acousticPanel(isHighlighted: false)
            }
        }
    }

    private var purchaseColumn: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            ForEach(entitlementManager.products) { descriptor in
                planCard(descriptor)
            }

            if let messageKey = entitlementManager.statusMessageKey {
                AcousticBadge(
                    text: HushL10n.text(messageKey, language: language),
                    tone: entitlementManager.isCreatorUnlocked ? .amber : .mist,
                    showsIndicatorDot: true
                )
            }

            Button {
                Task {
                    let result = await entitlementManager.purchase(selectedProductID)
                    if case .purchased = result {
                        try? await Task.sleep(for: .seconds(0.9))
                        dismiss()
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    if entitlementManager.isTransacting {
                        ProgressView()
                            .tint(theme.colors.onAccentText)
                    } else {
                        Image(systemName: entitlementManager.isCreatorUnlocked ? "checkmark.seal.fill" : "sparkles")
                    }
                    Text(
                        entitlementManager.isTransacting
                        ? HushL10n.text(.paywallCtaLoading, language: language)
                        : HushL10n.text(.paywallCtaPurchase, language: language)
                    )
                    .font(theme.typography.sectionTitle)
                }
                .foregroundStyle(theme.colors.onAccentText)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 52)
                .background {
                    RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                        .fill(theme.colors.accentAmber)
                        .shadow(color: theme.colors.accentAmber.opacity(0.28), radius: 10, y: 4)
                }
            }
            .buttonStyle(.plain)
            .disabled(entitlementManager.isTransacting || entitlementManager.isCreatorUnlocked)
            .hushPillHoverEffect()

            HStack(spacing: theme.spacing.md) {
                Button {
                    Task { await entitlementManager.restorePurchases() }
                } label: {
                    Text(HushL10n.text(.paywallCtaRestore, language: language))
                        .font(theme.typography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.accentMist)
                }
                .buttonStyle(.plain)
                .disabled(entitlementManager.isTransacting)

                Spacer()

                Button {
                    onOpenTermsOrPrivacy()
                } label: {
                    Text("\(HushL10n.text(.paywallLegalTerms, language: language)) · \(HushL10n.text(.paywallLegalPrivacy, language: language))")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 4)
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: true)
    }

    private func planCard(_ descriptor: HushProductDescriptor) -> some View {
        let isSelected = descriptor.productID == selectedProductID
        let badgeKey: HushStringKey = descriptor.isSubscription ? .paywallPlanAnnualBadge : .paywallPlanLifetimeBadge

        return Button {
            selectedProductID = descriptor.productID
        } label: {
            HStack(alignment: .center, spacing: theme.spacing.sm) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(isSelected ? theme.colors.accentAmber : theme.colors.textMuted)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(descriptor.localizedTitle(language: language))
                            .font(theme.typography.sectionTitle)
                            .foregroundStyle(theme.colors.textPrimary)
                        Text(HushL10n.text(badgeKey, language: language))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(theme.colors.onAccentText)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule(style: .continuous).fill(isSelected ? theme.colors.accentAmber : theme.colors.accentMist))
                    }
                    Text(descriptor.localizedSubtitle(language: language))
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 6)

                Text(descriptor.formattedPrice)
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(isSelected ? theme.colors.accentAmber : theme.colors.textPrimary)
            }
            .padding(theme.spacing.md)
            .acousticRecessedWell()
            .overlay {
                RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                    .strokeBorder(isSelected ? theme.colors.accentAmber : theme.colors.borderSubtle, lineWidth: isSelected ? 1.6 : 1)
            }
        }
        .buttonStyle(.plain)
        .hushPointerHoverEffect(hoverScale: 1.008, cornerRadius: theme.spacing.wellRadius)
    }
}
