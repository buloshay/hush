import Foundation

/// 【职责说明】：零声音占位的虚拟 DSP 生成器（专供 `PlaceholderSynthesisStrategy` 兼容保留）。
/// 【设计模式】：空对象模式（Null Object）。
/// 【设计原则】：遵循里氏替换原则(LSP)，输出合法零样本而不引起任何异常。
private final class SilentProceduralGenerator: ProceduralSoundGenerator {
    let kind: SoundKind

    /// 【业务意图】：初始化静音占位生成器。
    /// 【边界条件】：无特殊限制。
    /// 【副作用】：无副作用。
    init(kind: SoundKind) {
        self.kind = kind
    }

    /// 【业务意图】：向立体声缓冲写入全零静音数据。
    /// 【边界条件】：`frameCount <= 0` 直接返回。
    /// 【副作用】：覆写缓冲为 0。
    func renderStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    ) {
        guard frameCount > 0 else { return }
        left.initialize(repeating: 0.0, count: frameCount)
        right.initialize(repeating: 0.0, count: frameCount)
    }

    /// 【业务意图】：空实现复位。
    /// 【边界条件】：无状态可清。
    /// 【副作用】：无副作用。
    func reset() {}
}

/// 【职责说明】：第 1 步工程骨架兼容用占位策略，第 2 步起默认注册表已切换为真实程序化合成器策略族。
/// 【设计模式】：空对象策略（Placeholder Strategy）。
/// 【设计原则】：遵循开闭原则(OCP)与里氏替换原则(LSP)。
public struct PlaceholderSynthesisStrategy: AudioSynthesisStrategyProtocol {
    /// 对应声源类型
    public let kind: SoundKind
    /// 预留算法名称描述
    public let displayAlgorithmName: String

    /// 【业务意图】：为指定声源创建兼容占位合成策略实例。
    /// 【边界条件】：支持任意 `SoundKind`。
    /// 【副作用】：纯值构造，无副作用。
    public init(kind: SoundKind, displayAlgorithmName: String? = nil) {
        self.kind = kind
        self.displayAlgorithmName = displayAlgorithmName ?? "\(kind.displayName)（静音占位）"
    }

    /// 【业务意图】：提供骨架阶段默认混音参数。
    /// 【边界条件】：参数经安全区间校验。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.65, pan: 0.0, tone: 0.5, isMuted: false)
    }

    /// 【业务意图】：创建静音占位生成器实例。
    /// 【边界条件】：符合 `ProceduralSoundGenerator` 协议。
    /// 【副作用】：分配轻量静音桩对象。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        SilentProceduralGenerator(kind: kind)
    }
}

/// 【职责说明】：管理所有程序化声源合成策略的并发安全注册中心，默认完整装配全部 20 种独立 DSP 合成算法。
/// 【设计模式】：注册表模式（Registry Pattern）+ 策略工厂。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)，支持随时热替换或注册新声源算法而不修改引擎调度主体。
public actor SoundSynthesizerRegistry {
    private var strategies: [SoundKind: any AudioSynthesisStrategyProtocol] = [:]

    /// 【业务意图】：初始化合成策略注册表；当未传自定义列表时，自动装配全套 20 种纯代码程序化声源算法。
    /// 【边界条件】：覆盖 `SoundKind.allCases` 全部分支。
    /// 【副作用】：填充内部策略映射字典。
    public init(initialStrategies: [any AudioSynthesisStrategyProtocol] = []) {
        let sourceList: [any AudioSynthesisStrategyProtocol] = initialStrategies.isEmpty
            ? Self.builtInProceduralStrategies()
            : initialStrategies

        for strategy in sourceList {
            strategies[strategy.kind] = strategy
        }
    }

    /// 【业务意图】：向注册表注册或热替换某个声源的程序化合成策略。
    /// 【边界条件】：相同 `kind` 会被新策略安全覆盖。
    /// 【副作用】：更新内部策略字典。
    public func register(_ strategy: any AudioSynthesisStrategyProtocol) {
        strategies[strategy.kind] = strategy
    }

    /// 【业务意图】：根据声源类型查找对应的合成策略。
    /// 【边界条件】：未注册时返回 `nil`。
    /// 【副作用】：只读查找，无副作用。
    public func strategy(for kind: SoundKind) -> (any AudioSynthesisStrategyProtocol)? {
        strategies[kind]
    }

    /// 【业务意图】：返回当前全量策略快照字典，供混音内核在控制线程一次性读取。
    /// 【边界条件】：返回不可变值字典拷贝。
    /// 【副作用】：只读查询，无副作用。
    public func allStrategies() -> [SoundKind: any AudioSynthesisStrategyProtocol] {
        strategies
    }

    /// 【业务意图】：列出当前已就绪并可被引擎调度的所有声源类型，按标准枚举顺序输出。
    /// 【边界条件】：返回列表与 `SoundKind.allCases` 顺序一致。
    /// 【副作用】：纯只读查询，无副作用。
    public func registeredKinds() -> [SoundKind] {
        SoundKind.allCases.filter { strategies[$0] != nil }
    }

    /// 【业务意图】：构造内置全部 20 种纯程序化声源 DSP 策略实例。
    /// 【边界条件】：严格不依赖任何外部音频资源。
    /// 【副作用】：纯内存结构组装，无副作用。
    private static func builtInProceduralStrategies() -> [any AudioSynthesisStrategyProtocol] {
        [
            WhiteNoiseStrategy(),
            PinkNoiseStrategy(),
            BrownNoiseStrategy(),
            RainStrategy(),
            OceanWavesStrategy(),
            WindStrategy(),
            CampfireStrategy(),
            WindChimesStrategy(),
            ThunderStrategy(),
            MorningBirdsStrategy(),
            NightCricketsStrategy(),
            BrookStreamStrategy(),
            CafeAmbienceStrategy(),
            SteamTrainStrategy(),
            AirplaneCabinStrategy(),
            VintageClockStrategy(),
            HeartbeatStrategy(),
            SpaceDroneStrategy(),
            SingingBowlStrategy(),
            BinauralBeatsStrategy(),
            TuningForkSetStrategy(),
            HarmonicSingingBowlStrategy(),
            CrystalResonancePadStrategy()
        ]
    }
}
