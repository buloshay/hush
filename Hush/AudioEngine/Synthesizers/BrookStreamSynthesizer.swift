import Foundation

/// 【职责说明】：山间溪流程序化合成策略，融合宽频湍流噪声、慢速水势起伏调制与密集 Minnaert 气泡上滑音脉冲。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct BrookStreamStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .brookStream
    public let displayAlgorithmName: String = "双路非相关湍流调制 + 10 槽 Minnaert 上滑气泡群"

    /// 【业务意图】：初始化山间溪流合成策略。
    /// 【边界条件】：无外部依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：提供山间溪流推荐初始混音参数。
    /// 【边界条件】：音量设为 `0.68` 以呈现清澈立体流动感。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.68, pan: 0.0, tone: 0.56, isMuted: false)
    }

    /// 【业务意图】：创建 10 语音槽气泡实时溪流生成器。
    /// 【边界条件】：零运行时堆分配。
    /// 【副作用】：预初始化气泡槽位与水流滤波器。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        BrookStreamGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：山间溪流立体声实时合成器，模拟石间急流连续湍声与频繁错落的微小水泡迸裂滑音。
/// 【设计模式】：固定容量气泡语音池 + 连续 LFO 调幅水流基底。
/// 【设计原则】：遵循单一职责原则(SRP)与实时音频线程零分配原则。
final class BrookStreamGenerator: ProceduralSoundGenerator {
    /// 单个溪流水泡上滑音共振体
    private struct BubbleVoice {
        var active: Bool = false
        var phase: Double = 0.0
        var startFreqHz: Double = 600.0
        var endFreqHz: Double = 1_100.0
        var elapsedSamples: Int = 0
        var totalSamples: Int = 1
        var amplitude: Float = 0.0
        var leftGain: Float = 0.7
        var rightGain: Float = 0.7
    }

    let kind: SoundKind = .brookStream

    private var rng: FastPRNG
    private var bubbles: [BubbleVoice]
    private var nextBubbleCountdown: Int = 0

    // 连续湍流噪声整形器
    private var pinkLeft = VossPinkNoise()
    private var pinkRight = VossPinkNoise()
    private var bodyBandLeft = BiquadFilter()
    private var bodyBandRight = BiquadFilter()
    private var sheenHighLeft = BiquadFilter()
    private var sheenHighRight = BiquadFilter()
    private var lowBodyFilter = OnePoleFilter()
    private var toneFilterLeft = BiquadFilter()
    private var toneFilterRight = BiquadFilter()
    private var dcLeft = DCBlocker()
    private var dcRight = DCBlocker()

    private var modPhaseLeft: Double = 0.0
    private var modPhaseRight: Double = 1.9
    private var lastTone: Double = -1.0
    private var lastSampleRate: Double = 48_000.0

    /// 【业务意图】：初始化 10 槽 Minnaert 水泡池及左右去相关水流湍流滤波器，首批水泡在 `20ms` 内起振。
    /// 【边界条件】：全部水泡预先池化，避免内存抖动。
    /// 【副作用】：配置各双二阶与一阶滤波器参数。
    init(sampleRate: Double, seed: UInt64) {
        self.rng = FastPRNG(seed: seed ^ 0x8F4C_2391_7D05_4A19)
        self.bubbles = Array(repeating: BubbleVoice(), count: 10)
        let safeSR = max(8_000.0, sampleRate)
        self.lastSampleRate = safeSR
        self.lowBodyFilter.setCutoff(frequencyHz: 280.0, sampleRate: safeSR)
        self.dcLeft.configure(sampleRate: safeSR)
        self.dcRight.configure(sampleRate: safeSR)
        self.nextBubbleCountdown = 400
        updateFiltersIfNeeded(tone: 0.56, sampleRate: safeSR)
    }

