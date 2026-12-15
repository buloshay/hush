import Foundation

// MARK: - 节拍器核心领域与内核共享契约

/// 【职责说明】：程序化节拍器音色种类枚举，每类音色均对应独立的零分配合成策略实现。
/// 【设计模式】：策略标识枚举（Synthesis Timbre Strategy Key）。
/// 【设计原则】：遵循开闭原则(OCP)与并发安全(`Sendable`)。
public enum MetronomeTimbre: String, CaseIterable, Identifiable, Codable, Sendable {
    /// 机械摆钟擒纵器清脆滴答声
    case mechanicalTick
    /// 温润共鸣木鱼叩击声
    case woodblock
    /// 精准合成电子脉冲音
    case electronicPulse
    /// 通透青铜铃铛泛音鸣响
    case bellChime

    public var id: String { rawValue }

    /// 【业务意图】：提供用于 UI 与菜单栏展示的双语标题。
    /// 【边界条件】：全分支覆盖。
    /// 【副作用】：纯只读。
    public func displayName(isEnglish: Bool) -> String {
        switch self {
        case .mechanicalTick: return isEnglish ? "Mechanical Tick" : "机械滴答"
        case .woodblock: return isEnglish ? "Woodblock" : "木鱼叩响"
        case .electronicPulse: return isEnglish ? "Electronic Pulse" : "电子脉冲"
        case .bellChime: return isEnglish ? "Bell Chime" : "清脆铃铛"
        }
    }

    /// 【业务意图】：提供语义图标名。
    /// 【边界条件】：覆盖全部枚举分支。
    /// 【副作用】：纯计算属性。
    public var symbolName: String {
        switch self {
        case .mechanicalTick: return "metronome.fill"
        case .woodblock: return "capsule.portrait.fill"
        case .electronicPulse: return "waveform.path.ecg"
        case .bellChime: return "bell.fill"
        }
    }
}

/// 【职责说明】：单拍重音与静音音量等级，用于构建任意复杂拍号下的强弱律动分布。
/// 【设计模式】：阶梯增益值枚举（Accent Level Value Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum BeatAccentLevel: Int, CaseIterable, Codable, Sendable {
    /// 静音休止拍
    case mute = 0
    /// 极轻幽灵拍 / 弱拍过渡
    case ghost = 1
    /// 标准常态拍
    case normal = 2
    /// 次重音拍（常用于 5/4、6/8、7/8 复合分组强拍）
    case secondary = 3
    /// 小节首强重音拍
    case accent = 4

    /// 【业务意图】：映射为归一化振幅缩放因子。
    /// 【边界条件】：静音固定返回 `0.0`，重音固定返回 `1.0`。
    /// 【副作用】：纯只读。
    public var gainMultiplier: Float {
        switch self {
        case .mute: return 0.0
        case .ghost: return 0.34
        case .normal: return 0.68
        case .secondary: return 0.85
        case .accent: return 1.0
        }
    }

    /// 【业务意图】：点击重音格时循环切换下一音量等级（常态 -> 次重 -> 强重 -> 静音 -> 幽灵）。
    /// 【边界条件】：封闭循环。
    /// 【副作用】：纯值计算。
    public func nextLevel() -> BeatAccentLevel {
        switch self {
        case .normal: return .secondary
        case .secondary: return .accent
        case .accent: return .mute
        case .mute: return .ghost
        case .ghost: return .normal
        }
    }

    /// 【业务意图】：返回用于辅助功能读屏的双语重音等级文本。
    /// 【边界条件】：全分支覆盖。
    /// 【副作用】：纯只读。
    public func displayLabel(isEnglish: Bool) -> String {
        switch self {
        case .mute: return isEnglish ? "Mute" : "静音"
        case .ghost: return isEnglish ? "Soft" : "轻拍"
        case .normal: return isEnglish ? "Normal" : "普通"
        case .secondary: return isEnglish ? "Medium" : "次重音"
        case .accent: return isEnglish ? "Accent" : "重音"
        }
    }
}

