import Foundation

/// 【职责说明】：代表用户在「声音设计工作室」精心调校并保存的自定义声音配方，包含基础声源、发声宏参数、通道 DSP 链及双耳配置。
/// 【设计模式】：领域实体（Domain Entity，值语义并发安全）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 `Sendable` 并发安全规范，彻底脱离底层数据库模型。
public struct CustomSound: Identifiable, Codable, Equatable, Hashable, Sendable {
    /// 自定义声音唯一标识符
    public let id: UUID
    /// 用户命名的声音标题（如「暮秋松风檐雨」、「深潜 Theta 颂钵」）
    public var name: String
    /// 简短音色手记备注
    public var notes: String
    /// 底层承载的程序化合成器类型
    public var baseKind: SoundKind
    /// 推荐混音音量（0.0 ~ 1.0）
    public var volume: Double
    /// 推荐明暗滤波器系数（0.0 ~ 1.0）
    public var tone: Double
    /// 可选双耳节拍载波频率（Hz）
    public var binauralCarrierHz: Double?
    /// 可选双耳节拍差频（Hz）
    public var binauralBeatHz: Double?
    /// 4 维合成器微观发声宏参数
    public var designParams: SoundDesignParameterSet
    /// 绑定在声音配方上的独立通道 DSP 链配置（EQ + 动态 + 空间化 + 混响 Send）
    public var dspConfig: ChannelDSPConfig
    /// 创建时间戳
    public let createdAt: Date
    /// 最近编辑时间戳
    public var updatedAt: Date

    /// 【业务意图】：构建经参数归一化与空标题兜底校验的自定义声音实体。
    /// 【边界条件】：空白名称自动回退为 `"\(baseKind.displayName) · 自定"`；音高与音量安全钳位。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        id: UUID = UUID(),
        name: String,
        notes: String = "",
        baseKind: SoundKind,
        volume: Double = 0.65,
        tone: Double = 0.52,
        binauralCarrierHz: Double? = nil,
        binauralBeatHz: Double? = nil,
        designParams: SoundDesignParameterSet = .neutral,
        dspConfig: ChannelDSPConfig = .default,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = id
        self.name = trimmed.isEmpty ? "\(baseKind.displayName) · 自定" : trimmed
        self.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        self.baseKind = baseKind
        self.volume = min(max(volume.isFinite ? volume : 0.65, 0.0), 1.0)
        self.tone = min(max(tone.isFinite ? tone : 0.52, 0.0), 1.0)
        self.binauralCarrierHz = binauralCarrierHz
        self.binauralBeatHz = binauralBeatHz
        self.designParams = designParams
        self.dspConfig = dspConfig
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// 【业务意图】：将当前自定义声音配方直接实例化为可加入混音台或声景的 `SoundLayer`。
    /// 【边界条件】：可指定独立 `layerID` 与排序序号，不干扰原槽位身份。
    /// 【副作用】：纯值转换，无副作用。
    public func makeSoundLayer(layerID: UUID = UUID(), sortOrder: Int = 0) -> SoundLayer {
        SoundLayer(
            id: layerID,
            kind: baseKind,
            volume: volume,
            pan: 0.0,
            tone: tone,
            isMuted: false,
            sortOrder: sortOrder,
            binauralCarrierHz: binauralCarrierHz,
            binauralBeatHz: binauralBeatHz,
            designParams: designParams,
            dspConfig: dspConfig,
            customSoundID: id,
            customSoundName: name
        )
    }
}
