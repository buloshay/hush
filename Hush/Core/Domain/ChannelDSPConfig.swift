import Foundation

/// 【职责说明】：单通道三段参数化均衡器配置（低频搁架 Low Shelf + 中频参量 Peaking + 高频搁架 High Shelf），支持独立旁路开关。
/// 【设计模式】：不可变参数值对象（Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)与并发安全原则(`Sendable`)，对全部频率/增益/Q 值执行严格安全域钳位。
public struct ChannelEQConfig: Codable, Equatable, Hashable, Sendable {
    /// 是否旁路当前均衡器（`true` 时直通无相移滤波损耗）
    public var isBypassed: Bool
    /// 低频搁架拐点频率（40 ~ 500 Hz）
    public var lowShelfFreqHz: Double
    /// 低频搁架增益（-12 ~ +12 dB）
    public var lowShelfGainDB: Double
    /// 中频参量中心频率（200 ~ 6000 Hz）
    public var midPeakFreqHz: Double
    /// 中频参量峰值增益（-12 ~ +12 dB）
    public var midPeakGainDB: Double
    /// 中频参量品质因数 Q（0.4 ~ 8.0）
    public var midPeakQ: Double
    /// 高频搁架拐点频率（1500 ~ 14000 Hz）
    public var highShelfFreqHz: Double
    /// 高频搁架增益（-12 ~ +12 dB）
    public var highShelfGainDB: Double

    /// 默认旁路均衡配置
    public static let `default` = ChannelEQConfig()

    /// 【业务意图】：构建经声学安全区间校验的三段参量均衡器配置。
    /// 【边界条件】：所有频率、增益与 Q 值经有限性与区间钳位，避免双二阶滤波器极点逼近不稳定区。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        isBypassed: Bool = true,
        lowShelfFreqHz: Double = 120.0,
        lowShelfGainDB: Double = 0.0,
        midPeakFreqHz: Double = 1_000.0,
        midPeakGainDB: Double = 0.0,
        midPeakQ: Double = 1.2,
        highShelfFreqHz: Double = 5_000.0,
        highShelfGainDB: Double = 0.0
    ) {
        self.isBypassed = isBypassed
        self.lowShelfFreqHz = Self.clamp(lowShelfFreqHz, min: 40.0, max: 500.0, fallback: 120.0)
        self.lowShelfGainDB = Self.clamp(lowShelfGainDB, min: -12.0, max: 12.0, fallback: 0.0)
        self.midPeakFreqHz = Self.clamp(midPeakFreqHz, min: 200.0, max: 6_000.0, fallback: 1_000.0)
        self.midPeakGainDB = Self.clamp(midPeakGainDB, min: -12.0, max: 12.0, fallback: 0.0)
        self.midPeakQ = Self.clamp(midPeakQ, min: 0.4, max: 8.0, fallback: 1.2)
        self.highShelfFreqHz = Self.clamp(highShelfFreqHz, min: 1_500.0, max: 14_000.0, fallback: 5_000.0)
        self.highShelfGainDB = Self.clamp(highShelfGainDB, min: -12.0, max: 12.0, fallback: 0.0)
    }

    private static func clamp(_ value: Double, min minVal: Double, max maxVal: Double, fallback: Double) -> Double {
        let safe = value.isFinite ? value : fallback
        return Swift.min(Swift.max(safe, minVal), maxVal)
    }
}

/// 【职责说明】：单通道立体声联动动态处理器配置（压缩器 + 噪声门），用于塑形环境声呼吸感与抑制低电平本底起伏。
/// 【设计模式】：不可变参数值对象（Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)与实时音频线程无锁传参原则。
public struct ChannelDynamicsConfig: Codable, Equatable, Hashable, Sendable {
    /// 是否旁路通道动态处理
    public var isBypassed: Bool
    /// 压缩器启动阈值（-40 ~ 0 dBFS）
    public var compressorThresholdDB: Double
    /// 压缩比（1.0 ~ 12.0）
    public var compressorRatio: Double
    /// 启动时间常数（1 ~ 100 ms）
    public var attackMs: Double
    /// 释放时间常数（20 ~ 800 ms）
    public var releaseMs: Double
    /// 是否启用平滑噪声门
    public var gateEnabled: Bool
    /// 噪声门关断阈值（-80 ~ -10 dBFS）
    public var gateThresholdDB: Double