/// 【职责说明】：每一主拍内部的细分律动模式（四分 / 八分 / 三连音 / 十六分）。
/// 【设计模式】：值枚举（Subdivision Spec Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum BeatSubdivision: String, CaseIterable, Identifiable, Codable, Sendable {
    case quarter
    case eighth
    case triplet
    case sixteenth

    public var id: String { rawValue }

    /// 每拍切分的子步进总数
    public var stepsPerBeat: Int {
        switch self {
        case .quarter: return 1
        case .eighth: return 2
        case .triplet: return 3
        case .sixteenth: return 4
        }
    }

    /// 音符谱面提示符
    public var symbolGlyph: String {
        switch self {
        case .quarter: return "♩"
        case .eighth: return "♫"
        case .triplet: return "3"
        case .sixteenth: return "♬"
        }
    }

    /// 【业务意图】：返回中英双语细分名称。
    /// 【边界条件】：全分支覆盖。
    /// 【副作用】：纯只读。
    public func displayName(isEnglish: Bool) -> String {
        switch self {
        case .quarter: return isEnglish ? "Quarter (1)" : "四分音符 (1)"
        case .eighth: return isEnglish ? "Eighth (2)" : "八分音符 (2)"
        case .triplet: return isEnglish ? "Triplet (3)" : "三连音 (3)"
        case .sixteenth: return isEnglish ? "Sixteenth (4)" : "十六分音符 (4)"
        }
    }
}

/// 【职责说明】：完整拍号值对象，支持常规拍号与复合奇拍（2/4、3/4、4/4、5/4、6/8、7/8、9/8、12/8 等）。
/// 【设计模式】：不可变值对象（TimeSignature Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)与值语义原则。
public struct TimeSignature: Equatable, Hashable, Codable, Sendable, Identifiable {
    /// 每小节包含的记数拍数（1 ~ 16）
    public let beatsPerBar: Int
    /// 拍号分母（4 或 8，决定以四分还是八分音符为一拍）
    public let beatUnit: Int

    public var id: String { label }

    /// 标准拍号文本（如 `"4/4"`、`"7/8"`）
    public var label: String { "\(beatsPerBar)/\(beatUnit)" }

    public static let twoFour = TimeSignature(beatsPerBar: 2, beatUnit: 4)
    public static let threeFour = TimeSignature(beatsPerBar: 3, beatUnit: 4)
    public static let fourFour = TimeSignature(beatsPerBar: 4, beatUnit: 4)
    public static let fiveFour = TimeSignature(beatsPerBar: 5, beatUnit: 4)
    public static let sixEight = TimeSignature(beatsPerBar: 6, beatUnit: 8)
    public static let sevenEight = TimeSignature(beatsPerBar: 7, beatUnit: 8)
    public static let nineEight = TimeSignature(beatsPerBar: 9, beatUnit: 8)
    public static let twelveEight = TimeSignature(beatsPerBar: 12, beatUnit: 8)

    /// 预置 8 套完整节拍器拍号预设目录
    public static let presets: [TimeSignature] = [
        .twoFour,
        .threeFour,
        .fourFour,
        .fiveFour,
        .sixEight,
        .sevenEight,
        .nineEight,
        .twelveEight
    ]

    /// 【业务意图】：构建受安全区间保护的拍号值对象。
    /// 【边界条件】：`beatsPerBar` 钳位在 `1...16`；`beatUnit` 自动归一化为 4 或 8。
    /// 【副作用】：纯值构造，无副作用。
    public init(beatsPerBar: Int, beatUnit: Int) {
        self.beatsPerBar = min(max(beatsPerBar, 1), 16)
        self.beatUnit = beatUnit == 8 ? 8 : 4
    }

    /// 【业务意图】：根据乐理分组惯例生成对应拍号默认重音配列（含 5/4 的 3+2 与 7/8 的 2+2+3 重音结构）。
    /// 【边界条件】：返回数组长度严格等于 `beatsPerBar`。
    /// 【副作用】：纯计算。
    public var defaultAccents: [BeatAccentLevel] {
        switch (beatsPerBar, beatUnit) {
        case (2, _):
            return [.accent, .normal]
        case (3, _):
            return [.accent, .normal, .normal]
        case (4, _):
            return [.accent, .normal, .secondary, .normal]
        case (5, _):
            return [.accent, .normal, .normal, .secondary, .normal]
        case (6, 8):
            return [.accent, .ghost, .ghost, .secondary, .ghost, .ghost]
        case (7, 8):
            return [.accent, .normal, .secondary, .normal, .secondary, .normal, .normal]
        case (9, 8):
            return [.accent, .ghost, .ghost, .secondary, .ghost, .ghost, .secondary, .ghost, .ghost]
        case (12, 8):
            return [.accent, .ghost, .ghost, .secondary, .ghost, .ghost, .secondary, .ghost, .ghost, .secondary, .ghost, .ghost]
        default:
            return (0..<beatsPerBar).map { $0 == 0 ? .accent : .normal }
        }
    }

