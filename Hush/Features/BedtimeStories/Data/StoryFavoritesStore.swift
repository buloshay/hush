import Foundation
import os

/// 【职责说明】：持久化保存睡前故事收藏集合、已完成听读的故事 ID 与已完成的身体扫描放松脚本 ID 的仓库契约。
/// 【设计模式】：仓储接口（Repository Protocol）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与接口隔离原则(ISP)。
public protocol StoryFavoritesStoring: Sendable {
    /// 获取全部已收藏的故事或放松脚本 ID
    func favoriteIDs() -> Set<String>
    /// 获取全部已完整听完的睡前故事 ID（不包含放松脚本）
    func completedBedtimeStoryIDs() -> Set<String>
    /// 获取全部已完整完成的身体扫描与放松脚本 ID
    func completedRelaxationScriptIDs() -> Set<String>
    /// 切换指定篇目的收藏状态，返回切换后的最新是否已收藏
    @discardableResult
    func toggleFavorite(storyID: String) -> Bool
    /// 标记指定篇目已完成一次完整陪睡/放松阅读
    func markCompleted(storyID: String, kind: StoryKind)
    /// 清除全部收藏与完成档案（供数据重置使用）
    func resetAll()
}

/// 【职责说明】：基于 `UserDefaults` 的线程安全故事收藏与完成进度持久化仓储。
/// 【设计模式】：仓储实现（UserDefaults Repository）。
/// 【设计原则】：遵循单一职责原则(SRP)与里氏替换原则(LSP)，支持测试环境独立 `suiteName` 隔离。
public final class UserDefaultsStoryFavoritesStore: StoryFavoritesStoring, @unchecked Sendable {
    private struct Snapshot: Codable {
        var favorites: Set<String> = []
        var completedStories: Set<String> = []
        var completedScripts: Set<String> = []
    }

    private let suiteName: String?
    private let storageKey: String
    private let lock = OSAllocatedUnfairLock()

    /// 【业务意图】：构造故事与脚本收藏完成状态仓储。
    /// 【边界条件】：传入 `suiteName` 可完全隔离单元测验环境与宿主用户配置。
    /// 【副作用】：仅记录存储键名，不触发即时写盘。
    public init(
        suiteName: String? = nil,
        storageKey: String = "com.hush.stories.progress.v1"
    ) {
        self.suiteName = suiteName
        self.storageKey = storageKey
    }

    public func favoriteIDs() -> Set<String> {
        lock.withLock { loadLocked().favorites }
    }

    public func completedBedtimeStoryIDs() -> Set<String> {
        lock.withLock { loadLocked().completedStories }
    }

    public func completedRelaxationScriptIDs() -> Set<String> {
        lock.withLock { loadLocked().completedScripts }
    }

    @discardableResult
    public func toggleFavorite(storyID: String) -> Bool {
        lock.withLock {
            var snap = loadLocked()
            let nowFav: Bool
            if snap.favorites.contains(storyID) {
                snap.favorites.remove(storyID)
                nowFav = false
            } else {
                snap.favorites.insert(storyID)
                nowFav = true
            }
            saveLocked(snap)
            return nowFav
        }
    }

    public func markCompleted(storyID: String, kind: StoryKind) {
        lock.withLock {
            var snap = loadLocked()
            switch kind {
            case .bedtimeStory:
                snap.completedStories.insert(storyID)
            case .relaxationScript:
                snap.completedScripts.insert(storyID)
            }
            saveLocked(snap)
        }
    }

    public func resetAll() {
        lock.withLock {
            makeDefaults().removeObject(forKey: storageKey)
        }
    }

    private func loadLocked() -> Snapshot {
        let defaults = makeDefaults()
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(Snapshot.self, from: data) else {
            return Snapshot()
        }
        return decoded
    }

    private func saveLocked(_ snapshot: Snapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        makeDefaults().set(data, forKey: storageKey)
    }

    private func makeDefaults() -> UserDefaults {
        if let suiteName, let scoped = UserDefaults(suiteName: suiteName) {
            return scoped
        }
        return .standard
    }
}
