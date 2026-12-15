import SwiftUI

/// 【职责说明】：应用内「帮助中心」主工作台视图，覆盖 7 大分类筛选、全库双语全文搜索、28 篇原创图文教程阅读及零追踪邮件客服支持。
/// 【设计模式】：复合列表与详情调度视图（Help Center Hub View）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题适配与跨端全响应式准则。
public struct HelpCenterView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.dismiss) private var dismiss

    @Bindable private var viewModel: HelpCenterViewModel
    private let showsDismissButton: Bool

    /// 【业务意图】：构建应用内帮助中心界面。
    /// 【边界条件】：在 iPad 侧栏详情列隐藏关闭钮，外层弹窗保留关闭钮。
    /// 【副作用】：支持点击展开文章详情及唤醒系统邮件客户端。
    public init(viewModel: HelpCenterViewModel, showsDismissButton: Bool = true) {
        self.viewModel = viewModel
        self.showsDismissButton = showsDismissButton
    }

    public var body: some View {
        let isEn = language.effectiveLanguage() == .en
        let articles = viewModel.filteredArticles(isEnglish: isEn)

        ZStack(alignment: .top) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: theme.spacing.lg) {
                    headerBar(isEn: isEn)
                    searchBar(isEn: isEn)
                    categoryStrip(isEn: isEn)

                    if articles.isEmpty {
                        emptySearchCard(isEn: isEn)
                    } else {
                        articlesList(articles, isEn: isEn)
                    }

                    contactSupportCard(isEn: isEn)
                }
                .padding(.horizontal, theme.spacing.lg)
                .padding(.top, theme.spacing.lg)
                .padding(.bottom, showsDismissButton ? theme.spacing.xl : layoutMetrics.bottomClearance(theme: theme))
            }

            if let banner = viewModel.statusBanner {
                AcousticBadge(text: banner, tone: .amber, showsIndicatorDot: true)
                    .padding(.top, theme.spacing.xs)
                    .shadow(color: theme.colors.shadowColor, radius: 10, y: 4)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
        .sheet(item: $viewModel.selectedArticle) { article in
            HelpArticleDetailView(
                article: article,
                relatedArticles: viewModel.relatedArticles(for: article),
                supportURL: viewModel.makeContactSupportURL(isEnglish: isEn),
                onSelectRelated: { nextArticle in
                    viewModel.openArticle(nextArticle)
                },
                onCopyEmail: {
                    viewModel.copySupportEmail(isEnglish: isEn)
                }
            )
            .environment(\.hushTheme, theme)
            .environment(\.hushLanguage, language)
        }
    }

    private func headerBar(isEn: Bool) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("DOCUMENTATION · SUPPORT")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.4)

                Text(HushL10n.text(.helpCenterTitle, language: language))
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)

                Text(HushL10n.text(.helpCenterSubtitle, language: language))
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
            }
            Spacer()
            if showsDismissButton {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(theme.colors.textPrimary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(theme.colors.surfacePrimary))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(HushL10n.text(.commonClose, language: language))
            }
        }
    }

    private func searchBar(isEn: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.colors.textMuted)

            TextField(
                isEn ? "Search 28 guides: DSP, HUSH1, backup, PDF..." : "搜索 28 篇教程：混音、HUSH1、备份、PDF…",
                text: $viewModel.searchQuery
            )
            .font(theme.typography.body)
            .foregroundStyle(theme.colors.textPrimary)
            .accessibilityIdentifier("hush.help.searchField")

            if !viewModel.searchQuery.isEmpty {
                Button {
                    viewModel.searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(theme.colors.textMuted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isEn ? "Clear search" : "清除搜索")
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .acousticRecessedWell()
    }

    private func categoryStrip(isEn: Bool) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: theme.spacing.xs) {
                categoryChip(
                    title: isEn ? "All (\(viewModel.allArticles.count))" : "全部 (\(viewModel.allArticles.count))",
                    selected: viewModel.selectedCategory == nil
                ) {
                    viewModel.selectCategory(nil)
                }

                ForEach(HelpCategory.allCases) { cat in
                    categoryChip(
                        title: cat.displayTitle(isEnglish: isEn),
                        selected: viewModel.selectedCategory == cat
                    ) {
                        viewModel.selectCategory(cat)
                    }
                }
            }
        }
    }

    private func categoryChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(theme.typography.caption.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.textSecondary)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background {
                    Capsule(style: .continuous)
                        .fill(selected ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                        .overlay {
                            if !selected {
                                Capsule().strokeBorder(theme.colors.borderSubtle, lineWidth: 1)
                            }
                        }
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func articlesList(_ articles: [HelpArticleItem], isEn: Bool) -> some View {
        LazyVStack(spacing: theme.spacing.sm) {
            ForEach(articles) { article in
                Button {
                    viewModel.openArticle(article)
                } label: {
                    HStack(spacing: theme.spacing.md) {
                        Image(systemName: article.category.symbolName)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(theme.colors.accentMist)
                            .frame(width: 40, height: 40)
                            .acousticRecessedWell()

                        VStack(alignment: .leading, spacing: 3) {
                            Text(article.category.displayTitle(isEnglish: isEn))
                                .font(theme.typography.caption)
                                .foregroundStyle(theme.colors.accentAmber)

                            Text(article.title.localized(for: language))
                                .font(theme.typography.sectionTitle)
                                .foregroundStyle(theme.colors.textPrimary)
                                .multilineTextAlignment(.leading)

                            Text(article.summary.localized(for: language))
                                .font(theme.typography.caption)
                                .foregroundStyle(theme.colors.textSecondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }

                        Spacer(minLength: 4)

                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(theme.colors.textMuted)
                    }
                    .padding(theme.spacing.md)
                    .acousticPanel(isHighlighted: false)
                    .hushPointerHoverEffect(cornerRadius: theme.spacing.panelRadius)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("hush.help.article.\(article.id)")
            }
        }
    }

    private func emptySearchCard(isEn: Bool) -> some View {
        VStack(spacing: theme.spacing.sm) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 28))
                .foregroundStyle(theme.colors.textMuted)
            Text(isEn ? "No matching help articles" : "未找到匹配的帮助教程")
                .font(theme.typography.sectionTitle)
                .foregroundStyle(theme.colors.textPrimary)
            Button {
                viewModel.resetFilters()
            } label: {
                Text(isEn ? "Reset Search & Filters" : "清空搜索查看全部文档")
                    .font(theme.typography.caption.weight(.semibold))
                    .foregroundStyle(theme.colors.onAccentText)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 38)
                    .background(Capsule().fill(theme.colors.accentAmber))
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, theme.spacing.xl)
        .frame(maxWidth: .infinity)
        .acousticPanel(isHighlighted: false)
    }

    private func contactSupportCard(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            Text(isEn ? "CONTACT SUPPORT" : "联系我们")
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.accentMist)
            Text(
                isEn
                ? "Questions, bug reports, or acoustic suggestions are welcome directly via your local Mail app—no background telemetry."
                : "遇到问题、功能建议或反馈声音需求，欢迎通过本机邮件客户端直连支持团队（全程零后台隐私上报）。"
            )
            .font(theme.typography.caption)
            .foregroundStyle(theme.colors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: theme.spacing.sm) {
                if let url = viewModel.makeContactSupportURL(isEnglish: isEn) {
                    Link(destination: url) {
                        Label(isEn ? "Send Email" : "发送反馈邮件", systemImage: "envelope.fill")
                            .font(theme.typography.caption.weight(.semibold))
                            .foregroundStyle(theme.colors.onAccentText)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 40)
                            .background(Capsule().fill(theme.colors.accentAmber))
                    }
                }

                Button {
                    viewModel.copySupportEmail(isEnglish: isEn)
                } label: {
                    Label(HelpCenterSearchEngine.supportEmailAddress, systemImage: "doc.on.doc")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textPrimary)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 40)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
            }
        }
        .padding(theme.spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .acousticPanel(isHighlighted: false)
    }
}
