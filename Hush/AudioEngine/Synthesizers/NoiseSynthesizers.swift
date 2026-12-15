import Foundation

// MARK: - 白噪音合成器

/// 【职责说明】：均匀全频段白噪音程序化合成策略，内置空气感高频温和滚降，消除刺耳数字沙嘶感。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct WhiteNoiseStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .whiteNoise
    public let displayAlgorithmName: String = "双路独立 Xoshiro 白噪 + 空气低通塑性"

    /// 【业务意图】：初始化白噪音合成策略。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：提供白噪音推荐初始混音参数（偏轻柔音量以保护听力）。
    /// 【边界条件】：参数值均在合法区间内。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.45, pan: 0.0, tone: 0.55, isMuted: false)
    }

    /// 【业务意图】：创建零分配立体声白噪音生成器实例。
    /// 【边界条件】：支持传入独立随机种子区分多实例声场。
    /// 【副作用】：仅在控制线程初始化值状态。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        WhiteNoiseGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：实时立体声白噪音合成器，通过双路独立随机序列与音色低通塑形呈现宽广平滑的全频屏蔽声幕。
/// 【设计模式】：DSP 生成器实例（ProceduralSoundGenerator）。
/// 【设计原则】：遵循单一职责原则(SRP)与零分配原则。
final class WhiteNoiseGenerator: ProceduralSoundGenerator {
    let kind: SoundKind = .whiteNoise

    private var rngLeft: FastPRNG
    private var rngRight: FastPRNG
    private var toneFilterLeft = OnePoleFilter()
    private var toneFilterRight = OnePoleFilter()
    private var lastTone: Double = -1.0
    private var lastSampleRate: Double = 0.0

    /// 【业务意图】：以双通道错位种子初始化立体声去相关白噪音生成器。
    /// 【边界条件】：自动保证左右 PRNG 种子不同，形成自然立体声宽度。
    /// 【副作用】：初始化内部滤波参数。
    init(sampleRate: Double, seed: UInt64) {
        self.rngLeft = FastPRNG(seed: seed ^ 0xA1B2_C3D4_E5F6_0718)
        self.rngRight = FastPRNG(seed: seed ^ 0x55AA_1122_9988_7766)
        updateFiltersIfNeeded(tone: 0.55, sampleRate: sampleRate)
    }

    /// 【业务意图】：生成平滑防刺耳的立体声白噪音样本。
    /// 【边界条件】：`tone` 控制低通截止频率（`1800Hz ~ 14000Hz`），帧数或采样率非法时直接返回。
    /// 【副作用】：覆写输出缓冲区并更新随机与滤波状态。
    func renderStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }
        updateFiltersIfNeeded(tone: parameters.tone, sampleRate: sampleRate)

        let gain: Float = 0.24
        for i in 0..<frameCount {
            let lRaw = rngLeft.nextBipolar() * gain
            let rRaw = rngRight.nextBipolar() * gain
            left[i] = toneFilterLeft.processLowPass(lRaw)
            right[i] = toneFilterRight.processLowPass(rRaw)
        }
    }

    /// 【业务意图】：清零左右声道滤波延迟。
    /// 【边界条件】：无限制。
    /// 【副作用】：重置滤波记忆。
    func reset() {
        toneFilterLeft.reset()
        toneFilterRight.reset()
    }

    /// 【业务意图】：仅当音色或采样率变化时重算低通截止频率，节省音频线程算力。
    /// 【边界条件】：`tone` 映射到 `1800Hz ~ 14000Hz` 对数曲线。
    /// 【副作用】：更新一阶滤波器系数。
    private func updateFiltersIfNeeded(tone: Double, sampleRate: Double) {
        guard abs(tone - lastTone) > 0.002 || abs(sampleRate - lastSampleRate) > 1.0 else { return }
        lastTone = tone
        lastSampleRate = sampleRate
        let cutoff = 1_800.0 * pow(14_000.0 / 1_800.0, min(max(tone, 0.0), 1.0))
        toneFilterLeft.setCutoff(frequencyHz: cutoff, sampleRate: sampleRate)
        toneFilterRight.setCutoff(frequencyHz: cutoff, sampleRate: sampleRate)
    }
}

// MARK: - 粉红噪音合成器

