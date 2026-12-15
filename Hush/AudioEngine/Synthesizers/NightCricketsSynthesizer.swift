import Foundation

/// 【职责说明】：夏夜虫鸣（蟋蟀与螽斯）程序化合成策略，模拟夏夜草丛间多只蟋蟀的齿脉振翅鸣声与暖风底噪。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct NightCricketsStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .nightCrickets
    public let displayAlgorithmName: String = "多声部蟋蟀齿脉调幅振翅 + 草丛夜风共鸣"

    /// 【业务意图】：初始化夏夜虫鸣合成策略。
    /// 【边界条件】：无外部依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：提供夏夜虫鸣默认声学参数。
    /// 【边界条件】：音量设为 `0.55` 避免高频过于刺耳。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.55, pan: 0.0, tone: 0.52, isMuted: false)
    }

    /// 【业务意图】：创建 5 声部立体声夏夜蟋蟀合唱实时生成器。
    /// 【边界条件】：运行期零堆内存分配。
    /// 【副作用】：初始化 5 只独立蟋蟀状态机。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        NightCricketsGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：夏夜草丛蟋蟀合唱立体声实时合成器，通过 14~22Hz 齿脉序列调幅 3.6~5.2kHz 双谐振载波模拟逼真虫鸣脉冲簇。
/// 【设计模式】：独立个体合唱状态机（Multi-Agent Insect Stridulation Synthesizer）。
/// 【设计原则】：遵循单一职责原则(SRP)与零分配原则。
final class NightCricketsGenerator: ProceduralSoundGenerator {
    /// 单只蟋蟀个体发音状态
    private struct CricketAgent {
        var isChirping: Bool = false
        var carrierPhase: Double = 0.0
        var pulsePhase: Double = 0.0
        var carrierHz: Double = 4_200.0
        var pulseHz: Double = 18.5
        var pulsesRemainingInChirp: Int = 4
        var pulseElapsedSamples: Int = 0
        var pulseTotalSamples: Int = 1
        var waitCountdownSamples: Int = 0
        var amplitude: Float = 0.0
        var leftGain: Float = 0.7
        var rightGain: Float = 0.7
    }

    let kind: SoundKind = .nightCrickets

    private var rng: FastPRNG
    private var agents: [CricketAgent]
    private var pinkLeft = VossPinkNoise()
    private var pinkRight = VossPinkNoise()
    private var meadowLowPassLeft = OnePoleFilter()
    private var meadowLowPassRight = OnePoleFilter()
    private var toneFilterLeft = BiquadFilter()
    private var toneFilterRight = BiquadFilter()
    private var dcLeft = DCBlocker()
    private var dcRight = DCBlocker()
    private var lastTone: Double = -1.0
    private var lastSampleRate: Double = 48_000.0

    /// 【业务意图】：初始化 5 只分立在左右声场草丛中的蟋蟀个体，并让首只蟋蟀立即准备开鸣以便瞬态响应。
    /// 【边界条件】：个体参数相互去相关以避免合唱锁定产生机械拍频。
    /// 【副作用】：配置初始滤波器与首响倒计时。
    init(sampleRate: Double, seed: UInt64) {
        self.rng = FastPRNG(seed: seed ^ 0x51C7_90F3_A412_6D01)
        let safeSR = max(8_000.0, sampleRate)
        self.lastSampleRate = safeSR
        self.agents = []
        self.agents.reserveCapacity(5)

        let basePans: [Double] = [-0.72, -0.35, 0.08, 0.45, 0.78]
        for idx in 0..<5 {
            var agent = CricketAgent()
            agent.carrierHz = Double(rng.nextRange(3_650.0, 5_180.0))
            agent.pulseHz = Double(rng.nextRange(14.5, 22.0))
            let pan = basePans[idx] + Double(rng.nextRange(-0.10, 0.10))
            let angle = (min(max(pan, -0.92), 0.92) + 1.0) * 0.25 * Double.pi
            agent.leftGain = Float(cos(angle))
            agent.rightGain = Float(sin(angle))
            agent.amplitude = rng.nextRange(0.11, 0.21)
            // 第一只蟋蟀快速开鸣，其余错峰进场
            agent.waitCountdownSamples = idx == 0
                ? Int(0.04 * safeSR)
                : Int(Double(rng.nextRange(0.18, 1.45)) * safeSR)
            agents.append(agent)
        }

        self.meadowLowPassLeft.setCutoff(frequencyHz: 420.0, sampleRate: safeSR)
        self.meadowLowPassRight.setCutoff(frequencyHz: 420.0, sampleRate: safeSR)
        self.dcLeft.configure(sampleRate: safeSR)
        self.dcRight.configure(sampleRate: safeSR)
        updateFiltersIfNeeded(tone: 0.52, sampleRate: safeSR)
    }

