import Foundation

/// 【职责说明】：封装单个程序化声源合成器所需的实时 DSP 渲染参数快照。
/// 【设计模式】：参数对象（Parameter Object），避免渲染接口签名随调音维度膨胀。
/// 【设计原则】：遵循单一职责原则(SRP)与实时音频线程无锁值语义原则。
public struct SynthesisParameters: Sendable, Equatable {
    /// 归一化音量（0.0 ~ 1.0）
    public let volume: Double
    /// 立体声声像（-1.0 ~ 1.0）
    public let pan: Double
    /// 明暗滤波器截止倾向（0.0 ~ 1.0）
    public let tone: Double
    /// 是否处于静音旁路状态
    public let isMuted: Bool
    /// 双耳节拍载波频率（Hz，未用到时保持默认安全值）
    public let carrierFrequencyHz: Double
    /// 双耳节拍差频（Hz，未用到时保持默认安全值）
    public let beatFrequencyHz: Double
    /// 四维合成器微观发声宏参数集（来自声音设计工作室或默认中性态）
    public let designParams: SoundDesignParameterSet
    /// 单通道独立 DSP 处理链配置（EQ + 动态 + 空间化 + 混响 Send）
    public let dspConfig: ChannelDSPConfig

    /// 【业务意图】：构建裁剪到安全音域区间的合成参数对象。
    /// 【边界条件】：所有浮点参数均执行边界钳位，防止异常振荡或爆音。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        volume: Double,
        pan: Double,
        tone: Double,
        isMuted: Bool,
        carrierFrequencyHz: Double = BinauralBeatConfig.default.carrierFrequencyHz,
        beatFrequencyHz: Double = BinauralBeatConfig.default.beatFrequencyHz,
        designParams: SoundDesignParameterSet = .neutral,
        dspConfig: ChannelDSPConfig = .default
    ) {
        self.volume = min(max(volume, 0.0), 1.0)
        self.pan = min(max(pan, -1.0), 1.0)
        self.tone = min(max(tone, 0.0), 1.0)
        self.isMuted = isMuted
        let safeCarrier = carrierFrequencyHz.isFinite ? carrierFrequencyHz : BinauralBeatConfig.default.carrierFrequencyHz
        let safeBeat = beatFrequencyHz.isFinite ? beatFrequencyHz : BinauralBeatConfig.default.beatFrequencyHz
        self.carrierFrequencyHz = min(max(safeCarrier, BinauralBeatConfig.carrierRangeHz.lowerBound), BinauralBeatConfig.carrierRangeHz.upperBound)
        self.beatFrequencyHz = min(max(safeBeat, BinauralBeatConfig.beatRangeHz.lowerBound), BinauralBeatConfig.beatRangeHz.upperBound)
        self.designParams = designParams
        self.dspConfig = dspConfig
    }
}

/// 【职责说明】：有状态的单声层立体声实时程序化合成器实例契约，运行于音频渲染线程，严禁在渲染过程中分配堆内存或加锁。
/// 【设计模式】：原型/产品实例（Product of Strategy Factory），将无状态策略工厂与实时 DSP 状态机隔离。
/// 【设计原则】：遵循单一职责原则(SRP)与实时音频线程无阻塞、零分配原则。
public protocol ProceduralSoundGenerator: AnyObject {
    /// 本生成器对应的声源类型
    var kind: SoundKind { get }

    /// 【业务意图】：在调用方预先分配好的立体声非交错缓冲区内直接写入当前声源的程序化合成波形（范围建议在 -1.0 ~ 1.0 之间）。
    /// 【边界条件】：当 `frameCount <= 0` 或 `sampleRate <= 0` 时应立即返回；实现方必须在函数内保持零堆分配、零文件 I/O 与零阻塞锁。
    /// 【副作用】：直接覆写 `left[0..<frameCount]` 与 `right[0..<frameCount]` 样本，并推进内部滤波器及随机事件状态。
    func renderStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    )

    /// 【业务意图】：清空内部滤波器延迟线与包络相位，将生成器复位至初始静默状态。
    /// 【边界条件】：仅在音频线程停机或声层彻底重初始化时调用。
    /// 【副作用】：重置内部滤波与相位状态。
    func reset()
}

/// 【职责说明】：定义单个纯程序化声源的 DSP 合成策略契约（面向 `AVAudioSourceNode` 实时渲染，严禁加载外部版权音频）。
/// 【设计模式】：策略模式（Strategy Pattern）+ 抽象工厂方法。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)，每种声音算法独立演化而不修改音频引擎调度主体。
public protocol AudioSynthesisStrategyProtocol: Sendable {
    /// 本策略负责合成的声源类型标识
    var kind: SoundKind { get }
    /// 算法内部技术描述名（用于工作室工程面板显示）
    var displayAlgorithmName: String { get }

    /// 【业务意图】：返回该声源在新建声层时的推荐默认混音参数。
    /// 【边界条件】：返回值必须处于 `SynthesisParameters` 合法范围内。
    /// 【副作用】：纯读取配置，无副作用。
    func defaultParameters() -> SynthesisParameters

    /// 【业务意图】：在控制线程为混音内核创建一条独立持有的实时立体声 DSP 生成器实例。
    /// 【边界条件】：`sampleRate` 小于等于 0 时自动回退为 `48_000`；同一声源多次实例化应传入不同 `seed` 以保持声学随机性。
    /// 【副作用】：分配预初始化完毕的零运行时分配生成器对象。
    func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator

    /// 【业务意图】：第 1 步骨架占位兼容方法，返回指定帧数的静音样本缓冲。
    /// 【边界条件】：当 `frameCount <= 0` 时返回空数组；不得在内部执行阻塞 I/O 或文件读取。
    /// 【副作用】：仅分配返回指定长度的零值浮点缓冲区。
    func renderPlaceholderSilence(frameCount: Int, sampleRate: Double) -> [Float]
}

public extension AudioSynthesisStrategyProtocol {
    /// 【业务意图】：为遵循协议的真实合成策略提供默认静音占位实现，保持第 1 步单元测试向后兼容。
    /// 【边界条件】：`frameCount <= 0` 或 `sampleRate <= 0` 时返回空数组。
    /// 【副作用】：仅分配返回指定长度的零值浮点缓冲区。
    func renderPlaceholderSilence(frameCount: Int, sampleRate: Double) -> [Float] {
        guard frameCount > 0, sampleRate > 0 else { return [] }
        return [Float](repeating: 0.0, count: frameCount)
    }
}
