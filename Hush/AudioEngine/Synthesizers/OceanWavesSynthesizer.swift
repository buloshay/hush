import Foundation

/// 【职责说明】：海浪潮汐程序化合成策略，通过不规则波浪周期、拍岸浪花嘶鸣与左右耳相位差营造真实海岸空间感。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct OceanWavesStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .oceanWaves
    public let displayAlgorithmName: String = "非周期潮汐包络 + 双频涌浪浪花立体声模型"

    /// 【业务意图】：初始化海浪合成策略。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：提供海浪推荐默认混音参数。
    /// 【边界条件】：全参数均在合法闭区间。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.70, pan: 0.0, tone: 0.50, isMuted: false)
    }

    /// 【业务意图】：创建实时立体声海浪潮汐生成器。
    /// 【边界条件】：支持多实例种子去相关。
    /// 【副作用】：初始化滤波器与潮汐调度器。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        OceanWavesGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：实时立体声海浪潮汐合成器，模拟远海低频涌浪叠加不规则周期的近岸碎浪与退潮细沫。
/// 【设计模式】：双波浪调度状态机（Asynchronous Wave Scheduler）。
/// 【设计原则】：遵循单一职责原则(SRP)与零分配原则。
final class OceanWavesGenerator: ProceduralSoundGenerator {
    /// 单个非对称潮汐波浪周期状态
    private struct WaveCycle {
        var elapsedSeconds: Double = 0.0
        var totalSeconds: Double = 8.5
        var crestFraction: Double = 0.40
        var peakIntensity: Float = 0.85
        var stereoLagSeconds: Double = 0.22
    }

    let kind: SoundKind = .oceanWaves

    private var rng: FastPRNG
    private var pinkLeft = VossPinkNoise()
    private var pinkRight = VossPinkNoise()

    private var swellFilterLeft = BiquadFilter()
    private var swellFilterRight = BiquadFilter()
    private var foamFilterLeft = BiquadFilter()
    private var foamFilterRight = BiquadFilter()
    private var distantBedLeft = OnePoleFilter()
    private var distantBedRight = OnePoleFilter()

    private var primaryWave = WaveCycle()
    private var secondaryWave = WaveCycle()
    private var lastTone: Double = -1.0
    private var lastSampleRate: Double = 0.0

    /// 【业务意图】：初始化错位双潮汐波列，确保任何时刻都没有冷清断档或机械节拍感。
    /// 【边界条件】：主次波周期分别随机落在 `6.8s ~ 12.2s` 区间且初始相位错开一半。
    /// 【副作用】：初始化滤波器参数。
    init(sampleRate: Double, seed: UInt64) {
        self.rng = FastPRNG(seed: seed ^ 0xBB67_AE85_84CA_A73B)
        self.primaryWave = Self.makeNextWave(rng: &self.rng, initialProgress: 0.22)
        self.secondaryWave = Self.makeNextWave(rng: &self.rng, initialProgress: 0.68)
        updateFiltersIfNeeded(tone: 0.50, sampleRate: sampleRate)
    }

    /// 【业务意图】：逐采样推进主次潮汐波浪包络，驱动低频海涌共振峰与退潮高频白沫带通滤波。
    /// 【边界条件】：左右声道采用毫秒级波峰时差（`150ms ~ 420ms`）还原海岸线斜向拍岸感。
    /// 【副作用】：覆写输出缓冲区并推进滤波器与波浪状态。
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
        let cycleRate = 0.65 + 0.70 * design.param0                  // 0.5 -> 1.00
        let foamMixScale = Float((0.35 + 0.65 * parameters.tone) * (0.45 + 1.10 * design.param1))
        let lagScale = 0.25 + 1.50 * design.param2                   // 0.5 -> 1.00
        let swellGain = Float(0.60 + 0.80 * design.param3)           // 0.5 -> 1.00
        let dt = (1.0 / sampleRate) * cycleRate

