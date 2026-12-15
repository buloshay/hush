import StoreKit
import SwiftUI

/// 【职责说明】：App 内「已购内容管理」中心视图，呈现当前会员等级、已解锁产品凭证、离线缓存标记、恢复购买与系统订阅管理入口。
/// 【设计模式】：纯表现层账户权益管理页面（Purchase Management View）。
/// 【设计原则】：遵循单一职责原则(SRP)与四主题动态适配原则。
public struct PurchaseManagementView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    private let entitlementManager: StoreEntitlementManager
    private let showsCloseButton: Bool
    private let onRequestUpgrade: () -> Void

    @State private var showManageSubscriptionSheet: Bool = false

    /// 【业务意图】：构建应用内已购权益与恢复入口页面。
    /// 【边界条件】：兼容弹窗展示与设置页嵌入导航。
    /// 【副作用】：点击管理订阅可调起 StoreKit 系统订阅管理 Sheet。
    public init(
        entitlementManager: StoreEntitlementManager,
        showsCloseButton: Bool = true,
        onRequestUpgrade: @escaping () -> Void = {}
    ) {
        self.entitlementManager = entitlementManager
        self.showsCloseButton = showsCloseButton
        self.onRequestUpgrade = onRequestUpgrade
    }

    public var body: some View {
        let snapshot = entitlementManager.entitlementSnapshot

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                headerSection
                statusCard(snapshot)
                actionsSection
            }
            .padding(theme.spacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
        .manageSubscriptionsSheet(isPresented: $showManageSubscriptionSheet)
    }

    private var headerSection: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(HushL10n.text(.purchasesEyebrow, language: language))
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Text(HushL10n.text(.purchasesTitle, language: language))
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
            }
            Spacer()
            if showsCloseButton {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.colors.textSecondary)
                        .frame(width: 38, height: 38)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                .hushPillHoverEffect()
                .accessibilityLabel(HushL10n.text(.commonClose, language: language))
            }
        }
    }

    private func statusCard(_ snapshot: HushEntitlementSnapshot) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack {
                AcousticBadge(
                    text: snapshot.tier.isCreatorUnlocked
                        ? HushL10n.text(.purchasesTierCreator, language: language)
                        : HushL10n.text(.purchasesTierFree, language: language),
                    tone: snapshot.tier.isCreatorUnlocked ? .amber : .neutral,
                    showsIndicatorDot: true
                )
                Spacer()
                if snapshot.isFromOfflineCache {
                    Text("CACHE")
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(theme.colors.textMuted)
                }
            }

            if snapshot.ownedProductIDs.isEmpty {
                Text(HushL10n.text(.purchasesUpgradePrompt, language: language))
                    .font(theme.typography.body)
                    .foregroundStyle(theme.colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(snapshot.ownedProductIDs) { owned in
                    HStack(spacing: theme.spacing.sm) {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(theme.colors.accentAmber)
                        Text(
                            owned == .creatorLifetime
                            ? HushL10n.text(.purchasesLifetimeActive, language: language)
                            : HushL10n.text(.purchasesAnnualActive, language: language)
                        )
                        .font(theme.typography.body.weight(.semibold))
                        .foregroundStyle(theme.colors.textPrimary)
                    }
                    .padding(theme.spacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .acousticRecessedWell()
                }
            }

            Text(HushL10n.text(.purchasesOfflineNotice, language: language))
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textMuted)
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: snapshot.tier.isCreatorUnlocked)
    }

    private var actionsSection: some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            if !entitlementManager.isCreatorUnlocked {
                Button(action: onRequestUpgrade) {
                    HStack {
                        Image(systemName: "sparkles")
                        Text(HushL10n.text(.paywallTitle, language: language))
                            .font(theme.typography.sectionTitle)
                    }
                    .foregroundStyle(theme.colors.onAccentText)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous).fill(theme.colors.accentAmber))
                }
                .buttonStyle(.plain)
                .hushPillHoverEffect()
            }

            Button {
                Task { await entitlementManager.restorePurchases() }
            } label: {
                HStack {
                    Image(systemName: "arrow.clockwise.circle")
                        .foregroundStyle(theme.colors.accentMist)
                    Text(HushL10n.text(.paywallCtaRestore, language: language))
                        .font(theme.typography.body.weight(.semibold))
                        .foregroundStyle(theme.colors.textPrimary)
                    Spacer()
                }
                .padding(theme.spacing.md)
                .acousticRecessedWell()
            }
            .buttonStyle(.plain)
            .hushPillHoverEffect()

            if entitlementManager.entitlementSnapshot.ownedProductIDs.contains(.sanctuaryAnnual) {
                Button {
                    showManageSubscriptionSheet = true
                } label: {
                    HStack {
                        Image(systemName: "creditcard")
                            .foregroundStyle(theme.colors.accentAmber)
                        Text(HushL10n.text(.purchasesManageSubscription, language: language))
                            .font(theme.typography.body)
                            .foregroundStyle(theme.colors.textPrimary)
                        Spacer()
                    }
                    .padding(theme.spacing.md)
                    .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                .hushPillHoverEffect()
            }

            if let messageKey = entitlementManager.statusMessageKey {
                Text(HushL10n.text(messageKey, language: language))
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.accentAmber)
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }
}
