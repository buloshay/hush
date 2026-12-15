import SwiftUI

/// 【职责说明】：独立「成就收藏馆」页面，展示 24 枚程序化矢量徽章（已点亮辉煌印记与未解锁玄武岩剪影）、总解锁进度条与详情条件弹出卡片。
/// 【设计模式】：纯表现层展示视图（Pure Presentational Gallery Sheet）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)。
public struct AchievementGalleryView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.dismiss) private var dismiss

    private let viewModel: AchievementGalleryViewModel
    private let showsCloseButton: Bool

    /// 【业务意图】：装配成就收藏馆界面。
    /// 【边界条件】：在 iPhone 双列、iPad 3~4 列多栏自适应网格呈现。
    /// 【副作用】：呈现时刷新最新成就评估。
    public init(viewModel: AchievementGalleryViewModel, showsCloseButton: Bool = true) {
        self.viewModel = viewModel
        self.showsCloseButton = showsCloseButton
    }

    public var body: some View {
        @Bindable var bindableVM = viewModel

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                headerBar
                summaryProgressCard
                growthRankEmblemsCard
                seasonalBadgesCard
                categoryFilterBar
                badgeGrid
            }
            .padding(theme.spacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
        .task {
            await viewModel.refresh()
        }
        .sheet(item: $bindableVM.inspectingSnapshot) { snap in
            badgeDetailSheet(snap)
                .environment(\.hushTheme, theme)
                .preferredColorScheme(theme.preferredColorScheme)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
    }

    private var headerBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text("ACHIEVEMENTS · SANCTUARY")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentAmber)
                    .tracking(1.6)
                Text(HushL10n.text(.profileAchievementsEntry, language: language))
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
                        .frame(width: 44, height: 44)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                .hushPillHoverEffect()
                .accessibilityLabel("关闭成就收藏馆")
            }
        }
    }

    private var summaryProgressCard: some View {
        let pct = Int((viewModel.completionRatio * 100).rounded())

        return VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack {
                Text("已点亮印记")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                Text("\(viewModel.unlockedCount) / \(viewModel.totalCount) 枚（\(pct)%）")
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(theme.colors.accentAmber)
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(theme.colors.surfaceRecessed)
                        .frame(height: 8)
                    Capsule(style: .continuous)
                        .fill(theme.colors.accentAmber)
                        .frame(width: max(viewModel.unlockedCount > 0 ? 10 : 0, proxy.size.width * viewModel.completionRatio), height: 8)
                }
            }
            .frame(height: 8)

            Text("每一次专注深潜、完整呼吸引导、声景创造或每日疗愈打卡都会悄悄雕琢这些数字。")
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private var growthRankEmblemsCard: some View {
        let isEn = language.effectiveLanguage() == .en
        let currentXP = viewModel.growthSnapshot?.totalXP ?? 0
        let currentLevel = viewModel.growthSnapshot?.currentTier.level ?? 1

        return VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack {
                Text(isEn ? "GROWTH RANK EMBLEMS · LV.1–LV.10" : "成长段位徽章 · Lv.1–Lv.10")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                Spacer()
                Text("Lv.\(currentLevel) · \(currentXP) XP")
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(theme.colors.accentAmber)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: theme.spacing.sm) {
                    ForEach(GrowthRankTier.allCases) { tier in
                        let unlocked = currentXP >= tier.requiredXP
                        VStack(spacing: 5) {
                            GrowthRankBadgeCanvas(tier: tier, isUnlocked: unlocked, size: 58)
                            Text(tier.title(isEnglish: isEn))
                                .font(theme.typography.caption.weight(unlocked ? .semibold : .regular))
                                .foregroundStyle(unlocked ? theme.colors.textPrimary : theme.colors.textMuted)
                                .lineLimit(1)
                            Text("Lv.\(tier.level)")
                                .font(theme.typography.telemetryMono)
                                .foregroundStyle(unlocked ? theme.colors.accentAmber : theme.colors.textMuted)
                        }
                        .frame(width: 92)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 6)
                        .acousticRecessedWell()
                    }
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private var seasonalBadgesCard: some View {
        let isEn = language.effectiveLanguage() == .en
        let list = viewModel.seasonalProgresses

        return Group {
            if !list.isEmpty {
                VStack(alignment: .leading, spacing: theme.spacing.sm) {
                    HStack {
                        Text(isEn ? "SEASONAL JOURNEY BADGES · 4 SEASONS" : "四时限定成就 · 应季印记")
                            .font(theme.typography.eyebrow)
                            .foregroundStyle(theme.colors.accentBotanical)
                        Spacer()
                        Text("\(list.filter(\.isUnlocked).count) / \(list.count)")
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(theme.colors.accentAmber)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: theme.spacing.sm) {
                            ForEach(list) { prog in
                                VStack(spacing: 5) {
                                    Image(systemName: prog.definition.symbolName)
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundStyle(prog.isUnlocked ? theme.colors.accentAmber : theme.colors.textMuted)
                                        .frame(width: 44, height: 44)
                                        .background(
                                            Circle().fill(prog.isUnlocked ? theme.colors.accentAmber.opacity(0.16) : theme.colors.surfacePrimary)
                                        )
                                    Text(prog.definition.title.localized(for: language))
                                        .font(theme.typography.caption.weight(prog.isUnlocked ? .semibold : .regular))
                                        .foregroundStyle(prog.isUnlocked ? theme.colors.textPrimary : theme.colors.textMuted)
                                        .lineLimit(1)
                                    Text("\(prog.currentValue)/\(prog.definition.targetValue)")
                                        .font(theme.typography.telemetryMono)
                                        .foregroundStyle(prog.isUnlocked ? theme.colors.accentAmber : theme.colors.textMuted)
                                }
                                .frame(width: 102)
                                .padding(.vertical, 10)
                                .padding(.horizontal, 6)
                                .acousticRecessedWell()
                            }
                        }
                    }
                }
                .padding(theme.spacing.md)
                .acousticPanel(isHighlighted: false)
            }
        }
    }

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: theme.spacing.xs) {
                filterChip(title: "全部", isSelected: viewModel.selectedCategory == nil) {
                    viewModel.selectCategory(nil)
                }
                ForEach(AchievementCategory.allCases) { category in
                    filterChip(
                        title: HushBilingualContentCatalog.achievementCategoryTitle(category, language: language),
                        isSelected: viewModel.selectedCategory == category
                    ) {
                        viewModel.selectCategory(category)
                    }
                }
            }
        }
    }

    private func filterChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(theme.typography.caption)
                .fontWeight(isSelected ? .semibold : .regular)
                .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background {
                    Capsule(style: .continuous)
                        .fill(isSelected ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                        .overlay {
                            if !isSelected {
                                Capsule(style: .continuous)
                                    .strokeBorder(theme.colors.borderSubtle, lineWidth: 1)
                            }
                        }
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var badgeGrid: some View {
        let columns = Array(
            repeating: GridItem(.flexible(), spacing: theme.spacing.sm),
            count: layoutMetrics.achievementGridColumns
        )

        return LazyVGrid(columns: columns, spacing: theme.spacing.sm) {
            ForEach(viewModel.filteredSnapshots) { snap in
                Button {
                    viewModel.inspect(snap)
                } label: {
                    VStack(spacing: theme.spacing.sm) {
                        ProceduralAchievementBadgeView(
                            definition: snap.definition,
                            isUnlocked: snap.isUnlocked,
                            progressRatio: snap.progressRatio,
                            size: 70
                        )

                        Text(HushBilingualContentCatalog.achievementTitle(snap.definition, language: language))
                            .font(theme.typography.sectionTitle)
                            .foregroundStyle(snap.isUnlocked ? theme.colors.textPrimary : theme.colors.textMuted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        Text(
                            snap.isUnlocked
                            ? HushBilingualContentCatalog.achievementTierTitle(snap.definition.tier, language: language)
                            : HushBilingualContentCatalog.achievementCriteria(snap.definition, language: language)
                        )
                        .font(theme.typography.caption)
                        .foregroundStyle(snap.isUnlocked ? theme.colors.accentAmber : theme.colors.textMuted)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)

                        if !snap.isUnlocked {
                            Text("\(snap.currentValue) / \(snap.definition.targetValue)")
                                .font(theme.typography.telemetryMono)
                                .foregroundStyle(theme.colors.textSecondary)
                        }
                    }
                    .padding(theme.spacing.md)
                    .frame(maxWidth: .infinity, minHeight: 196)
                    .acousticPanel(isHighlighted: snap.isUnlocked)
                    .hushPointerHoverEffect(hoverScale: 1.012, cornerRadius: theme.spacing.panelRadius)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button {
                        viewModel.inspect(snap)
                    } label: {
                        Label("查看成就详情", systemImage: "info.circle")
                    }
                }
                .accessibilityLabel(
                    snap.isUnlocked
                    ? "\(snap.definition.title)，已解锁，\(snap.definition.subtitle)"
                    : "\(snap.definition.title)，未解锁，条件：\(snap.definition.unlockCriteriaText)，当前进度 \(snap.currentValue)/\(snap.definition.targetValue)"
                )
            }
        }
    }

    private func badgeDetailSheet(_ snap: AchievementProgressSnapshot) -> some View {
        VStack(spacing: theme.spacing.md) {
            ProceduralAchievementBadgeView(
                definition: snap.definition,
                isUnlocked: snap.isUnlocked,
                progressRatio: snap.progressRatio,
                size: 98
            )

            AcousticBadge(
                text: "\(snap.definition.category.displayName) · \(snap.definition.tier.displayName)",
                tone: snap.isUnlocked ? .amber : .neutral,
                showsIndicatorDot: snap.isUnlocked
            )

            Text(snap.definition.title)
                .font(theme.typography.displayTitle)
                .foregroundStyle(theme.colors.textPrimary)

            Text(snap.definition.subtitle)
                .font(theme.typography.body)
                .foregroundStyle(theme.colors.textSecondary)
                .multilineTextAlignment(.center)

            VStack(spacing: 6) {
                Text("解锁条件")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                Text(snap.definition.unlockCriteriaText)
                    .font(theme.typography.body)
                    .foregroundStyle(theme.colors.textPrimary)
                    .multilineTextAlignment(.center)

                if let unlockedAt = snap.unlockedAt {
                    Text("点亮于 \(unlockedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(theme.colors.accentAmber)
                } else {
                    Text("当前进度：\(snap.currentValue) / \(snap.definition.targetValue)")
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(theme.colors.textMuted)
                }
            }
            .padding(theme.spacing.md)
            .frame(maxWidth: .infinity)
            .acousticRecessedWell()
        }
        .padding(theme.spacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
    }
}