    /// 【业务意图】：根据当前拍号与 BPM 计算主拍实际间隔秒数（以四分音符=60/BPM 或 八分复拍兼容标定）。
    /// 【边界条件】：`bpm` 安全钳位在 `30.0...308.0`。
    /// 【副作用】：纯计算。
    public func stepDurationSeconds(bpm: Double, subdivision: BeatSubdivision) -> Double {
        let clampedBPM = min(max(bpm.isFinite ? bpm : 120.0, 30.0), 308.0)
        // 对于 x/8 拍（如 6/8、7/8），BPM 直接以单拍（八分或点击步）推进以符合通用乐手电子节拍器习惯
        let beatSeconds = 60.0 / clampedBPM
        return beatSeconds / Double(max(1, subdivision.stepsPerBeat))
    }
}

/// 【职责说明】：下发至音频内核 `AudioMixerKernel` 的节拍器实时配置值对象。
/// 【设计模式】：不可变配置载荷（Configuration Snapshot Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)与并发安全原则(`Sendable`)。
public struct MetronomeKernelConfig: Equatable, Sendable {
    /// 支持的最小与最大节拍速度范围（BPM）
    public static let minBPM: Double = 30.0
    public static let maxBPM: Double = 308.0

    public let isRunning: Bool
    public let bpm: Double
    public let timeSignature: TimeSignature
    public let subdivision: BeatSubdivision
    public let beatAccents: [BeatAccentLevel]
    public let subdivisionVolume: Double
    public let timbre: MetronomeTimbre
    public let volume: Double
    public let duckingEnabled: Bool
    public let duckingDepth: Double

    /// 默认停止配置
    public static let stoppedDefault = MetronomeKernelConfig(
        isRunning: false,
        bpm: 100.0,
        timeSignature: .fourFour,
        subdivision: .quarter,
        beatAccents: TimeSignature.fourFour.defaultAccents,
        subdivisionVolume: 0.55,
        timbre: .mechanicalTick,
        volume: 0.78,
        duckingEnabled: false,
        duckingDepth: 0.35
    )

    /// 【业务意图】：构造数值严格受控的节拍器内核配置，确保音高/速度/音量/躲避深度均处于物理安全范围内。
    /// 【边界条件】：`beatAccents` 自动对齐到 `timeSignature.beatsPerBar` 长度，不足补 `.normal`。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        isRunning: Bool,
        bpm: Double,
        timeSignature: TimeSignature,
        subdivision: BeatSubdivision,
        beatAccents: [BeatAccentLevel],
        subdivisionVolume: Double,
        timbre: MetronomeTimbre,
        volume: Double,
        duckingEnabled: Bool,
        duckingDepth: Double
    ) {
        self.isRunning = isRunning
        self.bpm = min(max(bpm.isFinite ? bpm : 100.0, Self.minBPM), Self.maxBPM)
        self.timeSignature = timeSignature
        self.subdivision = subdivision

        var aligned = Array(beatAccents.prefix(timeSignature.beatsPerBar))
        while aligned.count < timeSignature.beatsPerBar {
            let idx = aligned.count
            let defaults = timeSignature.defaultAccents
            aligned.append(idx < defaults.count ? defaults[idx] : .normal)
        }
        self.beatAccents = aligned
        self.subdivisionVolume = min(max(subdivisionVolume.isFinite ? subdivisionVolume : 0.55, 0.0), 1.0)
        self.timbre = timbre
        self.volume = min(max(volume.isFinite ? volume : 0.78, 0.0), 1.0)
        self.duckingEnabled = duckingEnabled
        self.duckingDepth = min(max(duckingDepth.isFinite ? duckingDepth : 0.35, 0.0), 0.75)
    }
}

/// 【职责说明】：音频内核在每次节拍/细分事件准确落点时发回的零分配实时节拍遥测快照。
/// 【设计模式】：轻量事件遥测 DTO（Beat Telemetry Snapshot）。
/// 【设计原则】：遵循单一职责原则(SRP)与实时线程安全原则(`Sendable`)。
public struct MetronomeBeatTelemetry: Equatable, Sendable {
    public let sequenceNumber: UInt64
    public let barIndex: Int
    public let beatIndex: Int
    public let subdivisionIndex: Int
    public let accentLevel: BeatAccentLevel
    public let isSubdivisionHit: Bool
    public let effectiveBPM: Double
    public let hostTimestampSeconds: TimeInterval

    public static let initial = MetronomeBeatTelemetry(
        sequenceNumber: 0,
        barIndex: 0,
        beatIndex: 0,
        subdivisionIndex: 0,
        accentLevel: .accent,
        isSubdivisionHit: false,
        effectiveBPM: 100.0,
        hostTimestampSeconds: 0
    )

