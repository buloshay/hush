import Foundation
import SwiftData

/// 【职责说明】：基于 SwiftData `@ModelActor` 实现的自定义声音配方仓储，在独立串行执行器上安全处理声音研发档案的读写与清理。
/// 【设计模式】：仓储模式（Repository Pattern）+ 数据映射器。
/// 【设计原则】：遵循单一职责原则(SRP)、里氏替换原则(LSP)与并发隔离原则，绝不向外部泄露 `@Model` 托管对象。
@ModelActor
public actor SwiftDataCustomSoundRepository: CustomSoundRepository {
    /// 【业务意图】：按最近更新倒序获取全部已保存的自定义声音配方。
    /// 【边界条件】：存储为空时返回空数组；异常映射为 `HushError.persistenceFailure`。
    /// 【副作用】：触发只读 SwiftData 查询。
    public func fetchAll() async throws -> [CustomSound] {
        do {
            let descriptor = FetchDescriptor<CustomSoundEntity>(
                sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
            )
            return try modelContext.fetch(descriptor).compactMap { $0.toDomain() }
        } catch {
            throw HushError.persistenceFailure(error.localizedDescription)
        }
    }

    /// 【业务意图】：按唯一标识符查询单个自定义声音配方。
    /// 【边界条件】：未命中返回 `nil` 不抛异常。
    /// 【副作用】：触发单条查询。
    public func fetch(id: UUID) async throws -> CustomSound? {
        do {
            let targetID = id
            var descriptor = FetchDescriptor<CustomSoundEntity>(
                predicate: #Predicate { $0.id == targetID }
            )
            descriptor.fetchLimit = 1
            return try modelContext.fetch(descriptor).first?.toDomain()
        } catch {
            throw HushError.persistenceFailure(error.localizedDescription)
        }
    }

    /// 【业务意图】：新增或覆写保存自定义声音配方及其完整 DSP 与发声参数。
    /// 【边界条件】：同 `id` 存在时执行就地更新，保持单条唯一性。
    /// 【副作用】：写入并提交本地 SwiftData 上下文。
    public func save(_ sound: CustomSound) async throws {
        do {
            let targetID = sound.id
            var descriptor = FetchDescriptor<CustomSoundEntity>(
                predicate: #Predicate { $0.id == targetID }
            )
            descriptor.fetchLimit = 1

            if let existing = try modelContext.fetch(descriptor).first {
                existing.apply(from: sound)
            } else {
                let entity = CustomSoundEntity(from: sound)
                modelContext.insert(entity)
            }
            try modelContext.save()
        } catch {
            throw HushError.persistenceFailure(error.localizedDescription)
        }
    }

    /// 【业务意图】：删除指定自定义声音配方。
    /// 【边界条件】：不存在时幂等直接返回。
    /// 【副作用】：从本地数据库移除目标记录。
    public func delete(id: UUID) async throws {
        do {
            let targetID = id
            var descriptor = FetchDescriptor<CustomSoundEntity>(
                predicate: #Predicate { $0.id == targetID }
            )
            descriptor.fetchLimit = 1
            if let existing = try modelContext.fetch(descriptor).first {
                modelContext.delete(existing)
                try modelContext.save()
            }
        } catch {
            throw HushError.persistenceFailure(error.localizedDescription)
        }
    }
}
