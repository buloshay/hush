import Foundation
import Observation

/// 【职责说明】：成就收藏馆视图模型，统筹分类筛选、全量刷新评估、已解锁/未解锁排序与详情下钻展示。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 依赖注入（DI）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与迪米特法则(LoD)。
@MainActor
@Observable
public final class AchievementGalleryViewModel {
    private let coordinator: AchievementCoordinator
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let growthSnapshotProvider: (() async -> GrowthProgressSnapshot?)?
    private let seasonalProgressProvider: (() async -> [SeasonalAchievementProgress])?

    /// 当前分类筛选（`nil` 代表全量展示）
    public var selectedCategory: AchievementCategory?
    /// 选中展示细则与达标进度的徽章快照
    public var inspectingSnapshot: AchievementProgressSnapshot?
    /// 当前个人成长等级与经验进度快照（用于展示 Lv.1–Lv.10 段位徽章矩阵）
    public private(set) var growthSnapshot: GrowthProgressSnapshot?
    /// 四季限定成就解锁进度清单（4 枚应季徽章，独立于既有 33 枚标准成就目录）
    public private(set) var seasonalProgresses: [SeasonalAchievementProgress] = []

    /// 【业务意图】：注入成就编排协调器、可选成长等级提供器、可选四季进度提供器与触觉服务。
    /// 【边界条件】：始终读取协调器实时快照保持跨页面同步。
    /// 【副作用】：无初始化持久化写入。
    public init(
        coordinator: AchievementCoordinator,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        growthSnapshotProvider: (() async -> GrowthProgressSnapshot?)? = nil,
        seasonalProgressProvider: (() async -> [SeasonalAchievementProgress])? = nil
    ) {
        self.coordinator = coordinator
        self.sensoryFeedback = sensoryFeedback
        self.growthSnapshotProvider = growthSnapshotProvider
        self.seasonalProgressProvider = seasonalProgressProvider
    }

    /// 已解锁枚数
    public var unlockedCount: Int { coordinator.unlockedCount }

    /// 徽章总数
    public var totalCount: Int { coordinator.snapshots.count }

    /// 解锁总完成百分比
    public var completionRatio: Double {
        guard totalCount > 0 else { return 0 }
        return Double(unlockedCount) / Double(totalCount)
    }

    /// 经分类过滤并按「已解锁优先 + 进度降序」稳定排序后的徽章快照列表
    public var filteredSnapshots: [AchievementProgressSnapshot] {
        let base: [AchievementProgressSnapshot]
        if let selectedCategory {
            base = coordinator.snapshots.filter { $0.definition.category == selectedCategory }
        } else {
            base = coordinator.snapshots
        }
        return base.sorted { lhs, rhs in
            if lhs.isUnlocked != rhs.isUnlocked {
                return lhs.isUnlocked
            }
            if lhs.progressRatio != rhs.progressRatio {
                return lhs.progressRatio > rhs.progressRatio
            }
            return lhs.definition.targetValue < rhs.definition.targetValue
        }
    }

    /// 【业务意图】：进入收藏馆时刷新全量成就进度计算。
    /// 【边界条件】：不重复弹窗。
    /// 【副作用】：刷新协调器快照。
    public func refresh() async {
        await coordinator.evaluateNow(suppressCelebrationIfBulk: false)
        if let growthSnapshotProvider {
            growthSnapshot = await growthSnapshotProvider()
        }
        if let seasonalProgressProvider {
            seasonalProgresses = await seasonalProgressProvider()
        }
    }

    /// 【业务意图】：切换收藏馆顶部分类筛选标签。
    /// 【边界条件】：重复选中相同项不触发震动。
    /// 【副作用】：更新 `selectedCategory`。
    public func selectCategory(_ category: AchievementCategory?) {
        guard selectedCategory != category else { return }
        selectedCategory = category
        sensoryFeedback?.trigger(.dockSwitch)
    }

    /// 【业务意图】：点击某徽章弹出详情细则卡片。
    /// 【边界条件】：支持已解锁与未解锁徽章。
    /// 【副作用】：更新 `inspectingSnapshot` 并输出轻微触觉。
    public func inspect(_ snapshot: AchievementProgressSnapshot) {
        sensoryFeedback?.trigger(.layerToggle)
        inspectingSnapshot = snapshot
    }
}