    public init(
        sequenceNumber: UInt64,
        barIndex: Int,
        beatIndex: Int,
        subdivisionIndex: Int,
        accentLevel: BeatAccentLevel,
        isSubdivisionHit: Bool,
        effectiveBPM: Double,
        hostTimestampSeconds: TimeInterval
    ) {
        self.sequenceNumber = sequenceNumber
        self.barIndex = barIndex
        self.beatIndex = beatIndex
        self.subdivisionIndex = subdivisionIndex
        self.accentLevel = accentLevel
        self.isSubdivisionHit = isSubdivisionHit
        self.effectiveBPM = effectiveBPM
        self.hostTimestampSeconds = hostTimestampSeconds
    }
}

// MARK: - 程序化音色合成策略（开闭原则 + 零堆分配值槽）

/// 【职责说明】：描述单次节拍触发时进入复音槽位的纯标量模态振荡参数（全值类型，零引用、零堆分配）。
/// 【设计模式】：预分配语音槽（Fixed Value-Type Voice Slot）。
/// 【设计原则】：遵循实时音频线程绝对零堆分配原则。
public struct MetronomeVoiceSlot: Sendable {
    public var active: Bool = false
    public var elapsedSamples: Int = 0
    public var totalSamples: Int = 1
    public var attackSamples: Int = 1
    public var phase1: Double = 0.0
    public var phase2: Double = 0.0
    public var phase3: Double = 0.0
    public var inc1: Double = 0.0
    public var inc2: Double = 0.0
    public var inc3: Double = 0.0
    public var decay1: Float = 0.99
    public var decay2: Float = 0.98
    public var decay3: Float = 0.97
    public var env1: Float = 0.0
    public var env2: Float = 0.0
    public var env3: Float = 0.0
    public var weight1: Float = 0.6
    public var weight2: Float = 0.3
    public var weight3: Float = 0.1
    public var noiseTransientSamples: Int = 0
    public var noiseWeight: Float = 0.0
    public var amplitude: Float = 0.0
    public var prngState: UInt64 = 0x1234_5678_9ABC_DEF1

    public init() {}

    /// 【业务意图】：在音频渲染线程生成下一帧该音色槽位采样值（含瞬态包络衰减与谐波阻尼）。
    /// 【边界条件】：包络归零或超时后自动置为非激活态。
    /// 【副作用】：推进内部相位与指数衰减包络状态。
    public mutating func renderNextSample() -> Float {
        guard active else { return 0.0 }

        elapsedSamples += 1
        if elapsedSamples > totalSamples {
            active = false
            return 0.0
        }

        let attackGain: Float = elapsedSamples < attackSamples
            ? Float(elapsedSamples) / Float(max(1, attackSamples))
            : 1.0

        phase1 += inc1
        phase2 += inc2
        phase3 += inc3
        if phase1 > 2.0 * Double.pi { phase1 -= 2.0 * Double.pi }
        if phase2 > 2.0 * Double.pi { phase2 -= 2.0 * Double.pi }
        if phase3 > 2.0 * Double.pi { phase3 -= 2.0 * Double.pi }

        let modalSum = Float(sin(phase1)) * weight1 * env1
            + Float(sin(phase2)) * weight2 * env2
            + Float(sin(phase3)) * weight3 * env3

        env1 *= decay1
        env2 *= decay2
        env3 *= decay3

        var noiseComponent: Float = 0.0
        if noiseTransientSamples > 0 && elapsedSamples <= noiseTransientSamples {
            // 轻量 Xorshift64 确定性木槌敲击瞬态摩擦声
            var x = prngState
            x ^= x << 13
            x ^= x >> 7
            x ^= x << 17
            prngState = x
            let signed = Float(Int32(truncatingIfNeeded: x)) / Float(Int32.max)
            let burstEnv = 1.0 - (Float(elapsedSamples) / Float(noiseTransientSamples))
            noiseComponent = signed * burstEnv * noiseWeight
        }

        return (modalSum + noiseComponent) * attackGain * amplitude
    }
}

/// 【职责说明】：节拍音色程序化合成策略协议，新增音色仅需新增策略实现并接入工厂即可，无需改写混音核。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public protocol MetronomeTimbreStrategy: Sendable {
    /// 【业务意图】：根据重音等级、细分标记与采样率装配一次节拍敲击的多模态参数槽位。
    /// 【边界条件】：保证全部泛音低于奈奎斯特频率 0.44 倍以绝无混叠杂音。
    /// 【副作用】：纯值构造返回。
    func configureSlot(
        accentLevel: BeatAccentLevel,
        isSubdivision: Bool,
        gain: Float,
        sampleRate: Double,
        seed: UInt64
    ) -> MetronomeVoiceSlot
}