    /// 默认旁路动态配置
    public static let `default` = ChannelDynamicsConfig()

    /// 【业务意图】：构建经合法物理时间常数与分贝阈值校验的动态配置。
    /// 【边界条件】：压缩比最小 `1.0`，时间常数最小 `1ms` 防止除以零。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        isBypassed: Bool = true,
        compressorThresholdDB: Double = -14.0,
        compressorRatio: Double = 3.0,
        attackMs: Double = 12.0,
        releaseMs: Double = 140.0,
        gateEnabled: Bool = false,
        gateThresholdDB: Double = -60.0
    ) {
        self.isBypassed = isBypassed
        self.compressorThresholdDB = Self.clamp(compressorThresholdDB, min: -40.0, max: 0.0, fallback: -14.0)
        self.compressorRatio = Self.clamp(compressorRatio, min: 1.0, max: 12.0, fallback: 3.0)
        self.attackMs = Self.clamp(attackMs, min: 1.0, max: 100.0, fallback: 12.0)
        self.releaseMs = Self.clamp(releaseMs, min: 20.0, max: 800.0, fallback: 140.0)
        self.gateEnabled = gateEnabled
        self.gateThresholdDB = Self.clamp(gateThresholdDB, min: -80.0, max: -10.0, fallback: -60.0)
    }

    private static func clamp(_ value: Double, min minVal: Double, max maxVal: Double, fallback: Double) -> Double {
        let safe = value.isFinite ? value : fallback
        return Swift.min(Swift.max(safe, minVal), maxVal)
    }
}

/// 【职责说明】：单通道双耳空间化定位配置（HRTF 头影微延迟方位 + Mid/Side 声场宽度 + Schroeder 全通去相关）。
/// 【设计模式】：不可变参数值对象（Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct ChannelSpatialConfig: Codable, Equatable, Hashable, Sendable {
    /// 是否旁路通道空间化处理
    public var isBypassed: Bool
    /// 声像水平方位（-1.0 极左 ~ 0.0 正中 ~ +1.0 极右）
    public var azimuth: Double
    /// 立体声声场宽度（0.0 单声道 ~ 1.0 原生立体 ~ 2.0 宽广扩展）
    public var stereoWidth: Double
    /// 双耳全通去相关深度（0.0 ~ 1.0），在耳机端显著拓展横向包络纵深
    public var binauralDecorrelation: Double

    /// 默认旁路空间配置
    public static let `default` = ChannelSpatialConfig()

    /// 【业务意图】：构建空间化定位参数对象。
    /// 【边界条件】：所有参数严格约束在安全区间内。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        isBypassed: Bool = true,
        azimuth: Double = 0.0,
        stereoWidth: Double = 1.0,
        binauralDecorrelation: Double = 0.35
    ) {
        self.isBypassed = isBypassed
        self.azimuth = Self.clamp(azimuth, min: -1.0, max: 1.0, fallback: 0.0)
        self.stereoWidth = Self.clamp(stereoWidth, min: 0.0, max: 2.0, fallback: 1.0)
        self.binauralDecorrelation = Self.clamp(binauralDecorrelation, min: 0.0, max: 1.0, fallback: 0.35)
    }

    private static func clamp(_ value: Double, min minVal: Double, max maxVal: Double, fallback: Double) -> Double {
        let safe = value.isFinite ? value : fallback
        return Swift.min(Swift.max(safe, minVal), maxVal)
    }
}

/// 【职责说明】：单声层完整 DSP 效果链聚合配置，整合通道总旁路、三段参量均衡、动态压缩/噪声门、双耳空间化及全局混响发送量。
/// 【设计模式】：组合参数对象（Composite DSP Config DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与向后兼容演化原则。
public struct ChannelDSPConfig: Codable, Equatable, Hashable, Sendable {
    /// 通道效果链总旁路（为 `true` 时直接跳过 EQ/动态/空间处理器，仍保留可选混响 Send）
    public var isBypassed: Bool
    /// 三段参量均衡器配置
    public var eq: ChannelEQConfig
    /// 压缩器与噪声门动态配置
    public var dynamics: ChannelDynamicsConfig
    /// 方位角、声场宽度与去相关配置
    public var spatial: ChannelSpatialConfig
    /// 送往全局 Schroeder 混响总线的发送量（0.0 ~ 1.0）
    public var reverbSend: Double