        for i in 0..<frameCount {
            advanceWave(&primaryWave, dt: dt)
            advanceWave(&secondaryWave, dt: dt)

            let envL = min(1.0, waveEnvelope(primaryWave, lagOffset: 0.0) + 0.55 * waveEnvelope(secondaryWave, lagOffset: 0.0))
            let envR = min(
                1.0,
                waveEnvelope(primaryWave, lagOffset: primaryWave.stereoLagSeconds * lagScale)
                    + 0.55 * waveEnvelope(secondaryWave, lagOffset: secondaryWave.stereoLagSeconds * lagScale)
            )

            let wL = rng.nextBipolar()
            let wR = rng.nextBipolar()
            let pL = pinkLeft.process(white: wL)
            let pR = pinkRight.process(white: wR)

            // 远海低沉衬底
            let bedL = distantBedLeft.processLowPass(pL) * 0.26 * swellGain
            let bedR = distantBedRight.processLowPass(pR) * 0.26 * swellGain

            // 涌浪体（低中频浑厚）
            let swellL = swellFilterLeft.process(pL) * (0.18 + 0.72 * envL) * swellGain
            let swellR = swellFilterRight.process(pR) * (0.18 + 0.72 * envR) * swellGain

            // 浪尖碎沫（非线性幂次使泡沫仅在浪顶与退潮瞬间亮起）
            let foamEnvL = envL * envL
            let foamEnvR = envR * envR
            let foamL = foamFilterLeft.process(wL * 0.16 + pL * 0.35) * foamEnvL * 0.52 * foamMixScale
            let foamR = foamFilterRight.process(wR * 0.16 + pR * 0.35) * foamEnvR * 0.52 * foamMixScale

            left[i] = bedL + swellL + foamL
            right[i] = bedR + swellR + foamR
        }
    }

    /// 【业务意图】：清空海浪滤波延迟并重启初始潮汐波列。
    /// 【边界条件】：无限制。
    /// 【副作用】：滤波器与波列状态复位。
    func reset() {
        pinkLeft.reset()
        pinkRight.reset()
        swellFilterLeft.reset()
        swellFilterRight.reset()
        foamFilterLeft.reset()
        foamFilterRight.reset()
        distantBedLeft.reset()
        distantBedRight.reset()
        primaryWave = Self.makeNextWave(rng: &rng, initialProgress: 0.22)
        secondaryWave = Self.makeNextWave(rng: &rng, initialProgress: 0.68)
    }

    /// 【业务意图】：推进单列海浪计时，结束后自动生成下一轮随机周期、振幅与左右拍岸角度的新海浪。
    /// 【边界条件】：`dt > 0`。
    /// 【副作用】：可能重建 `WaveCycle`。
    private func advanceWave(_ wave: inout WaveCycle, dt: Double) {
        wave.elapsedSeconds += dt
        if wave.elapsedSeconds >= wave.totalSeconds {
            wave = Self.makeNextWave(rng: &rng, initialProgress: 0.0)
        }
    }

    /// 【业务意图】：计算非对称潮汐曲线包络（涌起快、破浪饱满、退潮拖尾舒缓）。
    /// 【边界条件】：支持通过 `lagOffset` 查询延迟后的另一声道包络。
    /// 【副作用】：纯数学计算，无副作用。
    @inline(__always)
    private func waveEnvelope(_ wave: WaveCycle, lagOffset: Double) -> Float {
        var t = (wave.elapsedSeconds - lagOffset) / max(1.0, wave.totalSeconds)
        if t < 0.0 { t += 1.0 }
        t = min(max(t, 0.0), 1.0)

        let shape: Double
        if t < wave.crestFraction {
            // 蓄势涌升段：平滑 S 曲线
            let u = t / max(0.05, wave.crestFraction)
            shape = 0.5 - 0.5 * cos(u * Double.pi)
        } else {
            // 退潮回落段：幂次慢拖尾
            let u = (t - wave.crestFraction) / max(0.05, 1.0 - wave.crestFraction)
            shape = pow(0.5 + 0.5 * cos(u * Double.pi), 1.35)
        }
        return Float(shape) * wave.peakIntensity
    }

    /// 【业务意图】：生成下一轮具备受控随机波高与周期的潮汐波形参数。
    /// 【边界条件】：`initialProgress` 范围 `0.0...1.0`。
    /// 【副作用】：推进 `rng`。
    private static func makeNextWave(rng: inout FastPRNG, initialProgress: Double) -> WaveCycle {
        let total = Double(rng.nextRange(6.8, 12.2))
        let crest = Double(rng.nextRange(0.32, 0.44))
        let peak = rng.nextRange(0.62, 1.0)
        let lag = Double(rng.nextRange(-0.38, 0.38))
        return WaveCycle(
            elapsedSeconds: total * initialProgress,
            totalSeconds: total,
            crestFraction: crest,
            peakIntensity: peak,
            stereoLagSeconds: lag
        )
    }

    /// 【业务意图】：随 `tone` 与采样率调整涌浪低通上限与浪花带通中心频点。
    /// 【边界条件】：涌浪上限 `260Hz ~ 720Hz`，浪花中心 `1100Hz ~ 3200Hz`。
    /// 【副作用】：更新滤波器系数。
    private func updateFiltersIfNeeded(tone: Double, sampleRate: Double) {
        guard abs(tone - lastTone) > 0.002 || abs(sampleRate - lastSampleRate) > 1.0 else { return }
        lastTone = tone
        lastSampleRate = sampleRate

        let clampedTone = min(max(tone, 0.0), 1.0)
        distantBedLeft.setCutoff(frequencyHz: 240.0, sampleRate: sampleRate)
        distantBedRight.setCutoff(frequencyHz: 240.0, sampleRate: sampleRate)

        let swellCutoff = 260.0 + 460.0 * clampedTone
        swellFilterLeft.configure(mode: .lowPass, frequencyHz: swellCutoff, q: 0.78, sampleRate: sampleRate)
        swellFilterRight.configure(mode: .lowPass, frequencyHz: swellCutoff, q: 0.78, sampleRate: sampleRate)

        let foamCenter = 1_100.0 + 2_100.0 * clampedTone
        foamFilterLeft.configure(mode: .bandPass, frequencyHz: foamCenter, q: 0.65, sampleRate: sampleRate)
        foamFilterRight.configure(mode: .bandPass, frequencyHz: foamCenter, q: 0.65, sampleRate: sampleRate)
    }
}