/// 【职责说明】：机械钟表擒纵器滴答策略（强拍高音双共振峰脆响 / 次拍低共振 Tick-Tock / 细分轻敲）。
/// 【设计模式】：策略实现（Concrete Synthesis Strategy）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public struct MechanicalTickTimbreStrategy: MetronomeTimbreStrategy {
    public init() {}

    public func configureSlot(
        accentLevel: BeatAccentLevel,
        isSubdivision: Bool,
        gain: Float,
        sampleRate: Double,
        seed: UInt64
    ) -> MetronomeVoiceSlot {
        let safeSR = max(8_000.0, sampleRate)
        let twoPiOverSR = 2.0 * Double.pi / safeSR
        let nyquist = safeSR * 0.44

        let baseFreq: Double
        if isSubdivision {
            baseFreq = 2_450.0
        } else {
            switch accentLevel {
            case .accent: baseFreq = 1_960.0
            case .secondary: baseFreq = 1_620.0
            case .normal: baseFreq = 1_320.0
            case .ghost: baseFreq = 1_120.0
            case .mute: baseFreq = 1_000.0
            }
        }

        let f1 = min(baseFreq, nyquist)
        let f2 = min(baseFreq * 2.18, nyquist)
        let f3 = min(baseFreq * 3.45, nyquist)

        var slot = MetronomeVoiceSlot()
        slot.active = true
        slot.attackSamples = max(1, Int(0.0007 * safeSR))
        slot.totalSamples = max(64, Int((isSubdivision ? 0.022 : 0.036) * safeSR))
        slot.inc1 = f1 * twoPiOverSR
        slot.inc2 = f2 * twoPiOverSR
        slot.inc3 = f3 * twoPiOverSR
        slot.env1 = 1.0
        slot.env2 = 1.0
        slot.env3 = 1.0
        slot.decay1 = Float(exp(-1.0 / (0.0075 * safeSR)))
        slot.decay2 = Float(exp(-1.0 / (0.0042 * safeSR)))
        slot.decay3 = Float(exp(-1.0 / (0.0024 * safeSR)))
        slot.weight1 = 0.52
        slot.weight2 = 0.34
        slot.weight3 = 0.14
        slot.noiseTransientSamples = max(12, Int(0.0022 * safeSR))
        slot.noiseWeight = 0.38
        slot.amplitude = gain
        slot.prngState = seed == 0 ? 0xA5A5_5A5A_1234_9871 : seed
        return slot
    }
}

/// 【职责说明】：温润木鱼共振腔合成策略（三非整数木腔模态泛音，圆润厚实且长时练琴不刺耳）。
/// 【设计模式】：策略实现（Concrete Synthesis Strategy）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public struct WoodblockTimbreStrategy: MetronomeTimbreStrategy {
    public init() {}

    public func configureSlot(
        accentLevel: BeatAccentLevel,
        isSubdivision: Bool,
        gain: Float,
        sampleRate: Double,
        seed: UInt64
    ) -> MetronomeVoiceSlot {
        let safeSR = max(8_000.0, sampleRate)
        let twoPiOverSR = 2.0 * Double.pi / safeSR
        let nyquist = safeSR * 0.44

        let baseFreq: Double
        if isSubdivision {
            baseFreq = 980.0
        } else {
            switch accentLevel {
            case .accent: baseFreq = 880.0
            case .secondary: baseFreq = 760.0
            case .normal: baseFreq = 640.0
            case .ghost: baseFreq = 580.0
            case .mute: baseFreq = 580.0
            }
        }

        let f1 = min(baseFreq, nyquist)
        let f2 = min(baseFreq * 1.62, nyquist)
        let f3 = min(baseFreq * 2.74, nyquist)

        var slot = MetronomeVoiceSlot()
        slot.active = true
        slot.attackSamples = max(1, Int(0.0014 * safeSR))
        slot.totalSamples = max(120, Int((isSubdivision ? 0.036 : 0.058) * safeSR))
        slot.inc1 = f1 * twoPiOverSR
        slot.inc2 = f2 * twoPiOverSR
        slot.inc3 = f3 * twoPiOverSR
        slot.env1 = 1.0
        slot.env2 = 1.0
        slot.env3 = 1.0
        slot.decay1 = Float(exp(-1.0 / (0.016 * safeSR)))
        slot.decay2 = Float(exp(-1.0 / (0.009 * safeSR)))
        slot.decay3 = Float(exp(-1.0 / (0.0045 * safeSR)))
        slot.weight1 = 0.68
        slot.weight2 = 0.24
        slot.weight3 = 0.08
        slot.noiseTransientSamples = max(10, Int(0.0015 * safeSR))
        slot.noiseWeight = 0.16
        slot.amplitude = gain * 0.96
        slot.prngState = seed == 0 ? 0xBEEF_CAFE_7788_1123 : seed
        return slot
    }
}

