import Foundation

/// 【职责说明】：夜雨程序化合成策略，结合宽频立体声雨幕底噪、随机雨滴拍打声与水泡瞬态共振，告别单调白噪感。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct RainStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .rain
    public let displayAlgorithmName: String = "三层物理雨声（细雨底幕 + 泊松雨滴 + 水泡上滑音）"

    /// 【业务意图】：初始化夜雨合成策略。
    /// 【边界条件】：无限制。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：提供夜雨推荐初始混音参数。
    /// 【边界条件】：全参数处于合法区间。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.68, pan: 0.0, tone: 0.56, isMuted: false)
    }

    /// 【业务意图】：构造预分配 10 语音池的实时立体声夜雨合成器。
    /// 【边界条件】：零运行时内存分配。
    /// 【副作用】：在控制线程初始化语音池数组。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        RainGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：实时立体声夜雨合成器，内置固定容量雨滴瞬态池与多频段雨幕演化。
/// 【设计模式】：对象池（Pre-allocated Voice Pool）+ 泊松随机调度。
/// 【设计原则】：遵循单一职责原则(SRP)与音频线程零分配原则。
final class RainGenerator: ProceduralSoundGenerator {
    /// 单颗物理雨滴语音状态槽
    private struct RaindropVoice {
        var active: Bool = false
        var isBubble: Bool = false
        var ageSamples: Int = 0
        var totalSamples: Int = 1
        var phase: Double = 0.0
        var baseFreqHz: Double = 900.0
        var glideEndFreqHz: Double = 1400.0
        var amplitude: Float = 0.0
        var leftGain: Float = 0.7
        var rightGain: Float = 0.7
        var decayCoeff: Float = 0.995
        var env: Float = 0.0
    }

    let kind: SoundKind = .rain

    private var rng: FastPRNG
    private var pinkLeft = VossPinkNoise()
    private var pinkRight = VossPinkNoise()
    private var bedHPFLeft = BiquadFilter()
    private var bedHPFRight = BiquadFilter()
    private var bedLPFLeft = BiquadFilter()
    private var bedLPFRight = BiquadFilter()

    private var voices: [RaindropVoice]
    private var nextDropCountdown: Int = 0
    private var gustPhaseA: Double = 0.0
    private var gustPhaseB: Double = 0.0
    private var lastTone: Double = -1.0
    private var lastSampleRate: Double = 0.0

    /// 【业务意图】：初始化夜雨生成器并预分配 10 个零分配雨滴语音槽位。
    /// 【边界条件】：所有数组仅在初始化分配一次，音频渲染期间绝不扩容。
    /// 【副作用】：初始化滤波器与语音池。
    init(sampleRate: Double, seed: UInt64) {
        self.rng = FastPRNG(seed: seed ^ 0x6A09_E667_F3BC_C908)
        self.voices = Array(repeating: RaindropVoice(), count: 10)
        self.nextDropCountdown = 240
        updateFiltersIfNeeded(tone: 0.56, sampleRate: sampleRate)
    }

    /// 【业务意图】：实时混叠细雨空气底幕、随机雨滴拍打脉冲与少量清亮水泡共振，渲染层次分明的夜雨声景。
    /// 【边界条件】：`tone` 同时调节雨幕亮暗度与雨滴水花存在感；非周期雨势轻微起伏提升长时耐听度。
    /// 【副作用】：覆写立体声输出缓冲并推进全部语音与泊松调度器。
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
        let densityFactor = 0.45 + 1.30 * design.param0            // 0.5 -> ~1.10
        let curtainGain = Float(0.55 + 0.90 * design.param1)       // 0.5 -> 1.00
        let gustDepth = 0.30 + 1.40 * design.param2                // 0.5 -> 1.00
        let dropPresence = Float((0.55 + 0.45 * parameters.tone) * (0.55 + 0.90 * design.param3))

        let incA = 2.0 * Double.pi * (0.041 * gustDepth) / sampleRate
        let incB = 2.0 * Double.pi * (0.067 * gustDepth) / sampleRate

