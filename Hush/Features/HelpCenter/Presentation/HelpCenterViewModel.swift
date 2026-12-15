import Foundation
import Observation
#if canImport(UIKit)
import UIKit
#endif

/// 【职责说明】：应用内帮助中心视图模型，负责从 `HushContentPackRegistry` 读取结构化帮助文章库、实时双语全文检索、分类筛选、关联推荐追踪及「联系我们」邮件深链触发。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 依赖注入（DI）。
/// 【设计原则】：遵循单一职责原则(SRP)、开闭原则(OCP)与零服务端隐私合规原则。
@MainActor
@Observable
public final class HelpCenterViewModel: Identifiable {
    public nonisolated let id = UUID()

    private let contentRegistry: HushContentPackRegistry
    private let sensoryFeedback: SensoryFeedbackProviding?

    public var selectedCategory: HelpCategory?
    public var searchQuery: String = ""
    public var selectedArticle: HelpArticleItem?
    public private(set) var statusBanner: String?

    private var bannerTask: Task<Void, Never>?

    /// 【业务意图】：构建应用内帮助中心视图模型，可选通过深度路由锚点 `HelpTopicAnchor` 或文章 ID 直接展开对应教程。
    /// 【边界条件】：目标锚点在异常空库场景下自动安全降级至列表总览。
    /// 【副作用】：初始化读取共享只读帮助文档包。
    public init(
        contentRegistry: HushContentPackRegistry = .shared,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        initialAnchor: HelpTopicAnchor? = nil,
        initialArticleID: String? = nil
    ) {
        self.contentRegistry = contentRegistry
        self.sensoryFeedback = sensoryFeedback

        let all = contentRegistry.catalog.helpArticles
        if let initialArticleID, let matched = all.first(where: { $0.id == initialArticleID }) {
            self.selectedArticle = matched
        } else if let initialAnchor, let resolved = HelpCenterSearchEngine.resolveArticle(for: initialAnchor, in: all) {
            self.selectedArticle = resolved
        }
    }

    /// 全量帮助文章
    public var allArticles: [HelpArticleItem] {
        contentRegistry.catalog.helpArticles
    }

    /// 经分类过滤与多词模糊全文检索排序后的实时文章清单
    public func filteredArticles(isEnglish: Bool) -> [HelpArticleItem] {
        HelpCenterSearchEngine.search(
            articles: allArticles,
            category: selectedCategory,
            query: searchQuery,
            isEnglish: isEnglish
        )
    }

    /// 获取某篇文章的关联延伸阅读列表
    public func relatedArticles(for article: HelpArticleItem) -> [HelpArticleItem] {
        article.relatedArticleIDs.compactMap { relID in
            allArticles.first(where: { $0.id == relID })
        }
    }

    public func selectCategory(_ category: HelpCategory?) {
        guard selectedCategory != category else { return }
        selectedCategory = category
        sensoryFeedback?.trigger(.dockSwitch)
    }

    public func openArticle(_ article: HelpArticleItem) {
        selectedArticle = article
        sensoryFeedback?.trigger(.layerToggle)
    }

    public func openTopic(_ anchor: HelpTopicAnchor) {
        if let target = HelpCenterSearchEngine.resolveArticle(for: anchor, in: allArticles) {
            selectedArticle = target
            sensoryFeedback?.trigger(.sessionBoundary)
        }
    }

    public func resetFilters() {
        selectedCategory = nil
        searchQuery = ""
        sensoryFeedback?.trigger(.layerToggle)
    }

    /// 构建标准原生邮件联系 URL（包含平台与应用版本上下文标签）
    public func makeContactSupportURL(isEnglish: Bool) -> URL? {
        #if targetEnvironment(macCatalyst)
        let platform = "macOS Catalyst"
        #else
        let platform = "iOS / iPadOS"
        #endif
        return HelpCenterSearchEngine.makeSupportMailtoURL(
            appVersion: "1.0.0",
            platformName: platform,
            isEnglish: isEnglish,
            topicTitle: selectedArticle?.title.localized(for: isEnglish ? .en : .zhHans)
        )
    }

    /// 一键复制官方支持邮箱到系统剪贴板（兜底未配置本机邮件客户端情况）
    public func copySupportEmail(isEnglish: Bool) {
        #if canImport(UIKit)
        UIPasteboard.general.string = HelpCenterSearchEngine.supportEmailAddress
        #endif
        sensoryFeedback?.trigger(.layerToggle)
        showBanner(
            isEnglish
            ? "Support email copied: \(HelpCenterSearchEngine.supportEmailAddress)"
            : "已复制支持邮箱：\(HelpCenterSearchEngine.supportEmailAddress)"
        )
    }

    private func showBanner(_ message: String) {
        statusBanner = message
        bannerTask?.cancel()
        bannerTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            self?.statusBanner = nil
        }
    }
}