/// 【职责说明】：高辨识度电子脉冲合成策略（精密相位锁定正弦叠加奇次泛音，节奏对齐极为锐利明确）。
/// 【设计模式】：策略实现（Concrete Synthesis Strategy）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public struct ElectronicPulseTimbreStrategy: MetronomeTimbreStrategy {
    public init() {}

    public func configureSlot(
        accentLevel: BeatAccentLevel,
        isSubdivision: Bool,
        gain: Float,
        sampleRate: Double,
        seed: UInt64
    ) -> MetronomeVoiceSlot {
        let safeSR = max(8_000.0, sampleRate)
        let twoPiOverSR = 2.0 * Double.pi / safeSR
        let nyquist = safeSR * 0.44

        let baseFreq: Double
        if isSubdivision {
            baseFreq = 1_320.0
        } else {
            switch accentLevel {
            case .accent: baseFreq = 1_560.0
            case .secondary: baseFreq = 1_180.0
            case .normal: baseFreq = 880.0
            case .ghost: baseFreq = 690.0
            case .mute: baseFreq = 690.0
            }
        }

        let f1 = min(baseFreq, nyquist)
        let f2 = min(baseFreq * 2.0, nyquist)
        let f3 = min(baseFreq * 3.0, nyquist)

        var slot = MetronomeVoiceSlot()
        slot.active = true
        slot.attackSamples = max(1, Int(0.0009 * safeSR))
        slot.totalSamples = max(80, Int((isSubdivision ? 0.020 : 0.032) * safeSR))
        slot.inc1 = f1 * twoPiOverSR
        slot.inc2 = f2 * twoPiOverSR
        slot.inc3 = f3 * twoPiOverSR
        slot.env1 = 1.0
        slot.env2 = 1.0
        slot.env3 = 1.0
        slot.decay1 = Float(exp(-1.0 / (0.009 * safeSR)))
        slot.decay2 = Float(exp(-1.0 / (0.006 * safeSR)))
        slot.decay3 = Float(exp(-1.0 / (0.003 * safeSR)))
        slot.weight1 = 0.72
        slot.weight2 = 0.20
        slot.weight3 = 0.08
        slot.noiseTransientSamples = 0
        slot.noiseWeight = 0.0
        slot.amplitude = gain * 0.88
        slot.prngState = seed == 0 ? 0x1111_2222_3333_4445 : seed
        return slot
    }
}

/// 【职责说明】：通透金属小铃铛合成策略（四模态青铜铃音高与更舒缓的高频余韵，契合冥想/声景共鸣叠听）。
/// 【设计模式】：策略实现（Concrete Synthesis Strategy）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public struct BellChimeTimbreStrategy: MetronomeTimbreStrategy {
    public init() {}

    public func configureSlot(
        accentLevel: BeatAccentLevel,
        isSubdivision: Bool,
        gain: Float,
        sampleRate: Double,
        seed: UInt64
    ) -> MetronomeVoiceSlot {
        let safeSR = max(8_000.0, sampleRate)
        let twoPiOverSR = 2.0 * Double.pi / safeSR
        let nyquist = safeSR * 0.44

        let baseFreq: Double
        if isSubdivision {
            baseFreq = 2_093.0
        } else {
            switch accentLevel {
            case .accent: baseFreq = 1_760.0
            case .secondary: baseFreq = 1_480.0
            case .normal: baseFreq = 1_174.66
            case .ghost: baseFreq = 987.77
            case .mute: baseFreq = 987.77
            }
        }

        let f1 = min(baseFreq, nyquist)
        let f2 = min(baseFreq * 2.0, nyquist)
        let f3 = min(baseFreq * 2.76, nyquist)

        var slot = MetronomeVoiceSlot()
        slot.active = true
        slot.attackSamples = max(1, Int(0.0020 * safeSR))
        slot.totalSamples = max(256, Int((isSubdivision ? 0.075 : 0.165) * safeSR))
        slot.inc1 = f1 * twoPiOverSR
        slot.inc2 = f2 * twoPiOverSR
        slot.inc3 = f3 * twoPiOverSR
        slot.env1 = 1.0
        slot.env2 = 1.0
        slot.env3 = 1.0
        slot.decay1 = Float(exp(-1.0 / (0.048 * safeSR)))
        slot.decay2 = Float(exp(-1.0 / (0.028 * safeSR)))
        slot.decay3 = Float(exp(-1.0 / (0.015 * safeSR)))
        slot.weight1 = 0.56
        slot.weight2 = 0.30
        slot.weight3 = 0.14
        slot.noiseTransientSamples = max(8, Int(0.0010 * safeSR))
        slot.noiseWeight = 0.08
        slot.amplitude = gain * 0.85
        slot.prngState = seed == 0 ? 0x5555_6666_7777_8889 : seed
        return slot
    }
}

