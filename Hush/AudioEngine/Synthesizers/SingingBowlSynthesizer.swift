import Foundation

/// 【职责说明】：喜马拉雅青铜颂钵冥想垫程序化合成策略，结合持续旋转磨钵泛音基床与稀疏毡槌敲击泛音长尾。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct SingingBowlStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .singingBowl
    public let displayAlgorithmName: String = "青铜钵非谐模态揉钵延音 + 稀疏毡槌敲击共振"

    /// 【业务意图】：初始化颂钵冥想合成策略。
    /// 【边界条件】：无外部依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：提供颂钵冥想垫默认均衡声学参数。
    /// 【边界条件】：适度音量 `0.58` 保持宽广余韵留白。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.58, pan: 0.0, tone: 0.54, isMuted: false)
    }

    /// 【业务意图】：创建 4 语音槽青铜颂钵立体声实时生成器。
    /// 【边界条件】：运行期零堆内存分配。
    /// 【副作用】：预初始化颂钵持续声部与敲击模态语音池。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        SingingBowlGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：喜马拉雅青铜颂钵实时立体声合成器，同时生成柔和拍频晃动的木棒磨钵长音及不定时轻轻叩响的共鸣泛音长尾。
/// 【设计模式】：持续旋转摩擦体 + 模态敲击语音池（Friction Drone + Modal Strike Synthesizer）。
/// 【设计原则】：遵循单一职责原则(SRP)与实时音频线程零分配原则。
final class SingingBowlGenerator: ProceduralSoundGenerator {
    /// 单个毡槌敲击颂钵泛音共振体（1 : 2.71 : 5.18 青铜钟钵非谐模比）
    private struct BowlStrikeVoice {
        var active: Bool = false
        var phase1: Double = 0.0
        var phase2: Double = 0.0
        var phase3: Double = 0.0
        var inc1: Double = 0.0
        var inc2: Double = 0.0
        var inc3: Double = 0.0
        var env1: Float = 0.0
        var env2: Float = 0.0
        var env3: Float = 0.0
        var decay1: Float = 0.9999
        var decay2: Float = 0.9997
        var decay3: Float = 0.9993
        var leftGain: Float = 0.7
        var rightGain: Float = 0.7
    }

    /// 兼容和谐五声颂钵基频表（G3, C4, D4, G4）
    private static let bowlFrequenciesHz: [Double] = [196.00, 261.63, 293.66, 392.00]

    let kind: SoundKind = .singingBowl

    private var rng: FastPRNG
    private var strikes: [BowlStrikeVoice]
    private var nextStrikeCountdown: Int = 0

    // 持续木槌磨钵伴音（主根音 196Hz 与高五度 293.66Hz 略微拍频颤动）
    private var rubPhase1: Double = 0.0
    private var rubPhase2: Double = 0.8
    private var rubPhaseOvertone: Double = 0.0
    private var rubWobblePhase: Double = 0.0

    private var toneFilterLeft = BiquadFilter()
    private var toneFilterRight = BiquadFilter()
    private var dcLeft = DCBlocker()
    private var dcRight = DCBlocker()
    private var lastTone: Double = -1.0
    private var lastSampleRate: Double = 48_000.0

    /// 【业务意图】：初始化持续揉钵延音相位与 4 槽敲击声部，在 `0.08s~0.25s` 轻叩第一声颂钵。
    /// 【边界条件】：所有模态敲击槽预分配定长。
    /// 【副作用】：配置滤波器与初始敲击倒计时。
    init(sampleRate: Double, seed: UInt64) {
        self.rng = FastPRNG(seed: seed ^ 0xC82D_1107_6F3A_9921)
        self.strikes = Array(repeating: BowlStrikeVoice(), count: 4)
        let safeSR = max(8_000.0, sampleRate)
        self.lastSampleRate = safeSR
        self.dcLeft.configure(sampleRate: safeSR)
        self.dcRight.configure(sampleRate: safeSR)
        self.nextStrikeCountdown = Int(Double(rng.nextRange(0.08, 0.22)) * safeSR)
        updateFiltersIfNeeded(tone: 0.54, sampleRate: safeSR)
    }

    /// 【业务意图】：逐样本合成带有自然铜壁拍频晃动的长音揉钵以及悠远绵长的敲钵泛音余振。
    /// 【边界条件】：`tone` 控制高频金属泛音（2.71x 与 5.18x 模比）丰富度与明暗截频。
    /// 【副作用】：覆写立体声缓冲并推进旋转与模态相位。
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
        let strikeActivity = 0.25 + 1.50 * design.param0
        let tailScale = 0.55 + 0.90 * design.param1
        let pitchScale = 0.78 + 0.44 * design.param2
        let overtoneGain = Float((0.16 + 0.48 * parameters.tone) * (0.45 + 1.10 * design.param3))

        let wobbleInc = (2.0 * Double.pi * 1.45) / sampleRate
        let rubInc1 = (2.0 * Double.pi * (196.00 * pitchScale)) / sampleRate
        let rubInc2 = (2.0 * Double.pi * (293.66 * pitchScale)) / sampleRate
        let rubIncOver = (2.0 * Double.pi * (531.16 * pitchScale)) / sampleRate

