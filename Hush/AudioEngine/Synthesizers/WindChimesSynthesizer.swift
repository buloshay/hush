import Foundation

/// 【职责说明】：风铃程序化合成策略，采用真实金属管非谐模态频率比（1 : 2.756 : 5.404）与泊松微风阵发机制。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct WindChimesStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .windChimes
    public let displayAlgorithmName: String = "五声音阶金属管模态谐振 + 微风泊松成簇激发"

    /// 【业务意图】：初始化风铃合成策略。
    /// 【边界条件】：无外部依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：提供风铃默认混音参数（适中音量保留余韵留白）。
    /// 【边界条件】：参数处于安全区间。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.55, pan: 0.0, tone: 0.62, isMuted: false)
    }

    /// 【业务意图】：创建 8 语音模态金属风铃实时生成器。
    /// 【边界条件】：零运行时内存分配。
    /// 【副作用】：初始化谐振语音池与五声音阶频率表。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        WindChimesGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：实时立体声风铃模态合成器，模拟微风吹动八根 D 大调五声音阶铝/铜管清脆碰撞与长尾泛音余振。
/// 【设计模式】：预分配模态谐振语音池（Modal Synthesis Voice Pool）。
/// 【设计原则】：遵循单一职责原则(SRP)与零分配原则。
final class WindChimesGenerator: ProceduralSoundGenerator {
    /// 单根金属风铃管的三个主要模态谐振分量
    private struct ChimeVoice {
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
        var decay2: Float = 0.999
        var decay3: Float = 0.998
        var amplitude: Float = 0.0
        var leftGain: Float = 0.7
        var rightGain: Float = 0.7
        var strikeSamplesRemaining: Int = 0
    }

    /// D 大调五声音阶高频温和音域（D5, E5, F#5, A5, B5, D6, E6, A6）
    private static let pentatonicFrequenciesHz: [Double] = [
        587.33, 659.25, 739.99, 880.00, 987.77, 1_174.66, 1_318.51, 1_760.00
    ]

    let kind: SoundKind = .windChimes

    private var rng: FastPRNG
    private var voices: [ChimeVoice]
    private var nextStrikeCountdown: Int = 0
    private var clusterRemaining: Int = 2
    private var lastSampleRate: Double = 48_000.0
    private var toneFilterLeft = OnePoleFilter()
    private var toneFilterRight = OnePoleFilter()
    private var lastTone: Double = -1.0

    /// 【业务意图】：初始化 8 根五声音阶风铃语音槽，并在 `0.15s~0.4s` 内触发首串轻柔风铃碰撞以利即时验收。
    /// 【边界条件】：所有语音预分配在固定长度数组中。
    /// 【副作用】：初始化语音池与声色低通滤波器。
    init(sampleRate: Double, seed: UInt64) {
        self.rng = FastPRNG(seed: seed ^ 0x9E37_79B9_7F4A_7C15)
        self.voices = Array(repeating: ChimeVoice(), count: 8)
        let safeSR = max(8_000.0, sampleRate)
        self.lastSampleRate = safeSR
        self.nextStrikeCountdown = Int(Double(self.rng.nextRange(0.12, 0.38)) * safeSR)
        updateFilterIfNeeded(tone: 0.62, sampleRate: safeSR)
    }

