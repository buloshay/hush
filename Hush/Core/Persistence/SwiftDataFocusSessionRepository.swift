import Foundation
import SwiftData

/// 【职责说明】：基于 SwiftData `@ModelActor` 实现的专注与睡眠会话仓储。
/// 【设计模式】：仓储模式（Repository Pattern）。
/// 【设计原则】：遵循单一职责原则(SRP)与并发隔离原则，对外仅返回纯值类型 `FocusSession`。
@ModelActor
public actor SwiftDataFocusSessionRepository: FocusSessionRepository {
    /// 【业务意图】：按开始时间倒序拉取最近若干条计时会话记录。
    /// 【边界条件】：当 `limit <= 0` 时直接返回空数组，不执行无意义数据库查询。
    /// 【副作用】：读取本地 SwiftData 存储。
    public func fetchRecent(limit: Int) async throws -> [FocusSession] {
        guard limit > 0 else { return [] }
        do {
            var descriptor = FetchDescriptor<FocusSessionEntity>(
                sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
            )
            descriptor.fetchLimit = limit
            let entities = try modelContext.fetch(descriptor)
            return entities.map { $0.toDomain() }
        } catch {
            throw HushError.persistenceFailure(error.localizedDescription)
        }
    }

    /// 【业务意图】：按开始时间倒序拉取全部持久化专注与睡眠会话记录。
    /// 【边界条件】：空数据库返回空数组；底层异常统一包装为 `HushError.persistenceFailure`。
    /// 【副作用】：执行只读 SwiftData 查询。
    public func fetchAll() async throws -> [FocusSession] {
        do {
            let descriptor = FetchDescriptor<FocusSessionEntity>(
                sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
            )
            let entities = try modelContext.fetch(descriptor)
            return entities.map { $0.toDomain() }
        } catch {
            throw HushError.persistenceFailure(error.localizedDescription)
        }
    }

    /// 【业务意图】：保存一条新的计时会话或更新已有会话的结束状态与实际时长。
    /// 【边界条件】：若相同 `id` 已存在则原地更新可变字段；失败统一包装为 `HushError.persistenceFailure`。
    /// 【副作用】：写入本地 SwiftData 存储并提交事务。
    public func save(_ session: FocusSession) async throws {
        do {
            let targetID = session.id
            var descriptor = FetchDescriptor<FocusSessionEntity>(
                predicate: #Predicate { $0.id == targetID }
            )
            descriptor.fetchLimit = 1

            if let existing = try modelContext.fetch(descriptor).first {
                existing.modeRawValue = session.mode.rawValue
                existing.soundscapeID = session.soundscapeID
                existing.soundscapeName = session.soundscapeName
                existing.plannedDurationSeconds = session.plannedDurationSeconds
                existing.actualDurationSeconds = session.actualDurationSeconds
                existing.startedAt = session.startedAt
                existing.endedAt = session.endedAt
                existing.statusRawValue = session.status.rawValue
            } else {
                modelContext.insert(FocusSessionEntity(from: session))
            }
            try modelContext.save()
        } catch {
            throw HushError.persistenceFailure(error.localizedDescription)
        }
    }

    /// 【业务意图】：按唯一 ID 删除一条历史计时记录。
    /// 【边界条件】：记录不存在时幂等返回。
    /// 【副作用】：从本地存储删除指定记录。
    public func delete(id: UUID) async throws {
        do {
            let targetID = id
            var descriptor = FetchDescriptor<FocusSessionEntity>(
                predicate: #Predicate { $0.id == targetID }
            )
            descriptor.fetchLimit = 1

            guard let existing = try modelContext.fetch(descriptor).first else {
                return
            }
            modelContext.delete(existing)
            try modelContext.save()
        } catch {
            throw HushError.persistenceFailure(error.localizedDescription)
        }
    }

    /// 【业务意图】：清空全部历史专注与伴眠会话记录，用于全局设置中的数据重置功能。
    /// 【边界条件】：遍历删除托管实体以确保同时兼容磁盘 SQLite 与测试内存容器。
    /// 【副作用】：永久删除本地库中全部 `FocusSessionEntity` 记录并提交事务。
    public func deleteAll() async throws {
        do {
            let entities = try modelContext.fetch(FetchDescriptor<FocusSessionEntity>())
            guard !entities.isEmpty else { return }
            for entity in entities {
                modelContext.delete(entity)
            }
            try modelContext.save()
        } catch {
            throw HushError.persistenceFailure(error.localizedDescription)
        }
    }
}
