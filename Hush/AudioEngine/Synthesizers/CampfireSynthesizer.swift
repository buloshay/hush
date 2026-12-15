import Foundation

/// 【职责说明】：篝火燃烧程序化合成策略，结合暖炉低频热浪轰鸣、摇曳火舌气流与随机成簇木柴噼啪爆裂声。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct CampfireStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .campfire
    public let displayAlgorithmName: String = "三层篝火模型（热浪轰鸣 + 火舌呼吸 + 成簇爆裂瞬态）"

    /// 【业务意图】：初始化篝火合成策略。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：返回篝火推荐默认参数。
    /// 【边界条件】：参数处于安全闭区间。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.66, pan: 0.0, tone: 0.54, isMuted: false)
    }

    /// 【业务意图】：创建预分配 8 语音噼啪爆裂池的立体声篝火生成器。
    /// 【边界条件】：音频线程零堆分配。
    /// 【副作用】：初始化语音池与多频段滤波器。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        CampfireGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：实时立体声篝火合成器，通过随机木柴爆裂成簇触发打造温暖惬意的炉边氛围。
/// 【设计模式】：预分配语音池 + 成簇泊松随机调度。
/// 【设计原则】：遵循单一职责原则(SRP)与零分配原则。
final class CampfireGenerator: ProceduralSoundGenerator {
    /// 单次木柴爆裂或微啪瞬态槽
    private struct CrackleVoice {
        var active: Bool = false
        var isDeepPop: Bool = false
        var env: Float = 0.0
        var decay: Float = 0.99
        var amplitude: Float = 0.0
        var phase: Double = 0.0
        var freqHz: Double = 1800.0
        var leftGain: Float = 0.7
        var rightGain: Float = 0.7
        var ageSamples: Int = 0
        var maxSamples: Int = 64
    }

    let kind: SoundKind = .campfire

    private var rng: FastPRNG
    private var pinkLeft = VossPinkNoise()
    private var pinkRight = VossPinkNoise()

    private var roarFilterLeft = BiquadFilter()
    private var roarFilterRight = BiquadFilter()
    private var hissFilterLeft = BiquadFilter()
    private var hissFilterRight = BiquadFilter()
    private var crackleFilterLeft = BiquadFilter()
    private var crackleFilterRight = BiquadFilter()

    private var voices: [CrackleVoice]
    private var nextCrackleCountdown: Int = 0
    private var burstRemaining: Int = 0
    private var flickerPhaseA: Double = 0.0
    private var flickerPhaseB: Double = 0.0
    private var lastTone: Double = -1.0
    private var lastSampleRate: Double = 0.0

    /// 【业务意图】：初始化篝火生成器并预分配 8 个噼啪瞬态语音槽位。
    /// 【边界条件】：所有滤波器初始校准完毕，首次噼啪在短延迟内触发。
    /// 【副作用】：初始化内部语音池与滤波器。
    init(sampleRate: Double, seed: UInt64) {
        self.rng = FastPRNG(seed: seed ^ 0x3C6E_F372_FE94_F82A)
        self.voices = Array(repeating: CrackleVoice(), count: 8)
        self.nextCrackleCountdown = 400
        updateFiltersIfNeeded(tone: 0.54, sampleRate: sampleRate)
    }

