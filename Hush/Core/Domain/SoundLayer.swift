import Foundation

/// 【职责说明】：表示声景中的一个独立程序化声层配置，包含音量、声像、音色滤波与排序索引。
/// 【设计模式】：值对象（Value Object），确保跨并发域传递时的不可变性与线程安全。
/// 【设计原则】：遵循单一职责原则(SRP)，仅表达声层领域参数，不掺杂 SwiftData 或 AVAudioEngine 细节。
public struct SoundLayer: Identifiable, Codable, Equatable, Hashable, Sendable {
    /// 声层唯一标识符
    public let id: UUID
    /// 声源合成类型
    public var kind: SoundKind
    /// 归一化音量（0.0 ~ 1.0）
    public var volume: Double
    /// 立体声声像（-1.0 左声道 ~ 1.0 右声道）
    public var pan: Double
    /// 音色明暗滤波系数（0.0 极暗 ~ 1.0 明亮）
    public var tone: Double
    /// 是否静音
    public var isMuted: Bool
    /// 在声景中的稳定排序序号
    public var sortOrder: Int
    /// 可选双耳节拍载波频率（Hz，仅 `.binauralBeats` 等双耳声源使用）
    public var binauralCarrierHz: Double?
    /// 可选双耳节拍差频频率（Hz，仅 `.binauralBeats` 使用）
    public var binauralBeatHz: Double?
    /// 可选声音设计四维微观发声参数（来自声音设计工作室）
    public var designParams: SoundDesignParameterSet?
    /// 可选通道 DSP 效果链配置（EQ + 动态 + 空间化 + 混响 Send）
    public var dspConfig: ChannelDSPConfig?
    /// 若来自用户自建声音配方，关联的 `CustomSound` ID
    public var customSoundID: UUID?
    /// 若来自用户自建声音配方，展示用的自定义声音名
    public var customSoundName: String?

    /// 【职责说明】：显式声明编码键集合，确保新增双耳节拍及 DSP 字段对历史 JSON 完全向后兼容。
    /// 【设计模式】：序列化映射键（CodingKeys）。
    /// 【设计原则】：遵循单一职责原则(SRP)。
    private enum CodingKeys: String, CodingKey {
        case id
        case kind
        case volume
        case pan
        case tone
        case isMuted
        case sortOrder
        case binauralCarrierHz
        case binauralBeatHz
        case designParams
        case dspConfig
        case customSoundID
        case customSoundName
    }

    /// 【业务意图】：构造经过安全边界裁剪的声层值对象，防止非法声学参数传入引擎层。
    /// 【边界条件】：`volume` 与 `tone` 被裁剪到 `0.0...1.0`，`pan` 被裁剪到 `-1.0...1.0`，`sortOrder` 最小为 `0`；双耳参数按 `BinauralBeatConfig` 安全钳位。
    /// 【副作用】：纯值初始化，无副作用。
    public init(
        id: UUID = UUID(),
        kind: SoundKind,
        volume: Double = 0.65,
        pan: Double = 0.0,
        tone: Double = 0.5,
        isMuted: Bool = false,
        sortOrder: Int = 0,
        binauralCarrierHz: Double? = nil,
        binauralBeatHz: Double? = nil,
        designParams: SoundDesignParameterSet? = nil,
        dspConfig: ChannelDSPConfig? = nil,
        customSoundID: UUID? = nil,
        customSoundName: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.volume = Self.clamp(volume, min: 0.0, max: 1.0)
        self.pan = Self.clamp(pan, min: -1.0, max: 1.0)
        self.tone = Self.clamp(tone, min: 0.0, max: 1.0)
        self.isMuted = isMuted
        self.sortOrder = max(0, sortOrder)
        if let binauralCarrierHz, binauralCarrierHz.isFinite {
            self.binauralCarrierHz = Self.clamp(
                binauralCarrierHz,
                min: BinauralBeatConfig.carrierRangeHz.lowerBound,
                max: BinauralBeatConfig.carrierRangeHz.upperBound
            )
        } else {
            self.binauralCarrierHz = nil
        }
        if let binauralBeatHz, binauralBeatHz.isFinite {
            self.binauralBeatHz = Self.clamp(
                binauralBeatHz,
                min: BinauralBeatConfig.beatRangeHz.lowerBound,
                max: BinauralBeatConfig.beatRangeHz.upperBound
            )
        } else {
            self.binauralBeatHz = nil
        }
        self.designParams = designParams
        self.dspConfig = dspConfig
        self.customSoundID = customSoundID
        if let customSoundName {
            let trimmed = customSoundName.trimmingCharacters(in: .whitespacesAndNewlines)
            self.customSoundName = trimmed.isEmpty ? nil : trimmed
        } else {
            self.customSoundName = nil
        }
    }

