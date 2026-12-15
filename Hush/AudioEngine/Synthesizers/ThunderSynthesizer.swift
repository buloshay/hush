import Foundation

/// 【职责说明】：远雷程序化合成策略，模拟阴云低频空气底噪叠加长间隔、带多次山谷回声肿胀与频率暗化的深沉雷鸣。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct ThunderStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .thunder
    public let displayAlgorithmName: String = "远距暴风底压 + 多回声肿胀扫描低通雷鸣模型"

    /// 【业务意图】：初始化远雷合成策略。
    /// 【边界条件】：无外部依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：返回远雷默认混音参数。
    /// 【边界条件】：参数处于安全闭区间。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.65, pan: 0.0, tone: 0.48, isMuted: false)
    }

    /// 【业务意图】：创建预分配 3 语音远雷回响池的立体声生成器。
    /// 【边界条件】：零运行时堆分配。
    /// 【副作用】：初始化语音池与低通滤波器。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        ThunderGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：实时立体声远雷合成器，每次雷鸣均由主冲击峰与随机延迟的 2~4 次余韵肿胀构成，避免突兀吓人。
/// 【设计模式】：预分配语音池 + 泊松长间隔调度。
/// 【设计原则】：遵循单一职责原则(SRP)与零分配原则。
final class ThunderGenerator: ProceduralSoundGenerator {
    /// 单次远距雷鸣事件及多回声状态
    private struct ThunderStrikeVoice {
        var active: Bool = false
        var elapsedSamples: Int = 0
        var totalSamples: Int = 1
        var attackSamples: Int = 1
        var echo1Start: Int = 0
        var echo1Amp: Float = 0.0
        var echo2Start: Int = 0
        var echo2Amp: Float = 0.0
        var amplitude: Float = 0.0
        var leftGain: Float = 0.7
        var rightGain: Float = 0.7
        var filterL = BiquadFilter()
        var filterR = BiquadFilter()
        var filterUpdateCounter: Int = 0
    }

    let kind: SoundKind = .thunder

    private var rng: FastPRNG
    private var pinkLeft = VossPinkNoise()
    private var pinkRight = VossPinkNoise()
    private var airBedFilterL = BiquadFilter()
    private var airBedFilterR = BiquadFilter()

    private var voices: [ThunderStrikeVoice]
    private var nextStrikeCountdown: Int = 0
    private var lastSampleRate: Double = 0.0
    private var lastTone: Double = -1.0

    /// 【业务意图】：初始化远雷生成器，设定首次轻柔远雷在 0.55~1.1s 内触发以便试听与测试，后续进入 7~19s 泊松长间隔。
    /// 【边界条件】：预分配 3 个允许重叠尾音的雷鸣语音槽位。
    /// 【副作用】：初始化低频空气滤波器。
    init(sampleRate: Double, seed: UInt64) {
        self.rng = FastPRNG(seed: seed ^ 0xD857_4920_11EE_FF33)
        self.voices = Array(repeating: ThunderStrikeVoice(), count: 3)
        let safeSR = max(8_000.0, sampleRate)
        self.nextStrikeCountdown = Int(Double(self.rng.nextRange(0.45, 0.95)) * safeSR)
        updateAirBedIfNeeded(tone: 0.48, sampleRate: safeSR)
    }