    /// 【业务意图】：合成暖炉轰鸣、火焰轻舔声与高动态随机立体声噼啪爆裂声。
    /// 【边界条件】：`tone` 控制炭火清脆噼啪存在感与火焰空气感亮度。
    /// 【副作用】：覆写左右立体声输出并推进语音池。
    func renderStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }
        updateFiltersIfNeeded(tone: parameters.tone, sampleRate: sampleRate)

        let design = parameters.designParams
        let crackleRateScale = 0.40 + 1.40 * design.param0
        let roarGain = Float(0.50 + 1.00 * design.param1)
        let flickerRate = 0.55 + 0.90 * design.param2
        let crackleWeight = Float((0.45 + 0.75 * parameters.tone) * (0.50 + 1.00 * design.param3))

        let incA = 2.0 * Double.pi * (0.43 * flickerRate) / sampleRate
        let incB = 2.0 * Double.pi * (0.71 * flickerRate) / sampleRate

        for i in 0..<frameCount {
            flickerPhaseA += incA
            flickerPhaseB += incB
            if flickerPhaseA > Double.pi * 2.0 { flickerPhaseA -= Double.pi * 2.0 }
            if flickerPhaseB > Double.pi * 2.0 { flickerPhaseB -= Double.pi * 2.0 }

            // 火舌摇曳随机起伏包络
            let flicker = Float(0.78 + 0.14 * sin(flickerPhaseA) + 0.08 * cos(flickerPhaseB))

            let wL = rng.nextBipolar()
            let wR = rng.nextBipolar()
            let pL = pinkLeft.process(white: wL)
            let pR = pinkRight.process(white: wR)

            // 1. 低频木柴热浪轰鸣
            let roarL = roarFilterLeft.process(pL) * 0.68 * flicker * roarGain
            let roarR = roarFilterRight.process(pR) * 0.68 * flicker * roarGain

            // 2. 中频火焰空气流动感
            let hissL = hissFilterLeft.process(pL) * 0.18 * flicker
            let hissR = hissFilterRight.process(pR) * 0.18 * flicker

            // 3. 成簇噼啪调度（木柴炸裂常伴随 2~4 连发短促微裂）
            nextCrackleCountdown -= 1
            if nextCrackleCountdown <= 0 {
                spawnCrackle(sampleRate: sampleRate)
                if burstRemaining > 0 {
                    burstRemaining -= 1
                    nextCrackleCountdown = rng.nextExponentialDelaySamples(meanSeconds: 0.035 / crackleRateScale, sampleRate: sampleRate)
                } else {
                    if rng.nextFloat() < 0.35 {
                        burstRemaining = Int(rng.nextRange(1, 3.9))
                    }
                    nextCrackleCountdown = rng.nextExponentialDelaySamples(meanSeconds: 0.24 / crackleRateScale, sampleRate: sampleRate)
                }
            }

            var popL: Float = 0.0
            var popR: Float = 0.0
            for idx in 0..<voices.count where voices[idx].active {
                let sample = renderCrackleVoice(&voices[idx], sampleRate: sampleRate) * crackleWeight
                popL += sample * voices[idx].leftGain
                popR += sample * voices[idx].rightGain
            }

            left[i] = roarL + hissL + crackleFilterLeft.process(popL)
            right[i] = roarR + hissR + crackleFilterRight.process(popR)
        }
    }

    /// 【业务意图】：清空噼啪语音池与滤波器状态。
    /// 【边界条件】：无限制。
    /// 【副作用】：语音池与滤波状态归零。
    func reset() {
        pinkLeft.reset()
        pinkRight.reset()
        roarFilterLeft.reset()
        roarFilterRight.reset()
        hissFilterLeft.reset()
        hissFilterRight.reset()
        crackleFilterLeft.reset()
        crackleFilterRight.reset()
        for idx in 0..<voices.count {
            voices[idx].active = false
        }
        nextCrackleCountdown = 400
        burstRemaining = 0
    }

    /// 【业务意图】：在空闲槽位生成一次高频脆裂脉冲或中低频木柴空心爆音。
    /// 【边界条件】：语音池满时安全跳过，保证无锁无分配。
    /// 【副作用】：激活一个 `CrackleVoice`。
    private func spawnCrackle(sampleRate: Double) {
        guard let slot = voices.firstIndex(where: { !$0.active }) else { return }

        let isDeepPop = rng.nextFloat() < 0.22
        let pan = rng.nextRange(-0.78, 0.78)
        let angle = Double((pan + 1.0) * 0.25) * Double.pi

        var v = CrackleVoice()
        v.active = true
        v.isDeepPop = isDeepPop
        v.ageSamples = 0
        v.phase = 0.0
        v.env = 1.0
        v.leftGain = Float(cos(angle))
        v.rightGain = Float(sin(angle))

        if isDeepPop {
            let durationSec = Double(rng.nextRange(0.015, 0.036))
            v.maxSamples = max(20, Int(durationSec * sampleRate))
            v.freqHz = Double(rng.nextRange(280, 720))
            v.amplitude = rng.nextRange(0.18, 0.38)
            v.decay = Float(exp(-6.5 / Double(v.maxSamples)))
        } else {
            let durationSec = Double(rng.nextRange(0.003, 0.012))
            v.maxSamples = max(12, Int(durationSec * sampleRate))
            v.freqHz = Double(rng.nextRange(1800, 5200))
            v.amplitude = rng.nextRange(0.16, 0.42)
            v.decay = Float(exp(-8.5 / Double(v.maxSamples)))
        }

        voices[slot] = v
    }

    /// 【业务意图】：渲染单个噼啪瞬态采样并推进衰减包络。
    /// 【边界条件】：生命周期结束后自动释放槽位。
    /// 【副作用】：更新 `voice` 内部状态。
    @inline(__always)
    private func renderCrackleVoice(_ voice: inout CrackleVoice, sampleRate: Double) -> Float {
        voice.phase += 2.0 * Double.pi * voice.freqHz / sampleRate
        if voice.phase > Double.pi * 2.0 { voice.phase -= Double.pi * 2.0 }

        let raw: Float
        if voice.isDeepPop {
            raw = Float(sin(voice.phase)) * 0.75 + rng.nextBipolar() * 0.25
        } else {
            raw = rng.nextBipolar() * 0.65 + Float(sin(voice.phase)) * 0.35
        }

        let output = raw * voice.env * voice.amplitude
        voice.env *= voice.decay
        voice.ageSamples += 1

        if voice.ageSamples >= voice.maxSamples || voice.env < 0.002 {
            voice.active = false
        }
        return output
    }

    /// 【业务意图】：根据 `tone` 与采样率调整篝火热浪、火焰及爆裂带通滤波特性。
    /// 【边界条件】：参数受控钳位。
    /// 【副作用】：更新六组双二阶滤波器。
    private func updateFiltersIfNeeded(tone: Double, sampleRate: Double) {
        guard abs(tone - lastTone) > 0.002 || abs(sampleRate - lastSampleRate) > 1.0 else { return }
        lastTone = tone
        lastSampleRate = sampleRate

        let clampedTone = min(max(tone, 0.0), 1.0)
        roarFilterLeft.configure(mode: .lowPass, frequencyHz: 185.0 + 130.0 * clampedTone, q: 0.75, sampleRate: sampleRate)
        roarFilterRight.configure(mode: .lowPass, frequencyHz: 185.0 + 130.0 * clampedTone, q: 0.75, sampleRate: sampleRate)

        hissFilterLeft.configure(mode: .bandPass, frequencyHz: 750.0 + 700.0 * clampedTone, q: 0.9, sampleRate: sampleRate)
        hissFilterRight.configure(mode: .bandPass, frequencyHz: 750.0 + 700.0 * clampedTone, q: 0.9, sampleRate: sampleRate)

        let crackleCenter = 2_200.0 + 2_600.0 * clampedTone
        crackleFilterLeft.configure(mode: .bandPass, frequencyHz: crackleCenter, q: 0.65, sampleRate: sampleRate)
        crackleFilterRight.configure(mode: .bandPass, frequencyHz: crackleCenter, q: 0.65, sampleRate: sampleRate)
    }
}