    /// 【业务意图】：实时渲染清脆通透的立体声风铃余韵，以微风成簇碰撞 + 自然静谧留白确保长时聆听无疲劳感。
    /// 【边界条件】：`tone` 控制高次非谐泛音与明亮度（`2400Hz ~ 14000Hz`）。
    /// 【副作用】：覆写输出缓冲区并推进模态相位衰减。
    func renderStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }
        updateFilterIfNeeded(tone: parameters.tone, sampleRate: sampleRate)

        let design = parameters.designParams
        let clusterDensity = 0.45 + 1.25 * design.param0
        let tailScale = 0.55 + 0.90 * design.param1
        let pitchScale = 0.75 + 0.50 * design.param2               // 0.5 -> 1.00
        let overtoneWeight = Float((0.18 + 0.55 * parameters.tone) * (0.45 + 1.10 * design.param3))

        for i in 0..<frameCount {
            nextStrikeCountdown -= 1
            if nextStrikeCountdown <= 0 {
                spawnChimeNote(sampleRate: sampleRate, pitchScale: pitchScale, tailScale: tailScale)
                if clusterRemaining > 0 {
                    clusterRemaining -= 1
                    nextStrikeCountdown = rng.nextExponentialDelaySamples(meanSeconds: 0.28 / clusterDensity, sampleRate: sampleRate)
                } else {
                    // 一阵微风掠过后留出舒缓呼吸留白
                    clusterRemaining = Int(rng.nextRange(1.0, 4.2))
                    nextStrikeCountdown = rng.nextExponentialDelaySamples(meanSeconds: 2.6 / clusterDensity, sampleRate: sampleRate)
                }
            }

            var sumL: Float = 0.0
            var sumR: Float = 0.0
            for idx in 0..<voices.count where voices[idx].active {
                let note = renderVoice(&voices[idx], overtoneWeight: overtoneWeight)
                sumL += note * voices[idx].leftGain
                sumR += note * voices[idx].rightGain
            }

            left[i] = toneFilterLeft.processLowPass(sumL)
            right[i] = toneFilterRight.processLowPass(sumR)
        }
    }

    /// 【业务意图】：静音全部铃管并复位声色滤波与敲击调度。
    /// 【边界条件】：无限制。
    /// 【副作用】：状态重置。
    func reset() {
        toneFilterLeft.reset()
        toneFilterRight.reset()
        for idx in 0..<voices.count {
            voices[idx].active = false
        }
        clusterRemaining = 2
        nextStrikeCountdown = Int(Double(rng.nextRange(0.12, 0.38)) * max(8_000.0, lastSampleRate))
    }

    /// 【业务意图】：从五声音阶中随机挑选一根铃管激活，赋予其基频及 2.756x / 5.404x 真实自由悬垂金属管泛音比例。
    /// 【边界条件】：若 8 语音均在余振中，复用振幅最微弱的槽位以保证微风成簇不丢音符。
    /// 【副作用】：覆写一个 `ChimeVoice` 槽。
    private func spawnChimeNote(sampleRate: Double, pitchScale: Double = 1.0, tailScale: Double = 1.0) {
        let slot: Int
        if let free = voices.firstIndex(where: { !$0.active }) {
            slot = free
        } else {
            slot = voices.enumerated().min(by: { ($0.element.env1 * $0.element.amplitude) < ($1.element.env1 * $1.element.amplitude) })?.offset ?? 0
        }

        let noteIndex = Int(rng.nextUInt64() % UInt64(Self.pentatonicFrequenciesHz.count))
        let baseFreq = Self.pentatonicFrequenciesHz[noteIndex] * pitchScale * Double(rng.nextRange(0.997, 1.003))
        let twoPiOverSR = 2.0 * Double.pi / sampleRate
        let nyquistLimit = sampleRate * 0.44

        let f1 = min(baseFreq, nyquistLimit)
        let f2 = min(baseFreq * 2.756, nyquistLimit)
        let f3 = min(baseFreq * 5.404, nyquistLimit)

        let pan = rng.nextRange(-0.76, 0.76)
        let angle = Double((pan + 1.0) * 0.25) * Double.pi

        var v = ChimeVoice()
        v.active = true
        v.phase1 = 0.0
        v.phase2 = 0.0
        v.phase3 = 0.0
        v.inc1 = f1 * twoPiOverSR
        v.inc2 = f2 * twoPiOverSR
        v.inc3 = f3 * twoPiOverSR
        v.env1 = 1.0
        v.env2 = f2 < nyquistLimit * 0.95 ? 1.0 : 0.0
        v.env3 = f3 < nyquistLimit * 0.95 ? 1.0 : 0.0
        // 高次泛音衰减更快，基频拖尾悠长 2.4~3.8 秒
        let baseTailSec = Double(rng.nextRange(2.4, 3.8)) * tailScale
        v.decay1 = Float(exp(-5.2 / (baseTailSec * sampleRate)))
        v.decay2 = Float(exp(-6.5 / ((baseTailSec * 0.38) * sampleRate)))
        v.decay3 = Float(exp(-7.5 / ((baseTailSec * 0.16) * sampleRate)))
        v.amplitude = rng.nextRange(0.11, 0.23)
        v.leftGain = Float(cos(angle))
        v.rightGain = Float(sin(angle))
        v.strikeSamplesRemaining = max(4, Int(0.0025 * sampleRate))

        voices[slot] = v
    }

    /// 【业务意图】：渲染单根铃管的基频、泛音与极短木锤瞬态，并推进各自独立指数衰减。
    /// 【边界条件】：全部能量衰减至极小阈值时自动回收槽位。
    /// 【副作用】：推进相位与包络。
    @inline(__always)
    private func renderVoice(_ voice: inout ChimeVoice, overtoneWeight: Float) -> Float {
        voice.phase1 += voice.inc1
        voice.phase2 += voice.inc2
        voice.phase3 += voice.inc3
        if voice.phase1 > Double.pi * 2.0 { voice.phase1 -= Double.pi * 2.0 }
        if voice.phase2 > Double.pi * 2.0 { voice.phase2 -= Double.pi * 2.0 }
        if voice.phase3 > Double.pi * 2.0 { voice.phase3 -= Double.pi * 2.0 }

        var sample = Float(sin(voice.phase1)) * voice.env1
        sample += Float(sin(voice.phase2)) * voice.env2 * 0.34 * overtoneWeight
        sample += Float(sin(voice.phase3)) * voice.env3 * 0.14 * overtoneWeight

        if voice.strikeSamplesRemaining > 0 {
            voice.strikeSamplesRemaining -= 1
            sample += rng.nextBipolar() * 0.10
        }

        let output = sample * voice.amplitude
        voice.env1 *= voice.decay1
        voice.env2 *= voice.decay2
        voice.env3 *= voice.decay3

        if voice.env1 < 0.0004 && voice.env2 < 0.0004 {
            voice.active = false
        }
        return output
    }

    /// 【业务意图】：随 `tone` 与采样率调整风铃高频通透度。
    /// 【边界条件】：截止频率范围 `2400Hz ~ 14000Hz`。
    /// 【副作用】：更新一阶滤波极点。
    private func updateFilterIfNeeded(tone: Double, sampleRate: Double) {
        guard abs(tone - lastTone) > 0.002 || abs(sampleRate - lastSampleRate) > 1.0 else { return }
        lastTone = tone
        lastSampleRate = sampleRate
        let cutoff = 2_400.0 * pow(14_000.0 / 2_400.0, min(max(tone, 0.0), 1.0))
        toneFilterLeft.setCutoff(frequencyHz: cutoff, sampleRate: sampleRate)
        toneFilterRight.setCutoff(frequencyHz: cutoff, sampleRate: sampleRate)
    }
}
