import Foundation

/// 【职责说明】：深空长音（Space Drone）程序化合成策略，基于 6 路 D Lydian 宽泛音程慢漂移合成器叠加双路共振扫频营造浩瀚星云空间感。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct SpaceDroneStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .spaceDrone
    public let displayAlgorithmName: String = "六声部 LFO 漂移五度泛音簇 + 双路共振星云扫频"

    /// 【业务意图】：初始化深空长音合成策略。
    /// 【边界条件】：无外部依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：提供深空冥想合成垫默认平衡参数。
    /// 【边界条件】：中等温和增益 `0.58` 防止多谐波过载。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.58, pan: 0.0, tone: 0.48, isMuted: false)
    }

    /// 【业务意图】：创建深空长音立体声实时生成器。
    /// 【边界条件】：运行期零堆内存分配。
    /// 【副作用】：初始化 6 声部漂移振荡器与立体声共振扫频器。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        SpaceDroneGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：深空长音合成垫立体声实时生成器，用温暖缓慢进退的开阔五度/九度谐波配合微光星尘高音与慢速低通扫频构筑静谧太空音景。
/// 【设计模式】：多振荡器漂移加性合成与双通道包络扫频（Ambient Drone Pad Synthesizer）。
/// 【设计原则】：遵循单一职责原则(SRP)与零分配原则。
final class SpaceDroneGenerator: ProceduralSoundGenerator {
    /// 单个 Drone 和声声部
    private struct DronePartial {
        var phase: Double = 0.0
        var baseFreqHz: Double
        var lfoPhase: Double
        var lfoRateHz: Double
        var panLeft: Float
        var panRight: Float
        var weight: Float
    }

    let kind: SoundKind = .spaceDrone

    private var rng: FastPRNG
    private var partials: [DronePartial]
    private var filterModPhaseLeft: Double = 0.0
    private var filterModPhaseRight: Double = 1.7
    private var dustPinkLeft = VossPinkNoise()
    private var dustPinkRight = VossPinkNoise()
    private var dustHighPassLeft = BiquadFilter()
    private var dustHighPassRight = BiquadFilter()
    private var sweepFilterLeft = BiquadFilter()
    private var sweepFilterRight = BiquadFilter()
    private var dcLeft = DCBlocker()
    private var dcRight = DCBlocker()

    private var sweepControlCountdown: Int = 0
    private var lastSampleRate: Double = 48_000.0

    /// 【业务意图】：在控制期初始化 D Lydian 六音和声漂移声部，赋予定向立体声扩展相位。
    /// 【边界条件】：全部振荡器均匀分布左右声场，消除驻波干涉单调感。
    /// 【副作用】：预配置共振滤波与隔直器。
    init(sampleRate: Double, seed: UInt64) {
        self.rng = FastPRNG(seed: seed ^ 0xB419_6C0E_2D38_7F41)
        let safeSR = max(8_000.0, sampleRate)
        self.lastSampleRate = safeSR

        // D2, A2, D3, E3, F#3, A3 — 温暖宇宙五度与大九度开放声场
        let specs: [(hz: Double, pan: Double, weight: Float)] = [
            (73.42,  0.00, 0.34),
            (110.00, -0.35, 0.28),
            (146.83,  0.35, 0.24),
            (164.81, -0.62, 0.16),
            (185.00,  0.62, 0.14),
            (220.00,  0.05, 0.12)
        ]

        var built: [DronePartial] = []
        built.reserveCapacity(specs.count)
        for spec in specs {
            let angle = (spec.pan + 1.0) * 0.25 * Double.pi
            built.append(
                DronePartial(
                    phase: Double(rng.nextFloat()) * 2.0 * Double.pi,
                    baseFreqHz: spec.hz,
                    lfoPhase: Double(rng.nextFloat()) * 2.0 * Double.pi,
                    lfoRateHz: Double(rng.nextRange(0.03, 0.11)),
                    panLeft: Float(cos(angle)),
                    panRight: Float(sin(angle)),
                    weight: spec.weight
                )
            )
        }
        self.partials = built
        self.dustHighPassLeft.configure(mode: .bandPass, frequencyHz: 2_600.0, q: 1.2, sampleRate: safeSR)
        self.dustHighPassRight.configure(mode: .bandPass, frequencyHz: 3_100.0, q: 1.2, sampleRate: safeSR)
        self.sweepFilterLeft.configure(mode: .lowPass, frequencyHz: 750.0, q: 1.2, sampleRate: safeSR)
        self.sweepFilterRight.configure(mode: .lowPass, frequencyHz: 820.0, q: 1.2, sampleRate: safeSR)
        self.dcLeft.configure(sampleRate: safeSR)
        self.dcRight.configure(sampleRate: safeSR)
    }

