import Foundation

/// 【职责说明】：定义双耳节拍（Binaural Beats）的四大脑波频段预设，覆盖深度睡眠到高强度专注心流。
/// 【设计模式】：策略预设枚举（Brainwave Band Preset Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与并发安全原则(`Sendable`)，仅表达频段语义与推荐声学参数。
public enum BinauralBrainwaveBand: String, CaseIterable, Codable, Sendable, Identifiable {
    /// Delta 深度睡眠频段（0.5 ~ 4.0 Hz）
    case delta
    /// Theta 冥想内观频段（4.0 ~ 8.0 Hz）
    case theta
    /// Alpha 放松心流频段（8.0 ~ 13.0 Hz）
    case alpha
    /// Beta 深度专注频段（13.0 ~ 30.0 Hz）
    case beta

    /// 唯一标识符，复用枚举原始值
    public var id: String { rawValue }

    /// 【业务意图】：提供用于工作室界面与无障碍朗读的中文频段完整名称。
    /// 【边界条件】：覆盖全部 4 个枚举分支。
    /// 【副作用】：纯只读映射。
    public var displayName: String {
        switch self {
        case .delta:
            return "Delta 深度睡眠"
        case .theta:
            return "Theta 冥想内观"
        case .alpha:
            return "Alpha 放松心流"
        case .beta:
            return "Beta 深度专注"
        }
    }

    /// 【业务意图】：提供紧凑胶囊按钮展示的频段短标签。
    /// 【边界条件】：保持英文科学命名，便于与等宽频率读数对齐。
    /// 【副作用】：纯只读映射。
    public var shortLabel: String {
        switch self {
        case .delta:
            return "Delta"
        case .theta:
            return "Theta"
        case .alpha:
            return "Alpha"
        case .beta:
            return "Beta"
        }
    }

    /// 【业务意图】：返回当前脑波频段对应的双耳频差（Hz）有效区间。
    /// 【边界条件】：左闭右闭区间，衔接连续。
    /// 【副作用】：纯只读配置。
    public var frequencyRangeHz: ClosedRange<Double> {
        switch self {
        case .delta:
            return 0.5...4.0
        case .theta:
            return 4.0...8.0
        case .alpha:
            return 8.0...13.0
        case .beta:
            return 13.0...30.0
        }
    }

    /// 【业务意图】：提供切换该脑波频段时的推荐双耳频差中心值（Hz）。
    /// 【边界条件】：均位于各自 `frequencyRangeHz` 核心甜点区间。
    /// 【副作用】：纯只读配置。
    public var recommendedBeatHz: Double {
        switch self {
        case .delta:
            return 2.5
        case .theta:
            return 6.0
        case .alpha:
            return 10.0
        case .beta:
            return 16.0
        }
    }

    /// 【业务意图】：提供该脑波频段对应的温暖易听推荐载波基频（Hz）。
    /// 【边界条件】：处于 `BinauralBeatConfig.carrierRangeHz` 区间内。
    /// 【副作用】：纯只读配置。
    public var recommendedCarrierHz: Double {
        switch self {
        case .delta:
            return 160.0
        case .theta:
            return 180.0
        case .alpha:
            return 200.0
        case .beta:
            return 240.0
        }
    }

    /// 【业务意图】：根据任意双耳频差（Hz）自动归类所属脑波频段。
    /// 【边界条件】：超界数值按最接近端点归入 `.delta` 或 `.beta`；`NaN` 安全回落 `.alpha`。
    /// 【副作用】：纯函数分类。
    public static func band(forBeatHz beatHz: Double) -> BinauralBrainwaveBand {
        guard beatHz.isFinite else { return .alpha }
        switch beatHz {
        case ..<4.0:
            return .delta
        case 4.0..<8.0:
            return .theta
        case 8.0..<13.0:
            return .alpha
        default:
            return .beta
        }
    }
}

/// 【职责说明】：双耳节拍（Binaural Beats）完整调音配置值对象，封装载波频率、双耳频差与左右耳纯音精确频率计算。
/// 【设计模式】：不可变值对象（Value Object），保证声学安全边界。
/// 【设计原则】：遵循单一职责原则(SRP)与值语义并发安全原则(`Sendable`)。
public struct BinauralBeatConfig: Codable, Equatable, Hashable, Sendable {
    /// 允许设置的载波基准频率范围（80 ~ 500 Hz，兼顾耳机低频响应与长时聆听舒适度）
    public static let carrierRangeHz: ClosedRange<Double> = 80.0...500.0
    /// 允许设置的双耳频差范围（0.5 ~ 30.0 Hz，完整覆盖 Delta/Theta/Alpha/Beta）
    public static let beatRangeHz: ClosedRange<Double> = 0.5...30.0

    /// 默认双耳节拍参数（Alpha 10 Hz 心流，200 Hz 载波）
    public static let `default` = BinauralBeatConfig(
        carrierFrequencyHz: 200.0,
        beatFrequencyHz: 10.0
    )

    /// 中心载波基准频率（Hz）
    public var carrierFrequencyHz: Double
    /// 左右耳目标双耳频差（Hz）
    public var beatFrequencyHz: Double

    /// 【业务意图】：构建经合法物理音域钳位后的双耳节拍参数配置。
    /// 【边界条件】：非有限数值自动兜底为默认值；频率钳位到 `carrierRangeHz` 与 `beatRangeHz`。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        carrierFrequencyHz: Double = 200.0,
        beatFrequencyHz: Double = 10.0
    ) {
        let safeCarrier = carrierFrequencyHz.isFinite ? carrierFrequencyHz : 200.0
        let safeBeat = beatFrequencyHz.isFinite ? beatFrequencyHz : 10.0
        self.carrierFrequencyHz = min(max(safeCarrier, Self.carrierRangeHz.lowerBound), Self.carrierRangeHz.upperBound)
        self.beatFrequencyHz = min(max(safeBeat, Self.beatRangeHz.lowerBound), Self.beatRangeHz.upperBound)
    }

    /// 【业务意图】：计算左耳纯音振荡频率 $f_L = f_c - \Delta f / 2$。
    /// 【边界条件】：下限保护为 `20.0 Hz` 以始终落入可听频带。
    /// 【副作用】：纯数学计算。
    public var leftFrequencyHz: Double {
        max(20.0, carrierFrequencyHz - beatFrequencyHz * 0.5)
    }

    /// 【业务意图】：计算右耳纯音振荡频率 $f_R = f_c + \Delta f / 2$，保证 $f_R - f_L = \Delta f$。
    /// 【边界条件】：基于合法载波与频差区间始终远高于可听下限。
    /// 【副作用】：纯数学计算。
    public var rightFrequencyHz: Double {
        carrierFrequencyHz + beatFrequencyHz * 0.5
    }

    /// 【业务意图】：推导当前频差所属的脑波状态频段。
    /// 【边界条件】：委托 `BinauralBrainwaveBand.band(forBeatHz:)` 确定性映射。
    /// 【副作用】：纯只读计算。
    public var brainwaveBand: BinauralBrainwaveBand {
        BinauralBrainwaveBand.band(forBeatHz: beatFrequencyHz)
    }
}
