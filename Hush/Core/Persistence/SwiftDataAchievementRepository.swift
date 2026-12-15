import Foundation
import SwiftData

/// 【职责说明】：基于 SwiftData `@ModelActor` 的用户成就印记并发安全持久化仓储。
/// 【设计模式】：仓储模式（Repository Pattern）+ Actor 串行隔离器。
/// 【设计原则】：遵循单一职责原则(SRP)与并发安全原则。
@ModelActor
public actor SwiftDataAchievementRepository: AchievementRepository {
    /// 【业务意图】：拉取全部已点亮的成就解锁记录（按解锁时间倒序）。
    /// 【边界条件】：过滤掉未来版本废弃的未知枚举标识。
    /// 【副作用】：只读查询。
    public func fetchAllUnlocks() async throws -> [AchievementUnlockRecord] {
        do {
            let descriptor = FetchDescriptor<AchievementUnlockEntity>(
                sortBy: [SortDescriptor(\.unlockedAt, order: .reverse)]
            )
            return try modelContext.fetch(descriptor).compactMap { $0.toDomain() }
        } catch {
            throw HushError.persistenceFailure("读取成就档案失败: \(error.localizedDescription)")
        }
    }

    /// 【业务意图】：幂等持久化单条成就解锁印记，已存在时保留原始首次达成时间戳。
    /// 【边界条件】：防止重复解锁覆盖历史解锁日期。
    /// 【副作用】：写入本地持久化库。
    public func saveUnlock(_ record: AchievementUnlockRecord) async throws {
        do {
            let targetRaw = record.achievementID.rawValue
            var descriptor = FetchDescriptor<AchievementUnlockEntity>(
                predicate: #Predicate { $0.achievementIDRaw == targetRaw }
            )
            descriptor.fetchLimit = 1

            if let existing = try modelContext.fetch(descriptor).first {
                if record.hasBeenCelebrated && !existing.hasBeenCelebrated {
                    existing.hasBeenCelebrated = true
                    try modelContext.save()
                }
                return
            }

            modelContext.insert(AchievementUnlockEntity(from: record))
            try modelContext.save()
        } catch {
            throw HushError.persistenceFailure("保存成就解锁记录失败: \(error.localizedDescription)")
        }
    }

    /// 【业务意图】：将指定成就标记为已展示横幅庆祝，避免重复弹出。
    /// 【边界条件】：未找到记录时静默跳过。
    /// 【副作用】：更新持久化标记位。
    public func markCelebrated(id: AchievementID) async throws {
        do {
            let targetRaw = id.rawValue
            var descriptor = FetchDescriptor<AchievementUnlockEntity>(
                predicate: #Predicate { $0.achievementIDRaw == targetRaw }
            )
            descriptor.fetchLimit = 1
            if let existing = try modelContext.fetch(descriptor).first, !existing.hasBeenCelebrated {
                existing.hasBeenCelebrated = true
                try modelContext.save()
            }
        } catch {
            throw HushError.persistenceFailure("更新成就庆祝状态失败: \(error.localizedDescription)")
        }
    }

    /// 【业务意图】：清空全部成就记录以支持测试复位或手动清理。
    /// 【边界条件】：为空时幂等安全。
    /// 【副作用】：删除全部 `AchievementUnlockEntity`。
    public func deleteAll() async throws {
        do {
            let descriptor = FetchDescriptor<AchievementUnlockEntity>()
            for item in try modelContext.fetch(descriptor) {
                modelContext.delete(item)
            }
            try modelContext.save()
        } catch {
            throw HushError.persistenceFailure("清空成就档案失败: \(error.localizedDescription)")
        }
    }
}
