import Foundation

/// 【职责说明】：万米高空机舱低鸣程序化合成策略，结合双发涡扇发动机微弱失谐低频嗡鸣与加压客舱宽频气流屏蔽声场。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct AirplaneCabinStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .airplaneCabin
    public let displayAlgorithmName: String = "双涡扇微失谐谐波 + 加压客舱体共振屏蔽场"

    /// 【业务意图】：初始化万米机舱合成策略。
    /// 【边界条件】：无外部依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：提供客舱白噪音默认声学参数。
    /// 【边界条件】：适合长时隔音遮蔽。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.64, pan: 0.0, tone: 0.44, isMuted: false)
    }

    /// 【业务意图】：创建万米机舱立体声实时生成器。
    /// 【边界条件】：运行期零堆内存分配。
    /// 【副作用】：初始化涡扇振荡相位与机身腔体共振滤波器。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        AirplaneCabinGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：万米高空客舱立体声实时合成器，提供极其平稳均匀且无刺激感的高空巡航引擎底鸣与空调风道空气声。
/// 【设计模式】：稳态谐波无人机舱体（Steady-State Turbine & Fuselage Airframe Synthesizer）。
/// 【设计原则】：遵循单一职责原则(SRP)与实时音频线程零分配原则。
final class AirplaneCabinGenerator: ProceduralSoundGenerator {
    let kind: SoundKind = .airplaneCabin

    private var rng: FastPRNG
    private var enginePhaseLeft: Double = 0.0
    private var enginePhaseRight: Double = 1.2
    private var driftPhase: Double = 0.0

    private var pinkLeft = VossPinkNoise()
    private var pinkRight = VossPinkNoise()
    private var lowBrownLeft: Float = 0.0
    private var lowBrownRight: Float = 0.0

    // 机身舱壁共振带通与空调出风口搁架滤波
    private var cabinResLeft = BiquadFilter()
    private var cabinResRight = BiquadFilter()
    private var ventAirLeft = BiquadFilter()
    private var ventAirRight = BiquadFilter()
    private var toneFilterLeft = BiquadFilter()
    private var toneFilterRight = BiquadFilter()
    private var dcLeft = DCBlocker()
    private var dcRight = DCBlocker()

    private var lastTone: Double = -1.0
    private var lastSampleRate: Double = 48_000.0

    /// 【业务意图】：初始化双涡扇相位与客舱气压腔体滤波器组。
    /// 【边界条件】：左右噪声与引擎频率刻意错开微小频差，产生真实机翼两侧空间包围感。
    /// 【副作用】：配置初始滤波器与隔直器。
    init(sampleRate: Double, seed: UInt64) {
        self.rng = FastPRNG(seed: seed ^ 0x7A31_C904_5E2B_118D)
        let safeSR = max(8_000.0, sampleRate)
        self.lastSampleRate = safeSR

        self.cabinResLeft.configure(mode: .bandPass, frequencyHz: 185.0, q: 1.5, sampleRate: safeSR)
        self.cabinResRight.configure(mode: .bandPass, frequencyHz: 215.0, q: 1.5, sampleRate: safeSR)
        self.ventAirLeft.configure(mode: .bandPass, frequencyHz: 1_150.0, q: 0.75, sampleRate: safeSR)
        self.ventAirRight.configure(mode: .bandPass, frequencyHz: 1_240.0, q: 0.75, sampleRate: safeSR)
        self.dcLeft.configure(sampleRate: safeSR)
        self.dcRight.configure(sampleRate: safeSR)
        updateFiltersIfNeeded(tone: 0.44, sampleRate: safeSR)
    }