/// 【职责说明】：节拍器合成策略统一查找表，按开闭原则提供音色与策略实例的解耦映射。
/// 【设计模式】：注册表 / 工厂方法模式（Strategy Registry）。
/// 【设计原则】：遵循开闭原则(OCP)与依赖倒置原则(DIP)。
public enum MetronomeTimbreRegistry: Sendable {
    public static func strategy(for timbre: MetronomeTimbre) -> any MetronomeTimbreStrategy {
        switch timbre {
        case .mechanicalTick: return MechanicalTickTimbreStrategy()
        case .woodblock: return WoodblockTimbreStrategy()
        case .electronicPulse: return ElectronicPulseTimbreStrategy()
        case .bellChime: return BellChimeTimbreStrategy()
        }
    }
}

// MARK: - 独立采样级节拍总线与声景 Ducking 处理器

/// 【职责说明】：音频线程独享的高精度采样级节拍器渲染总线，提供精确亚毫秒步进、多复音余韵叠加以及声景自适应闪避（Ducking）。
/// 【设计模式】：预分配复音混音处理器（Pre-Allocated Polyphonic Bus Processor）。
/// 【设计原则】：遵循单一职责原则(SRP)与音频渲染线程零分配、零阻塞原则。
public struct MetronomeBusProcessor: Sendable {
    private static let voicePoolCapacity = 8

    // 预分配 8 个复音槽位（通过展开或固定数组保证实时无重新分配）
    private var voice0 = MetronomeVoiceSlot()
    private var voice1 = MetronomeVoiceSlot()
    private var voice2 = MetronomeVoiceSlot()
    private var voice3 = MetronomeVoiceSlot()
    private var voice4 = MetronomeVoiceSlot()
    private var voice5 = MetronomeVoiceSlot()
    private var voice6 = MetronomeVoiceSlot()
    private var voice7 = MetronomeVoiceSlot()
    private var nextVoiceCursor: Int = 0

    private var wasRunning: Bool = false
    private var samplesUntilNextStep: Double = 0.0
    private var barIndex: Int = 0
    private var beatIndex: Int = 0
    private var subdivisionIndex: Int = 0
    private var sequenceNumber: UInt64 = 0
    private var duckingGain: Float = 1.0

    /// 【业务意图】：初始化静默状态的采样级节拍总线处理器。
    /// 【边界条件】：未开启时零 CPU 消耗。
    /// 【副作用】：纯值构造，无副作用。
    public init() {}

    /// 【业务意图】：按真实采样计数精度推进节拍时钟、触发节拍合成语音、执行可选声景闪避，并与立体声环境声混音合流。
    /// 【边界条件】：当 `config.isRunning == false` 时仅淡出既有敲击尾音并释放 Ducking 包络至 `1.0`；`frameCount <= 0` 安全忽略。
    /// 【副作用】：修改 `ambientLeft` / `ambientRight` 样本缓冲，并在每次击拍落点触发 `onBeatEvent` 回调。
    public mutating func renderAndMix(
        ambientLeft: UnsafeMutablePointer<Float>,
        ambientRight: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        config: MetronomeKernelConfig,
        onBeatEvent: (MetronomeBeatTelemetry) -> Void
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }

        let safeSR = max(8_000.0, sampleRate)
        if config.isRunning && !wasRunning {
            // 新启动一轮节拍器：从第 1 小节第 1 拍第 0 细分立即精准发声
            wasRunning = true
            barIndex = 0
            beatIndex = 0
            subdivisionIndex = 0
            samplesUntilNextStep = 0.0
        } else if !config.isRunning && wasRunning {
            wasRunning = false
        }

        let hasAnyActiveVoices = voice0.active || voice1.active || voice2.active || voice3.active
            || voice4.active || voice5.active || voice6.active || voice7.active
        let needsProcessing = config.isRunning || hasAnyActiveVoices || duckingGain < 0.999
        guard needsProcessing else { return }

