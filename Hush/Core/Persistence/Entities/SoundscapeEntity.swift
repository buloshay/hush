import Foundation
import SwiftData

/// 【职责说明】：SwiftData 声景持久化实体，仅用于基础设施层内部数据映射，严禁暴露给 UI 或领域层。
/// 【设计模式】：数据映射器实体（Data Mapper Entity），负责关系型/对象存储与领域聚合根转换。
/// 【设计原则】：遵循单一职责原则(SRP)与并发隔离原则，隔离不可跨线程传递的 `@Model` 对象。
@Model
final class SoundscapeEntity {
    /// 声景唯一标识符
    @Attribute(.unique) var id: UUID
    /// 声景名称
    var name: String
    /// 副标题描述
    var subtitle: String
    /// 是否收藏
    var isFavorite: Bool
    /// 是否内置预设
    var isBuiltIn: Bool
    /// 序列化后的全局混响总线配置载荷
    var reverbConfigData: Data?
    /// 序列化后的共创 Remix 署名血缘信息（可选，兼容轻量迁移）
    var attributionData: Data?
    /// 创建时间戳
    var createdAt: Date
    /// 更新时间戳
    var updatedAt: Date
    /// 级联关联的声层实体集合
    @Relationship(deleteRule: .cascade, inverse: \SoundLayerEntity.soundscape)
    var layers: [SoundLayerEntity] = []

    /// 【业务意图】：由领域模型字段构建 SwiftData 持久化实体。
    /// 【边界条件】：调用方负责在构建后单独绑定并插入 `layers` 关系，避免跨上下文引用异常。
    /// 【副作用】：初始化托管对象实例。
    init(
        id: UUID,
        name: String,
        subtitle: String,
        isFavorite: Bool,
        isBuiltIn: Bool,
        reverbConfigData: Data? = nil,
        attributionData: Data? = nil,
        createdAt: Date,
        updatedAt: Date
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.isFavorite = isFavorite
        self.isBuiltIn = isBuiltIn
        self.reverbConfigData = reverbConfigData
        self.attributionData = attributionData
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// 【业务意图】：将持久化实体安全转换为可跨线程传递的 `Sendable` 领域聚合模型。
    /// 【边界条件】：自动过滤无法识别的声源原始值，并按 `sortOrder` 升序排列声层。
    /// 【副作用】：纯只读映射，不修改托管对象上下文。
    func toDomain() -> Soundscape {
        let domainLayers = layers
            .compactMap { $0.toDomain() }
            .sorted { $0.sortOrder < $1.sortOrder }
        let reverbConfig: ReverbBusConfig? = {
            guard let data = reverbConfigData else { return nil }
            return try? JSONDecoder().decode(ReverbBusConfig.self, from: data)
        }()
        let remixAttribution: SoundscapeRemixAttribution? = {
            guard let data = attributionData else { return nil }
            return try? JSONDecoder().decode(SoundscapeRemixAttribution.self, from: data)
        }()

        return Soundscape(
            id: id,
            name: name,
            subtitle: subtitle,
            layers: domainLayers,
            isFavorite: isFavorite,
            isBuiltIn: isBuiltIn,
            reverbConfig: reverbConfig,
            remixAttribution: remixAttribution,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}