/// 【职责说明】：粉红噪音（-3 dB/oct）程序化合成策略，音色近似瀑布雾气与森林微风，兼具极佳长时聆听耐听度。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct PinkNoiseStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .pinkNoise
    public let displayAlgorithmName: String = "Paul Kellet 七阶粉红滤波 + 微呼吸倾斜"

    /// 【业务意图】：初始化粉红噪音合成策略。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：返回粉红噪音推荐默认参数。
    /// 【边界条件】：参数均经安全区间约束。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.58, pan: 0.0, tone: 0.50, isMuted: false)
    }

    /// 【业务意图】：创建实时立体声粉红噪音生成器。
    /// 【边界条件】：支持多实例种子去相关。
    /// 【副作用】：仅分配结构体状态。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        PinkNoiseGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：实时立体声粉红噪音合成器，结合极缓慢超低频呼吸感消除纯静态听觉疲劳。
/// 【设计模式】：DSP 生成器实例（ProceduralSoundGenerator）。
/// 【设计原则】：遵循单一职责原则(SRP)与零分配原则。
final class PinkNoiseGenerator: ProceduralSoundGenerator {
    let kind: SoundKind = .pinkNoise

    private var rngLeft: FastPRNG
    private var rngRight: FastPRNG
    private var pinkLeft = VossPinkNoise()
    private var pinkRight = VossPinkNoise()
    private var toneFilterLeft = OnePoleFilter()
    private var toneFilterRight = OnePoleFilter()
    private var driftPhase: Double = 0.0
    private var lastTone: Double = -1.0
    private var lastSampleRate: Double = 0.0

    /// 【业务意图】：初始化去相关双声道粉红噪音生成器。
    /// 【边界条件】：独立左右种子与初始随机漂移相位。
    /// 【副作用】：初始化滤波系数。
    init(sampleRate: Double, seed: UInt64) {
        self.rngLeft = FastPRNG(seed: seed ^ 0x3C6E_F372_FE94_F82A)
        self.rngRight = FastPRNG(seed: seed ^ 0xBB67_AE85_84CA_A73B)
        self.driftPhase = Double(seed & 0xFFFF) / 65536.0 * Double.pi * 2.0
        updateFiltersIfNeeded(tone: 0.50, sampleRate: sampleRate)
    }

    /// 【业务意图】：生成具有 -3dB/oct 粉红频谱斜率与微弱自然呼吸感的立体声流。
    /// 【边界条件】：`tone` 控制高频明暗度（`700Hz ~ 9500Hz`）。
    /// 【副作用】：覆写输出缓冲并推进粉红滤波状态。
    func renderStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }
        updateFiltersIfNeeded(tone: parameters.tone, sampleRate: sampleRate)

        let phaseInc = 2.0 * Double.pi * 0.075 / sampleRate
        let gain: Float = 0.52

        for i in 0..<frameCount {
            driftPhase += phaseInc
            if driftPhase > Double.pi * 2.0 { driftPhase -= Double.pi * 2.0 }
            // ±6% 极缓呼吸振幅微动，缓解长时听觉麻木
            let breath = Float(0.94 + 0.06 * sin(driftPhase))

            let pL = pinkLeft.process(white: rngLeft.nextBipolar()) * gain * breath
            let pR = pinkRight.process(white: rngRight.nextBipolar()) * gain * breath

            left[i] = toneFilterLeft.processLowPass(pL)
            right[i] = toneFilterRight.processLowPass(pR)
        }
    }

    /// 【业务意图】：重置粉红滤波状态与声色低通状态。
    /// 【边界条件】：无限制。
    /// 【副作用】：内部延迟全部归零。
    func reset() {
        pinkLeft.reset()
        pinkRight.reset()
        toneFilterLeft.reset()
        toneFilterRight.reset()
    }

    /// 【业务意图】：随音色滑条动态更新粉红噪声高频截断点。
    /// 【边界条件】：映射范围为 `700Hz ~ 9500Hz`。
    /// 【副作用】：更新一阶滤波器极点。
    private func updateFiltersIfNeeded(tone: Double, sampleRate: Double) {
        guard abs(tone - lastTone) > 0.002 || abs(sampleRate - lastSampleRate) > 1.0 else { return }
        lastTone = tone
        lastSampleRate = sampleRate
        let cutoff = 700.0 * pow(9_500.0 / 700.0, min(max(tone, 0.0), 1.0))
        toneFilterLeft.setCutoff(frequencyHz: cutoff, sampleRate: sampleRate)
        toneFilterRight.setCutoff(frequencyHz: cutoff, sampleRate: sampleRate)
    }
}

// MARK: - 深棕噪音合成器

/// 【职责说明】：深棕噪音（-6 dB/oct 布朗运动噪声）程序化合成策略，呈现深沉厚实的机舱/地下瀑布共鸣质感。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct BrownNoiseStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .brownNoise
    public let displayAlgorithmName: String = "泄露积分布朗噪声 + 隔直低频塑形"

    /// 【业务意图】：初始化深棕噪音合成策略。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：返回深棕噪音默认参数。
    /// 【边界条件】：全参数处于合法区间。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.65, pan: 0.0, tone: 0.42, isMuted: false)
    }

    /// 【业务意图】：创建实时立体声深棕噪音生成器。
    /// 【边界条件】：支持传入随机种子。
    /// 【副作用】：初始化零分配生成器。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        BrownNoiseGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：实时立体声深棕噪音生成器，采用带阻尼随机游走积分与隔直滤波避免次声频漂移。
