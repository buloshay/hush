import Foundation
import SwiftData

/// 【职责说明】：基于 SwiftData `@ModelActor` 实现的声景仓储，在独立并发执行器上安全执行所有数据库操作。
/// 【设计模式】：仓储模式（Repository Pattern）+ 数据映射器（Data Mapper）。
/// 【设计原则】：遵循单一职责原则(SRP)、里氏替换原则(LSP)与并发隔离原则，不向外部泄露任何 `@Model` 实例。
@ModelActor
public actor SwiftDataSoundscapeRepository: SoundscapeRepository {
    /// 【业务意图】：按更新时间倒序读取全部已持久化的声景聚合模型。
    /// 【边界条件】：存储为空时返回空数组；底层读取异常统一转换为 `HushError.persistenceFailure`。
    /// 【副作用】：在仓储私有 `ModelContext` 上执行读取查询。
    public func fetchAll() async throws -> [Soundscape] {
        do {
            let descriptor = FetchDescriptor<SoundscapeEntity>(
                sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
            )
            let entities = try modelContext.fetch(descriptor)
            return entities.map { $0.toDomain() }
        } catch {
            throw HushError.persistenceFailure(error.localizedDescription)
        }
    }

    /// 【业务意图】：按唯一 ID 查询单个声景。
    /// 【边界条件】：不存在时返回 `nil`，不视作错误。
    /// 【副作用】：触发单条 SwiftData 谓词查询。
    public func fetch(id: UUID) async throws -> Soundscape? {
        do {
            let targetID = id
            var descriptor = FetchDescriptor<SoundscapeEntity>(
                predicate: #Predicate { $0.id == targetID }
            )
            descriptor.fetchLimit = 1
            return try modelContext.fetch(descriptor).first?.toDomain()
        } catch {
            throw HushError.persistenceFailure(error.localizedDescription)
        }
    }

    /// 【业务意图】：新增或全量更新一条声景记录及其有序声层列表。
    /// 【边界条件】：更新已有声景时显式清除旧 `SoundLayerEntity` 后重建，彻底避免孤儿声层残留。
    /// 【副作用】：写入并提交到本地 SwiftData 持久化存储。
    public func save(_ soundscape: Soundscape) async throws {
        do {
            let targetID = soundscape.id
            var descriptor = FetchDescriptor<SoundscapeEntity>(
                predicate: #Predicate { $0.id == targetID }
            )
            descriptor.fetchLimit = 1

            let reverbData: Data? = soundscape.reverbConfig.flatMap { try? JSONEncoder().encode($0) }
            let attributionData: Data? = soundscape.remixAttribution.flatMap { try? JSONEncoder().encode($0) }
            let entity: SoundscapeEntity
            if let existing = try modelContext.fetch(descriptor).first {
                existing.name = soundscape.name
                existing.subtitle = soundscape.subtitle
                existing.isFavorite = soundscape.isFavorite
                existing.isBuiltIn = soundscape.isBuiltIn
                existing.reverbConfigData = reverbData
                existing.attributionData = attributionData
                existing.updatedAt = soundscape.updatedAt

                for oldLayer in existing.layers {
                    modelContext.delete(oldLayer)
                }
                existing.layers.removeAll()
                entity = existing
            } else {
                let created = SoundscapeEntity(
                    id: soundscape.id,
                    name: soundscape.name,
                    subtitle: soundscape.subtitle,
                    isFavorite: soundscape.isFavorite,
                    isBuiltIn: soundscape.isBuiltIn,
                    reverbConfigData: reverbData,
                    attributionData: attributionData,
                    createdAt: soundscape.createdAt,
                    updatedAt: soundscape.updatedAt
                )
                modelContext.insert(created)
                entity = created
            }

            let orderedLayers = soundscape.layers.enumerated().map { index, layer in
                let designData = layer.designParams.flatMap { try? JSONEncoder().encode($0) }
                let dspData = layer.dspConfig.flatMap { try? JSONEncoder().encode($0) }
                return SoundLayerEntity(
                    id: layer.id,
                    kindRawValue: layer.kind.rawValue,
                    volume: layer.volume,
                    pan: layer.pan,
                    tone: layer.tone,
                    isMuted: layer.isMuted,
                    sortOrder: index,
                    binauralCarrierHz: layer.binauralCarrierHz,
                    binauralBeatHz: layer.binauralBeatHz,
                    designParamsData: designData,
                    dspConfigData: dspData,
                    customSoundID: layer.customSoundID,
                    customSoundName: layer.customSoundName,
                    soundscape: entity
                )
            }
            for layerEntity in orderedLayers {
                modelContext.insert(layerEntity)
            }
            entity.layers = orderedLayers

            try modelContext.save()
        } catch {
            throw HushError.persistenceFailure(error.localizedDescription)
        }
    }

    /// 【业务意图】：删除指定 ID 的声景及其级联声层。
    /// 【边界条件】：目标不存在时幂等直接返回，不抛出异常。
    /// 【副作用】：从本地存储永久移除目标记录并提交事务。
    public func delete(id: UUID) async throws {
        do {
            let targetID = id
            var descriptor = FetchDescriptor<SoundscapeEntity>(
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
}
