import Foundation
import SwiftData

/// 【职责说明】：基于 SwiftData `@ModelActor` 的多日疗愈计划进度并发安全持久化仓储。
/// 【设计模式】：仓储模式（Repository Pattern）+ Actor 串行隔离器。
/// 【设计原则】：遵循单一职责原则(SRP)、里氏替换原则(LSP)与并发边界隔离原则。
@ModelActor
public actor SwiftDataProgramProgressRepository: HealingProgramProgressRepository {
    /// 【业务意图】：拉取全部已加入疗愈计划进度记录（按开始时间倒序）。
    /// 【边界条件】：读取异常包装为 `HushError.persistenceFailure`。
    /// 【副作用】：执行只读数据库查询。
    public func fetchAll() async throws -> [ProgramEnrollmentRecord] {
        do {
            let descriptor = FetchDescriptor<ProgramProgressEntity>(
                sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
            )
            return try modelContext.fetch(descriptor).map { $0.toDomain() }
        } catch {
            throw HushError.persistenceFailure("读取疗愈计划进度失败: \(error.localizedDescription)")
        }
    }

    /// 【业务意图】：按计划稳定标识符精确查询单条进度档案。
    /// 【边界条件】：不存在返回 `nil`。
    /// 【副作用】：只读数据库查询。
    public func fetch(programID: String) async throws -> ProgramEnrollmentRecord? {
        do {
            var descriptor = FetchDescriptor<ProgramProgressEntity>(
                predicate: #Predicate { $0.programID == programID }
            )
            descriptor.fetchLimit = 1
            return try modelContext.fetch(descriptor).first?.toDomain()
        } catch {
            throw HushError.persistenceFailure("查询疗愈计划进度失败: \(error.localizedDescription)")
        }
    }

    /// 【业务意图】：新增或覆写保存指定疗愈计划进度记录。
    /// 【边界条件】：相同 `programID` 原地更新而不产生重复记录。
    /// 【副作用】：写入并持久化至 SQLite / 内存容器。
    public func save(_ record: ProgramEnrollmentRecord) async throws {
        do {
            let targetID = record.programID
            var descriptor = FetchDescriptor<ProgramProgressEntity>(
                predicate: #Predicate { $0.programID == targetID }
            )
            descriptor.fetchLimit = 1

            if let existing = try modelContext.fetch(descriptor).first {
                existing.update(from: record)
            } else {
                modelContext.insert(ProgramProgressEntity(from: record))
            }
            try modelContext.save()
        } catch {
            throw HushError.persistenceFailure("保存疗愈计划进度失败: \(error.localizedDescription)")
        }
    }

    /// 【业务意图】：删除指定计划进度以支持用户重修或重置课程。
    /// 【边界条件】：目标不存在时安全返回。
    /// 【副作用】：从容器移除目标记录。
    public func delete(programID: String) async throws {
        do {
            let descriptor = FetchDescriptor<ProgramProgressEntity>(
                predicate: #Predicate { $0.programID == programID }
            )
            for item in try modelContext.fetch(descriptor) {
                modelContext.delete(item)
            }
            try modelContext.save()
        } catch {
            throw HushError.persistenceFailure("删除疗愈计划进度失败: \(error.localizedDescription)")
        }
    }
}