        for i in 0..<frameCount {
            gustPhaseA += incA
            gustPhaseB += incB
            if gustPhaseA > Double.pi * 2.0 { gustPhaseA -= Double.pi * 2.0 }
            if gustPhaseB > Double.pi * 2.0 { gustPhaseB -= Double.pi * 2.0 }

            // 非有理数倍双 LFO 营造自然雨势强弱呼吸
            let rainDensity = Float(0.84 + (0.10 * sin(gustPhaseA) + 0.06 * cos(gustPhaseB)) * min(1.8, gustDepth))

            // 1. 立体声细雨底幕
            let wL = rng.nextBipolar()
            let wR = rng.nextBipolar()
            let bedL = bedLPFLeft.process(bedHPFLeft.process(pinkLeft.process(white: wL) * 0.42 + wL * 0.04)) * rainDensity * curtainGain
            let bedR = bedLPFRight.process(bedHPFRight.process(pinkRight.process(white: wR) * 0.42 + wR * 0.04)) * rainDensity * curtainGain

            var sumL = bedL
            var sumR = bedR

            // 2. 泊松随机雨滴触发
            nextDropCountdown -= 1
            if nextDropCountdown <= 0 {
                spawnRaindrop(sampleRate: sampleRate, densityScale: rainDensity)
                // 平均每 ~32ms 有一颗独立近/中景雨滴（受雨势与设计密度共同调节）
                let meanSec = 0.032 / Double(max(0.35, Double(rainDensity) * densityFactor))
                nextDropCountdown = rng.nextExponentialDelaySamples(meanSeconds: meanSec, sampleRate: sampleRate)
            }

            // 3. 渲染活跃雨滴池
            for vIdx in 0..<voices.count where voices[vIdx].active {
                let sample = renderVoice(&voices[vIdx], sampleRate: sampleRate) * dropPresence
                sumL += sample * voices[vIdx].leftGain
                sumR += sample * voices[vIdx].rightGain
            }

            left[i] = sumL
            right[i] = sumR
        }
    }

    /// 【业务意图】：关闭全部活跃雨滴并清零滤波器状态。
    /// 【边界条件】：无限制。
    /// 【副作用】：重置语音池与滤波器。
    func reset() {
        pinkLeft.reset()
        pinkRight.reset()
        bedHPFLeft.reset()
        bedHPFRight.reset()
        bedLPFLeft.reset()
        bedLPFRight.reset()
        for idx in 0..<voices.count {
            voices[idx].active = false
        }
        nextDropCountdown = 240
    }

    /// 【业务意图】：在空闲语音槽中生成一颗随机声像、随机粒径（清脆拍打或 Minnaert 上滑水泡音）的雨滴。
    /// 【边界条件】：槽位满时安静跳过，绝不阻塞或重分配数组。
    /// 【副作用】：激活一个空闲 `RaindropVoice` 槽。
    private func spawnRaindrop(sampleRate: Double, densityScale: Float) {
        guard let slot = voices.firstIndex(where: { !$0.active }) else { return }

        let isBubble = rng.nextFloat() < 0.28
        let pan = rng.nextRange(-0.92, 0.92)
        let angle = Double((pan + 1.0) * 0.25) * Double.pi
        let panL = Float(cos(angle))
        let panR = Float(sin(angle))

        var v = RaindropVoice()
        v.active = true
        v.isBubble = isBubble
        v.ageSamples = 0
        v.phase = 0.0
        v.leftGain = panL
        v.rightGain = panR

        if isBubble {
            // Minnaert 水泡微音：快速指数衰减正弦波 + 频率上滑
            let durationSec = Double(rng.nextRange(0.018, 0.042))
            v.totalSamples = max(16, Int(durationSec * sampleRate))
            v.baseFreqHz = Double(rng.nextRange(750, 2100))
            v.glideEndFreqHz = v.baseFreqHz * Double(rng.nextRange(1.45, 2.05))
            v.amplitude = rng.nextRange(0.04, 0.11) * densityScale
            v.decayCoeff = Float(exp(-6.0 / Double(v.totalSamples)))
            v.env = 1.0
        } else {
            // 叶片/檐下水滴瞬态拍打：极短带噪高频击打
            let durationSec = Double(rng.nextRange(0.008, 0.022))
            v.totalSamples = max(12, Int(durationSec * sampleRate))
            v.baseFreqHz = Double(rng.nextRange(1400, 4200))
            v.glideEndFreqHz = v.baseFreqHz * 0.72
            v.amplitude = rng.nextRange(0.03, 0.095) * densityScale
            v.decayCoeff = Float(exp(-7.5 / Double(v.totalSamples)))
            v.env = 1.0
        }

        voices[slot] = v
    }

    /// 【业务意图】：计算单颗雨滴的当前采样点输出并推进其包络生命周期。
    /// 【边界条件】：到达结束采样点数或包络极小时自动释放槽位。
    /// 【副作用】：修改 `voice` 相位与包络值。
    @inline(__always)
    private func renderVoice(_ voice: inout RaindropVoice, sampleRate: Double) -> Float {
        let progress = Double(voice.ageSamples) / Double(max(1, voice.totalSamples))
        let instFreq = voice.baseFreqHz + (voice.glideEndFreqHz - voice.baseFreqHz) * progress
        voice.phase += 2.0 * Double.pi * instFreq / sampleRate
        if voice.phase > Double.pi * 2.0 { voice.phase -= Double.pi * 2.0 }

        let core: Float
        if voice.isBubble {
            core = Float(sin(voice.phase))
        } else {
            // 拍打声融合瞬态噪声与短共鸣
            core = Float(sin(voice.phase)) * 0.45 + rng.nextBipolar() * 0.55
        }

        let output = core * voice.env * voice.amplitude
        voice.env *= voice.decayCoeff
        voice.ageSamples += 1

        if voice.ageSamples >= voice.totalSamples || voice.env < 0.001 {
            voice.active = false
        }
        return output
    }

    /// 【业务意图】：随 `tone` 参数同步调整雨幕高频明亮区与低频闷感清理。
    /// 【边界条件】：低切固定约 `160Hz`，高切在 `1800Hz ~ 11500Hz` 之间变化。
    /// 【副作用】：重算双二阶滤波系数。
    private func updateFiltersIfNeeded(tone: Double, sampleRate: Double) {
        guard abs(tone - lastTone) > 0.002 || abs(sampleRate - lastSampleRate) > 1.0 else { return }
        lastTone = tone
        lastSampleRate = sampleRate

        bedHPFLeft.configure(mode: .highPass, frequencyHz: 165.0, q: 0.707, sampleRate: sampleRate)
        bedHPFRight.configure(mode: .highPass, frequencyHz: 165.0, q: 0.707, sampleRate: sampleRate)

        let lowPassFreq = 1_800.0 * pow(11_500.0 / 1_800.0, min(max(tone, 0.0), 1.0))
        bedLPFLeft.configure(mode: .lowPass, frequencyHz: lowPassFreq, q: 0.68, sampleRate: sampleRate)
        bedLPFRight.configure(mode: .lowPass, frequencyHz: lowPassFreq, q: 0.68, sampleRate: sampleRate)
    }
}
