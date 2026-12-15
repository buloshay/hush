import Foundation

/// 【职责说明】：双耳节拍（Binaural Beats）程序化纯音发生器策略，通过向左右声道分别注入精密偏置纯音频率 $f_L = f_c - \Delta f/2$ 与 $f_R = f_c + \Delta f/2$ 诱发对应脑波节奏。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct BinauralBeatsStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .binauralBeats
    public let displayAlgorithmName: String = "左右耳独立锁相纯音合成（Delta / Theta / Alpha / Beta）"

    /// 【业务意图】：初始化双耳节拍合成策略。
    /// 【边界条件】：无外部依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：提供默认 Alpha（10Hz）放松心流双耳混音参数（轻柔增益避免疲劳）。
    /// 【边界条件】：默认载波 `200Hz`，差频 `10Hz`。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(
            volume: 0.42,
            pan: 0.0,
            tone: 0.35,
            isMuted: false,
            carrierFrequencyHz: BinauralBeatConfig.default.carrierFrequencyHz,
            beatFrequencyHz: BinauralBeatConfig.default.beatFrequencyHz
        )
    }

    /// 【业务意图】：创建双耳节拍实时立体声相位累加生成器。
    /// 【边界条件】：运行期零堆内存分配。
    /// 【副作用】：初始化左右频率平滑器。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        BinauralBeatsGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：高精度双耳节拍立体声合成器，保证左耳精确振荡在 $f_L$、右耳精确振荡在 $f_R$，频率调整全程通过指数平滑器无阶跃过渡。
/// 【设计模式】：双独立相角累加纯音引擎（Dual Phase-Accumulator Pure Tone Generator）。
/// 【设计原则】：遵循单一职责原则(SRP)与实时音频线程零分配、绝对频率精准原则。
final class BinauralBeatsGenerator: ProceduralSoundGenerator {
    let kind: SoundKind = .binauralBeats

    private var leftPhase: Double = 0.0
    private var rightPhase: Double = 0.0
    private var smoothLeftHz = SmoothParameter(initialValue: Float(BinauralBeatConfig.default.leftFrequencyHz))
    private var smoothRightHz = SmoothParameter(initialValue: Float(BinauralBeatConfig.default.rightFrequencyHz))
    private var toneFilterLeft = OnePoleFilter()
    private var toneFilterRight = OnePoleFilter()
    private var hasInitializedFreqs: Bool = false
    private var lastSampleRate: Double = 48_000.0
    private var lastTone: Double = -1.0

    /// 【业务意图】：初始化双耳纯音相角累加器及频率平滑插值器。
    /// 【边界条件】：首次渲染会自动 `snap` 至目标频率以避免开机滑音影响瞬态精准度；后续更改参数平滑滑移。
    /// 【副作用】：配置平滑时间常数（`20ms`）与防刺耳滚降滤波。
    init(sampleRate: Double, seed: UInt64) {
        _ = seed
        let safeSR = max(8_000.0, sampleRate)
        self.lastSampleRate = safeSR
        self.smoothLeftHz.configure(timeConstantSeconds: 0.020, sampleRate: safeSR)
        self.smoothRightHz.configure(timeConstantSeconds: 0.020, sampleRate: safeSR)
        self.toneFilterLeft.setCutoff(frequencyHz: 1_800.0, sampleRate: safeSR)
        self.toneFilterRight.setCutoff(frequencyHz: 1_800.0, sampleRate: safeSR)
    }

    /// 【业务意图】：精确向左右耳输出独立正交纯音正弦波（左耳 $f_c - \Delta f/2$，右耳 $f_c + \Delta f/2$）。
    /// 【边界条件】：`tone` 控制微弱温暖二次泛音点缀比例（≤ -22 dB），绝不干扰主载波频谱峰值准确性。
    /// 【副作用】：覆写左右立体声缓冲区并推进锁相角与平滑频率器。
    func renderStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }

        if abs(sampleRate - lastSampleRate) > 1.0 {
            lastSampleRate = sampleRate
            smoothLeftHz.configure(timeConstantSeconds: 0.020, sampleRate: sampleRate)
            smoothRightHz.configure(timeConstantSeconds: 0.020, sampleRate: sampleRate)
            lastTone = -1.0
        }

        if abs(parameters.tone - lastTone) > 0.005 {
            lastTone = parameters.tone
            let cutoff = 650.0 + pow(parameters.tone, 1.3) * 2_800.0
            toneFilterLeft.setCutoff(frequencyHz: cutoff, sampleRate: sampleRate)
            toneFilterRight.setCutoff(frequencyHz: cutoff, sampleRate: sampleRate)
        }

        let cfg = BinauralBeatConfig(
            carrierFrequencyHz: parameters.carrierFrequencyHz,
            beatFrequencyHz: parameters.beatFrequencyHz
        )
        let targetLeft = Float(cfg.leftFrequencyHz)
        let targetRight = Float(cfg.rightFrequencyHz)

        if !hasInitializedFreqs {
            smoothLeftHz.snap(to: targetLeft)
            smoothRightHz.snap(to: targetRight)
            hasInitializedFreqs = true
        } else {
            smoothLeftHz.setTarget(targetLeft)
            smoothRightHz.setTarget(targetRight)
        }

        let twoPi = 2.0 * Double.pi
        let shimmerGain = Float(0.06 * parameters.tone)

        for i in 0..<frameCount {
            let fL = Double(smoothLeftHz.next())
            let fR = Double(smoothRightHz.next())

            leftPhase += (twoPi * fL) / sampleRate
            rightPhase += (twoPi * fR) / sampleRate
            if leftPhase >= twoPi { leftPhase -= twoPi }
            if rightPhase >= twoPi { rightPhase -= twoPi }

            let rawL = (Float(sin(leftPhase)) + Float(sin(leftPhase * 2.0)) * shimmerGain) * 0.42
            let rawR = (Float(sin(rightPhase)) + Float(sin(rightPhase * 2.0)) * shimmerGain) * 0.42

            left[i] = toneFilterLeft.processLowPass(rawL)
            right[i] = toneFilterRight.processLowPass(rawR)
        }
    }

    /// 【业务意图】：清空双耳振荡相位与平滑状态。
    /// 【边界条件】：下次渲染将直接锁定最新目标频点。
    /// 【副作用】：相位与滤波器状态归零。
    func reset() {
        leftPhase = 0.0
        rightPhase = 0.0
        hasInitializedFreqs = false
        toneFilterLeft.reset()
        toneFilterRight.reset()
    }
}
