import SwiftUI

/// 【职责说明】：「我的声屿」个人数据统计中心主页面（Tab 3），纯声明式渲染概览四宫格、自绘趋势图、声景偏好洞察、历史明细及全局设置抽屉。
/// 【设计模式】：纯表现层容器视图（Pure Presentation View）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)，全部统计与偏好逻辑完全收口在 `ProfileViewModel`。
public struct ProfileView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let viewModel: ProfileViewModel
    private let designFactory: HushDesignFactoryProtocol
    private let embeddedSection: IPadProfileSection

    /// 【业务意图】：装配个人数据统计中心视图。
    /// 【边界条件】：依赖注入 ViewModel 与抽象设计工厂；iPad 宽屏下支持多卡片驾驶舱布局及按分区聚焦。
    /// 【副作用】：无副作用。
    public init(
        viewModel: ProfileViewModel,
        designFactory: HushDesignFactoryProtocol,
        embeddedSection: IPadProfileSection = .allDashboard
    ) {
        self.viewModel = viewModel
        self.designFactory = designFactory
        self.embeddedSection = embeddedSection
    }

    public var body: some View {
        @Bindable var bindableVM = viewModel

        ZStack(alignment: .top) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: theme.spacing.lg) {
                    headerSection

                    switch embeddedSection {
                    case .allDashboard:
                        ProfileOverviewMetricsGrid(overview: viewModel.overview)

                        if layoutMetrics.usesTwoColumnDashboard {
                            focusGrowthEntryCard
                            HStack(alignment: .top, spacing: theme.spacing.md) {
                                yearInReviewEntryCard
                                    .frame(maxWidth: .infinity)
                                helpCenterEntryCard
                                    .frame(maxWidth: .infinity)
                            }
                            HStack(alignment: .top, spacing: theme.spacing.md) {
                                themeCenterEntryCard
                                    .frame(maxWidth: .infinity)
                                achievementEntryCard
                                    .frame(maxWidth: .infinity)
                            }
                            HStack(alignment: .top, spacing: theme.spacing.md) {
                                pdfReportEntryCard
                                    .frame(maxWidth: .infinity)
                                dataManagementEntryCard
                                    .frame(maxWidth: .infinity)
                            }

                            HStack(alignment: .top, spacing: theme.spacing.md) {
                                creatorMembershipEntryCard
                                    .frame(maxWidth: .infinity)
                                if let healthCoord = viewModel.healthSyncCoordinator {
                                    HealthIntegrationCardView(coordinator: healthCoord) {
                                        viewModel.isHealthGuidePresented = true
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                            }

                            HStack(alignment: .top, spacing: theme.spacing.md) {
                                FocusTrendChartCard(
                                    points: viewModel.trendPoints,
                                    selectedRange: viewModel.selectedTrendRange,
                                    onSelectRange: { range in
                                        viewModel.selectTrendRange(range)
                                    }
                                )
                                .frame(maxWidth: .infinity)

                                SoundscapeInsightsCard(insights: viewModel.insights)
                                    .frame(maxWidth: .infinity)
                            }
                        } else {
                            focusGrowthEntryCard
                            yearInReviewEntryCard
                            helpCenterEntryCard
                            pdfReportEntryCard
                            themeCenterEntryCard
                            creatorMembershipEntryCard
                            dataManagementEntryCard
                            if let healthCoord = viewModel.healthSyncCoordinator {
                                HealthIntegrationCardView(coordinator: healthCoord) {
                                    viewModel.isHealthGuidePresented = true
                                }
                            }
                            ProfileOverviewMetricsGrid(overview: viewModel.overview)
                            achievementEntryCard

                            FocusTrendChartCard(
                                points: viewModel.trendPoints,
                                selectedRange: viewModel.selectedTrendRange,
                                onSelectRange: { range in
                                    viewModel.selectTrendRange(range)
                                }
                            )

                            SoundscapeInsightsCard(insights: viewModel.insights)
                        }

                        SessionHistoryListCard(
                            groups: viewModel.historyGroups,
                            onDeleteSession: { id in
                                Task { await viewModel.deleteSession(id: id) }
                            }
                        )

                    case .trendAnalytics:
                        ProfileOverviewMetricsGrid(overview: viewModel.overview)
                        FocusTrendChartCard(
                            points: viewModel.trendPoints,
                            selectedRange: viewModel.selectedTrendRange,
                            onSelectRange: { range in
                                viewModel.selectTrendRange(range)
                            }
                        )

                    case .soundscapeInsights:
                        SoundscapeInsightsCard(insights: viewModel.insights)
                        HStack(alignment: .top, spacing: theme.spacing.md) {
                            themeCenterEntryCard.frame(maxWidth: .infinity)
                            achievementEntryCard.frame(maxWidth: .infinity)
                        }

                    case .sessionArchive:
                        SessionHistoryListCard(
                            groups: viewModel.historyGroups,
                            onDeleteSession: { id in
                                Task { await viewModel.deleteSession(id: id) }
                            }
                        )
                    }
                }
                .padding(.horizontal, theme.spacing.lg)
                .padding(.top, theme.spacing.lg)
                .padding(.bottom, layoutMetrics.bottomClearance(theme: theme))
            }

            if let toast = viewModel.toastMessage {
                AcousticBadge(text: toast, tone: .amber, showsIndicatorDot: true)
                    .padding(.top, theme.spacing.xs)
                    .shadow(color: Color.black.opacity(0.45), radius: 12, y: 6)
                    .allowsHitTesting(false)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82), value: viewModel.toastMessage)
        .task {
            await viewModel.loadProfileData()
        }
        .sheet(isPresented: $bindableVM.isSettingsPresented) {
            SettingsView(viewModel: viewModel)
                .environment(\.hushTheme, theme)
                .preferredColorScheme(theme.preferredColorScheme)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(
            isPresented: $bindableVM.isAchievementGalleryPresented,
            onDismiss: {
                viewModel.handleAchievementGalleryDismissed()
            }
        ) {
            if let galleryVM = viewModel.activeAchievementGalleryViewModel {
                AchievementGalleryView(viewModel: galleryVM)
                    .environment(\.hushTheme, theme)
                    .preferredColorScheme(theme.preferredColorScheme)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
        .sheet(
            isPresented: $bindableVM.isNotificationSettingsPresented,
            onDismiss: {
                viewModel.handleNotificationSettingsDismissed()
            }
        ) {
            if let notifVM = viewModel.activeNotificationSettingsViewModel {
                NotificationSettingsView(viewModel: notifVM)
                    .environment(\.hushTheme, theme)
                    .preferredColorScheme(theme.preferredColorScheme)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
        .sheet(
            isPresented: $bindableVM.isThemeCenterPresented,
            onDismiss: {
                viewModel.handleThemeCenterDismissed()
            }
        ) {
            if let themeVM = viewModel.activeThemeSelectionViewModel {
                ThemeSelectionView(viewModel: themeVM)
                    .environment(\.hushTheme, theme)
                    .environment(\.hushLanguage, language)
                    .preferredColorScheme(theme.preferredColorScheme)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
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
        .sheet(isPresented: $bindableVM.isPurchaseManagementPresented) {
            if let entitlementManager = viewModel.entitlementManager {
                PurchaseManagementView(entitlementManager: entitlementManager) {
                    viewModel.isPurchaseManagementPresented = false
                    viewModel.isPaywallPresented = true
                }
                .environment(\.hushTheme, theme)
                .environment(\.hushLanguage, language)
                .preferredColorScheme(theme.preferredColorScheme)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $bindableVM.isHealthGuidePresented) {
            if let healthCoord = viewModel.healthSyncCoordinator {
                HealthPermissionGuideSheet(coordinator: healthCoord)
                    .environment(\.hushTheme, theme)
                    .environment(\.hushLanguage, language)
                    .preferredColorScheme(theme.preferredColorScheme)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
        .sheet(
            isPresented: $bindableVM.isDataManagementPresented,
            onDismiss: {
                viewModel.handleDataManagementDismissed()
            }
        ) {
            if let dataVM = viewModel.activeDataManagementViewModel {
                DataManagementView(viewModel: dataVM)
                    .environment(\.hushTheme, theme)
                    .environment(\.hushLanguage, language)
                    .preferredColorScheme(theme.preferredColorScheme)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
        .sheet(
            isPresented: $bindableVM.isPDFReportPresented,
            onDismiss: {
                viewModel.handlePDFReportDismissed()
            }
        ) {
            if let reportVM = viewModel.activePDFReportViewModel {
                PDFReportSheetView(viewModel: reportVM)
                    .environment(\.hushTheme, theme)
                    .environment(\.hushLanguage, language)
                    .preferredColorScheme(theme.preferredColorScheme)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
        .sheet(
            isPresented: $bindableVM.isFocusGrowthPresented,
            onDismiss: {
                viewModel.handleFocusGrowthDismissed()
            }
        ) {
            if let growthVM = viewModel.activeFocusGrowthViewModel {
                FocusGrowthHubView(viewModel: growthVM, showsDismissButton: true)
                    .environment(\.hushTheme, theme)
                    .environment(\.hushLanguage, language)
                    .preferredColorScheme(theme.preferredColorScheme)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $bindableVM.isWeeklyInsightPresented) {
            if let insight = viewModel.weeklyInsightReport {
                PersonalWeeklyInsightView(report: insight) {
                    viewModel.isWeeklyInsightPresented = false
                    viewModel.presentPDFReport()
                }
                .environment(\.hushTheme, theme)
                .environment(\.hushLanguage, language)
                .preferredColorScheme(theme.preferredColorScheme)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
        }
        .fullScreenCover(
            isPresented: $bindableVM.isYearInReviewPresented,
            onDismiss: { viewModel.handleYearInReviewDismissed() }
        ) {
            if let yearVM = viewModel.activeYearInReviewViewModel {
                YearInReviewView(
                    viewModel: yearVM,
                    showsDismissButton: true,
                    onOpenHelp: {
                        viewModel.handleYearInReviewDismissed()
                        viewModel.presentHelpCenter(anchor: .yearInReview)
                    }
                )
                .environment(\.hushTheme, theme)
                .environment(\.hushLanguage, language)
                .preferredColorScheme(theme.preferredColorScheme)
            }
        }
        .sheet(
            isPresented: $bindableVM.isHelpCenterPresented,
            onDismiss: { viewModel.handleHelpCenterDismissed() }
        ) {
            if let helpVM = viewModel.activeHelpCenterViewModel {
                HelpCenterView(viewModel: helpVM, showsDismissButton: true)
                    .environment(\.hushTheme, theme)
                    .environment(\.hushLanguage, language)
                    .preferredColorScheme(theme.preferredColorScheme)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
    }

    private var yearInReviewEntryCard: some View {
        Button {
            viewModel.presentYearInReview()
        } label: {
            HStack(spacing: theme.spacing.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(theme.colors.accentAmber.opacity(0.16))
                        .frame(width: 40, height: 40)
                    Image(systemName: "sparkles")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(theme.colors.accentAmber)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(HushL10n.text(.yearInReviewTitle, language: language))
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text(HushL10n.text(.yearInReviewSubtitle, language: language))
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.colors.textMuted)
            }
            .padding(theme.spacing.md)
            .acousticPanel(isHighlighted: false)
            .hushPointerHoverEffect(hoverScale: 1.006, cornerRadius: theme.spacing.panelRadius)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("hush.profile.yearInReviewEntry")
    }

    private var helpCenterEntryCard: some View {
        Button {
            viewModel.presentHelpCenter(anchor: nil)
        } label: {
            HStack(spacing: theme.spacing.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(theme.colors.accentMist.opacity(0.16))
                        .frame(width: 40, height: 40)
                    Image(systemName: "questionmark.circle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(theme.colors.accentMist)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(HushL10n.text(.helpCenterTitle, language: language))
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text(HushL10n.text(.helpCenterSubtitle, language: language))
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.colors.textMuted)
            }
            .padding(theme.spacing.md)
            .acousticPanel(isHighlighted: false)
            .hushPointerHoverEffect(hoverScale: 1.006, cornerRadius: theme.spacing.panelRadius)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("hush.profile.helpCenterEntry")
    }

    private var focusGrowthEntryCard: some View {
        let isEn = language.effectiveLanguage() == .en
        let score = viewModel.focusScoreBreakdown.overallScore
        let tier = viewModel.growthSnapshot.currentTier

        return VStack(spacing: theme.spacing.sm) {
            Button {
                viewModel.presentFocusGrowth()
            } label: {
                HStack(spacing: theme.spacing.md) {
                    GrowthRankBadgeCanvas(tier: tier, isUnlocked: true, size: 52)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(HushL10n.text(.growthHubTitle, language: language))
                                .font(theme.typography.sectionTitle)
                                .foregroundStyle(theme.colors.textPrimary)
                            AcousticBadge(
                                text: "Lv.\(tier.level) · \(score)\(isEn ? "pt" : "分")",
                                tone: .amber,
                                showsIndicatorDot: true
                            )
                        }
                        Text("\(tier.title(isEnglish: isEn)) · \(viewModel.growthSnapshot.totalXP) XP")
                            .font(theme.typography.caption)
                            .foregroundStyle(theme.colors.accentMist)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.colors.textMuted)
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("hush.profile.focusGrowthEntry")

            HStack {
                Text(
                    isEn
                    ? "Score \(score)/100 · \(viewModel.focusScoreBreakdown.grade.displayTitle(isEnglish: true))"
                    : "专注评分 \(score)/100 · \(viewModel.focusScoreBreakdown.grade.displayTitle(isEnglish: false))"
                )
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)

                Spacer()

                Button {
                    viewModel.presentWeeklyInsight(isEnglish: isEn)
                } label: {
                    Text(isEn ? "Weekly Insight →" : "本周洞察 →")
                        .font(theme.typography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.accentAmber)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("hush.profile.weeklyInsightButton")
            }
            .padding(.top, 2)
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: score >= 68)
        .hushPointerHoverEffect(hoverScale: 1.006, cornerRadius: theme.spacing.panelRadius)
    }

    private var pdfReportEntryCard: some View {
        let isEn = language.effectiveLanguage() == .en
        return Button {
            viewModel.presentPDFReport()
        } label: {
            HStack(spacing: theme.spacing.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(theme.colors.accentAmber.opacity(0.16))
                        .frame(width: 40, height: 40)
                    Image(systemName: "doc.richtext.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(theme.colors.accentAmber)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(isEn ? "PDF Focus & Healing Report" : "专注与疗愈 PDF 周期报告")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text(isEn ? "3-page vector A4 summary · Charts, badges, print & share" : "手写矢量三页 A4 周报/月报 · 支持分享、存盘与系统打印")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.colors.textMuted)
            }
            .padding(theme.spacing.md)
            .acousticPanel(isHighlighted: false)
            .hushPointerHoverEffect(hoverScale: 1.006, cornerRadius: theme.spacing.panelRadius)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(HushAccessibilityID.Profile.openPDFReportButton)
    }

    private var dataManagementEntryCard: some View {
        Button {
            viewModel.presentDataManagement()
        } label: {
            HStack(spacing: theme.spacing.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(theme.colors.accentMist.opacity(0.15))
                        .frame(width: 40, height: 40)
                    Image(systemName: "externaldrive.badge.icloud")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(theme.colors.accentMist)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(HushL10n.text(.dataManagementTitle, language: language))
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text(HushL10n.text(.dataManagementSubtitle, language: language))
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.colors.textMuted)
            }
            .padding(theme.spacing.md)
            .acousticPanel(isHighlighted: false)
            .hushPointerHoverEffect(hoverScale: 1.006, cornerRadius: theme.spacing.panelRadius)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(HushAccessibilityID.Profile.openDataManagementButton)
    }

    @ViewBuilder
    private var creatorMembershipEntryCard: some View {
        if let entitlementManager = viewModel.entitlementManager {
            let unlocked = entitlementManager.isCreatorUnlocked
            Button {
                if unlocked {
                    viewModel.isPurchaseManagementPresented = true
                } else {
                    viewModel.isPaywallPresented = true
                }
            } label: {
                HStack(spacing: theme.spacing.md) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(theme.colors.accentAmber.opacity(0.15))
                            .frame(width: 40, height: 40)
                        Image(systemName: unlocked ? "checkmark.seal.fill" : "sparkles")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(theme.colors.accentAmber)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(
                            unlocked
                            ? HushL10n.text(.purchasesTierCreator, language: language)
                            : HushL10n.text(.paywallTitle, language: language)
                        )
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)

                        Text(
                            unlocked
                            ? HushL10n.text(.purchasesTitle, language: language)
                            : HushL10n.text(.paywallPlanLifetimeBadge, language: language)
                        )
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.accentMist)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.colors.textMuted)
                }
                .padding(theme.spacing.md)
                .acousticPanel(isHighlighted: unlocked)
                .hushPointerHoverEffect(hoverScale: 1.006, cornerRadius: theme.spacing.panelRadius)
            }
            .buttonStyle(.plain)
        }
    }

    /// 【业务意图】：渲染顶部眉标、标题、连胜小铭牌及「全局设置」入口按钮。
    /// 【边界条件】：设置按钮保证足够点击热区与语义可访问性。
    /// 【副作用】：点击设置按钮开启 `SettingsView` 模态抽屉。
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: theme.spacing.xs) {
            HStack(alignment: .center) {
                Text("SANCTUARY · ARCHIVE")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Spacer()
                Button {
                    viewModel.presentNotificationSettings()
                } label: {
                    Image(systemName: viewModel.preferences.resolvedNotificationConfig.isMasterEnabled ? "bell.badge.fill" : "bell")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(
                            viewModel.preferences.resolvedNotificationConfig.isMasterEnabled
                            ? theme.colors.accentAmber
                            : theme.colors.textPrimary
                        )
                        .frame(width: 34, height: 34)
                        .background {
                            Circle()
                                .fill(theme.colors.surfacePrimary)
                                .overlay {
                                    Circle()
                                        .strokeBorder(theme.colors.borderSubtle, lineWidth: theme.spacing.hairlineWidth)
                                }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("智能通知与提醒设置")

                Button {
                    viewModel.isSettingsPresented = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 12, weight: .semibold))
                        Text(HushL10n.text(.profileSettingsButton, language: language))
                            .font(theme.typography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(theme.colors.textPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background {
                        Capsule(style: .continuous)
                            .fill(theme.colors.surfacePrimary)
                            .overlay {
                                Capsule(style: .continuous)
                                    .strokeBorder(theme.colors.borderSubtle, lineWidth: theme.spacing.hairlineWidth)
                            }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("打开全局设置")
            }

            HStack(alignment: .firstTextBaseline) {
                Text("我的声屿")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                AcousticBadge(
                    text: viewModel.overview.currentStreakDays > 0
                        ? "连胜 \(viewModel.overview.currentStreakDays) 天"
                        : "本地加密存档",
                    tone: viewModel.overview.currentStreakDays > 0 ? .amber : .neutral,
                    showsIndicatorDot: true
                )
            }
        }
    }

    /// 【业务意图】：渲染「视觉主题中心」快捷入口卡片，显示当前生效主题名称、极性及实时调色盘圆点。
    /// 【边界条件】：始终点击直达主题实时预览与切换页。
    /// 【副作用】：触发 `viewModel.presentThemeCenter()`。
    private var themeCenterEntryCard: some View {
        let paletteDots = [
            theme.colors.canvasDeep,
            theme.colors.surfacePrimary,
            theme.colors.accentAmber,
            theme.colors.accentMist
        ]

        return Button {
            viewModel.presentThemeCenter()
        } label: {
            HStack(spacing: theme.spacing.md) {
                HStack(spacing: -4) {
                    ForEach(paletteDots.indices, id: \.self) { index in
                        Circle()
                            .fill(paletteDots[index])
                            .frame(width: 22, height: 22)
                            .overlay {
                                Circle()
                                    .strokeBorder(theme.colors.borderSubtle, lineWidth: 1)
                            }
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("视觉主题 · \(theme.name)")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text("\(theme.themeID.englishSubtitle) · 切换 4 套质感视觉与零件形态")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.accentMist)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.colors.textMuted)
            }
            .padding(theme.spacing.md)
            .acousticPanel(isHighlighted: false)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("视觉主题与外观，当前 \(theme.name)")
        .accessibilityIdentifier(HushAccessibilityID.Profile.openThemePickerButton)
    }

    /// 【业务意图】：渲染「成就收藏馆」入口面板卡片，展示已解锁数与前 3 枚程序化徽章预览。
    /// 【边界条件】：点击直接展开全量 24 枚徽章收藏馆弹窗。
    /// 【副作用】：纯视图拼装与点击响应。
    private var achievementEntryCard: some View {
        Button {
            viewModel.presentAchievementGallery()
        } label: {
            HStack(spacing: theme.spacing.md) {
                HStack(spacing: -10) {
                    ForEach(viewModel.previewAchievementSnapshots) { snap in
                        ProceduralAchievementBadgeView(
                            definition: snap.definition,
                            isUnlocked: snap.isUnlocked,
                            progressRatio: snap.progressRatio,
                            size: 40
                        )
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("成就收藏馆")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text("已点亮 \(viewModel.unlockedAchievementsCount) / \(viewModel.totalAchievementsCount) 枚印记")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.accentAmber)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.colors.textMuted)
            }
            .padding(theme.spacing.md)
            .acousticPanel(isHighlighted: viewModel.unlockedAchievementsCount > 0)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("打开成就收藏馆，已解锁 \(viewModel.unlockedAchievementsCount) 枚，共 \(viewModel.totalAchievementsCount) 枚")
    }
}
