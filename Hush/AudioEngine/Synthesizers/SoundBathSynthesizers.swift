import Foundation

// MARK: - 1. 调音叉套组合成器（432Hz / 440Hz / 528Hz 可切换）

/// 【职责说明】：纯代码程序化调音叉套组合成策略（主音叉 + 纯五度 3:2 + 八度 2:1 辅叉），支持 432Hz / 440Hz / 528Hz 基准切换。
/// 【设计模式】：策略模式（Concrete Synthesis Strategy）。
/// 【设计原则】：遵循单一职责原则(SRP)与实时音频线程零分配原则。
public struct TuningForkSetStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .tuningForkSet
    public let displayAlgorithmName: String = "三叉精密共振与 432/440/528Hz 基准音切换"

    public init() {}

    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.56, pan: 0.0, tone: 0.45, isMuted: false)
    }

    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        TuningForkSetGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：实时调音叉套组声学波形生成器：轻敲激振平滑起音 + 8~14 秒极慢指数衰减再敲击，附带左右耳 1.2Hz 温柔拍频。
/// 【设计模式】：生成器实例（Zero-Allocation Generator）。
/// 【设计原则】：遵循单一职责原则(SRP)与实时线程零堆分配原则。
private final class TuningForkSetGenerator: ProceduralSoundGenerator {
    let kind: SoundKind = .tuningForkSet
    private var prng: FastPRNG
    private var phaseRootL: Double = 0.0
    private var phaseRootR: Double = 0.0
    private var phaseFifth: Double = 0.0
    private var phaseOctave: Double = 0.0
    private var strikeElapsedSamples: Int = 0
    private var strikeCycleSamples: Int = 480_000
    private var toneFilterL = OnePoleFilter()
    private var toneFilterR = OnePoleFilter()

    init(sampleRate: Double, seed: UInt64) {
        self.prng = FastPRNG(seed: seed ^ 0x4320_5280_1199)
        let sr = max(8_000.0, sampleRate)
        self.strikeCycleSamples = Int(9.5 * sr)
    }

    func reset() {
        phaseRootL = 0.0
        phaseRootR = 0.0
        phaseFifth = 0.0
        phaseOctave = 0.0
        strikeElapsedSamples = 0
        toneFilterL.reset()
        toneFilterR.reset()
    }

