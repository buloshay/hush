import SwiftUI

/// 【职责说明】：单篇帮助教程详情页视图，展示所属分类徽章、矢量示意图（`HelpDiagramCanvas`）、多步骤结构化正文与锦囊、关联文章直跳以及直连邮箱支持入口。
/// 【设计模式】：纯粹详情呈现视图（Article Detail View）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题适应准则与完整双语适配原则。
public struct HelpArticleDetailView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.dismiss) private var dismiss

    private let article: HelpArticleItem
    private let relatedArticles: [HelpArticleItem]
    private let supportURL: URL?
    private let onSelectRelated: (HelpArticleItem) -> Void
    private let onCopyEmail: () -> Void

    /// 【业务意图】：构建文章深度阅读详情页。
    /// 【边界条件】：关联文章或邮箱链接均安全可选。
    /// 【副作用】：纯视图绑定，支持站内点击关联教程平滑跳转。
    public init(
        article: HelpArticleItem,
        relatedArticles: [HelpArticleItem],
        supportURL: URL?,
        onSelectRelated: @escaping (HelpArticleItem) -> Void,
        onCopyEmail: @escaping () -> Void
    ) {
        self.article = article
        self.relatedArticles = relatedArticles
        self.supportURL = supportURL
        self.onSelectRelated = onSelectRelated
        self.onCopyEmail = onCopyEmail
    }

    public var body: some View {
        let isEn = language.effectiveLanguage() == .en

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                HStack(alignment: .top) {
                    AcousticBadge(
                        text: article.category.displayTitle(isEnglish: isEn),
                        tone: .mist,
                        showsIndicatorDot: true
                    )
                    Spacer()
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

                VStack(alignment: .leading, spacing: 6) {
                    Text(article.title.localized(for: language))
                        .font(theme.typography.displayTitle)
                        .foregroundStyle(theme.colors.textPrimary)

                    Text(article.summary.localized(for: language))
                        .font(theme.typography.body)
                        .foregroundStyle(theme.colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                // 程序化原理示意图
                HelpDiagramCanvas(kind: article.diagramKind, isEnglish: isEn)

                // 分步教程正文
                VStack(alignment: .leading, spacing: theme.spacing.md) {
                    ForEach(Array(article.sections.enumerated()), id: \.offset) { _, section in
                        VStack(alignment: .leading, spacing: theme.spacing.xs) {
                            Text(section.heading.localized(for: language))
                                .font(theme.typography.sectionTitle)
                                .foregroundStyle(theme.colors.accentAmber)

                            Text(section.body.localized(for: language))
                                .font(theme.typography.body)
                                .foregroundStyle(theme.colors.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)

                            if let tip = section.tip {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "lightbulb.fill")
                                        .font(.system(size: 12))
                                        .foregroundStyle(theme.colors.accentBotanical)
                                    Text(tip.localized(for: language))
                                        .font(theme.typography.caption)
                                        .foregroundStyle(theme.colors.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(theme.spacing.sm)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .acousticRecessedWell()
                            }
                        }
                        .padding(theme.spacing.md)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .acousticPanel(isHighlighted: false)
                    }
                }

                if !relatedArticles.isEmpty {
                    VStack(alignment: .leading, spacing: theme.spacing.xs) {
                        Text(isEn ? "RELATED GUIDES" : "相关推荐阅读")
                            .font(theme.typography.eyebrow)
                            .foregroundStyle(theme.colors.accentMist)

                        ForEach(relatedArticles) { rel in
                            Button {
                                onSelectRelated(rel)
                            } label: {
                                HStack {
                                    Text(rel.title.localized(for: language))
                                        .font(theme.typography.caption.weight(.semibold))
                                        .foregroundStyle(theme.colors.textPrimary)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(theme.colors.textMuted)
                                }
                                .padding(theme.spacing.sm)
                                .acousticRecessedWell()
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(theme.spacing.md)
                    .acousticPanel(isHighlighted: false)
                }

                // 联系支持卡片
                VStack(alignment: .leading, spacing: theme.spacing.sm) {
                    Text(isEn ? "Still Need Assistance?" : "仍未解决你的疑问？")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)

                    HStack(spacing: theme.spacing.sm) {
                        if let supportURL {
                            Link(destination: supportURL) {
                                Label(isEn ? "Email Support" : "写邮件联系我们", systemImage: "envelope.fill")
                                    .font(theme.typography.caption.weight(.semibold))
                                    .foregroundStyle(theme.colors.onAccentText)
                                    .padding(.horizontal, 14)
                                    .frame(minHeight: 40)
                                    .background(Capsule().fill(theme.colors.accentAmber))
                            }
                        }
                        Button(action: onCopyEmail) {
                            Label(isEn ? "Copy Email" : "复制邮箱地址", systemImage: "doc.on.doc")
                                .font(theme.typography.caption.weight(.semibold))
                                .foregroundStyle(theme.colors.textPrimary)
                                .padding(.horizontal, 14)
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
            .padding(theme.spacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
    }
}
