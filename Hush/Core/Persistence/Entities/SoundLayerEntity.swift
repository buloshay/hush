import Foundation
import SwiftData

/// 【职责说明】：SwiftData 声层持久化实体，记录单个声源在某声景中的混音参数及排序索引。
/// 【设计模式】：持久化实体（Persistence Entity），与 `SoundLayer` 值对象一一对应。
/// 【设计原则】：遵循单一职责原则(SRP)，通过显式 `sortOrder` 字段弥补关系数组无序性。
@Model
final class SoundLayerEntity {
    /// 声层唯一标识符
    @Attribute(.unique) var id: UUID
    /// 声源类型原始字符串，避免枚举迁移兼容性问题
    var kindRawValue: String
    /// 归一化音量（0.0 ~ 1.0）
    var volume: Double
    /// 立体声声像（-1.0 ~ 1.0）
    var pan: Double
    /// 音色滤波系数（0.0 ~ 1.0）
    var tone: Double
    /// 是否静音
    var isMuted: Bool
    /// 稳定排序序号
    var sortOrder: Int
    /// 可选双耳节拍载波频率（Hz）
    var binauralCarrierHz: Double?
    /// 可选双耳节拍频差（Hz）
    var binauralBeatHz: Double?
    /// 序列化后的声音设计参数集载荷
    var designParamsData: Data?
    /// 序列化后的单通道 DSP 效果链载荷
    var dspConfigData: Data?
    /// 关联自定义声音 ID
    var customSoundID: UUID?
    /// 关联自定义声音展示名称
    var customSoundName: String?
    /// 所属声景反向关系
    var soundscape: SoundscapeEntity?

    /// 【业务意图】：根据领域值对象 `SoundLayer` 构建 SwiftData 托管声层实体。
    /// 【边界条件】：`kindRawValue` 存储 `SoundKind.rawValue` 保证向后兼容。
    /// 【副作用】：初始化托管对象实例。
    init(
        id: UUID,
        kindRawValue: String,
        volume: Double,
        pan: Double,
        tone: Double,
        isMuted: Bool,
        sortOrder: Int,
        binauralCarrierHz: Double? = nil,
        binauralBeatHz: Double? = nil,
        designParamsData: Data? = nil,
        dspConfigData: Data? = nil,
        customSoundID: UUID? = nil,
        customSoundName: String? = nil,
        soundscape: SoundscapeEntity? = nil
    ) {
        self.id = id
        self.kindRawValue = kindRawValue
        self.volume = volume
        self.pan = pan
        self.tone = tone
        self.isMuted = isMuted
        self.sortOrder = sortOrder
        self.binauralCarrierHz = binauralCarrierHz
        self.binauralBeatHz = binauralBeatHz
        self.designParamsData = designParamsData
        self.dspConfigData = dspConfigData
        self.customSoundID = customSoundID
        self.customSoundName = customSoundName
        self.soundscape = soundscape
    }

    /// 【业务意图】：将持久化实体映射为安全的 `Sendable` 领域声层值对象。
    /// 【边界条件】：若历史数据中出现未知的 `kindRawValue`，返回 `nil` 以防止崩溃。
    /// 【副作用】：纯只读映射，无副作用。
    func toDomain() -> SoundLayer? {
        guard let kind = SoundKind(rawValue: kindRawValue) else {
            return nil
        }
        let decodedDesignParams: SoundDesignParameterSet? = {
            guard let data = designParamsData else { return nil }
            return try? JSONDecoder().decode(SoundDesignParameterSet.self, from: data)
        }()
        let decodedDSPConfig: ChannelDSPConfig? = {
            guard let data = dspConfigData else { return nil }
            return try? JSONDecoder().decode(ChannelDSPConfig.self, from: data)
        }()

        return SoundLayer(
            id: id,
            kind: kind,
            volume: volume,
            pan: pan,
            tone: tone,
            isMuted: isMuted,
            sortOrder: sortOrder,
            binauralCarrierHz: binauralCarrierHz,
            binauralBeatHz: binauralBeatHz,
            designParams: decodedDesignParams,
            dspConfig: decodedDSPConfig,
            customSoundID: customSoundID,
            customSoundName: customSoundName
        )
    }
}
