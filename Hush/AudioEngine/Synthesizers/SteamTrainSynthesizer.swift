import Foundation

/// 【职责说明】：蒸汽火车旅途程序化合成策略，真实模拟车轮滚过四拍铁轨接缝节拍、蒸汽缸喷吐节奏、车厢轰鸣与远处汽笛。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct SteamTrainStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .steamTrain
    public let displayAlgorithmName: String = "四拍铁轨接缝脉冲 + 同步蒸汽喷吐 + 车厢共振底床"

    /// 【业务意图】：初始化蒸汽火车合成策略。
    /// 【边界条件】：无外部依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：提供蒸汽火车旅途默认均衡参数。
    /// 【边界条件】：音量设为 `0.64` 兼顾低频质感与久听舒适度。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.64, pan: 0.0, tone: 0.48, isMuted: false)
    }

    /// 【业务意图】：创建蒸汽火车实时立体声生成器。
    /// 【边界条件】：运行期零堆内存分配。
    /// 【副作用】：初始化铁轨节拍与蒸汽滤波器状态。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        SteamTrainGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：蒸汽火车旅途实时合成器，以有机慢漂移速度驱动「哐当—哐当」双轴钢轨撞击、四冲程气缸喷汽声以及远方隐约汽笛和声。
/// 【设计模式】：周期相位事件调度器（Cadence-Driven Mechanical Synthesizer）。
/// 【设计原则】：遵循单一职责原则(SRP)与零分配原则。
final class SteamTrainGenerator: ProceduralSoundGenerator {
    let kind: SoundKind = .steamTrain

    private var rng: FastPRNG
    private var cycleSamplesRemaining: Int = 0
    private var beatStepIndex: Int = 0
    private var railThumpEnvLeft: Float = 0.0
    private var railThumpEnvRight: Float = 0.0
    private var chugEnv: Float = 0.0
    private var chugCountdownSamples: Int = 0

    // 远处温柔和声汽笛（四度/五度双音低通滤波）
    private var whistleEnv: Float = 0.0
    private var whistleRemainingSamples: Int = 0
    private var whistleTotalSamples: Int = 1
    private var nextWhistleCountdown: Int = 0
    private var whistlePhase1: Double = 0.0
    private var whistlePhase2: Double = 0.0

    private var carriageNoise = VossPinkNoise()
    private var railNoise = VossPinkNoise()
    private var chugFilter = BiquadFilter()
    private var railResonanceLeft = BiquadFilter()
    private var railResonanceRight = BiquadFilter()
    private var rumbleFilter = OnePoleFilter()
    private var whistleLowPass = OnePoleFilter()
    private var toneFilterLeft = BiquadFilter()
    private var toneFilterRight = BiquadFilter()
    private var dcLeft = DCBlocker()
    private var dcRight = DCBlocker()

    private var speedDriftPhase: Double = 0.0
    private var lastTone: Double = -1.0
    private var lastSampleRate: Double = 48_000.0

    /// 【业务意图】：初始化铁轨冲击、气缸蒸汽及车厢低频滤波器，并在 `50ms` 内进入第一个四拍钢轨循环。
    /// 【边界条件】：保证低频不产生直流累积。
    /// 【副作用】：配置初始滤波器。
    init(sampleRate: Double, seed: UInt64) {
        self.rng = FastPRNG(seed: seed ^ 0x6E19_55DA_C038_92B7)
        let safeSR = max(8_000.0, sampleRate)
        self.lastSampleRate = safeSR

        self.chugFilter.configure(mode: .bandPass, frequencyHz: 950.0, q: 1.25, sampleRate: safeSR)
        self.railResonanceLeft.configure(mode: .bandPass, frequencyHz: 155.0, q: 2.2, sampleRate: safeSR)
        self.railResonanceRight.configure(mode: .bandPass, frequencyHz: 185.0, q: 2.2, sampleRate: safeSR)
        self.rumbleFilter.setCutoff(frequencyHz: 115.0, sampleRate: safeSR)
        self.whistleLowPass.setCutoff(frequencyHz: 740.0, sampleRate: safeSR)
        self.dcLeft.configure(sampleRate: safeSR)
        self.dcRight.configure(sampleRate: safeSR)

        self.cycleSamplesRemaining = Int(0.05 * safeSR)
        self.chugCountdownSamples = Int(0.08 * safeSR)
        self.nextWhistleCountdown = Int(Double(rng.nextRange(4.0, 9.0)) * safeSR)
        updateFiltersIfNeeded(tone: 0.48, sampleRate: safeSR)
    }