    /// 【业务意图】：向后兼容反序列化，旧版 JSON 缺少双耳扩展字段时安全保留为 `nil`。
    /// 【边界条件】：使用 `decodeIfPresent` 避免升级后无法读取旧工作台快照。
    /// 【副作用】：纯解码构造。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(UUID.self, forKey: .id)
        let kind = try container.decode(SoundKind.self, forKey: .kind)
        let volume = try container.decode(Double.self, forKey: .volume)
        let pan = try container.decode(Double.self, forKey: .pan)
        let tone = try container.decode(Double.self, forKey: .tone)
        let isMuted = try container.decode(Bool.self, forKey: .isMuted)
        let sortOrder = try container.decode(Int.self, forKey: .sortOrder)
        let carrier = try container.decodeIfPresent(Double.self, forKey: .binauralCarrierHz)
        let beat = try container.decodeIfPresent(Double.self, forKey: .binauralBeatHz)
        let designParams = try container.decodeIfPresent(SoundDesignParameterSet.self, forKey: .designParams)
        let dspConfig = try container.decodeIfPresent(ChannelDSPConfig.self, forKey: .dspConfig)
        let customSoundID = try container.decodeIfPresent(UUID.self, forKey: .customSoundID)
        let customSoundName = try container.decodeIfPresent(String.self, forKey: .customSoundName)
        self.init(
            id: id,
            kind: kind,
            volume: volume,
            pan: pan,
            tone: tone,
            isMuted: isMuted,
            sortOrder: sortOrder,
            binauralCarrierHz: carrier,
            binauralBeatHz: beat,
            designParams: designParams,
            dspConfig: dspConfig,
            customSoundID: customSoundID,
            customSoundName: customSoundName
        )
    }

    /// 【业务意图】：解析当前声层的有效双耳节拍参数配置，未显式设定时回落默认 Alpha 10Hz。
    /// 【边界条件】：数值均处于 `BinauralBeatConfig` 合法区间。
    /// 【副作用】：纯只读计算。
    public var resolvedBinauralConfig: BinauralBeatConfig {
        BinauralBeatConfig(
            carrierFrequencyHz: binauralCarrierHz ?? BinauralBeatConfig.default.carrierFrequencyHz,
            beatFrequencyHz: binauralBeatHz ?? BinauralBeatConfig.default.beatFrequencyHz
        )
    }

    /// 【业务意图】：解析当前声层的四维合成器设计参数，未设定时回落中性默认 `.neutral`。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：纯只读计算。
    public var resolvedDesignParams: SoundDesignParameterSet {
        designParams ?? .neutral
    }

    /// 【业务意图】：解析当前声层的通道 DSP 链配置，未设定时回落旁路默认 `.default`。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：纯只读计算。
    public var resolvedDSPConfig: ChannelDSPConfig {
        dspConfig ?? .default
    }

    /// 【业务意图】：将任意浮点参数限制在合法闭区间内，防止 NaN 或越界值破坏音频渲染节点。
    /// 【边界条件】：当输入为 NaN 时回退为下界 `minValue`；当 `minValue > maxValue` 时直接返回 `minValue`。
    /// 【副作用】：纯数学计算，无副作用。
    private static func clamp(_ value: Double, min minValue: Double, max maxValue: Double) -> Double {
        guard !value.isNaN, minValue <= maxValue else { return minValue }
        return Swift.min(Swift.max(value, minValue), maxValue)
    }
}