    /// 【业务意图】：逐样本合成随时间缓慢呼吸进退的宇宙和声与轻微星尘气息。
    /// 【边界条件】：`tone` 控制星云共振扫频中心亮度和高次泛音光泽。
    /// 【副作用】：覆写立体声缓冲并每 64 帧平滑步进滤波截止频率（极大降耗同时无阶跃感）。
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
            dustHighPassLeft.configure(mode: .bandPass, frequencyHz: 2_600.0, q: 1.2, sampleRate: sampleRate)
            dustHighPassRight.configure(mode: .bandPass, frequencyHz: 3_100.0, q: 1.2, sampleRate: sampleRate)
            dcLeft.configure(sampleRate: sampleRate)
            dcRight.configure(sampleRate: sampleRate)
        }

        let sweepIncL = (2.0 * Double.pi * 0.055) / sampleRate
        let sweepIncR = (2.0 * Double.pi * 0.043) / sampleRate
        let dustGain = Float(0.03 + 0.14 * parameters.tone)

        for i in 0..<frameCount {
            filterModPhaseLeft += sweepIncL
            filterModPhaseRight += sweepIncR
            if filterModPhaseLeft >= 2.0 * Double.pi { filterModPhaseLeft -= 2.0 * Double.pi }
            if filterModPhaseRight >= 2.0 * Double.pi { filterModPhaseRight -= 2.0 * Double.pi }

            sweepControlCountdown -= 1
            if sweepControlCountdown <= 0 {
                sweepControlCountdown = 64
                let baseCut = 260.0 + pow(parameters.tone, 1.3) * 1_650.0
                let cutL = baseCut * (0.78 + 0.34 * sin(filterModPhaseLeft))
                let cutR = baseCut * (0.78 + 0.34 * sin(filterModPhaseRight))
                sweepFilterLeft.configure(mode: .lowPass, frequencyHz: cutL, q: 1.15, sampleRate: sampleRate)
                sweepFilterRight.configure(mode: .lowPass, frequencyHz: cutR, q: 1.15, sampleRate: sampleRate)
            }

            var sumL: Float = 0.0
            var sumR: Float = 0.0

            for idx in 0..<partials.count {
                partials[idx].lfoPhase += (2.0 * Double.pi * partials[idx].lfoRateHz) / sampleRate
                if partials[idx].lfoPhase >= 2.0 * Double.pi { partials[idx].lfoPhase -= 2.0 * Double.pi }

                // 极微妙 ±0.3% 温润模拟合成器失谐漂移与有机振幅呼吸
                let pitchDetune = 1.0 + 0.0028 * sin(partials[idx].lfoPhase)
                let ampBreath = Float(0.72 + 0.28 * cos(partials[idx].lfoPhase * 0.7))
                let freq = partials[idx].baseFreqHz * pitchDetune

                partials[idx].phase += (2.0 * Double.pi * freq) / sampleRate
                if partials[idx].phase >= 2.0 * Double.pi { partials[idx].phase -= 2.0 * Double.pi }

                // 带轻微奇次暖管饱和的纯正弦基波与温和倍音
                let fundamental = sin(partials[idx].phase)
                let warmOctave = sin(partials[idx].phase * 2.0) * 0.22
                let warmFifth = sin(partials[idx].phase * 3.0) * 0.08
                let voiceOut = Float(fundamental + warmOctave + warmFifth) * partials[idx].weight * ampBreath

                sumL += voiceOut * partials[idx].panLeft
                sumR += voiceOut * partials[idx].panRight
            }

            let stardustL = dustHighPassLeft.process(dustPinkLeft.process(white: rng.nextBipolar())) * dustGain
            let stardustR = dustHighPassRight.process(dustPinkRight.process(white: rng.nextBipolar())) * dustGain

            left[i] = dcLeft.process(sweepFilterLeft.process(sumL) + stardustL)
            right[i] = dcRight.process(sweepFilterRight.process(sumR) + stardustR)
        }
    }

    /// 【业务意图】：清空扫频与星尘滤波器历史状态。
    /// 【边界条件】：无特殊限制。
    /// 【副作用】：延迟线归零。
    func reset() {
        dustPinkLeft.reset()
        dustPinkRight.reset()
        dustHighPassLeft.reset()
        dustHighPassRight.reset()
        sweepFilterLeft.reset()
        sweepFilterRight.reset()
        dcLeft.reset()
        dcRight.reset()
    }
}