    func renderStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    ) {
        guard frameCount > 0 else { return }
        let sr = max(8_000.0, sampleRate)
        let nyquist = sr * 0.44
        let twoPiOverSR = 2.0 * Double.pi / sr

        // 解析调音叉基准频点：若指定 carrierFrequencyHz（>=100）优先使用；否则按 designParams.param0 映射 432 / 440 / 528Hz
        let baseHz: Double
        if parameters.carrierFrequencyHz >= 100.0 && abs(parameters.carrierFrequencyHz - 200.0) > 1.0 {
            baseHz = parameters.carrierFrequencyHz
        } else {
            let p0 = parameters.designParams.param0
            if p0 <= 0.33 {
                baseHz = 432.0
            } else if p0 <= 0.66 {
                baseHz = 440.0
            } else {
                baseHz = 528.0
            }
        }

        // param1 控制基音偏低八度温润分叉比例（避免长时聆听尖锐）
        let octaveShift = parameters.designParams.param1 < 0.45 ? 0.5 : 1.0
        let fRoot = min(baseHz * octaveShift, nyquist)
        let fFifth = min(fRoot * 1.5, nyquist)
        let fOctave = min(fRoot * 2.0, nyquist)
        // 左右微失谐 1.1Hz 产生柔和立体空间脉冲
        let binauralDelta = 0.4 + parameters.designParams.param2 * 1.6

        let strikeSeconds = 7.5 + (1.0 - parameters.designParams.param3) * 5.0
        strikeCycleSamples = max(Int(4.0 * sr), Int(strikeSeconds * sr))
        let attackSamples = max(64, Int(0.018 * sr))
        let fifthGain = Float(0.22 + parameters.designParams.param3 * 0.24)
        let octaveGain = Float(0.10 + parameters.tone * 0.16)

        let cutoff = 900.0 + parameters.tone * 4_200.0
        toneFilterL.setCutoff(frequencyHz: cutoff, sampleRate: sr)
        toneFilterR.setCutoff(frequencyHz: cutoff, sampleRate: sr)

        for i in 0..<frameCount {
            if strikeElapsedSamples >= strikeCycleSamples {
                strikeElapsedSamples = 0
            }

            let tCycle = Double(strikeElapsedSamples) / sr
            let attackEnv: Float = strikeElapsedSamples < attackSamples
                ? Float(strikeElapsedSamples) / Float(attackSamples)
                : 1.0
            // 极缓慢余音衰减并保持 25% 持续支撑能量，确保长时声浴连绵不停
            let ringEnv = Float(0.26 + 0.74 * exp(-tCycle * 0.28)) * attackEnv
            let transientPing = Float(exp(-tCycle * 28.0)) * 0.08 * attackEnv

            phaseRootL += fRoot * twoPiOverSR
            phaseRootR += (fRoot + binauralDelta) * twoPiOverSR
            phaseFifth += fFifth * twoPiOverSR
            phaseOctave += fOctave * twoPiOverSR

            if phaseRootL > 2.0 * Double.pi { phaseRootL -= 2.0 * Double.pi }
            if phaseRootR > 2.0 * Double.pi { phaseRootR -= 2.0 * Double.pi }
            if phaseFifth > 2.0 * Double.pi { phaseFifth -= 2.0 * Double.pi }
            if phaseOctave > 2.0 * Double.pi { phaseOctave -= 2.0 * Double.pi }

            let rootL = Float(sin(phaseRootL)) * 0.62
            let rootR = Float(sin(phaseRootR)) * 0.62
            let fifth = Float(sin(phaseFifth)) * fifthGain
            let oct = Float(sin(phaseOctave)) * octaveGain
            let faintAir = prng.nextBipolar() * 0.0025

            let rawL = (rootL + fifth * 0.92 + oct * 0.7 + transientPing + faintAir) * ringEnv * 0.36
            let rawR = (rootR + fifth * 1.08 + oct * 0.7 + transientPing + faintAir) * ringEnv * 0.36

            left[i] = toneFilterL.processLowPass(rawL)
            right[i] = toneFilterR.processLowPass(rawR)
            strikeElapsedSamples += 1
        }
    }
}

// MARK: - 2. 颂钵谐波层合成器（非谐泛音列 + 拍频干涉）

/// 【职责说明】：喜马拉雅颂钵非谐波共鸣层合成策略，利用经典金属钵体泛音比率（1 / 2.756 / 5.404 / 8.933）与成对微失谐拍频渲染。
/// 【设计模式】：策略模式（Concrete Synthesis Strategy）。
/// 【设计原则】：遵循单一职责原则(SRP)与实时线程零分配原则。
public struct HarmonicSingingBowlStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .harmonicSingingBowl
    public let displayAlgorithmName: String = "非谐金属泛音列与慢速拍频干涉声浴层"

    public init() {}

    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.60, pan: 0.0, tone: 0.52, isMuted: false)
    }

    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        HarmonicSingingBowlGenerator(seed: seed)
    }
}