        let stepSamples = config.timeSignature.stepDurationSeconds(
            bpm: config.bpm,
            subdivision: config.subdivision
        ) * safeSR
        let strategy = MetronomeTimbreRegistry.strategy(for: config.timbre)
        let duckReleaseCoeff = Float(1.0 - exp(-1.0 / (0.115 * safeSR)))
        let stepsPerBeat = max(1, config.subdivision.stepsPerBeat)
        let beatsPerBar = max(1, config.timeSignature.beatsPerBar)

        for sampleIdx in 0..<frameCount {
            if config.isRunning {
                if samplesUntilNextStep <= 0.0 {
                    // 确定当前拍重音或细分增益
                    let clampedBeatIdx = beatIndex % beatsPerBar
                    let accent = clampedBeatIdx < config.beatAccents.count
                        ? config.beatAccents[clampedBeatIdx]
                        : .normal
                    let isSub = subdivisionIndex > 0

                    let hitGain: Float
                    if isSub {
                        hitGain = Float(config.volume) * Float(config.subdivisionVolume) * 0.58 * (accent == .mute ? 0.0 : 1.0)
                    } else {
                        hitGain = Float(config.volume) * accent.gainMultiplier * 0.72
                    }

                    sequenceNumber &+= 1
                    if hitGain > 0.001 {
                        let seed = sequenceNumber &* 0x9E37_79B9_7F4A_7C15
                        let configured = strategy.configureSlot(
                            accentLevel: accent,
                            isSubdivision: isSub,
                            gain: hitGain,
                            sampleRate: safeSR,
                            seed: seed
                        )
                        assignSlot(configured)

                        // 仅在主拍（非静音）触发或所有击发时按配置深度瞬时闪避环境声景
                        if config.duckingEnabled && (!isSub || config.duckingDepth > 0.0) {
                            let targetFloor = Float(1.0 - config.duckingDepth * (isSub ? 0.45 : 1.0))
                            duckingGain = min(duckingGain, max(0.15, targetFloor))
                        }
                    }

                    let eventTimestamp = Date.timeIntervalSinceReferenceDate
                        + Double(sampleIdx) / safeSR
                    onBeatEvent(
                        MetronomeBeatTelemetry(
                            sequenceNumber: sequenceNumber,
                            barIndex: barIndex,
                            beatIndex: clampedBeatIdx,
                            subdivisionIndex: subdivisionIndex,
                            accentLevel: accent,
                            isSubdivisionHit: isSub,
                            effectiveBPM: config.bpm,
                            hostTimestampSeconds: eventTimestamp
                        )
                    )

                    // 推进细分 / 主拍 / 小节计数
                    subdivisionIndex += 1
                    if subdivisionIndex >= stepsPerBeat {
                        subdivisionIndex = 0
                        beatIndex += 1
                        if beatIndex >= beatsPerBar {
                            beatIndex = 0
                            barIndex += 1
                        }
                    }
                    samplesUntilNextStep += stepSamples
                }
                samplesUntilNextStep -= 1.0
            }

            // 平滑恢复声景避让增益
            if config.duckingEnabled && config.isRunning {
                duckingGain += (1.0 - duckingGain) * duckReleaseCoeff
            } else {
                duckingGain += (1.0 - duckingGain) * min(1.0, duckReleaseCoeff * 2.5)
            }

            let clickSample = renderAllVoicesNextSample()
            ambientLeft[sampleIdx] = ambientLeft[sampleIdx] * duckingGain + clickSample
            ambientRight[sampleIdx] = ambientRight[sampleIdx] * duckingGain + clickSample
        }
    }

    private mutating func assignSlot(_ slot: MetronomeVoiceSlot) {
        switch nextVoiceCursor % Self.voicePoolCapacity {
        case 0: voice0 = slot
        case 1: voice1 = slot
        case 2: voice2 = slot
        case 3: voice3 = slot
        case 4: voice4 = slot
        case 5: voice5 = slot
        case 6: voice6 = slot
        default: voice7 = slot
        }
        nextVoiceCursor = (nextVoiceCursor + 1) % Self.voicePoolCapacity
    }

    private mutating func renderAllVoicesNextSample() -> Float {
        var sum: Float = 0.0
        if voice0.active { sum += voice0.renderNextSample() }
        if voice1.active { sum += voice1.renderNextSample() }
        if voice2.active { sum += voice2.renderNextSample() }
        if voice3.active { sum += voice3.renderNextSample() }
        if voice4.active { sum += voice4.renderNextSample() }
        if voice5.active { sum += voice5.renderNextSample() }
        if voice6.active { sum += voice6.renderNextSample() }
        if voice7.active { sum += voice7.renderNextSample() }
        return sum
    }
}