    /// 【业务意图】：逐样本合成火车铁轨「哐当-哐当」节拍、蒸汽喷吐、车身震动及远方汽笛。
    /// 【边界条件】：`tone` 控制铁轨高频金属感与蒸汽明亮度。
    /// 【副作用】：覆写立体声缓冲区并推进四拍机械周期。
    func renderStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }
        updateFiltersIfNeeded(tone: parameters.tone, sampleRate: sampleRate)

        let speedDriftInc = (2.0 * Double.pi * 0.045) / sampleRate

        for i in 0..<frameCount {
            speedDriftPhase += speedDriftInc
            if speedDriftPhase >= 2.0 * Double.pi { speedDriftPhase -= 2.0 * Double.pi }
            // 行驶速度在 ±8% 区间缓慢自然波动
            let tempoScale = 1.0 + 0.08 * sin(speedDriftPhase)

            cycleSamplesRemaining -= 1
            if cycleSamplesRemaining <= 0 {
                // 经典「da-dum ... da-dum」前后转向架错峰接缝节拍
                let isHeavyAxle = beatStepIndex == 0 || beatStepIndex == 2
                let baseImpulse = isHeavyAxle ? rng.nextRange(0.55, 0.72) : rng.nextRange(0.38, 0.52)
                railThumpEnvLeft = baseImpulse * rng.nextRange(0.90, 1.05)
                railThumpEnvRight = baseImpulse * rng.nextRange(0.85, 1.00)

                let stepSeconds: Double
                switch beatStepIndex {
                case 0: stepSeconds = 0.145
                case 1: stepSeconds = 0.295
                case 2: stepSeconds = 0.145
                default: stepSeconds = 0.680
                }
                beatStepIndex = (beatStepIndex + 1) & 3
                cycleSamplesRemaining = max(128, Int(stepSeconds * tempoScale * sampleRate))
            }

            chugCountdownSamples -= 1
            if chugCountdownSamples <= 0 {
                chugEnv = rng.nextRange(0.24, 0.36)
                chugCountdownSamples = max(128, Int(0.315 * tempoScale * sampleRate))
            }

            nextWhistleCountdown -= 1
            if nextWhistleCountdown <= 0 && whistleRemainingSamples <= 0 {
                let dur = Double(rng.nextRange(1.4, 2.2))
                whistleTotalSamples = max(512, Int(dur * sampleRate))
                whistleRemainingSamples = whistleTotalSamples
                whistleEnv = rng.nextRange(0.06, 0.10)
                nextWhistleCountdown = rng.nextExponentialDelaySamples(meanSeconds: 18.0, sampleRate: sampleRate)
            }

            let cNoise = carriageNoise.process(white: rng.nextBipolar())
            let rNoise = railNoise.process(white: rng.nextBipolar())

            let rumble = rumbleFilter.processLowPass(cNoise) * 0.55
            let thumpL = railResonanceLeft.process(rNoise + rng.nextBipolar() * 0.25) * railThumpEnvLeft * 1.45
            let thumpR = railResonanceRight.process(rNoise + rng.nextBipolar() * 0.25) * railThumpEnvRight * 1.45
            let chug = chugFilter.process(rng.nextBipolar()) * chugEnv

            railThumpEnvLeft *= 0.99945
            railThumpEnvRight *= 0.99940
            chugEnv *= 0.99962

            var whistleL: Float = 0.0
            var whistleR: Float = 0.0
            if whistleRemainingSamples > 0 {
                let prog = 1.0 - Double(whistleRemainingSamples) / Double(max(1, whistleTotalSamples))
                let swell = Float(sin(prog * Double.pi))
                whistlePhase1 += (2.0 * Double.pi * 311.13) / sampleRate // D#4
                whistlePhase2 += (2.0 * Double.pi * 466.16) / sampleRate // A#4 纯五度蒸汽笛声
                if whistlePhase1 >= 2.0 * Double.pi { whistlePhase1 -= 2.0 * Double.pi }
                if whistlePhase2 >= 2.0 * Double.pi { whistlePhase2 -= 2.0 * Double.pi }
                let toneWave = Float(sin(whistlePhase1) * 0.65 + sin(whistlePhase2) * 0.45) * swell * whistleEnv
                let filteredWhistle = whistleLowPass.processLowPass(toneWave)
                whistleL = filteredWhistle * 0.55
                whistleR = filteredWhistle * 0.85
                whistleRemainingSamples -= 1
            }

            let rawL = rumble + thumpL + chug * 0.72 + whistleL + cNoise * 0.12
            let rawR = rumble * 0.96 + thumpR + chug * 0.64 + whistleR + cNoise * 0.14

            left[i] = dcLeft.process(toneFilterLeft.process(rawL))
            right[i] = dcRight.process(toneFilterRight.process(rawR))
        }
    }

    /// 【业务意图】：清空铁轨、蒸汽与车厢共振滤波器历史状态。
    /// 【边界条件】：无特殊限制。
    /// 【副作用】：延迟线归零。
    func reset() {
        railThumpEnvLeft = 0.0
        railThumpEnvRight = 0.0
        chugEnv = 0.0
        whistleRemainingSamples = 0
        carriageNoise.reset()
        railNoise.reset()
        chugFilter.reset()
        railResonanceLeft.reset()
        railResonanceRight.reset()
        rumbleFilter.reset()
        whistleLowPass.reset()
        toneFilterLeft.reset()
        toneFilterRight.reset()
        dcLeft.reset()
        dcRight.reset()
    }

    // MARK: - 内部声学辅助

    /// 根据 `tone` 刷新整轨低通滤波与蒸汽喷口亮度
    private func updateFiltersIfNeeded(tone: Double, sampleRate: Double) {
        guard abs(tone - lastTone) > 0.005 || abs(sampleRate - lastSampleRate) > 1.0 else { return }
        lastTone = tone
        lastSampleRate = sampleRate
        let cutoff = 720.0 + pow(tone, 1.35) * 4_400.0
        toneFilterLeft.configure(mode: .lowPass, frequencyHz: cutoff, q: 0.707, sampleRate: sampleRate)
        toneFilterRight.configure(mode: .lowPass, frequencyHz: cutoff, q: 0.707, sampleRate: sampleRate)
        chugFilter.configure(mode: .bandPass, frequencyHz: 680.0 + tone * 850.0, q: 1.2, sampleRate: sampleRate)
        dcLeft.configure(sampleRate: sampleRate)
        dcRight.configure(sampleRate: sampleRate)
    }
}
