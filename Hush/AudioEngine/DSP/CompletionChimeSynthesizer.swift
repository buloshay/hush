import Foundation

/// 【职责说明】：纯代码实时合成专注完成禅意提示音（三音阶错位钵铃和弦 D5 → A5 → D6），零音频文件依赖。
/// 【设计模式】：无堆分配值类型合成器（Zero-Allocation Value-Type Synthesizer）。
/// 【设计原则】：遵循单一职责原则(SRP)与核心音频线程零分配、无锁渲染原则。
public struct CompletionChimeSynthesizer: Sendable {
    /// 【职责说明】：单个金属钵铃泛音语音状态（全标量值存储，避免堆分配）。
    /// 【设计模式】：模态谐振状态结构体。
    /// 【设计原则】：遵循值语义原则。
    private struct BellVoice: Sendable {
        var active: Bool = false
        var delaySamplesRemaining: Int = 0
        var elapsedSamples: Int = 0
        var attackSamples: Int = 1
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
    }

    private var voice0 = BellVoice()
    private var voice1 = BellVoice()
    private var voice2 = BellVoice()

    /// 【业务意图】：初始化静默状态的完成提示音合成器。
    /// 【边界条件】：默认三路语音均为未激活态，不消耗 CPU。
    /// 【副作用】：纯值构造，无副作用。
    public init() {}

    /// 【业务意图】：指示当前是否仍有未衰减完毕的提示音余振。
    /// 【边界条件】：三路全灭时返回 `false`。
    /// 【副作用】：只读计算，无副作用。
    public var isActive: Bool {
        voice0.active || voice1.active || voice2.active
    }

    /// 【业务意图】：触发一轮三音阶错峰禅意钵铃提示音（D5 587.33Hz、A5 880.0Hz、D6 1174.66Hz）。
    /// 【边界条件】：`sampleRate <= 0` 时安全回退至 `48_000 Hz`；可在播放期间安全重触发。
    /// 【副作用】：配置三路内联谐振语音初始相位、泛音比率与平滑起音参数。
    public mutating func trigger(sampleRate: Double) {
        let safeSR = sampleRate > 0 ? sampleRate : 48_000.0
        voice0 = Self.makeVoice(freqHz: 587.33, delaySeconds: 0.00, pan: -0.24, amplitude: 0.22, sampleRate: safeSR)
        voice1 = Self.makeVoice(freqHz: 880.00, delaySeconds: 0.18, pan: 0.00, amplitude: 0.20, sampleRate: safeSR)
        voice2 = Self.makeVoice(freqHz: 1174.66, delaySeconds: 0.36, pan: 0.24, amplitude: 0.18, sampleRate: safeSR)
    }

    /// 【业务意图】：将提示音叠加混入立体声输出缓冲，位于主总线限幅器之前以保证清晰通透且绝不削波。
    /// 【边界条件】：未激活或 `frameCount <= 0` 时直接返回，零额外耗时。
    /// 【副作用】：原地累加修改 `left[0..<frameCount]` 与 `right[0..<frameCount]`。
    public mutating func renderAddStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double
    ) {
        guard frameCount > 0, sampleRate > 0, isActive else { return }

        for i in 0..<frameCount {
            var sumL: Float = 0.0
            var sumR: Float = 0.0

            if voice0.active {
                let s = Self.renderVoice(&voice0)
                sumL += s * voice0.leftGain
                sumR += s * voice0.rightGain
            }
            if voice1.active {
                let s = Self.renderVoice(&voice1)
                sumL += s * voice1.leftGain
                sumR += s * voice1.rightGain
            }
            if voice2.active {
                let s = Self.renderVoice(&voice2)
                sumL += s * voice2.leftGain
                sumR += s * voice2.rightGain
            }

            left[i] += sumL
            right[i] += sumR
        }
    }

    /// 【业务意图】：构造单音钵铃泛音语音参数，含 18ms 软起音与 2.6 秒自然指数尾音。
    /// 【边界条件】：所有高次泛音均限制在奈奎斯特频率 0.44 倍以内防止混叠失真。
    /// 【副作用】：纯值构造，无副作用。
    private static func makeVoice(
        freqHz: Double,
        delaySeconds: Double,
        pan: Double,
        amplitude: Float,
        sampleRate: Double
    ) -> BellVoice {
        let twoPiOverSR = 2.0 * Double.pi / sampleRate
        let nyquist = sampleRate * 0.44
        let f1 = min(freqHz, nyquist)
        let f2 = min(freqHz * 2.0, nyquist)
        let f3 = min(freqHz * 2.76, nyquist)

        let angle = (pan + 1.0) * 0.25 * Double.pi
        var v = BellVoice()
        v.active = true
        v.delaySamplesRemaining = max(0, Int(delaySeconds * sampleRate))
        v.elapsedSamples = 0
        v.attackSamples = max(1, Int(0.018 * sampleRate))
        v.inc1 = f1 * twoPiOverSR
        v.inc2 = f2 * twoPiOverSR
        v.inc3 = f3 * twoPiOverSR
        v.env1 = 1.0
        v.env2 = f2 < nyquist * 0.95 ? 1.0 : 0.0
        v.env3 = f3 < nyquist * 0.95 ? 1.0 : 0.0
        v.decay1 = Float(exp(-8.2 / (2.6 * sampleRate)))
        v.decay2 = Float(exp(-8.2 / (1.3 * sampleRate)))
        v.decay3 = Float(exp(-8.2 / (0.65 * sampleRate)))
        v.amplitude = amplitude
        v.leftGain = Float(cos(angle))
        v.rightGain = Float(sin(angle))
        return v
    }

    /// 【业务意图】：计算单个钵铃语音的瞬时采样值并推进相位与衰减包络。
    /// 【边界条件】：延迟倒计时期间静默不衰减；能量衰减殆尽后自动停机。
    /// 【副作用】：更新 `voice` 内部相位与包络。
    @inline(__always)
    private static func renderVoice(_ voice: inout BellVoice) -> Float {
        if voice.delaySamplesRemaining > 0 {
            voice.delaySamplesRemaining -= 1
            return 0.0
        }

        voice.phase1 += voice.inc1
        voice.phase2 += voice.inc2
        voice.phase3 += voice.inc3
        if voice.phase1 > Double.pi * 2.0 { voice.phase1 -= Double.pi * 2.0 }
        if voice.phase2 > Double.pi * 2.0 { voice.phase2 -= Double.pi * 2.0 }
        if voice.phase3 > Double.pi * 2.0 { voice.phase3 -= Double.pi * 2.0 }

        let attackRamp: Float
        if voice.elapsedSamples < voice.attackSamples {
            attackRamp = Float(voice.elapsedSamples) / Float(max(1, voice.attackSamples))
        } else {
            attackRamp = 1.0
        }
        voice.elapsedSamples += 1

        var sample = Float(sin(voice.phase1)) * voice.env1
        sample += Float(sin(voice.phase2)) * voice.env2 * 0.28
        sample += Float(sin(voice.phase3)) * voice.env3 * 0.12
        let output = sample * attackRamp * voice.amplitude

        voice.env1 *= voice.decay1
        voice.env2 *= voice.decay2
        voice.env3 *= voice.decay3

        if voice.env1 < 0.0003 && voice.env2 < 0.0003 {
            voice.active = false
        }
        return output
    }
}
