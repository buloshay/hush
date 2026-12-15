import Foundation

/// 【职责说明】：山风程序化合成策略，通过非周期阵风包络与多路动态共振峰带通滤波再现风过松林山谷的立体流动感。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct WindStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .wind
    public let displayAlgorithmName: String = "三共振峰风道滤波 + 随机游走阵风左右扫掠模型"

    /// 【业务意图】：初始化山风合成策略。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：返回山风推荐默认混音参数。
    /// 【边界条件】：参数处于安全闭区间。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.62, pan: 0.0, tone: 0.50, isMuted: false)
    }

    /// 【业务意图】：创建实时立体声山风生成器。
    /// 【边界条件】：支持多实例种子去相关。
    /// 【副作用】：初始化内部三共振峰滤波组。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        WindGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：实时立体声山风生成器，风力强度随平滑随机游走动态升降并驱动共鸣频率上扬。
/// 【设计模式】：控制信号调制器 + 多共振峰并行滤波。
/// 【设计原则】：遵循单一职责原则(SRP)与零分配原则。
final class WindGenerator: ProceduralSoundGenerator {
    let kind: SoundKind = .wind

    private var rngLeft: FastPRNG
    private var rngRight: FastPRNG
    private var pinkLeft = VossPinkNoise()
    private var pinkRight = VossPinkNoise()

    private var valleyFilterL = BiquadFilter()
    private var valleyFilterR = BiquadFilter()
    private var howlFilterL = BiquadFilter()
    private var howlFilterR = BiquadFilter()
    private var foliageFilterL = BiquadFilter()
    private var foliageFilterR = BiquadFilter()

    private var gustTarget: Double = 0.55
    private var gustCurrent: Double = 0.48
    private var gustTimerSamples: Int = 0
    private var panSweepPhase: Double = 0.0
    private var filterUpdateCountdown: Int = 0
    private var lastTone: Double = 0.50

    /// 【业务意图】：初始化山风共振峰滤波器并设定首个随机阵风目标。
    /// 【边界条件】：默认每 128 帧刷新一次动态风速共振频点，避免逐帧三角函数重算开销。
    /// 【副作用】：初始化滤波器与控制相位。
    init(sampleRate: Double, seed: UInt64) {
        self.rngLeft = FastPRNG(seed: seed ^ 0x7284_1199_AABB_CCDD)
        self.rngRight = FastPRNG(seed: seed ^ 0x1029_3847_56AB_CDEF)
        self.panSweepPhase = Double(seed & 0xFFFF) / 65536.0 * Double.pi * 2.0
        refreshFormants(gust: gustCurrent, tone: 0.50, sampleRate: sampleRate)
    }

    /// 【业务意图】：生成风力自然起伏、左右空间缓缓游走且高中低频协调变化的立体声山风。
    /// 【边界条件】：`tone` 控制枝叶高频沙沙声比例与风啸明亮程度。
    /// 【副作用】：覆写输出缓冲并周期性更新风啸共振中心频点。
    func renderStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }
        if abs(parameters.tone - lastTone) > 0.005 {
            lastTone = parameters.tone
            filterUpdateCountdown = 0
        }

        let gustSmoothCoeff = 1.0 - exp(-1.0 / (1.8 * sampleRate))
        let panInc = 2.0 * Double.pi * 0.045 / sampleRate
        let foliageBright = Float(0.35 + 0.75 * parameters.tone)

        for i in 0..<frameCount {
            gustTimerSamples -= 1
            if gustTimerSamples <= 0 {
                gustTarget = Double(rngLeft.nextRange(0.25, 1.0))
                gustTimerSamples = rngLeft.nextExponentialDelaySamples(meanSeconds: 3.4, sampleRate: sampleRate)
            }
            gustCurrent += gustSmoothCoeff * (gustTarget - gustCurrent)

            panSweepPhase += panInc
            if panSweepPhase > Double.pi * 2.0 { panSweepPhase -= Double.pi * 2.0 }

            filterUpdateCountdown -= 1
            if filterUpdateCountdown <= 0 {
                refreshFormants(gust: gustCurrent, tone: parameters.tone, sampleRate: sampleRate)
                filterUpdateCountdown = 128
            }

            let sweep = sin(panSweepPhase)
            let envL = Float(gustCurrent * (0.82 + 0.18 * sweep))
            let envR = Float(gustCurrent * (0.82 - 0.18 * sweep))

            let nL = pinkLeft.process(white: rngLeft.nextBipolar())
            let nR = pinkRight.process(white: rngRight.nextBipolar())

            let valleyL = valleyFilterL.process(nL) * 0.65 * (0.55 + 0.45 * envL)
            let valleyR = valleyFilterR.process(nR) * 0.65 * (0.55 + 0.45 * envR)

            // 强风掠过才突显的风啸共振峰
            let howlGainL = envL * envL * 0.42
            let howlGainR = envR * envR * 0.42
            let howlL = howlFilterL.process(nL) * howlGainL
            let howlR = howlFilterR.process(nR) * howlGainR

            // 林梢树叶沙沙高频
            let leafL = foliageFilterL.process(nL) * 0.22 * envL * foliageBright
            let leafR = foliageFilterR.process(nR) * 0.22 * envR * foliageBright

            left[i] = valleyL + howlL + leafL
            right[i] = valleyR + howlR + leafR
        }
    }

    /// 【业务意图】：清空全部共振峰滤波器延迟并复位阵风包络。
    /// 【边界条件】：无限制。
    /// 【副作用】：状态归零。
    func reset() {
        pinkLeft.reset()
        pinkRight.reset()
        valleyFilterL.reset()
        valleyFilterR.reset()
        howlFilterL.reset()
        howlFilterR.reset()
        foliageFilterL.reset()
        foliageFilterR.reset()
        gustCurrent = 0.48
        gustTarget = 0.55
        gustTimerSamples = 0
        filterUpdateCountdown = 0
    }

    /// 【业务意图】：随实时阵风强度 `gust` 与 `tone` 联动偏移低谷风声及松林哨音共振峰。
    /// 【边界条件】：低谷 `140~340Hz`，哨音 `360~940Hz`，叶声 `1600~4000Hz`。
    /// 【副作用】：更新 6 个双二阶带通滤波器系数。
    private func refreshFormants(gust: Double, tone: Double, sampleRate: Double) {
        let clampedTone = min(max(tone, 0.0), 1.0)
        let g = min(max(gust, 0.0), 1.0)

        let valleyFreq = (140.0 + 180.0 * g) * (0.80 + 0.35 * clampedTone)
        valleyFilterL.configure(mode: .bandPass, frequencyHz: valleyFreq, q: 1.15, sampleRate: sampleRate)
        valleyFilterR.configure(mode: .bandPass, frequencyHz: valleyFreq * 1.04, q: 1.15, sampleRate: sampleRate)

        let howlFreq = (360.0 + 520.0 * g) * (0.78 + 0.45 * clampedTone)
        howlFilterL.configure(mode: .bandPass, frequencyHz: howlFreq, q: 2.8, sampleRate: sampleRate)
        howlFilterR.configure(mode: .bandPass, frequencyHz: howlFreq * 0.96, q: 2.8, sampleRate: sampleRate)

        let leafFreq = 1_600.0 + 2_400.0 * clampedTone + 400.0 * g
        foliageFilterL.configure(mode: .bandPass, frequencyHz: leafFreq, q: 0.75, sampleRate: sampleRate)
        foliageFilterR.configure(mode: .bandPass, frequencyHz: leafFreq * 1.05, q: 0.75, sampleRate: sampleRate)
    }
}