private final class HarmonicSingingBowlGenerator: ProceduralSoundGenerator {
    let kind: SoundKind = .harmonicSingingBowl
    private var phases = (0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
    private var lfoPhase: Double = 0.0
    private var spinPhase: Double = 0.0
    private var lowPassL = OnePoleFilter()
    private var lowPassR = OnePoleFilter()

    init(seed: UInt64) {
        var rng = FastPRNG(seed: seed ^ 0xB071_5166)
        self.lfoPhase = Double(rng.nextFloat()) * 2.0 * Double.pi
        self.spinPhase = Double(rng.nextFloat()) * 2.0 * Double.pi
    }

    func reset() {
        phases = (0, 0, 0, 0, 0, 0)
        lowPassL.reset()
        lowPassR.reset()
    }

    func renderStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    ) {
        guard frameCount > 0 else { return }
        let sr = max(8_000.0, sampleRate)
        let nyquist = sr * 0.44
        let twoPiOverSR = 2.0 * Double.pi / sr

        // 基频 110Hz ~ 220Hz（受 param1 口径调控），同时支持 432Hz 调音比例对齐
        let rootHz = 108.0 + parameters.designParams.param1 * 108.0
        let beatRateHz = 0.45 + parameters.designParams.param0 * 2.4

        // 六路非谐青铜泛音：成对基频拍频 + 2.756 钟形主泛音对 + 5.404 + 8.933 高次闪辉
        let f0 = min(rootHz, nyquist)
        let f1 = min(rootHz + beatRateHz, nyquist)
        let f2 = min(rootHz * 2.756, nyquist)
        let f3 = min(rootHz * 2.756 + beatRateHz * 1.4, nyquist)
        let f4 = min(rootHz * 5.404, nyquist)
        let f5 = min(rootHz * 8.933, nyquist)

        let inc0 = f0 * twoPiOverSR
        let inc1 = f1 * twoPiOverSR
        let inc2 = f2 * twoPiOverSR
        let inc3 = f3 * twoPiOverSR
        let inc4 = f4 * twoPiOverSR
        let inc5 = f5 * twoPiOverSR

        let harmonicWeight = Float(0.22 + parameters.designParams.param2 * 0.35)
        let shimmerWeight = Float(0.05 + parameters.designParams.param3 * 0.14)
        let lfoInc = 0.11 * twoPiOverSR
        let spinInc = 0.08 * twoPiOverSR

        let cutoff = 850.0 + parameters.tone * 4_600.0
        lowPassL.setCutoff(frequencyHz: cutoff, sampleRate: sr)
        lowPassR.setCutoff(frequencyHz: cutoff, sampleRate: sr)

        for i in 0..<frameCount {
            phases.0 += inc0
            phases.1 += inc1
            phases.2 += inc2
            phases.3 += inc3
            phases.4 += inc4
            phases.5 += inc5
            lfoPhase += lfoInc
            spinPhase += spinInc

            if phases.0 > 2.0 * Double.pi { phases.0 -= 2.0 * Double.pi }
            if phases.1 > 2.0 * Double.pi { phases.1 -= 2.0 * Double.pi }
            if phases.2 > 2.0 * Double.pi { phases.2 -= 2.0 * Double.pi }
            if phases.3 > 2.0 * Double.pi { phases.3 -= 2.0 * Double.pi }
            if phases.4 > 2.0 * Double.pi { phases.4 -= 2.0 * Double.pi }
            if phases.5 > 2.0 * Double.pi { phases.5 -= 2.0 * Double.pi }
            if lfoPhase > 2.0 * Double.pi { lfoPhase -= 2.0 * Double.pi }
            if spinPhase > 2.0 * Double.pi { spinPhase -= 2.0 * Double.pi }

            let breath = Float(0.76 + 0.24 * sin(lfoPhase))
            let panSweep = Float(0.5 + 0.35 * sin(spinPhase))

            let fundamentalPairL = Float(sin(phases.0) * 0.55 + sin(phases.1) * 0.45)
            let fundamentalPairR = Float(sin(phases.0) * 0.45 + sin(phases.1) * 0.55)
            let midOvertoneL = Float(sin(phases.2) * (0.65 + 0.35 * Double(panSweep)) + sin(phases.3) * 0.5) * harmonicWeight
            let midOvertoneR = Float(sin(phases.2) * 0.5 + sin(phases.3) * (0.65 + 0.35 * Double(1.0 - panSweep))) * harmonicWeight
            let highShimmer = (f4 < nyquist * 0.9 ? Float(sin(phases.4)) * shimmerWeight : 0.0)
                + (f5 < nyquist * 0.9 ? Float(sin(phases.5)) * shimmerWeight * 0.55 : 0.0)

            let outL = (fundamentalPairL * 0.54 + midOvertoneL + highShimmer * 0.85) * breath * 0.38
            let outR = (fundamentalPairR * 0.54 + midOvertoneR + highShimmer * 1.15) * breath * 0.38

            left[i] = lowPassL.processLowPass(outL)
            right[i] = lowPassR.processLowPass(outR)
        }
    }
}

// MARK: - 3. 水晶共振垫合成器（石英水晶钵广域铺垫）

/// 【职责说明】：石英水晶共振垫程序化合成策略，构建高纯净度水晶共振泛音云与缓慢起伏的宽立体声空间包裹感。
/// 【设计模式】：策略模式（Concrete Synthesis Strategy）。
/// 【设计原则】：遵循单一职责原则(SRP)与实时线程零堆分配原则。
public struct CrystalResonancePadStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .crystalResonancePad
    public let displayAlgorithmName: String = "多频石英水晶钵宽广共振铺垫合成器"

    public init() {}

    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.54, pan: 0.0, tone: 0.58, isMuted: false)
    }

    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        CrystalResonancePadGenerator(seed: seed)
    }
}

