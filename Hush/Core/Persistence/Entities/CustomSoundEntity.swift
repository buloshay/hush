import Foundation
import SwiftData

/// 【职责说明】：SwiftData 自定义声音配方持久化实体，隔离 `@Model` 托管上下文与领域值对象 `CustomSound`。
/// 【设计模式】：持久化数据映射器（Data Mapper Entity）。
/// 【设计原则】：遵循单一职责原则(SRP)与并发安全隔离原则，复杂嵌套 DSP/设计参数使用 JSON `Data` 存储保证轻量化迁移。
@Model
final class CustomSoundEntity {
    /// 声音唯一标识符
    @Attribute(.unique) var id: UUID
    /// 用户命名的声音标题
    var name: String
    /// 声音手记备注
    var notes: String
    /// 基础合成器原始枚举值
    var baseKindRawValue: String
    /// 推荐音量
    var volume: Double
    /// 推荐音色明暗
    var tone: Double
    /// 可选双耳载波频率
    var binauralCarrierHz: Double?
    /// 可选双耳差频
    var binauralBeatHz: Double?
    /// 序列化后的 `SoundDesignParameterSet` JSON 载荷
    var designParamsData: Data?
    /// 序列化后的 `ChannelDSPConfig` JSON 载荷
    var dspConfigData: Data?
    /// 创建时间
    var createdAt: Date
    /// 更新时间
    var updatedAt: Date

    /// 【业务意图】：使用 `CustomSound` 领域值对象构造托管持久化实体。
    /// 【边界条件】：JSON 编码异常时优雅降级为 `nil` 并由读取方回退默认参数。
    /// 【副作用】：初始化托管对象实例。
    init(from domain: CustomSound) {
        self.id = domain.id
        self.name = domain.name
        self.notes = domain.notes
        self.baseKindRawValue = domain.baseKind.rawValue
        self.volume = domain.volume
        self.tone = domain.tone
        self.binauralCarrierHz = domain.binauralCarrierHz
        self.binauralBeatHz = domain.binauralBeatHz
        self.designParamsData = try? JSONEncoder().encode(domain.designParams)
        self.dspConfigData = try? JSONEncoder().encode(domain.dspConfig)
        self.createdAt = domain.createdAt
        self.updatedAt = domain.updatedAt
    }

    /// 【业务意图】：将字段同步更新为最新领域值对象内容。
    /// 【边界条件】：保留原 `id` 与 `createdAt`。
    /// 【副作用】：修改托管实体属性。
    func apply(from domain: CustomSound) {
        self.name = domain.name
        self.notes = domain.notes
        self.baseKindRawValue = domain.baseKind.rawValue
        self.volume = domain.volume
        self.tone = domain.tone
        self.binauralCarrierHz = domain.binauralCarrierHz
        self.binauralBeatHz = domain.binauralBeatHz
        self.designParamsData = try? JSONEncoder().encode(domain.designParams)
        self.dspConfigData = try? JSONEncoder().encode(domain.dspConfig)
        self.updatedAt = domain.updatedAt
    }

    /// 【业务意图】：转换为纯 `Sendable` 领域值对象 `CustomSound`。
    /// 【边界条件】：若未知 `baseKindRawValue` 返回 `nil`；JSON 解码缺失回退中性默认参数。
    /// 【副作用】：纯只读映射。
    func toDomain() -> CustomSound? {
        guard let kind = SoundKind(rawValue: baseKindRawValue) else {
            return nil
        }
        let designParams: SoundDesignParameterSet = {
            guard let data = designParamsData,
                  let decoded = try? JSONDecoder().decode(SoundDesignParameterSet.self, from: data) else {
                return .neutral
            }
            return decoded
        }()
        let dspConfig: ChannelDSPConfig = {
            guard let data = dspConfigData,
                  let decoded = try? JSONDecoder().decode(ChannelDSPConfig.self, from: data) else {
                return .default
            }
            return decoded
        }()
        return CustomSound(
            id: id,
            name: name,
            notes: notes,
            baseKind: kind,
            volume: volume,
            tone: tone,
            binauralCarrierHz: binauralCarrierHz,
            binauralBeatHz: binauralBeatHz,
            designParams: designParams,
            dspConfig: dspConfig,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}