    /// 【业务意图】：逐样本合成夏夜草丛蟋蟀振翅脉冲与微温草地夜风背景。
    /// 【边界条件】：`tone` 控制蟋蟀高次泛音穿透度（`3800Hz ~ 11500Hz`）。
    /// 【副作用】：覆写立体声缓冲并推进 5 个虫鸣状态机。
    func renderStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }
        updateFiltersIfNeeded(tone: parameters.tone, sampleRate: sampleRate)

        let harmonicWeight = Float(0.10 + 0.28 * parameters.tone)

        for i in 0..<frameCount {
            // 夜间草丛深温微风底噪声
            let nightAirL = meadowLowPassLeft.processLowPass(pinkLeft.process(white: rng.nextBipolar())) * 0.08
            let nightAirR = meadowLowPassRight.processLowPass(pinkRight.process(white: rng.nextBipolar())) * 0.08

            var cricketL: Float = 0.0
            var cricketR: Float = 0.0

            for idx in 0..<agents.count {
                let s = renderAgent(&agents[idx], sampleRate: sampleRate, harmonicWeight: harmonicWeight)
                cricketL += s * agents[idx].leftGain
                cricketR += s * agents[idx].rightGain
            }

            left[i] = dcLeft.process(toneFilterLeft.process(cricketL) + nightAirL)
            right[i] = dcRight.process(toneFilterRight.process(cricketR) + nightAirR)
        }
    }

    /// 【业务意图】：清零滤波器与个体制振相角。
    /// 【边界条件】：保留个体自然分布参数。
    /// 【副作用】：清空状态机累积值。
    func reset() {
        for idx in 0..<agents.count {
            agents[idx].isChirping = false
            agents[idx].carrierPhase = 0.0
            agents[idx].pulsePhase = 0.0
            agents[idx].waitCountdownSamples = 1_200 * (idx + 1)
        }
        pinkLeft.reset()
        pinkRight.reset()
        meadowLowPassLeft.reset()
        meadowLowPassRight.reset()
        toneFilterLeft.reset()
        toneFilterRight.reset()
        dcLeft.reset()
        dcRight.reset()
    }

    // MARK: - 内部声学辅助

    /// 根据 `tone` 刷新虫鸣低通滤波与草地夜风截止频率
    private func updateFiltersIfNeeded(tone: Double, sampleRate: Double) {
        guard abs(tone - lastTone) > 0.005 || abs(sampleRate - lastSampleRate) > 1.0 else { return }
        lastTone = tone
        lastSampleRate = sampleRate
        let cutoff = 3_800.0 + pow(tone, 1.2) * 7_800.0
        toneFilterLeft.configure(mode: .lowPass, frequencyHz: cutoff, q: 0.72, sampleRate: sampleRate)
        toneFilterRight.configure(mode: .lowPass, frequencyHz: cutoff, q: 0.72, sampleRate: sampleRate)
        meadowLowPassLeft.setCutoff(frequencyHz: 320.0 + tone * 420.0, sampleRate: sampleRate)
        meadowLowPassRight.setCutoff(frequencyHz: 320.0 + tone * 420.0, sampleRate: sampleRate)
        dcLeft.configure(sampleRate: sampleRate)
        dcRight.configure(sampleRate: sampleRate)
    }

    /// 推进单只蟋蟀的脉冲簇发音周期
    @inline(__always)
    private func renderAgent(_ agent: inout CricketAgent, sampleRate: Double, harmonicWeight: Float) -> Float {
        if !agent.isChirping {
            agent.waitCountdownSamples -= 1
            if agent.waitCountdownSamples <= 0 {
                agent.isChirping = true
                agent.pulsesRemainingInChirp = Int(rng.nextRange(3.0, 6.2))
                let pulseDurSec = 1.0 / max(10.0, agent.pulseHz)
                agent.pulseTotalSamples = max(64, Int(pulseDurSec * sampleRate))
                agent.pulseElapsedSamples = 0
                agent.carrierHz = max(3_200.0, min(5_600.0, agent.carrierHz + Double(rng.nextRange(-35.0, 35.0))))
            }
            return 0.0
        }

        if agent.pulseElapsedSamples >= agent.pulseTotalSamples {
            agent.pulsesRemainingInChirp -= 1
            if agent.pulsesRemainingInChirp > 0 {
                agent.pulseElapsedSamples = 0
            } else {
                agent.isChirping = false
                let pauseSec = rng.nextFloat() < 0.25
                    ? Double(rng.nextRange(1.2, 2.8))
                    : Double(rng.nextRange(0.28, 0.78))
                agent.waitCountdownSamples = max(256, Int(pauseSec * sampleRate))
                return 0.0
            }
        }

        // 单个振翅齿脉冲只占 62% 占空比，余下形成清晰的断奏间隙
        let ratio = Double(agent.pulseElapsedSamples) / Double(max(1, agent.pulseTotalSamples))
        agent.pulseElapsedSamples += 1

        guard ratio < 0.64 else { return 0.0 }
        let localRatio = ratio / 0.64
        let pulseEnv = Float(pow(sin(localRatio * Double.pi), 1.4))

        agent.carrierPhase += (2.0 * Double.pi * agent.carrierHz) / sampleRate
        if agent.carrierPhase >= 2.0 * Double.pi { agent.carrierPhase -= 2.0 * Double.pi }

        let c1 = Float(sin(agent.carrierPhase))
        let c2 = Float(sin(agent.carrierPhase * 2.0)) * harmonicWeight
        return (c1 + c2) * pulseEnv * agent.amplitude
    }
}
