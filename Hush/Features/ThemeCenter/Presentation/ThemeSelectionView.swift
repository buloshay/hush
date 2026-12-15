import SwiftUI

/// 【职责说明】：视觉主题中心主页面，陈列全套官方主题的交互式实时缩略预览卡、提供零重启瞬切与桌面 AppIcon 同步切换选项。
/// 【设计模式】：表现层容器视图（Presentation Container View）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)，一切主题状态调度委托给 `ThemeSelectionViewModel`。
public struct ThemeSelectionView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let viewModel: ThemeSelectionViewModel
    private let showsCloseButton: Bool

    /// 【业务意图】：装配主题中心页面并绑定 `ThemeSelectionViewModel`。
    /// 【边界条件】：内嵌于设置导航栈时可将 `showsCloseButton` 设为 `false`，由外层返回键负责退栈。
    /// 【副作用】：纯 SwiftUI 声明式视图渲染。
    public init(
        viewModel: ThemeSelectionViewModel,
        showsCloseButton: Bool = true
    ) {
        self.viewModel = viewModel
        self.showsCloseButton = showsCloseButton
    }

    public var body: some View {
        @Bindable var bindableVM = viewModel

        ZStack(alignment: .top) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: theme.spacing.lg) {
                    headerSection
                    accentVariantSection
                    appIconSyncSection

                    let gridColumns = Array(
                        repeating: GridItem(.flexible(), spacing: theme.spacing.md),
                        count: layoutMetrics.themeCardColumns
                    )

                    LazyVGrid(columns: gridColumns, alignment: .leading, spacing: theme.spacing.md) {
                        ForEach(viewModel.availableThemes) { candidate in
                            ThemeLivePreviewCard(
                                candidate: candidate,
                                isSelected: candidate.id == viewModel.selectedThemeID
                            ) {
                                Task {
                                    await viewModel.selectTheme(id: candidate.id)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, theme.spacing.lg)
                .padding(.top, theme.spacing.lg)
                .padding(.bottom, theme.spacing.xl)
            }
            .accessibilityIdentifier("hush.theme.scrollView")

            if let toast = viewModel.statusMessage {
                AcousticBadge(text: toast, tone: .amber, showsIndicatorDot: true)
                    .padding(.top, theme.spacing.xs)
                    .shadow(color: theme.colors.shadowColor, radius: 10, y: 4)
                    .allowsHitTesting(false)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
        .animation(reduceMotion ? nil : theme.motion.interactiveSpring, value: viewModel.selectedThemeID)
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82), value: viewModel.statusMessage)
        .sheet(isPresented: $bindableVM.isPaywallPresented) {
            if let entitlementManager = viewModel.entitlementManager {
                HushPaywallView(entitlementManager: entitlementManager)
                    .environment(\.hushTheme, theme)
                    .environment(\.hushLanguage, language)
                    .preferredColorScheme(theme.preferredColorScheme)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
    }

    private var accentVariantSection: some View {
        let isSignature = viewModel.accentVariant == .creatorSignature
        return HStack(spacing: theme.spacing.md) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(HushL10n.text(.themeVariantTitle, language: language))
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    if !viewModel.isCreatorAccentUnlocked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.colors.accentAmber)
                    }
                }
                Text(HushL10n.text(.themeVariantSubtitle, language: language))
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            AcousticToggleSwitch(
                isOn: isSignature,
                accessibilityLabel: HushL10n.text(.themeVariantTitle, language: language)
            ) {
                Task {
                    await viewModel.selectAccentVariant(isSignature ? .standard : .creatorSignature)
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: isSignature)
    }

    /// 【业务意图】：渲染页面眉标、大标题、当前生效主题描述与可选关闭按钮。
    /// 【边界条件】：无特殊限制。
    /// 【副作用】：点击关闭触发系统 `dismiss`。
    private var headerSection: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("VISUAL ATELIER")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Text("视觉主题中心")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Text("四套完整设计系统，包含独立调色板、材质纹理与推子/开关零件形态，切换即刻全端生效。")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 10)

            if showsCloseButton {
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
                .accessibilityLabel("关闭视觉主题中心")
                .accessibilityIdentifier("hush.theme.close")
            }
        }
    }

    /// 【业务意图】：控制切换视觉主题时是否同步替换主屏幕应用图标（Alternate AppIcon）。
    /// 【边界条件】：不支持多图标的运行环境给出温和说明并安全降级。
    /// 【副作用】：触发 `viewModel.toggleSyncAppIcon()`。
    private var appIconSyncSection: some View {
        HStack(spacing: theme.spacing.md) {
            VStack(alignment: .leading, spacing: 3) {
                Text("桌面图标联动切换")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Text(
                    viewModel.supportsAlternateIcons
                    ? "开启后切换主题将同步更新主屏幕对应质感应用图标"
                    : "当前运行环境暂不支持备选图标，切换主题时自动安全降级"
                )
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            AcousticToggleSwitch(
                isOn: viewModel.syncAppIconEnabled,
                accessibilityLabel: "桌面图标联动切换开关"
            ) {
                Task {
                    await viewModel.toggleSyncAppIcon()
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }
}
