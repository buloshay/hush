import Foundation

/// 【职责说明】：安心心跳程序化合成策略，采用生理学呼吸性窦性心律不齐（RSA）调制 ~62 BPM S1「扑」/ S2「通」双心音并辅以温暖低频动脉流动底声。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct HeartbeatStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .heartbeat
    public let displayAlgorithmName: String = "S1/S2 心瓣膜下扫脉冲 + 呼吸节律心搏周期"

    /// 【业务意图】：初始化安心心跳合成策略。
    /// 【边界条件】：无外部依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：提供心跳安抚声音的默认柔和参数。
    /// 【边界条件】：略偏低沉温润，营造安心包裹感。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.72, pan: 0.0, tone: 0.42, isMuted: false)
    }

    /// 【业务意图】：创建安心心跳立体声实时生成器。
    /// 【边界条件】：运行期零堆内存分配。
    /// 【副作用】：初始化心音共振滤波器与首次心跳倒计时。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        HeartbeatGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：生理心搏立体声实时合成器，按约 62 次/分钟与慢呼吸同步波动节奏，依次激发低沉 S1 房室瓣闭合震波与紧随 270ms 后的 S2 动脉瓣回响。
/// 【设计模式】：二相生理心脏周期状态机（Dual-Valve Cardiac Synthesizer）。
/// 【设计原则】：遵循单一职责原则(SRP)与零分配原则。
final class HeartbeatGenerator: ProceduralSoundGenerator {
    /// 单个心音震波槽（S1 lub 或 S2 dub）
    private struct ValvePulse {
        var active: Bool = false
        var phase: Double = 0.0
        var startHz: Double = 72.0
        var endHz: Double = 42.0
        var elapsedSamples: Int = 0
        var totalSamples: Int = 1
        var amplitude: Float = 0.0
        var leftGain: Float = 0.74
        var rightGain: Float = 0.68
    }

    let kind: SoundKind = .heartbeat

    private var rng: FastPRNG
    private var pulseS1 = ValvePulse()
    private var pulseS2 = ValvePulse()
    private var nextBeatCountdown: Int = 0
    private var pendingS2Countdown: Int = -1
    private var breathPhase: Double = 0.0

    private var bloodPinkLeft = VossPinkNoise()
    private var bloodPinkRight = VossPinkNoise()
    private var bloodLowPassLeft = OnePoleFilter()
    private var bloodLowPassRight = OnePoleFilter()
    private var toneFilterLeft = BiquadFilter()
    private var toneFilterRight = BiquadFilter()
    private var dcLeft = DCBlocker()
    private var dcRight = DCBlocker()

    private var lastTone: Double = -1.0
    private var lastSampleRate: Double = 48_000.0

    /// 【业务意图】：初始化心搏瓣膜波形状态与温暖动脉背景血流滤波器，在 `40ms` 内产生首次「扑通」心搏。
    /// 【边界条件】：严格过滤 18Hz 以下次声波直流漂移以防止耳机振膜轰耳。
    /// 【副作用】：配置初始滤波器与首拍计数。
    init(sampleRate: Double, seed: UInt64) {
        self.rng = FastPRNG(seed: seed ^ 0x91E2_3847_BF01_6A55)
        let safeSR = max(8_000.0, sampleRate)
        self.lastSampleRate = safeSR
        self.bloodLowPassLeft.setCutoff(frequencyHz: 110.0, sampleRate: safeSR)
        self.bloodLowPassRight.setCutoff(frequencyHz: 120.0, sampleRate: safeSR)
        self.dcLeft.configure(sampleRate: safeSR, cutoffHz: 22.0)
        self.dcRight.configure(sampleRate: safeSR, cutoffHz: 22.0)
        self.nextBeatCountdown = Int(0.04 * safeSR)
        updateFiltersIfNeeded(tone: 0.42, sampleRate: safeSR)
    }

