import Foundation

/// 【职责说明】：清晨鸟鸣程序化合成策略，模拟林间晨曦时刻多物种鸟类异步鸣叫与微风树梢背景呼吸。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct MorningBirdsStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .morningBirds
    public let displayAlgorithmName: String = "四物种仿生声道物理模型 + 泊松鸣唱短语编排"

    /// 【业务意图】：初始化清晨鸟鸣合成策略。
    /// 【边界条件】：无外部依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：提供清晨鸟鸣默认均衡声学参数。
    /// 【边界条件】：音量设为 `0.62` 以保持通透空间感。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.62, pan: 0.0, tone: 0.58, isMuted: false)
    }

    /// 【业务意图】：构造 6 语音槽立体声鸟鸣实时生成器。
    /// 【边界条件】：运行期零堆内存分配。
    /// 【副作用】：分配预初始化固定语音槽。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        MorningBirdsGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：清晨林间多物种鸟鸣立体声实时合成器，包含知更鸟滑音哨音、柳莺颤音、布谷鸟小三度双音及林鸽低吟，叠加晨风森林空气底床。
/// 【设计模式】：预分配多物种鸣叫语音池（Multi-Species Bioacoustic Voice Pool）。
/// 【设计原则】：遵循单一职责原则(SRP)与音频渲染线程零分配原则。
final class MorningBirdsGenerator: ProceduralSoundGenerator {
    /// 四类林鸟声学物种模型
    private enum Species: Int, CaseIterable {
        case robin = 0     // 知更鸟：甜美滑音哨声
        case warbler = 1   // 柳莺：高频急速 FM 颤音
        case cuckoo = 2    // 山谷布谷：温暖小三度下行双音
        case dove = 3      // 林鸽：低频胸腔颤振柔鸣
    }

    /// 单只鸟鸣语音状态槽
    private struct BirdVoice {
        var active: Bool = false
        var species: Species = .robin
        var phase: Double = 0.0
        var modPhase: Double = 0.0
        var baseFreqHz: Double = 2_800.0
        var targetFreqHz: Double = 3_400.0
        var vibratoRateHz: Double = 18.0
        var vibratoDepthHz: Double = 140.0
        var elapsedSamples: Int = 0
        var totalSamples: Int = 1
        var attackSamples: Int = 1
        var releaseSamples: Int = 1
        var amplitude: Float = 0.0
        var leftGain: Float = 0.7
        var rightGain: Float = 0.7
        var isSecondSyllablePending: Bool = false
        var pauseBeforeSecondSamples: Int = 0
    }

    let kind: SoundKind = .morningBirds

    private var rng: FastPRNG
    private var voices: [BirdVoice]
    private var nextEventCountdown: Int = 0
    private var phraseSyllablesRemaining: Int = 2
    private var pinkLeft = VossPinkNoise()
    private var pinkRight = VossPinkNoise()
    private var airLowPassLeft = OnePoleFilter()
    private var airLowPassRight = OnePoleFilter()
    private var toneFilterLeft = BiquadFilter()
    private var toneFilterRight = BiquadFilter()
    private var dcLeft = DCBlocker()
    private var dcRight = DCBlocker()
    private var lastTone: Double = -1.0
    private var lastSampleRate: Double = 48_000.0

    /// 【业务意图】：初始化 6 槽位鸟鸣池及林间晨风底床滤波器，并在 `0.06s~0.18s` 内触发首段清亮鸟鸣。
    /// 【边界条件】：所有语音槽预分配定长，避免音频线程分配。
    /// 【副作用】：配置滤波器系数与初始倒计时。
    init(sampleRate: Double, seed: UInt64) {
        self.rng = FastPRNG(seed: seed ^ 0x31A5_884D_22B1_7E03)
        self.voices = Array(repeating: BirdVoice(), count: 6)
        let safeSR = max(8_000.0, sampleRate)
        self.lastSampleRate = safeSR
        self.airLowPassLeft.setCutoff(frequencyHz: 750.0, sampleRate: safeSR)
        self.airLowPassRight.setCutoff(frequencyHz: 750.0, sampleRate: safeSR)
        self.dcLeft.configure(sampleRate: safeSR)
        self.dcRight.configure(sampleRate: safeSR)
        self.nextEventCountdown = Int(Double(rng.nextRange(0.05, 0.16)) * safeSR)
        updateFiltersIfNeeded(tone: 0.58, sampleRate: safeSR)
    }

    /// 【业务意图】：逐样本合成清晨多物种立体声鸟鸣短语及树梢轻风底床。
    /// 【边界条件】：`tone` 调节林间鸟鸣空气感与清脆亮度（`2400Hz ~ 9200Hz`）。
    /// 【副作用】：覆写输出缓冲区并推进鸣唱语音状态机。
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
        let activityScale = 0.45 + 1.25 * design.param0
        let pitchScale = 0.78 + 0.44 * design.param1
        let panWidth = 0.30 + 0.70 * design.param2
        let airGain = Float(0.03 + 0.13 * design.param3)
        let overtoneMix = Float(0.08 + 0.14 * parameters.tone)

