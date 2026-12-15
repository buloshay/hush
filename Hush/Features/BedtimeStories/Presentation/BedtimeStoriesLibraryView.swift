import SwiftUI

/// 【职责说明】：睡前故事与引导放松脚本目录视图，呈现全部 18 篇原创文学睡前故事与身体扫描脚本，支持体裁、流派、收藏、关键词筛选与一键进入夜读模式。
/// 【设计模式】：纯表现层图书馆浏览视图（Pure Presentational Stories Library）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题一致性、中英双语适配与完整 VoiceOver 语义标注。
public struct BedtimeStoriesLibraryView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.dismiss) private var dismiss

    private let viewModel: BedtimeStoriesViewModel
    private let showsCloseButton: Bool

    /// 【业务意图】：初始化睡前故事与放松引导图书馆视图。
    /// 【边界条件】：在独立弹窗模式下展示关闭按钮；在 iPad 嵌入式详情栏中隐藏关闭按钮。
    /// 【副作用】：无初始化副作用。
    public init(viewModel: BedtimeStoriesViewModel, showsCloseButton: Bool = true) {
        self.viewModel = viewModel
        self.showsCloseButton = showsCloseButton
    }

    public var body: some View {
        let isEn = language.effectiveLanguage() == .en

        ZStack(alignment: .top) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: theme.spacing.lg) {
                    headerSection(isEn: isEn)
                    summaryStatsBanner(isEn: isEn)
                    searchBar(isEn: isEn)
                    kindFilterBar(isEn: isEn)
                    categoryFilterBar
                    storiesGridOrList(isEn: isEn)
                }
                .padding(theme.spacing.lg)
            }

            if let toast = viewModel.toastMessage {
                AcousticBadge(text: toast, tone: .amber, showsIndicatorDot: true)
                    .padding(.top, theme.spacing.xs)
                    .shadow(color: theme.colors.shadowColor, radius: 12, y: 6)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
        .onAppear {
            viewModel.refreshProgress()
        }
        .fullScreenCover(
            item: Binding(
                get: { viewModel.activeReaderViewModel.map(StoryReaderPresentationBox.init(viewModel:)) },
                set: { next in
                    if next == nil {
                        viewModel.handleReaderDismissed()
                    }
                }
            )
        ) { box in
            StoryReaderView(viewModel: box.viewModel)
                .environment(\.hushTheme, theme)
                .environment(\.hushLanguage, language)
                .preferredColorScheme(theme.preferredColorScheme)
        }
    }

    private func headerSection(isEn: Bool) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text(isEn ? "NIGHT READER · LITERATURE & BODY SCAN" : "夜间故事阁 · 原创文学与松弛引导")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.5)
                Text(HushL10n.text(.storiesTitle, language: language))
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
                .accessibilityLabel(HushL10n.text(.commonClose, language: language))
            }
        }
    }

    private func summaryStatsBanner(isEn: Bool) -> some View {
        HStack(spacing: theme.spacing.md) {
            statBlock(
                value: "\(viewModel.allStories.filter { $0.kind == .bedtimeStory }.count)",
                label: isEn ? "Stories" : "睡前故事",
                tint: theme.colors.accentAmber
            )
            dividerLine
            statBlock(
                value: "\(viewModel.allStories.filter { $0.kind == .relaxationScript }.count)",
                label: isEn ? "Body Scans" : "放松引导",
                tint: theme.colors.accentMist
            )
            dividerLine
            statBlock(
                value: "\(viewModel.totalCompletedCount)",
                label: isEn ? "Completed" : "已听读",
                tint: theme.colors.textPrimary
            )
        }
        .padding(theme.spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .acousticPanel(isHighlighted: false)
    }

    private func statBlock(value: String, label: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(theme.typography.telemetryMono.weight(.bold))
                .foregroundStyle(tint)
            Text(label)
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var dividerLine: some View {
        Rectangle()
            .fill(theme.colors.borderSubtle)
            .frame(width: 1, height: 32)
    }

    private func searchBar(isEn: Bool) -> some View {
        @Bindable var bindableVM = viewModel
        return HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.colors.textMuted)

            TextField(
                isEn ? "Search stories, body scans, moods..." : "搜索故事、身体扫描、夜读情绪…",
                text: $bindableVM.searchQuery
            )
            .font(theme.typography.body)
            .foregroundStyle(theme.colors.textPrimary)

            if !viewModel.searchQuery.isEmpty {
                Button {
                    viewModel.searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(theme.colors.textMuted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isEn ? "Clear search" : "清空搜索")
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .acousticRecessedWell()
    }

    private func kindFilterBar(isEn: Bool) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: theme.spacing.xs) {
                filterPill(
                    title: isEn ? "All (\(viewModel.allStories.count))" : "全部 (\(viewModel.allStories.count))",
                    isSelected: viewModel.selectedKind == nil && !viewModel.showsFavoritesOnly
                ) {
                    if viewModel.showsFavoritesOnly { viewModel.toggleFavoritesFilter() }
                    viewModel.selectKind(nil)
                }

                ForEach(StoryKind.allCases) { kind in
                    filterPill(
                        title: kind.displayName(language: language),
                        isSelected: viewModel.selectedKind == kind
                    ) {
                        viewModel.selectKind(kind)
                    }
                }

                filterPill(
                    title: isEn ? "Favorites" : "我的收藏",
                    isSelected: viewModel.showsFavoritesOnly
                ) {
                    viewModel.toggleFavoritesFilter()
                }
            }
        }
    }

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: theme.spacing.xs) {
                ForEach(viewModel.availableCategories) { category in
                    let isSelected = viewModel.selectedCategory == category
                    Button {
                        viewModel.selectCategory(category)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: category.symbolName)
                                .font(.system(size: 11, weight: .semibold))
                            Text(category.displayName(language: language))
                                .font(theme.typography.caption)
                        }
                        .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 32)
                        .background {
                            Capsule(style: .continuous)
                                .fill(isSelected ? theme.colors.accentMist : theme.colors.surfacePrimary)
                                .overlay {
                                    if !isSelected {
                                        Capsule(style: .continuous)
                                            .strokeBorder(theme.colors.borderSubtle, lineWidth: 1)
                                    }
                                }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func storiesGridOrList(isEn: Bool) -> some View {
        let items = viewModel.filteredStories
        return Group {
            if items.isEmpty {
                VStack(spacing: theme.spacing.sm) {
                    Image(systemName: "book.closed")
                        .font(.system(size: 28))
                        .foregroundStyle(theme.colors.textMuted)
                    Text(isEn ? "No matching stories found" : "未找到匹配的故事或放松脚本")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text(isEn ? "Try resetting category or favorites filters." : "请尝试清空搜索词或切换筛选标签。")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                }
                .padding(.vertical, theme.spacing.xl)
                .padding(.horizontal, theme.spacing.md)
                .frame(maxWidth: .infinity)
                .acousticPanel(isHighlighted: false)
            } else {
                LazyVStack(spacing: theme.spacing.md) {
                    ForEach(items) { story in
                        storyCard(story, isEn: isEn)
                    }
                }
            }
        }
    }

    private func storyCard(_ story: BedtimeStoryItem, isEn: Bool) -> some View {
        let isFav = viewModel.isFavorite(story.id)
        let isDone = viewModel.isCompleted(story)

        return Button {
            viewModel.openStory(story)
        } label: {
            VStack(alignment: .leading, spacing: theme.spacing.sm) {
                HStack(alignment: .top) {
                    HStack(spacing: 6) {
                        AcousticBadge(
                            text: story.category.displayName(language: language),
                            tone: story.kind == .bedtimeStory ? .amber : .mist,
                            showsIndicatorDot: isDone
                        )
                        AcousticBadge(
                            text: isEn ? "\(story.estimatedMinutes) min" : "\(story.estimatedMinutes) 分钟",
                            tone: .neutral,
                            showsIndicatorDot: false
                        )
                    }
                    Spacer()
                    Button {
                        viewModel.toggleFavorite(for: story)
                    } label: {
                        Image(systemName: isFav ? "heart.fill" : "heart")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(isFav ? theme.colors.accentAmber : theme.colors.textMuted)
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isEn ? "Toggle favorite" : "切换收藏")
                }

                Text(story.title.localized(for: language))
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                    .multilineTextAlignment(.leading)

                Text(story.subtitle.localized(for: language))
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack {
                    Label(
                        isDone
                            ? (isEn ? "Completed · Read again" : "已听读 · 再次打开")
                            : (isEn ? "Open night reader" : "进入夜读模式"),
                        systemImage: isDone ? "checkmark.seal.fill" : "play.circle.fill"
                    )
                    .font(theme.typography.caption.weight(.semibold))
                    .foregroundStyle(isDone ? theme.colors.accentMist : theme.colors.accentAmber)

                    Spacer()

                    Text(isEn ? "\(story.segments.count) passages" : "共 \(story.segments.count) 段")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                }
                .padding(.top, 2)
            }
            .padding(theme.spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .acousticPanel(isHighlighted: isDone)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private func filterPill(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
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
    }
}

private struct StoryReaderPresentationBox: Identifiable {
    let viewModel: StoryReaderViewModel
    var id: String { viewModel.story.id }
}