private final class CrystalResonancePadGenerator: ProceduralSoundGenerator {
    let kind: SoundKind = .crystalResonancePad
    private var prng: FastPRNG
    private var phases = (0.0, 0.0, 0.0, 0.0, 0.0)
    private var lfoPhaseA: Double = 0.0
    private var lfoPhaseB: Double = 1.4
    private var shimmerFilter = OnePoleFilter()

    init(seed: UInt64) {
        self.prng = FastPRNG(seed: seed ^ 0xC415_7A19)
        self.lfoPhaseA = Double(prng.nextFloat()) * 2.0 * Double.pi
    }

    func reset() {
        phases = (0, 0, 0, 0, 0)
        shimmerFilter.reset()
    }

    func renderStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    ) {
        guard frameCount > 0 else { return }
        let sr = max(8_000.0, sampleRate)
        let nyquist = sr * 0.44
        let twoPiOverSR = 2.0 * Double.pi / sr

        // F4 (349.23Hz) ~ C5 (523.25Hz) 之间，支持 param0 对齐 432Hz 降调
        let rootScale = parameters.designParams.param0 < 0.35 ? (432.0 / 440.0) : 1.0
        let rootHz = (261.63 + parameters.designParams.param1 * 130.0) * rootScale

        let f0 = min(rootHz, nyquist)
        let f1 = min(rootHz * 1.498, nyquist) // 近似纯五度（微暖失谐）
        let f2 = min(rootHz * 2.0, nyquist)
        let f3 = min(rootHz * 2.004, nyquist) // 极柔和左右合唱扩散
        let f4 = min(rootHz * 3.0, nyquist)

        let drift = parameters.designParams.param2 * 0.14
        let lfoIncA = (0.06 + drift) * twoPiOverSR
        let lfoIncB = (0.09 + drift * 0.7) * twoPiOverSR
        let airAmount = Float(0.10 + parameters.designParams.param3 * 0.25)

        shimmerFilter.setCutoff(frequencyHz: 1_400.0 + parameters.tone * 5_600.0, sampleRate: sr)

        for i in 0..<frameCount {
            phases.0 += f0 * twoPiOverSR
            phases.1 += f1 * twoPiOverSR
            phases.2 += f2 * twoPiOverSR
            phases.3 += f3 * twoPiOverSR
            phases.4 += f4 * twoPiOverSR
            lfoPhaseA += lfoIncA
            lfoPhaseB += lfoIncB

            if phases.0 > 2.0 * Double.pi { phases.0 -= 2.0 * Double.pi }
            if phases.1 > 2.0 * Double.pi { phases.1 -= 2.0 * Double.pi }
            if phases.2 > 2.0 * Double.pi { phases.2 -= 2.0 * Double.pi }
            if phases.3 > 2.0 * Double.pi { phases.3 -= 2.0 * Double.pi }
            if phases.4 > 2.0 * Double.pi { phases.4 -= 2.0 * Double.pi }
            if lfoPhaseA > 2.0 * Double.pi { lfoPhaseA -= 2.0 * Double.pi }
            if lfoPhaseB > 2.0 * Double.pi { lfoPhaseB -= 2.0 * Double.pi }

            let padEnvL = Float(0.66 + 0.34 * sin(lfoPhaseA))
            let padEnvR = Float(0.66 + 0.34 * sin(lfoPhaseB))
            let halo = shimmerFilter.processLowPass(prng.nextBipolar()) * 0.015

            let bodyL = Float(sin(phases.0)) * 0.46
                + Float(sin(phases.1)) * 0.24
                + Float(sin(phases.2)) * 0.22
                + Float(sin(phases.4)) * airAmount * 0.45
            let bodyR = Float(sin(phases.0)) * 0.46
                + Float(sin(phases.1)) * 0.24
                + Float(sin(phases.3)) * 0.22
                + Float(sin(phases.4)) * airAmount * 0.45

            left[i] = (bodyL * padEnvL + halo) * 0.34
            right[i] = (bodyR * padEnvR + halo) * 0.34
        }
    }
}