        for i in 0..<frameCount {
            nextStrikeCountdown -= 1
            if nextStrikeCountdown <= 0 {
                spawnBowlStrike(sampleRate: sampleRate, pitchScale: pitchScale, tailScale: tailScale)
                nextStrikeCountdown = rng.nextExponentialDelaySamples(meanSeconds: 3.4 / strikeActivity, sampleRate: sampleRate)
            }

            rubWobblePhase += wobbleInc
            if rubWobblePhase >= 2.0 * Double.pi { rubWobblePhase -= 2.0 * Double.pi }

            rubPhase1 += rubInc1
            rubPhase2 += rubInc2
            rubPhaseOvertone += rubIncOver
            if rubPhase1 >= 2.0 * Double.pi { rubPhase1 -= 2.0 * Double.pi }
            if rubPhase2 >= 2.0 * Double.pi { rubPhase2 -= 2.0 * Double.pi }
            if rubPhaseOvertone >= 2.0 * Double.pi { rubPhaseOvertone -= 2.0 * Double.pi }

            // 磨钵旋转时的自然手腕力度拍频晃动，左右反相轻微摆动带来绕耳空间感
            let wobbleL = Float(0.68 + 0.32 * sin(rubWobblePhase))
            let wobbleR = Float(0.68 + 0.32 * cos(rubWobblePhase))

            let rubBase = Float(sin(rubPhase1) * 0.22 + sin(rubPhase2) * 0.12)
            let rubOver = Float(sin(rubPhaseOvertone)) * 0.07 * overtoneGain
            var sumL = (rubBase + rubOver) * wobbleL
            var sumR = (rubBase + rubOver) * wobbleR

            for idx in 0..<strikes.count where strikes[idx].active {
                let s = renderStrike(&strikes[idx], overtoneGain: overtoneGain)
                sumL += s * strikes[idx].leftGain
                sumR += s * strikes[idx].rightGain
            }

            left[i] = dcLeft.process(toneFilterLeft.process(sumL))
            right[i] = dcRight.process(toneFilterRight.process(sumR))
        }
    }

    /// 【业务意图】：清空持续磨钵相位与敲击模态延迟状态。
    /// 【边界条件】：无特殊限制。
    /// 【副作用】：状态归零。
    func reset() {
        for idx in 0..<strikes.count {
            strikes[idx].active = false
        }
        rubPhase1 = 0.0
        rubPhase2 = 0.8
        rubPhaseOvertone = 0.0
        toneFilterLeft.reset()
        toneFilterRight.reset()
        dcLeft.reset()
        dcRight.reset()
    }

    // MARK: - 内部声学辅助

    /// 刷新明暗滤波器截频
    private func updateFiltersIfNeeded(tone: Double, sampleRate: Double) {
        guard abs(tone - lastTone) > 0.005 || abs(sampleRate - lastSampleRate) > 1.0 else { return }
        lastTone = tone
        lastSampleRate = sampleRate
        let cutoff = 1_100.0 + pow(tone, 1.3) * 6_400.0
        toneFilterLeft.configure(mode: .lowPass, frequencyHz: cutoff, q: 0.707, sampleRate: sampleRate)
        toneFilterRight.configure(mode: .lowPass, frequencyHz: cutoff, q: 0.707, sampleRate: sampleRate)
        dcLeft.configure(sampleRate: sampleRate)
        dcRight.configure(sampleRate: sampleRate)
    }

    /// 在空闲槽位触发一次青铜颂钵敲击
    private func spawnBowlStrike(sampleRate: Double, pitchScale: Double = 1.0, tailScale: Double = 1.0) {
        guard let slot = strikes.firstIndex(where: { !$0.active }) else { return }

        let noteIndex = Int(rng.nextFloat() * Float(Self.bowlFrequenciesHz.count)) % Self.bowlFrequenciesHz.count
        let fundamental = Self.bowlFrequenciesHz[noteIndex] * pitchScale
        let amp = rng.nextRange(0.24, 0.34)
        let pan = Double(rng.nextRange(-0.55, 0.55))
        let angle = (pan + 1.0) * 0.25 * Double.pi

        var v = BowlStrikeVoice()
        v.active = true
        v.inc1 = (2.0 * Double.pi * fundamental) / sampleRate
        v.inc2 = (2.0 * Double.pi * fundamental * 2.71) / sampleRate
        v.inc3 = (2.0 * Double.pi * fundamental * 5.18) / sampleRate
        v.env1 = amp
        v.env2 = amp * 0.42
        v.env3 = amp * 0.16
        v.decay1 = Float(exp(-1.0 / (2.80 * tailScale * sampleRate)))
        v.decay2 = Float(exp(-1.0 / (1.35 * tailScale * sampleRate)))
        v.decay3 = Float(exp(-1.0 / (0.55 * tailScale * sampleRate)))
        v.leftGain = Float(cos(angle))
        v.rightGain = Float(sin(angle))
        strikes[slot] = v
    }

    /// 推进单枚青铜钵敲击的三阶非谐模衰减
    @inline(__always)
    private func renderStrike(_ v: inout BowlStrikeVoice, overtoneGain: Float) -> Float {
        v.phase1 += v.inc1
        v.phase2 += v.inc2
        v.phase3 += v.inc3
        if v.phase1 >= 2.0 * Double.pi { v.phase1 -= 2.0 * Double.pi }
        if v.phase2 >= 2.0 * Double.pi { v.phase2 -= 2.0 * Double.pi }
        if v.phase3 >= 2.0 * Double.pi { v.phase3 -= 2.0 * Double.pi }

        let s = Float(sin(v.phase1)) * v.env1
            + Float(sin(v.phase2)) * v.env2 * overtoneGain
            + Float(sin(v.phase3)) * v.env3 * overtoneGain

        v.env1 *= v.decay1
        v.env2 *= v.decay2
        v.env3 *= v.decay3

        if v.env1 < 1e-4 && v.env2 < 1e-4 && v.env3 < 1e-4 {
            v.active = false
        }
        return s
    }
}