    /// 【业务意图】：逐样本合成具有生理呼吸波动节律的「扑—通」心音与微温母体式环境共鸣。
    /// 【边界条件】：`tone` 控制胸腔传导泛音温暖度与中低频清晰度（`180Hz ~ 820Hz`）。
    /// 【副作用】：覆写立体声缓冲区并推进双瓣膜脉冲状态。
    func renderStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }
        updateFiltersIfNeeded(tone: parameters.tone, sampleRate: sampleRate)

        let breathInc = (2.0 * Double.pi * 0.21) / sampleRate
        let chestWarmth = Float(0.08 + 0.16 * parameters.tone)

        for i in 0..<frameCount {
            breathPhase += breathInc
            if breathPhase >= 2.0 * Double.pi { breathPhase -= 2.0 * Double.pi }

            nextBeatCountdown -= 1
            if nextBeatCountdown <= 0 {
                triggerS1(sampleRate: sampleRate)
                pendingS2Countdown = max(128, Int(0.265 * sampleRate))
                // 呼吸窦性心律调制（吸气微快、呼气微慢，基础 ~62 BPM ≈ 0.968s/拍）
                let rsaOffset = 0.055 * sin(breathPhase) + Double(rng.nextRange(-0.015, 0.015))
                nextBeatCountdown = max(512, Int((0.968 + rsaOffset) * sampleRate))
            }

            if pendingS2Countdown > 0 {
                pendingS2Countdown -= 1
                if pendingS2Countdown == 0 {
                    triggerS2(sampleRate: sampleRate)
                    pendingS2Countdown = -1
                }
            }

            // 温暖低频动脉/胸腔共鸣底床
            let bedL = bloodLowPassLeft.processLowPass(bloodPinkLeft.process(white: rng.nextBipolar())) * 0.24
            let bedR = bloodLowPassRight.processLowPass(bloodPinkRight.process(white: rng.nextBipolar())) * 0.24

            var beatL: Float = 0.0
            var beatR: Float = 0.0

            if pulseS1.active {
                let s1 = renderValvePulse(&pulseS1, sampleRate: sampleRate, harmonicGain: chestWarmth)
                beatL += s1 * pulseS1.leftGain
                beatR += s1 * pulseS1.rightGain
            }
            if pulseS2.active {
                let s2 = renderValvePulse(&pulseS2, sampleRate: sampleRate, harmonicGain: chestWarmth)
                beatL += s2 * pulseS2.leftGain
                beatR += s2 * pulseS2.rightGain
            }

            left[i] = dcLeft.process(toneFilterLeft.process(beatL + bedL))
            right[i] = dcRight.process(toneFilterRight.process(beatR + bedR))
        }
    }

    /// 【业务意图】：清空双瓣膜波形状态与低频共鸣滤波器。
    /// 【边界条件】：无特殊限制。
    /// 【副作用】：状态归零。
    func reset() {
        pulseS1.active = false
        pulseS2.active = false
        pendingS2Countdown = -1
        bloodPinkLeft.reset()
        bloodPinkRight.reset()
        bloodLowPassLeft.reset()
        bloodLowPassRight.reset()
        toneFilterLeft.reset()
        toneFilterRight.reset()
        dcLeft.reset()
        dcRight.reset()
    }

    // MARK: - 内部声学辅助

    /// 根据 `tone` 刷新胸腔声传导低通截频
    private func updateFiltersIfNeeded(tone: Double, sampleRate: Double) {
        guard abs(tone - lastTone) > 0.005 || abs(sampleRate - lastSampleRate) > 1.0 else { return }
        lastTone = tone
        lastSampleRate = sampleRate
        let cutoff = 180.0 + pow(tone, 1.3) * 640.0
        toneFilterLeft.configure(mode: .lowPass, frequencyHz: cutoff, q: 0.72, sampleRate: sampleRate)
        toneFilterRight.configure(mode: .lowPass, frequencyHz: cutoff, q: 0.72, sampleRate: sampleRate)
        dcLeft.configure(sampleRate: sampleRate, cutoffHz: 22.0)
        dcRight.configure(sampleRate: sampleRate, cutoffHz: 22.0)
    }

    /// 激发第一心音（S1，较深沉有力，略偏心尖左侧）
    private func triggerS1(sampleRate: Double) {
        var p = ValvePulse()
        p.active = true
        p.startHz = Double(rng.nextRange(72.0, 80.0))
        p.endHz = 40.0
        p.totalSamples = max(64, Int(0.115 * sampleRate))
        p.amplitude = rng.nextRange(0.76, 0.88)
        p.leftGain = 0.74
        p.rightGain = 0.67
        pulseS1 = p
    }

    /// 激发第二心音（S2，略高且短促收尾，微偏心底右侧）
    private func triggerS2(sampleRate: Double) {
        var p = ValvePulse()
        p.active = true
        p.startHz = Double(rng.nextRange(104.0, 114.0))
        p.endHz = 60.0
        p.totalSamples = max(64, Int(0.082 * sampleRate))
        p.amplitude = rng.nextRange(0.56, 0.66)
        p.leftGain = 0.67
        p.rightGain = 0.74
        pulseS2 = p
    }

    /// 渲染单个心瓣膜下行扫频衰减脉冲
    @inline(__always)
    private func renderValvePulse(_ p: inout ValvePulse, sampleRate: Double, harmonicGain: Float) -> Float {
        guard p.elapsedSamples < p.totalSamples else {
            p.active = false
            return 0.0
        }

        let u = Double(p.elapsedSamples) / Double(max(1, p.totalSamples))
        let freq = p.startHz + (p.endHz - p.startHz) * sqrt(u)
        p.phase += (2.0 * Double.pi * freq) / sampleRate
        if p.phase >= 2.0 * Double.pi { p.phase -= 2.0 * Double.pi }

        // 快速起音 + 温暖指数衰减
        let attack = u < 0.14 ? (u / 0.14) : 1.0
        let decay = exp(-4.2 * u)
        let wave = Float(sin(p.phase)) + Float(sin(p.phase * 2.0)) * harmonicGain
        p.elapsedSamples += 1
        return wave * Float(attack * decay) * p.amplitude
    }
}