        for i in 0..<frameCount {
            nextEventCountdown -= 1
            if nextEventCountdown <= 0 {
                spawnBirdCall(sampleRate: sampleRate, pitchScale: pitchScale, panWidth: panWidth)
                if phraseSyllablesRemaining > 0 {
                    phraseSyllablesRemaining -= 1
                    nextEventCountdown = rng.nextExponentialDelaySamples(meanSeconds: 0.24 / activityScale, sampleRate: sampleRate)
                } else {
                    phraseSyllablesRemaining = Int(rng.nextRange(1.0, 3.8))
                    nextEventCountdown = rng.nextExponentialDelaySamples(meanSeconds: 1.55 / activityScale, sampleRate: sampleRate)
                }
            }

            // 柔和晨间林地微风底床（左右独立非相关微风，保留空间开阔感）
            let airL = airLowPassLeft.processLowPass(pinkLeft.process(white: rng.nextBipolar())) * airGain
            let airR = airLowPassRight.processLowPass(pinkRight.process(white: rng.nextBipolar())) * airGain

            var birdL: Float = 0.0
            var birdR: Float = 0.0
            for idx in 0..<voices.count where voices[idx].active {
                let sample = renderVoice(&voices[idx], sampleRate: sampleRate, overtoneMix: overtoneMix)
                birdL += sample * voices[idx].leftGain
                birdR += sample * voices[idx].rightGain
            }

            let outL = dcLeft.process(toneFilterLeft.process(birdL) + airL)
            let outR = dcRight.process(toneFilterRight.process(birdR) + airR)
            left[i] = outL
            right[i] = outR
        }
    }

    /// 【业务意图】：清空全部鸣叫语音槽与滤波器状态。
    /// 【边界条件】：无特殊限制。
    /// 【副作用】：语音失活并重置滤波器延迟线。
    func reset() {
        for idx in 0..<voices.count {
            voices[idx].active = false
        }
        pinkLeft.reset()
        pinkRight.reset()
        airLowPassLeft.reset()
        airLowPassRight.reset()
        toneFilterLeft.reset()
        toneFilterRight.reset()
        dcLeft.reset()
        dcRight.reset()
    }

    // MARK: - 内部声学辅助

    /// 当 `tone` 或 `sampleRate` 变更时刷新高频亮度滤波与隔直器
    private func updateFiltersIfNeeded(tone: Double, sampleRate: Double) {
        guard abs(tone - lastTone) > 0.005 || abs(sampleRate - lastSampleRate) > 1.0 else { return }
        lastTone = tone
        lastSampleRate = sampleRate
        let cutoff = 2_400.0 + pow(tone, 1.35) * 6_800.0
        toneFilterLeft.configure(mode: .lowPass, frequencyHz: cutoff, q: 0.72, sampleRate: sampleRate)
        toneFilterRight.configure(mode: .lowPass, frequencyHz: cutoff, q: 0.72, sampleRate: sampleRate)
        airLowPassLeft.setCutoff(frequencyHz: 520.0 + tone * 580.0, sampleRate: sampleRate)
        airLowPassRight.setCutoff(frequencyHz: 520.0 + tone * 580.0, sampleRate: sampleRate)
        dcLeft.configure(sampleRate: sampleRate)
        dcRight.configure(sampleRate: sampleRate)
    }

    /// 在空闲语音槽上随机生成一个林鸟鸣唱音节
    private func spawnBirdCall(sampleRate: Double, pitchScale: Double = 1.0, panWidth: Double = 1.0) {
        guard let slot = voices.firstIndex(where: { !$0.active }) else { return }

        let pickRoll = rng.nextFloat()
        let species: Species
        if pickRoll < 0.42 {
            species = .robin
        } else if pickRoll < 0.74 {
            species = .warbler
        } else if pickRoll < 0.90 {
            species = .cuckoo
        } else {
            species = .dove
        }

        let pan = Double(rng.nextRange(-0.82, 0.82)) * panWidth
        let angle = (min(max(pan, -0.92), 0.92) + 1.0) * 0.25 * Double.pi
        var v = BirdVoice()
        v.active = true
        v.species = species
        v.leftGain = Float(cos(angle))
        v.rightGain = Float(sin(angle))

        switch species {
        case .robin:
            let f0 = Double(rng.nextRange(2_100.0, 3_400.0)) * pitchScale
            let glide = Double(rng.nextRange(-520.0, 760.0)) * pitchScale
            let durSec = Double(rng.nextRange(0.11, 0.24))
            v.baseFreqHz = f0
            v.targetFreqHz = max(1_100.0, f0 + glide)
            v.vibratoRateHz = Double(rng.nextRange(12.0, 22.0))
            v.vibratoDepthHz = Double(rng.nextRange(55.0, 140.0))
            v.totalSamples = max(64, Int(durSec * sampleRate))
            v.attackSamples = max(16, Int(0.018 * sampleRate))
            v.releaseSamples = max(24, Int(0.045 * sampleRate))
            v.amplitude = rng.nextRange(0.22, 0.34)

        case .warbler:
            let f0 = Double(rng.nextRange(3_100.0, 4_700.0)) * pitchScale
            let durSec = Double(rng.nextRange(0.18, 0.36))
            v.baseFreqHz = f0
            v.targetFreqHz = f0 + Double(rng.nextRange(-350.0, 450.0)) * pitchScale
            v.vibratoRateHz = Double(rng.nextRange(24.0, 38.0))
            v.vibratoDepthHz = Double(rng.nextRange(190.0, 420.0))
            v.totalSamples = max(64, Int(durSec * sampleRate))
            v.attackSamples = max(16, Int(0.022 * sampleRate))
            v.releaseSamples = max(24, Int(0.055 * sampleRate))
            v.amplitude = rng.nextRange(0.16, 0.26)

        case .cuckoo:
            let highF = Double(rng.nextRange(720.0, 840.0)) * pitchScale
            let durSec = Double(rng.nextRange(0.12, 0.16))
            v.baseFreqHz = highF
            v.targetFreqHz = highF * 0.96
            v.vibratoRateHz = 5.5
            v.vibratoDepthHz = 8.0
            v.totalSamples = max(64, Int(durSec * sampleRate))
            v.attackSamples = max(16, Int(0.022 * sampleRate))
            v.releaseSamples = max(24, Int(0.038 * sampleRate))
            v.amplitude = rng.nextRange(0.22, 0.30)
            v.isSecondSyllablePending = true
            v.pauseBeforeSecondSamples = Int(0.11 * sampleRate)

        case .dove:
            let f0 = Double(rng.nextRange(460.0, 560.0)) * pitchScale
            let durSec = Double(rng.nextRange(0.28, 0.44))
            v.baseFreqHz = f0
            v.targetFreqHz = f0 * 0.92
            v.vibratoRateHz = 11.0
            v.vibratoDepthHz = 18.0
            v.totalSamples = max(64, Int(durSec * sampleRate))
            v.attackSamples = max(32, Int(0.055 * sampleRate))
            v.releaseSamples = max(32, Int(0.090 * sampleRate))
            v.amplitude = rng.nextRange(0.18, 0.28)
        }

        voices[slot] = v
    }

    /// 推进单只鸟鸣声学包络与瞬时调频相位
    @inline(__always)
    private func renderVoice(_ v: inout BirdVoice, sampleRate: Double, overtoneMix: Float) -> Float {
        if v.elapsedSamples >= v.totalSamples {
            if v.isSecondSyllablePending {
                if v.pauseBeforeSecondSamples > 0 {
                    v.pauseBeforeSecondSamples -= 1
                    return 0.0
                }
                // 布谷鸟第二音节降小三度
                v.isSecondSyllablePending = false
                v.elapsedSamples = 0
                v.baseFreqHz *= 0.841
                v.targetFreqHz = v.baseFreqHz * 0.96
                v.totalSamples = Int(Double(v.totalSamples) * 1.15)
                v.amplitude *= 0.92
            } else {
                v.active = false
                return 0.0
            }
        }

        let progress = Double(v.elapsedSamples) / Double(max(1, v.totalSamples))
        let shapedProgress = sin(progress * Double.pi * 0.5)
        let carrierBase = v.baseFreqHz + (v.targetFreqHz - v.baseFreqHz) * shapedProgress

        v.modPhase += (2.0 * Double.pi * v.vibratoRateHz) / sampleRate
        if v.modPhase >= 2.0 * Double.pi { v.modPhase -= 2.0 * Double.pi }
        let freq = max(80.0, carrierBase + sin(v.modPhase) * v.vibratoDepthHz)

        v.phase += (2.0 * Double.pi * freq) / sampleRate
        if v.phase >= 2.0 * Double.pi { v.phase -= 2.0 * Double.pi }

        // 升余弦起音/释音包络，避免鸣叫切入出现咔哒声
        let env: Float
        if v.elapsedSamples < v.attackSamples {
            let a = Double(v.elapsedSamples) / Double(max(1, v.attackSamples))
            env = Float(0.5 - 0.5 * cos(a * Double.pi))
        } else if v.elapsedSamples > v.totalSamples - v.releaseSamples {
            let r = Double(v.totalSamples - v.elapsedSamples) / Double(max(1, v.releaseSamples))
            env = Float(0.5 - 0.5 * cos(max(0.0, r) * Double.pi))
        } else {
            env = 1.0
        }

        v.elapsedSamples += 1
        let fundamental = Float(sin(v.phase))
        let secondHarmonic = Float(sin(v.phase * 2.0)) * overtoneMix
        return (fundamental + secondHarmonic) * env * v.amplitude
    }
}
