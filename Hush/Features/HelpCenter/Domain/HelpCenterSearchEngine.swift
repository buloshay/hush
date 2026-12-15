import Foundation

/// 【职责说明】：应用内帮助中心纯函数全文搜索与上下文路由解析引擎，支持中英双语关键词权重排序（标题命中 > 关键字标签 > 摘要 > 正文），并提供 RFC 安全合规的「联系我们」邮件深链构建器。
/// 【设计模式】：无状态搜索与路由服务（Stateless Search & Support Link Engine）。
/// 【设计原则】：遵循单一职责原则(SRP)与零副作用纯函数可测原则。
public enum HelpCenterSearchEngine: Sendable {
    /// 默认隐私合规支持邮箱（仅通过用户点击本机邮件客户端拉起，绝不后台静默外发任何信息）
    public static let supportEmailAddress = "support@hushsanctuary.app"

    /// 【业务意图】：结合可选分类与多词空白分词关键词执行中英全量模糊检索与相关度加权排序。
    /// 【边界条件】：查询串为空白时按原文顺序返回分类下全部文章；多空格自动拆词要求全部词元命中或部分高分匹配。
    /// 【副作用】：纯只读数组过滤排序。
    public static func search(
        articles: [HelpArticleItem],
        category: HelpCategory?,
        query: String,
        isEnglish: Bool
    ) -> [HelpArticleItem] {
        let scoped = category == nil ? articles : articles.filter { $0.category == category }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return scoped
        }

        let tokens = trimmed
            .lowercased()
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
        guard !tokens.isEmpty else { return scoped }

        let scored: [(article: HelpArticleItem, score: Int)] = scoped.compactMap { article in
            let score = relevanceScore(for: article, tokens: tokens, isEnglish: isEnglish)
            return score > 0 ? (article, score) : nil
        }

        return scored.sorted { lhs, rhs in
            if lhs.score != rhs.score {
                return lhs.score > rhs.score
            }
            return lhs.article.title.localized(for: isEnglish ? .en : .zhHans)
                < rhs.article.title.localized(for: isEnglish ? .en : .zhHans)
        }.map(\.article)
    }

    /// 【业务意图】：根据功能页传入的上下文锚点 `HelpTopicAnchor` 解析目标文章，若因 JSON 精简暂缺则平滑回退同分类首篇文章。
    /// 【边界条件】：文章列表为空时返回 `nil`。
    /// 【副作用】：纯只读查找。
    public static func resolveArticle(
        for anchor: HelpTopicAnchor,
        in articles: [HelpArticleItem]
    ) -> HelpArticleItem? {
        if let exact = articles.first(where: { $0.id == anchor.targetArticleID }) {
            return exact
        }
        return articles.first
    }

    /// 【业务意图】：构造面向原生系统邮件客户端的 `mailto:` 深度链接，自动附带版本号、语言及上下文议题标签以便极速诊断。
    /// 【边界条件】：自动对主题与正文执行 URLQuery 百分号转义防止特殊字符截断；绝不拼入任何个人隐私流水数据。
    /// 【副作用】：纯只读 URL 构造。
    public static func makeSupportMailtoURL(
        appVersion: String = "1.0.0",
        platformName: String = "Apple",
        isEnglish: Bool,
        topicTitle: String? = nil
    ) -> URL? {
        let topicSuffix = topicTitle.map { " [\($0)]" } ?? ""
        let subject = isEnglish
            ? "Hush Feedback & Support\(topicSuffix)"
            : "Hush · 声屿 使用反馈与支持\(topicSuffix)"
        let body = isEnglish
            ? "App Version: \(appVersion)\nPlatform: \(platformName)\n\nPlease describe your question or suggestion below:\n"
            : "应用版本：\(appVersion)\n运行平台：\(platformName)\n\n请在此输入您的疑问或改进建议：\n"

        var components = URLComponents()
        components.scheme = "mailto"
        components.path = supportEmailAddress
        components.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: body)
        ]
        return components.url
    }

    private static func relevanceScore(
        for article: HelpArticleItem,
        tokens: [String],
        isEnglish: Bool
    ) -> Int {
        let titleText = "\(article.title.zhHans) \(article.title.en)".lowercased()
        let summaryText = "\(article.summary.zhHans) \(article.summary.en)".lowercased()
        let keywordsText = article.keywords.joined(separator: " ").lowercased()
        let sectionsText = article.sections
            .map { "\($0.heading.zhHans) \($0.heading.en) \($0.body.zhHans) \($0.body.en) \($0.tip?.zhHans ?? "") \($0.tip?.en ?? "")" }
            .joined(separator: " ")
            .lowercased()

        var total = 0
        for token in tokens {
            var tokenScore = 0
            if titleText.contains(token) {
                tokenScore += 12
                // 当前语言精确标题匹配再额外加权
                let activeTitle = article.title.localized(for: isEnglish ? .en : .zhHans).lowercased()
                if activeTitle.contains(token) {
                    tokenScore += 4
                }
            }
            if keywordsText.contains(token) {
                tokenScore += 8
            }
            if summaryText.contains(token) {
                tokenScore += 5
            }
            if sectionsText.contains(token) {
                tokenScore += 2
            }
            if tokenScore == 0 {
                return 0 // 多词查询采取全词元命中策略
            }
            total += tokenScore
        }
        return total
    }
}