/// 【设计模式】：DSP 生成器实例（ProceduralSoundGenerator）。
/// 【设计原则】：遵循单一职责原则(SRP)与数值有界安全性原则。
final class BrownNoiseGenerator: ProceduralSoundGenerator {
    let kind: SoundKind = .brownNoise

    private var rngLeft: FastPRNG
    private var rngRight: FastPRNG
    private var integratorLeft: Float = 0.0
    private var integratorRight: Float = 0.0
    private var dcLeft = DCBlocker()
    private var dcRight = DCBlocker()
    private var toneFilterLeft = BiquadFilter()
    private var toneFilterRight = BiquadFilter()
    private var swellPhase: Double = 0.0
    private var lastTone: Double = -1.0
    private var lastSampleRate: Double = 0.0

    /// 【业务意图】：初始化双通道深棕噪音生成器并配置隔直器。
    /// 【边界条件】：`sampleRate` 自动安全钳位。
    /// 【副作用】：初始化双二阶与隔直器系数。
    init(sampleRate: Double, seed: UInt64) {
        self.rngLeft = FastPRNG(seed: seed ^ 0x510E_527F_ADE6_82D1)
        self.rngRight = FastPRNG(seed: seed ^ 0x9B05_688C_2B3E_6C1F)
        self.swellPhase = Double(seed & 0xFFFF) / 65536.0 * Double.pi * 2.0
        updateFiltersIfNeeded(tone: 0.42, sampleRate: sampleRate)
    }

    /// 【业务意图】：执行布朗积分并经过低通塑形与隔直，输出深沉温暖不轰头的低频噪音场。
    /// 【边界条件】：积分状态被硬约束防漂移，`tone` 调整范围为 `180Hz ~ 1400Hz`。
    /// 【副作用】：覆写输出缓冲并推进积分状态。
    func renderStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }
        updateFiltersIfNeeded(tone: parameters.tone, sampleRate: sampleRate)

        let leak: Float = 0.9965
        let stepGain: Float = 0.022
        let swellInc = 2.0 * Double.pi * 0.055 / sampleRate

        for i in 0..<frameCount {
            swellPhase += swellInc
            if swellPhase > Double.pi * 2.0 { swellPhase -= Double.pi * 2.0 }
            let swell = Float(0.92 + 0.08 * sin(swellPhase))

            integratorLeft = max(-1.2, min(1.2, integratorLeft * leak + rngLeft.nextBipolar() * stepGain))
            integratorRight = max(-1.2, min(1.2, integratorRight * leak + rngRight.nextBipolar() * stepGain))

            let cleanL = dcLeft.process(integratorLeft) * 1.35 * swell
            let cleanR = dcRight.process(integratorRight) * 1.35 * swell

            left[i] = toneFilterLeft.process(cleanL)
            right[i] = toneFilterRight.process(cleanR)
        }
    }

    /// 【业务意图】：复位积分器与滤波状态。
    /// 【边界条件】：无限制。
    /// 【副作用】：状态归零。
    func reset() {
        integratorLeft = 0.0
        integratorRight = 0.0
        dcLeft.reset()
        dcRight.reset()
        toneFilterLeft.reset()
        toneFilterRight.reset()
    }

    /// 【业务意图】：随 `tone` 与采样率调整深棕噪低通截止频点。
    /// 【边界条件】：截止频率范围 `180Hz ~ 1400Hz`。
    /// 【副作用】：更新隔直及双二阶滤波系数。
    private func updateFiltersIfNeeded(tone: Double, sampleRate: Double) {
        guard abs(tone - lastTone) > 0.002 || abs(sampleRate - lastSampleRate) > 1.0 else { return }
        lastTone = tone
        lastSampleRate = sampleRate
        dcLeft.configure(sampleRate: sampleRate, cutoffHz: 22.0)
        dcRight.configure(sampleRate: sampleRate, cutoffHz: 22.0)

        let cutoff = 180.0 * pow(1_400.0 / 180.0, min(max(tone, 0.0), 1.0))
        toneFilterLeft.configure(mode: .lowPass, frequencyHz: cutoff, q: 0.707, sampleRate: sampleRate)
        toneFilterRight.configure(mode: .lowPass, frequencyHz: cutoff, q: 0.707, sampleRate: sampleRate)
    }
}
