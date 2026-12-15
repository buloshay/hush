import Foundation
import os

/// 【职责说明】：持久化管理用户对声景市场精选配方的收藏、已导入记录与创作者署名昵称（100% 本地 `UserDefaults`，零服务端交互）。
/// 【设计模式】：依赖倒置端口协议（Port Protocol）+ `UserDefaults` 本地仓储适配器。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与严格 `Sendable` 并发安全原则。
public protocol SoundscapeMarketFavoritesStoring: Sendable {
    func favoriteListingIDs() -> Set<UUID>
    func toggleFavorite(listingID: UUID) -> Bool
    func importedListingIDs() -> Set<UUID>
    func markImported(listingID: UUID)
    func loadCreatorAlias() -> String
    func saveCreatorAlias(_ alias: String)
}

/// 【职责说明】：基于 `UserDefaults` 的声景市场本地偏好与署名仓储，支持通过自定义 `suiteName` 在单测中彻底隔离。
/// 【设计模式】：本地持久化仓储（UserDefaults Repository Adapter）。
/// 【设计原则】：遵循单一职责原则(SRP)与线程安全互斥锁保护原则。
public final class UserDefaultsSoundscapeMarketFavoritesStore: SoundscapeMarketFavoritesStoring, @unchecked Sendable {
    private let suiteName: String?
    private let favoritesKey = "com.hush.market.favorites.v1"
    private let importedKey = "com.hush.market.imported.v1"
    private let aliasKey = "com.hush.market.creatorAlias.v1"
    private let lock = OSAllocatedUnfairLock()

    /// 【业务意图】：构建声景市场本地状态仓储。
    /// 【边界条件】：测试环境传入独立 `suiteName` 避免污染主应用域。
    /// 【副作用】：无初始化磁盘读写。
    public init(suiteName: String? = nil) {
        self.suiteName = suiteName
    }

    public func favoriteListingIDs() -> Set<UUID> {
        lock.withLock {
            readUUIDSet(forKey: favoritesKey)
        }
    }

    @discardableResult
    public func toggleFavorite(listingID: UUID) -> Bool {
        lock.withLock {
            var current = readUUIDSet(forKey: favoritesKey)
            let nowFavorited: Bool
            if current.contains(listingID) {
                current.remove(listingID)
                nowFavorited = false
            } else {
                current.insert(listingID)
                nowFavorited = true
            }
            writeUUIDSet(current, forKey: favoritesKey)
            return nowFavorited
        }
    }

    public func importedListingIDs() -> Set<UUID> {
        lock.withLock {
            readUUIDSet(forKey: importedKey)
        }
    }

    public func markImported(listingID: UUID) {
        lock.withLock {
            var current = readUUIDSet(forKey: importedKey)
            current.insert(listingID)
            writeUUIDSet(current, forKey: importedKey)
        }
    }

    public func loadCreatorAlias() -> String {
        lock.withLock {
            let defaults = makeDefaults()
            let saved = defaults.string(forKey: aliasKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return saved.isEmpty ? "声屿旅人" : saved
        }
    }

    public func saveCreatorAlias(_ alias: String) {
        lock.withLock {
            let trimmed = alias.trimmingCharacters(in: .whitespacesAndNewlines)
            let defaults = makeDefaults()
            defaults.set(trimmed.isEmpty ? "声屿旅人" : trimmed, forKey: aliasKey)
        }
    }

    private func makeDefaults() -> UserDefaults {
        if let suiteName, let scoped = UserDefaults(suiteName: suiteName) {
            return scoped
        }
        return .standard
    }

    private func readUUIDSet(forKey key: String) -> Set<UUID> {
        let defaults = makeDefaults()
        let raw = defaults.stringArray(forKey: key) ?? []
        return Set(raw.compactMap(UUID.init(uuidString:)))
    }

    private func writeUUIDSet(_ set: Set<UUID>, forKey key: String) {
        let defaults = makeDefaults()
        let encoded = set.map(\.uuidString).sorted()
        defaults.set(encoded, forKey: key)
    }
}