    /// 【业务意图】：渲染极低频阴云空气底压与具备山谷余震拖尾的深沉远雷。
    /// 【边界条件】：`tone` 控制雷声滚雷上沿截止频率（约 `180Hz ~ 560Hz`）；全输出受隔直与限幅保护。
    /// 【副作用】：覆写输出缓冲区并推进语音衰减与滤波器扫频状态。
    func renderStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }
        updateAirBedIfNeeded(tone: parameters.tone, sampleRate: sampleRate)

        for i in 0..<frameCount {
            let nL = pinkLeft.process(white: rng.nextBipolar())
            let nR = pinkRight.process(white: rng.nextBipolar())

            // 远方乌云低频空气底圧，保证无雷声区间仍有场景沉浸感
            var sumL = airBedFilterL.process(nL) * 0.24
            var sumR = airBedFilterR.process(nR) * 0.24

            nextStrikeCountdown -= 1
            if nextStrikeCountdown <= 0 {
                spawnThunderStrike(sampleRate: sampleRate, tone: parameters.tone)
                nextStrikeCountdown = rng.nextExponentialDelaySamples(meanSeconds: 11.5, sampleRate: sampleRate)
            }

            for idx in 0..<voices.count where voices[idx].active {
                let sampleL = renderVoiceChannel(
                    &voices[idx],
                    noiseL: nL,
                    noiseR: nR,
                    sampleRate: sampleRate,
                    tone: parameters.tone
                )
                sumL += sampleL.0
                sumR += sampleL.1
            }

            left[i] = sumL
            right[i] = sumR
        }
    }

    /// 【业务意图】：关闭全部正在回响的雷鸣并复位滤波器。
    /// 【边界条件】：无限制。
    /// 【副作用】：状态归零并重新设定首次试听触发窗口。
    func reset() {
        pinkLeft.reset()
        pinkRight.reset()
        airBedFilterL.reset()
        airBedFilterR.reset()
        for idx in 0..<voices.count {
            voices[idx].active = false
            voices[idx].filterL.reset()
            voices[idx].filterR.reset()
        }
        let safeSR = max(8_000.0, lastSampleRate)
        nextStrikeCountdown = Int(Double(rng.nextRange(0.45, 0.95)) * safeSR)
    }

    /// 【业务意图】：激活一次具备非对称起音、主轰鸣及两段山谷延迟肿胀回声的远雷事件。
    /// 【边界条件】：槽位满时忽略，不阻塞音频线程。
    /// 【副作用】：配置一个空闲 `ThunderStrikeVoice`。
    private func spawnThunderStrike(sampleRate: Double, tone: Double) {
        guard let slot = voices.firstIndex(where: { !$0.active }) else { return }

        let pan = rng.nextRange(-0.68, 0.68)
        let angle = Double((pan + 1.0) * 0.25) * Double.pi
        let totalSec = Double(rng.nextRange(3.2, 6.4))
        let totalSamples = max(100, Int(totalSec * sampleRate))

        var v = ThunderStrikeVoice()
        v.active = true
        v.elapsedSamples = 0
        v.totalSamples = totalSamples
        v.attackSamples = max(16, Int(Double(rng.nextRange(0.08, 0.28)) * sampleRate))
        v.echo1Start = Int(Double(totalSamples) * Double(rng.nextRange(0.24, 0.38)))
        v.echo1Amp = rng.nextRange(0.45, 0.72)
        v.echo2Start = Int(Double(totalSamples) * Double(rng.nextRange(0.48, 0.65)))
        v.echo2Amp = rng.nextRange(0.25, 0.48)
        v.amplitude = rng.nextRange(0.58, 0.95)
        v.leftGain = Float(cos(angle))
        v.rightGain = Float(sin(angle))
        v.filterUpdateCounter = 0

        let startFreq = 180.0 + 360.0 * min(max(tone, 0.0), 1.0)
        v.filterL.configure(mode: .lowPass, frequencyHz: startFreq, q: 0.85, sampleRate: sampleRate)
        v.filterR.configure(mode: .lowPass, frequencyHz: startFreq * 0.94, q: 0.85, sampleRate: sampleRate)

        voices[slot] = v
    }

    /// 【业务意图】：计算当前采样点的多峰肿胀包络并随时间推移向下扫频低通截止点，模拟远雷消散感。
    /// 【边界条件】：每 128 帧刷新一次低通频率以保持轻量性能。
    /// 【副作用】：推进语音生命周期与双二阶状态。
    @inline(__always)
    private func renderVoiceChannel(
        _ voice: inout ThunderStrikeVoice,
        noiseL: Float,
        noiseR: Float,
        sampleRate: Double,
        tone: Double
    ) -> (Float, Float) {
        let elapsed = voice.elapsedSamples
        let total = max(1, voice.totalSamples)
        let progress = Double(elapsed) / Double(total)

        // 主冲击包络
        let mainEnv: Double
        if elapsed < voice.attackSamples {
            mainEnv = Double(elapsed) / Double(max(1, voice.attackSamples))
        } else {
            let decayT = Double(elapsed - voice.attackSamples) / Double(max(1, total - voice.attackSamples))
            mainEnv = exp(-3.4 * decayT)
        }

        // 两段山谷回响脉冲肿胀
        let echo1Env = Self.echoBump(elapsed: elapsed, center: voice.echo1Start, widthSamples: total / 7) * Double(voice.echo1Amp)
        let echo2Env = Self.echoBump(elapsed: elapsed, center: voice.echo2Start, widthSamples: total / 6) * Double(voice.echo2Amp)
        let env = Float(min(1.15, mainEnv + echo1Env + echo2Env)) * voice.amplitude

        voice.filterUpdateCounter -= 1
        if voice.filterUpdateCounter <= 0 {
            let maxFreq = 180.0 + 380.0 * min(max(tone, 0.0), 1.0)
            let swept = max(62.0, maxFreq * (1.0 - 0.78 * progress))
            voice.filterL.configure(mode: .lowPass, frequencyHz: swept, q: 0.82, sampleRate: sampleRate)
            voice.filterR.configure(mode: .lowPass, frequencyHz: swept * 0.95, q: 0.82, sampleRate: sampleRate)
            voice.filterUpdateCounter = 128
        }

        let outL = voice.filterL.process(noiseL) * env * voice.leftGain
        let outR = voice.filterR.process(noiseR) * env * voice.rightGain

        voice.elapsedSamples += 1
        if voice.elapsedSamples >= total {
            voice.active = false
        }
        return (outL, outR)
    }

    /// 【业务意图】：生成平滑钟形余振回声包络。
    /// 【边界条件】：远离中心超过 3 倍宽度直接归零。
    /// 【副作用】：纯运算，无副作用。
    @inline(__always)
    private static func echoBump(elapsed: Int, center: Int, widthSamples: Int) -> Double {
        let dist = Double(elapsed - center)
        let w = Double(max(1, widthSamples))
        guard abs(dist) < w * 3.0 else { return 0.0 }
        let ratio = dist / w
        return exp(-0.5 * ratio * ratio)
    }

    /// 【业务意图】：随 `tone` 与采样率调整阴云低频空气底噪截止点。
    /// 【边界条件】：限制在 `95Hz ~ 220Hz`。
    /// 【副作用】：更新双二阶滤波器。
    private func updateAirBedIfNeeded(tone: Double, sampleRate: Double) {
        guard abs(tone - lastTone) > 0.002 || abs(sampleRate - lastSampleRate) > 1.0 else { return }
        lastTone = tone
        lastSampleRate = sampleRate
        let bedCutoff = 95.0 + 125.0 * min(max(tone, 0.0), 1.0)
        airBedFilterL.configure(mode: .lowPass, frequencyHz: bedCutoff, q: 0.707, sampleRate: sampleRate)
        airBedFilterR.configure(mode: .lowPass, frequencyHz: bedCutoff, q: 0.707, sampleRate: sampleRate)
    }
}
