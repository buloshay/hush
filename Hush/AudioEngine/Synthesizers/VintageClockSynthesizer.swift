import Foundation

/// 【职责说明】：复古机械座钟滴答程序化合成策略，精准区分擒纵机构左右摆齿（「滴 / Tick」与「答 / Tock」）的不同高频撞击与木质共鸣箱响应。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct VintageClockStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .vintageClock
    public let displayAlgorithmName: String = "锚式擒纵双腔交替共鸣 + 微摆动自然节律"

    /// 【业务意图】：初始化复古时钟合成策略。
    /// 【边界条件】：无外部依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：提供复古时钟默认声学参数。
    /// 【边界条件】：适中音量 `0.56` 以凸显清晰清脆不刺耳的木箱质感。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.56, pan: 0.0, tone: 0.50, isMuted: false)
    }

    /// 【业务意图】：创建复古座钟立体声实时生成器。
    /// 【边界条件】：运行期零堆内存分配。
    /// 【副作用】：初始化木箱共振模式滤波器与齿轮游丝微噪。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        VintageClockGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：复古机械摆钟立体声实时合成器，以 1Hz 双拍（0.5s 间隔）交替激发异频硬木钟箱模态谐振与金属擒纵齿碰撞声。
/// 【设计模式】：双模态交替触发状态机（Alternating Escapement Resonator）。
/// 【设计原则】：遵循单一职责原则(SRP)与零分配原则。
final class VintageClockGenerator: ProceduralSoundGenerator {
    /// 单枚「滴/答」敲击瞬间激励状态
    private struct StrikeVoice {
        var active: Bool = false
        var clickPhase1: Double = 0.0
        var clickPhase2: Double = 0.0
        var boxPhase: Double = 0.0
        var incClick1: Double = 0.0
        var incClick2: Double = 0.0
        var incBox: Double = 0.0
        var envClick: Float = 0.0
        var envBox: Float = 0.0
        var decayClick: Float = 0.98
        var decayBox: Float = 0.995
        var noiseBurstEnv: Float = 0.0
        var leftGain: Float = 0.7
        var rightGain: Float = 0.7
    }

    let kind: SoundKind = .vintageClock

    private var rng: FastPRNG
    private var voices: [StrikeVoice]
    private var nextTickCountdown: Int = 0
    private var isTickPhase: Bool = true

    private var gearPinkLeft = VossPinkNoise()
    private var gearPinkRight = VossPinkNoise()
    private var gearLowPassLeft = OnePoleFilter()
    private var gearLowPassRight = OnePoleFilter()
    private var toneFilterLeft = BiquadFilter()
    private var toneFilterRight = BiquadFilter()
    private var dcLeft = DCBlocker()
    private var dcRight = DCBlocker()

    private var lastTone: Double = -1.0
    private var lastSampleRate: Double = 48_000.0

    /// 【业务意图】：初始化 3 槽交替打击池与钟箱木质过滤底床，并在 `30ms` 内敲响首声「Tick」。
    /// 【边界条件】：加入 `±1.8ms` 模拟机械钟摆微幅不匀感。
    /// 【副作用】：配置初始滤波器与首响倒计时。
    init(sampleRate: Double, seed: UInt64) {
        self.rng = FastPRNG(seed: seed ^ 0x4C28_A7E9_1F03_5B2D)
        self.voices = Array(repeating: StrikeVoice(), count: 3)
        let safeSR = max(8_000.0, sampleRate)
        self.lastSampleRate = safeSR
        self.gearLowPassLeft.setCutoff(frequencyHz: 460.0, sampleRate: safeSR)
        self.gearLowPassRight.setCutoff(frequencyHz: 460.0, sampleRate: safeSR)
        self.dcLeft.configure(sampleRate: safeSR)
        self.dcRight.configure(sampleRate: safeSR)
        self.nextTickCountdown = Int(0.03 * safeSR)
        updateFiltersIfNeeded(tone: 0.50, sampleRate: safeSR)
    }

