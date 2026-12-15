import Foundation
import Observation

/// 【职责说明】：睡前故事与引导放松脚本图书馆视图模型，承载全量 18 篇原创作品筛选、收藏、完成标记及点击拉起阅读器流程。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 依赖注入（DI）。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)。
@MainActor
@Observable
public final class BedtimeStoriesViewModel {
    private let contentRegistry: HushContentPackRegistry
    private let favoritesStore: StoryFavoritesStoring
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let makeReaderViewModel: (BedtimeStoryItem) -> StoryReaderViewModel

    /// 当前按体裁筛选条件（nil = 全部）
    public var selectedKind: StoryKind?
    /// 当前按流派细分筛选条件（nil = 全部）
    public var selectedCategory: StoryCategory?
    /// 是否仅查看已收藏篇目
    public var showsFavoritesOnly: Bool = false
    /// 实时中英检索关键词
    public var searchQuery: String = ""
    /// 当前选中打开阅读器的故事条目
    public var activeReaderViewModel: StoryReaderViewModel?
    /// 短时反馈提示文案
    public private(set) var toastMessage: String?

    /// 已收藏 ID 缓存（与 `StoryFavoritesStoring` 保持实时同步）
    public private(set) var favoriteIDs: Set<String> = []
    /// 已完成睡前故事 ID 缓存
    public private(set) var completedBedtimeIDs: Set<String> = []
    /// 已完成身体扫描/放松引导脚本 ID 缓存
    public private(set) var completedRelaxationIDs: Set<String> = []

    private var toastTask: Task<Void, Never>?

    /// 【业务意图】：注入内容包注册中心、收藏状态存储、触觉引擎与阅读器工厂闭包。
    /// 【边界条件】：支持零持久化降级（仅用空集合初始化）。
    /// 【副作用】：初始化后建议调用 `refreshProgress()` 同步本地收藏与打卡记录。
    public init(
        contentRegistry: HushContentPackRegistry = .shared,
        favoritesStore: StoryFavoritesStoring,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        makeReaderViewModel: @escaping (BedtimeStoryItem) -> StoryReaderViewModel
    ) {
        self.contentRegistry = contentRegistry
        self.favoritesStore = favoritesStore
        self.sensoryFeedback = sensoryFeedback
        self.makeReaderViewModel = makeReaderViewModel
        refreshProgress()
    }

    // MARK: - 派生查询

    /// 全量原创睡前故事与放松脚本条目
    public var allStories: [BedtimeStoryItem] {
        contentRegistry.catalog.stories
    }

    /// 按体裁、细分分类、收藏与关键词过滤后的篇目结果
    public var filteredStories: [BedtimeStoryItem] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return allStories.filter { item in
            if let selectedKind, item.kind != selectedKind {
                return false
            }
            if let selectedCategory, item.category != selectedCategory {
                return false
            }
            if showsFavoritesOnly && !favoriteIDs.contains(item.id) {
                return false
            }
            if !query.isEmpty {
                let matchesZh = item.title.zhHans.lowercased().contains(query)
                    || item.subtitle.zhHans.lowercased().contains(query)
                let matchesEn = item.title.en.lowercased().contains(query)
                    || item.subtitle.en.lowercased().contains(query)
                return matchesZh || matchesEn
            }
            return true
        }
    }

    /// 可供当前体裁筛选器展示的细分分类选项
    public var availableCategories: [StoryCategory] {
        guard let selectedKind else { return StoryCategory.allCases }
        return StoryCategory.allCases.filter { $0.kind == selectedKind }
    }

    /// 统计总完成篇数
    public var totalCompletedCount: Int {
        completedBedtimeIDs.count + completedRelaxationIDs.count
    }

    public func isFavorite(_ storyID: String) -> Bool {
        favoriteIDs.contains(storyID)
    }

    public func isCompleted(_ story: BedtimeStoryItem) -> Bool {
        completedBedtimeIDs.contains(story.id) || completedRelaxationIDs.contains(story.id)
    }

    // MARK: - 用户操作

    /// 【业务意图】：从仓储同步收藏及完成记录。
    /// 【边界条件】：读取完全线程安全。
    /// 【副作用】：刷新内存只读集合。
    public func refreshProgress() {
        favoriteIDs = favoritesStore.favoriteIDs()
        completedBedtimeIDs = favoritesStore.completedBedtimeStoryIDs()
        completedRelaxationIDs = favoritesStore.completedRelaxationScriptIDs()
    }

    /// 【业务意图】：切换故事体裁筛选胶囊并自动清空不匹配的分类标签。
    /// 【边界条件】：重复点击当前选中项不重复触发震动。
    /// 【副作用】：变更 `selectedKind` 并校验 `selectedCategory` 合法性。
    public func selectKind(_ kind: StoryKind?) {
        guard selectedKind != kind else { return }
        selectedKind = kind
        if let cat = selectedCategory, let kind, cat.kind != kind {
            selectedCategory = nil
        }
        sensoryFeedback?.trigger(.dockSwitch)
    }

    /// 【业务意图】：切换细分流派筛选标签。
    /// 【边界条件】：重复点击同一项取消过滤回退全部。
    /// 【副作用】：变更 `selectedCategory`。
    public func selectCategory(_ category: StoryCategory?) {
        selectedCategory = (selectedCategory == category) ? nil : category
        sensoryFeedback?.trigger(.dockSwitch)
    }

    /// 【业务意图】：切换仅显示收藏开关。
    /// 【边界条件】：触发轻微开关反馈。
    /// 【副作用】：变更 `showsFavoritesOnly`。
    public func toggleFavoritesFilter() {
        showsFavoritesOnly.toggle()
        sensoryFeedback?.trigger(.layerToggle)
    }

    /// 【业务意图】：切换某篇故事的收藏状态并持久化。
    /// 【边界条件】：立即反馈最新状态并在视图上展示提示。
    /// 【副作用】：写入 `StoryFavoritesStoring`。
    public func toggleFavorite(for story: BedtimeStoryItem) {
        let nowFav = favoritesStore.toggleFavorite(storyID: story.id)
        refreshProgress()
        sensoryFeedback?.trigger(.layerToggle)
        showToast(nowFav ? "已收藏「\(story.title.zhHans)」" : "已取消收藏")
    }

    /// 【业务意图】：构建指定篇目的专属夜读阅读器视图模型并弹出阅读器。
    /// 【边界条件】：关闭时自动调用 `refreshProgress()` 同步完成状态。
    /// 【副作用】：创建 `activeReaderViewModel`。
    public func openStory(_ story: BedtimeStoryItem) {
        sensoryFeedback?.trigger(.sessionBoundary)
        activeReaderViewModel = makeReaderViewModel(story)
    }

    /// 【业务意图】：关闭阅读器时清理并刷新最新收藏与打卡徽章。
    /// 【边界条件】：同步清理。
    /// 【副作用】：置空 `activeReaderViewModel` 并同步进度。
    public func handleReaderDismissed() {
        activeReaderViewModel = nil
        refreshProgress()
    }

    private func showToast(_ message: String) {
        toastMessage = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }
}
