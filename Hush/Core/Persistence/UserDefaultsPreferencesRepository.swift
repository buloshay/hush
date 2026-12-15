import Foundation
import os

/// 【职责说明】：基于 `UserDefaults` 的轻量应用偏好仓储实现，使用互斥锁保护编解码访问。
/// 【设计模式】：仓储模式（Repository Pattern）。
/// 【设计原则】：遵循单一职责原则(SRP)与里氏替换原则(LSP)，数据缺失或损坏时无感回退默认配置。
public final class UserDefaultsPreferencesRepository: PreferencesRepository, @unchecked Sendable {
    private let storageKey: String
    private let suiteName: String?
    private let lock = OSAllocatedUnfairLock()

    /// 【业务意图】：初始化偏好仓储，允许测试环境传入独立 `suiteName` 与键名进行隔离。
    /// 【边界条件】：`suiteName` 为 `nil` 时使用 `.standard`。
    /// 【副作用】：仅保存配置标识，不立即执行磁盘读写。
    public init(
        suiteName: String? = nil,
        storageKey: String = "com.hush.app.preferences.v1"
    ) {
        self.suiteName = suiteName
        self.storageKey = storageKey
    }

    /// 【业务意图】：从 `UserDefaults` 读取并反序列化应用偏好设置。
    /// 【边界条件】：尚未存储或 JSON 结构不兼容时返回 `AppPreferences.default`，绝不崩溃。
    /// 【副作用】：读取本地键值存储。
    public func load() -> AppPreferences {
        lock.withLock {
            let defaults = makeDefaults()
            guard let data = defaults.data(forKey: storageKey),
                  let decoded = try? JSONDecoder().decode(AppPreferences.self, from: data) else {
                return .default
            }
            return decoded
        }
    }

    /// 【业务意图】：将最新应用偏好序列化为 JSON 并持久化到 `UserDefaults`。
    /// 【边界条件】：编码失败时安全跳过，不覆盖原有效数据。
    /// 【副作用】：写入本地键值存储。
    public func save(_ preferences: AppPreferences) {
        lock.withLock {
            guard let data = try? JSONEncoder().encode(preferences) else {
                return
            }
            let defaults = makeDefaults()
            defaults.set(data, forKey: storageKey)
        }
    }

    /// 【业务意图】：按注入的 `suiteName` 获取对应的 `UserDefaults` 实例。
    /// 【边界条件】：若自定义 suite 创建失败，回退至 `.standard`。
    /// 【副作用】：无副作用。
    private func makeDefaults() -> UserDefaults {
        if let suiteName, let scoped = UserDefaults(suiteName: suiteName) {
            return scoped
        }
        return .standard
    }
}