    /// 【业务意图】：逐样本合成节奏分明且具有温暖实木箱共鸣的滴答声响与细微游丝底音。
    /// 【边界条件】：`tone` 控制擒纵金属击齿的高频明亮度（`1600Hz ~ 8800Hz`）。
    /// 【副作用】：覆写立体声缓冲并推进节拍状态。
    func renderStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }
        updateFiltersIfNeeded(tone: parameters.tone, sampleRate: sampleRate)

        let clickBrightness = Float(0.55 + 0.65 * parameters.tone)

        for i in 0..<frameCount {
            nextTickCountdown -= 1
            if nextTickCountdown <= 0 {
                spawnEscapementBeat(isTick: isTickPhase, sampleRate: sampleRate)
                isTickPhase.toggle()
                let jitterSec = Double(rng.nextRange(-0.0022, 0.0022))
                nextTickCountdown = max(256, Int((0.500 + jitterSec) * sampleRate))
            }

            // 极温和的发条齿轮箱室内细微空气底噪
            let bedL = gearLowPassLeft.processLowPass(gearPinkLeft.process(white: rng.nextBipolar())) * 0.055
            let bedR = gearLowPassRight.processLowPass(gearPinkRight.process(white: rng.nextBipolar())) * 0.055

            var sumL: Float = 0.0
            var sumR: Float = 0.0
            for idx in 0..<voices.count where voices[idx].active {
                let s = renderStrike(&voices[idx], clickBrightness: clickBrightness)
                sumL += s * voices[idx].leftGain
                sumR += s * voices[idx].rightGain
            }

            left[i] = dcLeft.process(toneFilterLeft.process(sumL) + bedL)
            right[i] = dcRight.process(toneFilterRight.process(sumR) + bedR)
        }
    }

    /// 【业务意图】：重置全部敲击语音槽与木箱滤波器状态。
    /// 【边界条件】：无特殊限制。
    /// 【副作用】：状态归零。
    func reset() {
        for idx in 0..<voices.count {
            voices[idx].active = false
        }
        gearPinkLeft.reset()
        gearPinkRight.reset()
        gearLowPassLeft.reset()
        gearLowPassRight.reset()
        toneFilterLeft.reset()
        toneFilterRight.reset()
        dcLeft.reset()
        dcRight.reset()
    }

    // MARK: - 内部声学辅助

    /// 刷新音色低通截止频率
    private func updateFiltersIfNeeded(tone: Double, sampleRate: Double) {
        guard abs(tone - lastTone) > 0.005 || abs(sampleRate - lastSampleRate) > 1.0 else { return }
        lastTone = tone
        lastSampleRate = sampleRate
        let cutoff = 1_500.0 + pow(tone, 1.35) * 7_500.0
        toneFilterLeft.configure(mode: .lowPass, frequencyHz: cutoff, q: 0.72, sampleRate: sampleRate)
        toneFilterRight.configure(mode: .lowPass, frequencyHz: cutoff, q: 0.72, sampleRate: sampleRate)
        dcLeft.configure(sampleRate: sampleRate)
        dcRight.configure(sampleRate: sampleRate)
    }

    /// 触发一次「Tick（偏亮左微偏）」或「Tock（偏厚右微偏）」机械擒纵碰撞
    private func spawnEscapementBeat(isTick: Bool, sampleRate: Double) {
        guard let slot = voices.firstIndex(where: { !$0.active }) else { return }

        // Tick 略高亢偏左、Tock 略深沉偏右，还原真实钟摆左右入齿立体听感
        let clickFreq1 = isTick ? Double(rng.nextRange(2_480.0, 2_580.0)) : Double(rng.nextRange(1_920.0, 2_010.0))
        let clickFreq2 = isTick ? 4_120.0 : 3_240.0
        let boxFreq = isTick ? 890.0 : 680.0
        let pan = isTick ? -0.18 : 0.18
        let angle = (pan + 1.0) * 0.25 * Double.pi

        var v = StrikeVoice()
        v.active = true
        v.incClick1 = (2.0 * Double.pi * clickFreq1) / sampleRate
        v.incClick2 = (2.0 * Double.pi * clickFreq2) / sampleRate
        v.incBox = (2.0 * Double.pi * boxFreq) / sampleRate
        v.envClick = isTick ? 0.56 : 0.48
        v.envBox = isTick ? 0.28 : 0.34
        v.decayClick = Float(exp(-1.0 / (0.0055 * sampleRate)))
        v.decayBox = Float(exp(-1.0 / (0.022 * sampleRate)))
        v.noiseBurstEnv = 0.28
        v.leftGain = Float(cos(angle))
        v.rightGain = Float(sin(angle))
        voices[slot] = v
    }

    /// 渲染单个机械撞击瞬间与紧随的木质钟箱体衰减波
    @inline(__always)
    private func renderStrike(_ v: inout StrikeVoice, clickBrightness: Float) -> Float {
        v.clickPhase1 += v.incClick1
        v.clickPhase2 += v.incClick2
        v.boxPhase += v.incBox
        if v.clickPhase1 >= 2.0 * Double.pi { v.clickPhase1 -= 2.0 * Double.pi }
        if v.clickPhase2 >= 2.0 * Double.pi { v.clickPhase2 -= 2.0 * Double.pi }
        if v.boxPhase >= 2.0 * Double.pi { v.boxPhase -= 2.0 * Double.pi }

        let click = (Float(sin(v.clickPhase1)) * 0.68 + Float(sin(v.clickPhase2)) * 0.32) * v.envClick * clickBrightness
        let box = Float(sin(v.boxPhase)) * v.envBox
        let transient = rng.nextBipolar() * v.noiseBurstEnv

        v.envClick *= v.decayClick
        v.envBox *= v.decayBox
        v.noiseBurstEnv *= 0.96

        if v.envClick < 1e-4 && v.envBox < 1e-4 {
            v.active = false
        }
        return click + box + transient
    }
}