    /// 【业务意图】：逐样本合成清澈连绵的山涧溪水与错落气泡叮咚声。
    /// 【边界条件】：`tone` 控制水花高频透亮度与气泡触发密度。
    /// 【副作用】：覆写立体声缓冲区并推进气泡与湍流相位。
    func renderStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }
        updateFiltersIfNeeded(tone: parameters.tone, sampleRate: sampleRate)

        let meanBubbleIntervalSec = max(0.014, 0.042 - parameters.tone * 0.018)
        let modIncL = (2.0 * Double.pi * 0.37) / sampleRate
        let modIncR = (2.0 * Double.pi * 0.43) / sampleRate

        for i in 0..<frameCount {
            nextBubbleCountdown -= 1
            if nextBubbleCountdown <= 0 {
                spawnBubble(sampleRate: sampleRate, tone: parameters.tone)
                nextBubbleCountdown = rng.nextExponentialDelaySamples(
                    meanSeconds: meanBubbleIntervalSec,
                    sampleRate: sampleRate
                )
            }

            modPhaseLeft += modIncL
            if modPhaseLeft >= 2.0 * Double.pi { modPhaseLeft -= 2.0 * Double.pi }
            modPhaseRight += modIncR
            if modPhaseRight >= 2.0 * Double.pi { modPhaseRight -= 2.0 * Double.pi }

            let flowModL = Float(0.76 + 0.24 * sin(modPhaseLeft))
            let flowModR = Float(0.76 + 0.24 * sin(modPhaseRight))

            let wL = rng.nextBipolar()
            let wR = rng.nextBipolar()
            let pL = pinkLeft.process(white: wL)
            let pR = pinkRight.process(white: wR)

            let bodyL = bodyBandLeft.process(pL) * 0.65 + sheenHighLeft.process(pL) * 0.26
            let bodyR = bodyBandRight.process(pR) * 0.65 + sheenHighRight.process(pR) * 0.26
            let lowBed = lowBodyFilter.processLowPass((pL + pR) * 0.5) * 0.24

            var bubbleL: Float = 0.0
            var bubbleR: Float = 0.0
            for idx in 0..<bubbles.count where bubbles[idx].active {
                let sample = renderBubble(&bubbles[idx], sampleRate: sampleRate)
                bubbleL += sample * bubbles[idx].leftGain
                bubbleR += sample * bubbles[idx].rightGain
            }

            let rawL = bodyL * flowModL + lowBed + bubbleL
            let rawR = bodyR * flowModR + lowBed + bubbleR

            left[i] = dcLeft.process(toneFilterLeft.process(rawL))
            right[i] = dcRight.process(toneFilterRight.process(rawR))
        }
    }

    /// 【业务意图】：清空水泡语音槽与水流滤波器延迟状态。
    /// 【边界条件】：无特殊限制。
    /// 【副作用】：状态归零。
    func reset() {
        for idx in 0..<bubbles.count {
            bubbles[idx].active = false
        }
        pinkLeft.reset()
        pinkRight.reset()
        bodyBandLeft.reset()
        bodyBandRight.reset()
        sheenHighLeft.reset()
        sheenHighRight.reset()
        lowBodyFilter.reset()
        toneFilterLeft.reset()
        toneFilterRight.reset()
        dcLeft.reset()
        dcRight.reset()
    }

    // MARK: - 内部声学辅助

    /// 刷新水流共振带通与整体高频亮度截止点
    private func updateFiltersIfNeeded(tone: Double, sampleRate: Double) {
        guard abs(tone - lastTone) > 0.005 || abs(sampleRate - lastSampleRate) > 1.0 else { return }
        lastTone = tone
        lastSampleRate = sampleRate

        bodyBandLeft.configure(mode: .bandPass, frequencyHz: 780.0 + tone * 340.0, q: 0.9, sampleRate: sampleRate)
        bodyBandRight.configure(mode: .bandPass, frequencyHz: 890.0 + tone * 360.0, q: 0.9, sampleRate: sampleRate)
        sheenHighLeft.configure(mode: .bandPass, frequencyHz: 2_650.0 + tone * 1_400.0, q: 0.75, sampleRate: sampleRate)
        sheenHighRight.configure(mode: .bandPass, frequencyHz: 2_820.0 + tone * 1_450.0, q: 0.75, sampleRate: sampleRate)

        let masterCutoff = 1_800.0 + pow(tone, 1.3) * 8_200.0
        toneFilterLeft.configure(mode: .lowPass, frequencyHz: masterCutoff, q: 0.707, sampleRate: sampleRate)
        toneFilterRight.configure(mode: .lowPass, frequencyHz: masterCutoff, q: 0.707, sampleRate: sampleRate)
        lowBodyFilter.setCutoff(frequencyHz: 220.0 + tone * 160.0, sampleRate: sampleRate)
        dcLeft.configure(sampleRate: sampleRate)
        dcRight.configure(sampleRate: sampleRate)
    }

    /// 触发一颗带指数上滑音调的 Minnaert 水泡
    private func spawnBubble(sampleRate: Double, tone: Double) {
        guard let slot = bubbles.firstIndex(where: { !$0.active }) else { return }

        let baseFreq = Double(rng.nextRange(480.0, Float(1_650.0 + tone * 950.0)))
        let durSec = Double(rng.nextRange(0.018, 0.052))
        let pan = Double(rng.nextRange(-0.88, 0.88))
        let angle = (pan + 1.0) * 0.25 * Double.pi

        var b = BubbleVoice()
        b.active = true
        b.startFreqHz = baseFreq
        b.endFreqHz = baseFreq * Double(rng.nextRange(1.45, 2.25))
        b.totalSamples = max(32, Int(durSec * sampleRate))
        b.amplitude = rng.nextRange(0.08, 0.22)
        b.leftGain = Float(cos(angle))
        b.rightGain = Float(sin(angle))
        bubbles[slot] = b
    }

    /// 渲染单个水泡指数上滑音调并按指数规律衰灭
    @inline(__always)
    private func renderBubble(_ b: inout BubbleVoice, sampleRate: Double) -> Float {
        guard b.elapsedSamples < b.totalSamples else {
            b.active = false
            return 0.0
        }

        let u = Double(b.elapsedSamples) / Double(max(1, b.totalSamples))
        let freq = b.startFreqHz + (b.endFreqHz - b.startFreqHz) * (u * u)
        b.phase += (2.0 * Double.pi * freq) / sampleRate
        if b.phase >= 2.0 * Double.pi { b.phase -= 2.0 * Double.pi }

        let attack = u < 0.12 ? (u / 0.12) : 1.0
        let decay = exp(-4.8 * u)
        b.elapsedSamples += 1
        return Float(sin(b.phase)) * Float(attack * decay) * b.amplitude
    }
}