    /// 默认零损耗全旁路配置
    public static let `default` = ChannelDSPConfig()

    /// 【业务意图】：构建单通道 DSP 效果链配置。
    /// 【边界条件】：`reverbSend` 钳位在 `0.0...1.0`。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        isBypassed: Bool = true,
        eq: ChannelEQConfig = .default,
        dynamics: ChannelDynamicsConfig = .default,
        spatial: ChannelSpatialConfig = .default,
        reverbSend: Double = 0.0
    ) {
        self.isBypassed = isBypassed
        self.eq = eq
        self.dynamics = dynamics
        self.spatial = spatial
        let safeSend = reverbSend.isFinite ? reverbSend : 0.0
        self.reverbSend = min(max(safeSend, 0.0), 1.0)
    }

    /// 【业务意图】：判断当前通道是否启用了至少一项有效音频 DSP 处理或混响发送。
    /// 【边界条件】：通道总旁路打开且混响发送归零时返回 `false`。
    /// 【副作用】：纯计算。
    public var hasActiveProcessing: Bool {
        if reverbSend > 0.005 {
            return true
        }
        guard !isBypassed else { return false }
        return !eq.isBypassed || !dynamics.isBypassed || !spatial.isBypassed
    }
}

/// 【职责说明】：全局 Schroeder 算法混响总线配置（Comb × 4 并联反馈 + Allpass × 2 串联扩散 + 预延时 + 高频阻尼）。
/// 【设计模式】：不可变总线参数对象（Reverb Bus Parameter DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与稳定性钳位原则。
public struct ReverbBusConfig: Codable, Equatable, Hashable, Sendable {
    /// 是否启用全局混响总线
    public var isEnabled: Bool
    /// 湿声混合比例（0.0 纯干 ~ 1.0 全湿回响）
    public var wetMix: Double
    /// 空间尺寸与反馈时长（0.10 ~ 0.95）
    public var roomSize: Double
    /// 早期反射前预延时（0 ~ 80 ms）
    public var preDelayMs: Double
    /// 高频空气吸收阻尼（0.0 明亮石头洞穴 ~ 1.0 温暖厚重木屋）
    public var damping: Double

    /// 关闭混响总线配置
    public static let off = ReverbBusConfig(isEnabled: false, wetMix: 0.0, roomSize: 0.55, preDelayMs: 12.0, damping: 0.45)
    /// 预设 1：温暖木质书房（短混响、柔高频）
    public static let intimateWoodRoom = ReverbBusConfig(isEnabled: true, wetMix: 0.24, roomSize: 0.46, preDelayMs: 10.0, damping: 0.65)
    /// 预设 2：空旷圣殿礼堂（绵长尾音、舒展空间）
    public static let cathedralHall = ReverbBusConfig(isEnabled: true, wetMix: 0.38, roomSize: 0.84, preDelayMs: 32.0, damping: 0.36)
    /// 预设 3：雾气山谷溶洞（较长预延时、深沉幽谷回声）
    public static let mistyCavern = ReverbBusConfig(isEnabled: true, wetMix: 0.42, roomSize: 0.88, preDelayMs: 48.0, damping: 0.52)

    /// 【业务意图】：构建经反馈稳定性与毫秒范围约束的混响总线配置。
    /// 【边界条件】：`roomSize` 上限严控 `0.95` 以保证梳状滤波器反馈极点严格位于单位圆内。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        isEnabled: Bool = false,
        wetMix: Double = 0.28,
        roomSize: Double = 0.68,
        preDelayMs: Double = 18.0,
        damping: Double = 0.45
    ) {
        self.isEnabled = isEnabled
        self.wetMix = Self.clamp(wetMix, min: 0.0, max: 1.0, fallback: 0.28)
        self.roomSize = Self.clamp(roomSize, min: 0.10, max: 0.95, fallback: 0.68)
        self.preDelayMs = Self.clamp(preDelayMs, min: 0.0, max: 80.0, fallback: 18.0)
        self.damping = Self.clamp(damping, min: 0.0, max: 1.0, fallback: 0.45)
    }

    private static func clamp(_ value: Double, min minVal: Double, max maxVal: Double, fallback: Double) -> Double {
        let safe = value.isFinite ? value : fallback
        return Swift.min(Swift.max(safe, minVal), maxVal)
    }
}
