import Foundation
import os

/// 【职责说明】：持久化管理用户四季限定声景合集播放足迹的协议端口（100% 本地 `UserDefaults` 存储）。
/// 【设计模式】：依赖倒置端口协议（Port Protocol）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与接口隔离原则(ISP)。
public protocol SeasonalHistoryStoring: Sendable {
    func playedSeasons() -> Set<HushSeason>
    @discardableResult
    func markSeasonPlayed(_ season: HushSeason) -> Set<HushSeason>
    func lastInspectedSeason() -> HushSeason?
    func saveLastInspectedSeason(_ season: HushSeason)
    func resetHistory()
}

/// 【职责说明】：线程安全的 `UserDefaults` 四季游玩足迹适配器，支持测试传入独立 `suiteName` 完全隔离正式数据。
/// 【设计模式】：本地仓储适配器（UserDefaults Repository Adapter）。
/// 【设计原则】：遵循单一职责原则(SRP)与线程互斥锁保护原则。
public final class UserDefaultsSeasonalHistoryStore: SeasonalHistoryStoring, @unchecked Sendable {
    private let suiteName: String?
    private let playedKey = "com.hush.seasonal.played_seasons.v1"
    private let lastInspectedKey = "com.hush.seasonal.last_inspected.v1"
    private let lock = OSAllocatedUnfairLock()

    /// 【业务意图】：构建四季播放足迹本地持久化存储。
    /// 【边界条件】：测试应注入独立 `suiteName`；无磁盘写入副作用。
    /// 【副作用】：无初始化读写。
    public init(suiteName: String? = nil) {
        self.suiteName = suiteName
    }

    public func playedSeasons() -> Set<HushSeason> {
        lock.withLock {
            let raw = makeDefaults().stringArray(forKey: playedKey) ?? []
            return Set(raw.compactMap { HushSeason(rawValue: $0) })
        }
    }

    @discardableResult
    public func markSeasonPlayed(_ season: HushSeason) -> Set<HushSeason> {
        lock.withLock {
            let defaults = makeDefaults()
            var set = Set((defaults.stringArray(forKey: playedKey) ?? []).compactMap { HushSeason(rawValue: $0) })
            set.insert(season)
            defaults.set(set.map(\.rawValue).sorted(), forKey: playedKey)
            return set
        }
    }

    public func lastInspectedSeason() -> HushSeason? {
        lock.withLock {
            guard let raw = makeDefaults().string(forKey: lastInspectedKey) else { return nil }
            return HushSeason(rawValue: raw)
        }
    }

    public func saveLastInspectedSeason(_ season: HushSeason) {
        lock.withLock {
            makeDefaults().set(season.rawValue, forKey: lastInspectedKey)
        }
    }

    public func resetHistory() {
        lock.withLock {
            let defaults = makeDefaults()
            defaults.removeObject(forKey: playedKey)
            defaults.removeObject(forKey: lastInspectedKey)
        }
    }

    private func makeDefaults() -> UserDefaults {
        if let suiteName, let scoped = UserDefaults(suiteName: suiteName) {
            return scoped
        }
        return .standard
    }
}
