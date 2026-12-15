import Foundation
import SwiftData

/// 【职责说明】：SwiftData 成就解锁印记持久化实体，保存解锁日期与是否已完成仪式感展示标记。
/// 【设计模式】：持久化实体（Persistence Entity）。
/// 【设计原则】：遵循单一职责原则(SRP)与隔离原则。
@Model
final class AchievementUnlockEntity {
    /// 对应 `AchievementID.rawValue` 唯一索引
    @Attribute(.unique) var achievementIDRaw: String
    /// 解锁达成时间戳
    var unlockedAt: Date
    /// 是否已完成顶部横幅与触觉庆祝
    var hasBeenCelebrated: Bool

    /// 【业务意图】：由领域解锁记录构造持久化实体。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：初始化托管对象。
    init(from domain: AchievementUnlockRecord) {
        self.achievementIDRaw = domain.achievementID.rawValue
        self.unlockedAt = domain.unlockedAt
        self.hasBeenCelebrated = domain.hasBeenCelebrated
    }

    /// 【业务意图】：将持久化实体解码还原为领域值对象。
    /// 【边界条件】：若遇到历史/未知成就枚举 ID 返回 `nil` 安全忽略，不导致异常。
    /// 【副作用】：纯只读转换。
    func toDomain() -> AchievementUnlockRecord? {
        guard let achievementID = AchievementID(rawValue: achievementIDRaw) else {
            return nil
        }
        return AchievementUnlockRecord(
            achievementID: achievementID,
            unlockedAt: unlockedAt,
            hasBeenCelebrated: hasBeenCelebrated
        )
    }
}