    /// 【业务意图】：逐样本输出高度稳定的高空巡航双引擎低频基音与客舱增压气流声音场。
    /// 【边界条件】：`tone` 控制顶部空调风口丝丝高频空气感比例。
    /// 【副作用】：覆写立体声缓冲区并推进引擎谐波及气流滤波器状态。
    func renderStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }
        updateFiltersIfNeeded(tone: parameters.tone, sampleRate: sampleRate)

        let driftInc = (2.0 * Double.pi * 0.08) / sampleRate
        let ventWeight = Float(0.14 + 0.34 * parameters.tone)

        for i in 0..<frameCount {
            driftPhase += driftInc
            if driftPhase >= 2.0 * Double.pi { driftPhase -= 2.0 * Double.pi }

            // 左右双涡扇频率微弱失谐（~77.8Hz 与 78.3Hz）产生温和自然的缓动空间厚度
            let fLeft = 77.8 + 0.35 * sin(driftPhase)
            let fRight = 78.3 + 0.35 * cos(driftPhase * 0.7)

            enginePhaseLeft += (2.0 * Double.pi * fLeft) / sampleRate
            enginePhaseRight += (2.0 * Double.pi * fRight) / sampleRate
            if enginePhaseLeft >= 2.0 * Double.pi { enginePhaseLeft -= 2.0 * Double.pi }
            if enginePhaseRight >= 2.0 * Double.pi { enginePhaseRight -= 2.0 * Double.pi }

            let turbineL = Float(sin(enginePhaseLeft) * 0.14 + sin(enginePhaseLeft * 2.0) * 0.065)
            let turbineR = Float(sin(enginePhaseRight) * 0.14 + sin(enginePhaseRight * 2.0) * 0.065)

            let wL = rng.nextBipolar()
            let wR = rng.nextBipolar()
            let pL = pinkLeft.process(white: wL)
            let pR = pinkRight.process(white: wR)

            lowBrownLeft = lowBrownLeft * 0.988 + wL * 0.025
            lowBrownRight = lowBrownRight * 0.988 + wR * 0.025

            let bodyL = lowBrownLeft * 0.72 + cabinResLeft.process(pL) * 0.42 + pL * 0.25
            let bodyR = lowBrownRight * 0.72 + cabinResRight.process(pR) * 0.42 + pR * 0.25

            let ventL = ventAirLeft.process(pL) * ventWeight
            let ventR = ventAirRight.process(pR) * ventWeight

            left[i] = dcLeft.process(toneFilterLeft.process(bodyL + turbineL + ventL))
            right[i] = dcRight.process(toneFilterRight.process(bodyR + turbineR + ventR))
        }
    }

    /// 【业务意图】：重置机舱湍流、涡扇积分与全部滤波器状态。
    /// 【边界条件】：无特殊限制。
    /// 【副作用】：状态归零。
    func reset() {
        enginePhaseLeft = 0.0
        enginePhaseRight = 1.2
        lowBrownLeft = 0.0
        lowBrownRight = 0.0
        pinkLeft.reset()
        pinkRight.reset()
        cabinResLeft.reset()
        cabinResRight.reset()
        ventAirLeft.reset()
        ventAirRight.reset()
        toneFilterLeft.reset()
        toneFilterRight.reset()
        dcLeft.reset()
        dcRight.reset()
    }

    // MARK: - 内部声学辅助

    /// 根据 `tone` 刷新整机舱高频空气滚降截止点
    private func updateFiltersIfNeeded(tone: Double, sampleRate: Double) {
        guard abs(tone - lastTone) > 0.005 || abs(sampleRate - lastSampleRate) > 1.0 else { return }
        lastTone = tone
        lastSampleRate = sampleRate
        let cutoff = 420.0 + pow(tone, 1.4) * 3_400.0
        toneFilterLeft.configure(mode: .lowPass, frequencyHz: cutoff, q: 0.707, sampleRate: sampleRate)
        toneFilterRight.configure(mode: .lowPass, frequencyHz: cutoff, q: 0.707, sampleRate: sampleRate)
        dcLeft.configure(sampleRate: sampleRate)
        dcRight.configure(sampleRate: sampleRate)
    }
}
