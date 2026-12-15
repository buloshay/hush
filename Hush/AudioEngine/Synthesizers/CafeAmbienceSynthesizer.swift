import Foundation

/// 【职责说明】：午后咖啡馆氛围程序化合成策略，模拟模糊语调人声底噪、陶瓷杯盏轻碰及稀疏浓缩咖啡蒸汽声。
/// 【设计模式】：策略模式（Strategy Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct CafeAmbienceStrategy: AudioSynthesisStrategyProtocol {
    public let kind: SoundKind = .cafeAmbience
    public let displayAlgorithmName: String = "三共振峰无字语流集群 + 瓷器模态碰撞 + 蒸汽嘶鸣"

    /// 【业务意图】：初始化咖啡馆氛围合成策略。
    /// 【边界条件】：无外部依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：提供咖啡馆氛围默认均衡声学参数。
    /// 【边界条件】：参数保持背景温润陪伴感。
    /// 【副作用】：无副作用。
    public func defaultParameters() -> SynthesisParameters {
        SynthesisParameters(volume: 0.58, pan: 0.0, tone: 0.50, isMuted: false)
    }

    /// 【业务意图】：创建咖啡馆多重人声共振与杯盏事件实时生成器。
    /// 【边界条件】：运行期零堆分配。
    /// 【副作用】：分配预初始化共振峰槽与瓷器碰撞语音池。
    public func makeGenerator(sampleRate: Double, seed: UInt64) -> any ProceduralSoundGenerator {
        CafeAmbienceGenerator(sampleRate: sampleRate, seed: seed)
    }
}

/// 【职责说明】：午后咖啡馆立体声实时合成器，通过多声部随机元音共振峰起伏生成温暖无歌词语义的人声底噪，叠加陶瓷杯勺轻碰声与意式蒸汽脉冲。
/// 【设计模式】：共振峰滤波说话人阵列 + 模态瓷器撞击池。
/// 【设计原则】：遵循单一职责原则(SRP)与实时音频线程零分配原则。
final class CafeAmbienceGenerator: ProceduralSoundGenerator {
    /// 远景模糊说话人声部（仅模拟音节起伏与鼻/元音共振峰，不产生清晰语义）
    private struct MurmurVoice {
        var pink = VossPinkNoise()
        var f1Filter = BiquadFilter()
        var f2Filter = BiquadFilter()
        var envelope: Float = 0.2
        var targetEnvelope: Float = 0.35
        var syllableCountdown: Int = 4_000
        var leftGain: Float = 0.7
        var rightGain: Float = 0.7
    }

    /// 陶瓷杯盏与不锈钢咖啡勺模态轻碰语音
    private struct ClinkVoice {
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
        var decay1: Float = 0.999
        var decay2: Float = 0.998
        var decay3: Float = 0.996
        var leftGain: Float = 0.7
        var rightGain: Float = 0.7
    }

    let kind: SoundKind = .cafeAmbience

    private var rng: FastPRNG
    private var murmurs: [MurmurVoice]
    private var clinks: [ClinkVoice]
    private var nextClinkCountdown: Int = 0
    private var nextSteamCountdown: Int = 0
    private var steamEnv: Float = 0.0
    private var steamPanLeft: Float = 0.65
    private var steamPanRight: Float = 0.75
    private var steamBand = BiquadFilter()
    private var roomPinkLeft = VossPinkNoise()
    private var roomPinkRight = VossPinkNoise()
    private var toneFilterLeft = BiquadFilter()
    private var toneFilterRight = BiquadFilter()
    private var dcLeft = DCBlocker()
    private var dcRight = DCBlocker()
    private var lastTone: Double = -1.0
    private var lastSampleRate: Double = 48_000.0

    /// 【业务意图】：初始化 6 位远景谈笑说话人声部、4 槽瓷器轻碰池与蒸汽嘶鸣包络。
    /// 【边界条件】：所有音频槽在初始化期一次性配置完成。
    /// 【副作用】：预设首声杯盏碰撞在 `0.10s~0.28s` 触发以丰富声景轮廓。
    init(sampleRate: Double, seed: UInt64) {
        self.rng = FastPRNG(seed: seed ^ 0xA92C_74E1_3F08_B6D3)
        let safeSR = max(8_000.0, sampleRate)
        self.lastSampleRate = safeSR

        self.murmurs = []
        self.murmurs.reserveCapacity(6)
        let pans: [Double] = [-0.75, -0.42, -0.12, 0.18, 0.48, 0.78]
        for idx in 0..<6 {
            var m = MurmurVoice()
            let f1 = Double(rng.nextRange(280.0, 690.0))
            let f2 = Double(rng.nextRange(950.0, 2_050.0))
            m.f1Filter.configure(mode: .bandPass, frequencyHz: f1, q: 3.4, sampleRate: safeSR)
            m.f2Filter.configure(mode: .bandPass, frequencyHz: f2, q: 4.0, sampleRate: safeSR)
            let angle = (pans[idx] + 1.0) * 0.25 * Double.pi
            m.leftGain = Float(cos(angle))
            m.rightGain = Float(sin(angle))
            m.syllableCountdown = Int(Double(rng.nextRange(0.05, 0.35)) * safeSR)
            murmurs.append(m)
        }

        self.clinks = Array(repeating: ClinkVoice(), count: 4)
        self.steamBand.configure(mode: .bandPass, frequencyHz: 3_600.0, q: 0.75, sampleRate: safeSR)
        self.dcLeft.configure(sampleRate: safeSR)
        self.dcRight.configure(sampleRate: safeSR)
        self.nextClinkCountdown = Int(Double(rng.nextRange(0.08, 0.22)) * safeSR)
        self.nextSteamCountdown = Int(Double(rng.nextRange(0.45, 1.8)) * safeSR)
        updateFiltersIfNeeded(tone: 0.50, sampleRate: safeSR)
    }

    /// 【业务意图】：实时合成温暖的咖啡馆室内空间感、模糊语声与偶尔传来的杯碟轻碰。
    /// 【边界条件】：`tone` 控制高频空气感与杯碟明亮度。
    /// 【副作用】：覆写立体声缓冲区并推进语音与瓷器模态状态。
    func renderStereo(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }
        updateFiltersIfNeeded(tone: parameters.tone, sampleRate: sampleRate)

        let envSmooth: Float = 0.0025

        for i in 0..<frameCount {
            nextClinkCountdown -= 1
            if nextClinkCountdown <= 0 {
                spawnClink(sampleRate: sampleRate)
                nextClinkCountdown = rng.nextExponentialDelaySamples(meanSeconds: 1.85, sampleRate: sampleRate)
            }

            nextSteamCountdown -= 1
            if nextSteamCountdown <= 0 {
                steamEnv = rng.nextRange(0.14, 0.28)
                let pan = Double(rng.nextRange(-0.65, 0.65))
                let angle = (pan + 1.0) * 0.25 * Double.pi
                steamPanLeft = Float(cos(angle))
                steamPanRight = Float(sin(angle))
                nextSteamCountdown = rng.nextExponentialDelaySamples(meanSeconds: 4.5, sampleRate: sampleRate)
            }

            // 室内咖啡馆温馨空间底噪
            var sumL = roomPinkLeft.process(white: rng.nextBipolar()) * 0.14
            var sumR = roomPinkRight.process(white: rng.nextBipolar()) * 0.14

            // 6 组去相关人群谈话元音共振起伏
            for idx in 0..<murmurs.count {
                murmurs[idx].syllableCountdown -= 1
                if murmurs[idx].syllableCountdown <= 0 {
                    murmurs[idx].targetEnvelope = rng.nextFloat() < 0.28 ? 0.04 : rng.nextRange(0.16, 0.52)
                    murmurs[idx].syllableCountdown = rng.nextExponentialDelaySamples(meanSeconds: 0.18, sampleRate: sampleRate)
                }
                murmurs[idx].envelope += envSmooth * (murmurs[idx].targetEnvelope - murmurs[idx].envelope)
                let voicePink = murmurs[idx].pink.process(white: rng.nextBipolar())
                let voiced = (murmurs[idx].f1Filter.process(voicePink) * 1.1 + murmurs[idx].f2Filter.process(voicePink) * 0.75) * murmurs[idx].envelope * 0.42
                sumL += voiced * murmurs[idx].leftGain
                sumR += voiced * murmurs[idx].rightGain
            }

            // 浓缩咖啡机微弱高压蒸汽丝嘶声
            if steamEnv > 0.0005 {
                let hiss = steamBand.process(rng.nextBipolar()) * steamEnv
                sumL += hiss * steamPanLeft
                sumR += hiss * steamPanRight
                steamEnv *= 0.99978
            }

            // 陶瓷杯碟与调羹轻碰模态余振
            for idx in 0..<clinks.count where clinks[idx].active {
                let c = renderClink(&clinks[idx])
                sumL += c * clinks[idx].leftGain
                sumR += c * clinks[idx].rightGain
            }

            left[i] = dcLeft.process(toneFilterLeft.process(sumL))
            right[i] = dcRight.process(toneFilterRight.process(sumR))
        }
    }

    /// 【业务意图】：清空所有人声、瓷器与蒸汽滤波器状态。
    /// 【边界条件】：无特殊限制。
    /// 【副作用】：延迟线与包络归零。
    func reset() {
        for idx in 0..<murmurs.count {
            murmurs[idx].pink.reset()
            murmurs[idx].f1Filter.reset()
            murmurs[idx].f2Filter.reset()
            murmurs[idx].envelope = 0.0
        }
        for idx in 0..<clinks.count {
            clinks[idx].active = false
        }
        steamEnv = 0.0
        steamBand.reset()
        roomPinkLeft.reset()
        roomPinkRight.reset()
        toneFilterLeft.reset()
        toneFilterRight.reset()
        dcLeft.reset()
        dcRight.reset()
    }

    // MARK: - 内部声学辅助

    /// 刷新室内明暗截止频率
    private func updateFiltersIfNeeded(tone: Double, sampleRate: Double) {
        guard abs(tone - lastTone) > 0.005 || abs(sampleRate - lastSampleRate) > 1.0 else { return }
        lastTone = tone
        lastSampleRate = sampleRate
        let cutoff = 1_450.0 + pow(tone, 1.3) * 7_500.0
        toneFilterLeft.configure(mode: .lowPass, frequencyHz: cutoff, q: 0.707, sampleRate: sampleRate)
        toneFilterRight.configure(mode: .lowPass, frequencyHz: cutoff, q: 0.707, sampleRate: sampleRate)
        dcLeft.configure(sampleRate: sampleRate)
        dcRight.configure(sampleRate: sampleRate)
    }

    /// 触发一次清脆的瓷杯/咖啡勺非谐模态轻碰
    private func spawnClink(sampleRate: Double) {
        guard let slot = clinks.firstIndex(where: { !$0.active }) else { return }

        let base = Double(rng.nextRange(1_950.0, 2_850.0))
        let pan = Double(rng.nextRange(-0.85, 0.85))
        let angle = (pan + 1.0) * 0.25 * Double.pi
        let amp = rng.nextRange(0.10, 0.20)

        var c = ClinkVoice()
        c.active = true
        c.inc1 = (2.0 * Double.pi * base) / sampleRate
        c.inc2 = (2.0 * Double.pi * base * 2.29) / sampleRate
        c.inc3 = (2.0 * Double.pi * base * 3.64) / sampleRate
        c.env1 = amp
        c.env2 = amp * 0.65
        c.env3 = amp * 0.35
        c.decay1 = Float(exp(-1.0 / (0.14 * sampleRate)))
        c.decay2 = Float(exp(-1.0 / (0.075 * sampleRate)))
        c.decay3 = Float(exp(-1.0 / (0.040 * sampleRate)))
        c.leftGain = Float(cos(angle))
        c.rightGain = Float(sin(angle))
        clinks[slot] = c
    }

    /// 推进单枚瓷器碰撞的三阶模态衰减波
    @inline(__always)
    private func renderClink(_ c: inout ClinkVoice) -> Float {
        c.phase1 += c.inc1
        c.phase2 += c.inc2
        c.phase3 += c.inc3
        if c.phase1 >= 2.0 * Double.pi { c.phase1 -= 2.0 * Double.pi }
        if c.phase2 >= 2.0 * Double.pi { c.phase2 -= 2.0 * Double.pi }
        if c.phase3 >= 2.0 * Double.pi { c.phase3 -= 2.0 * Double.pi }

        let s = Float(sin(c.phase1)) * c.env1
            + Float(sin(c.phase2)) * c.env2
            + Float(sin(c.phase3)) * c.env3

        c.env1 *= c.decay1
        c.env2 *= c.decay2
        c.env3 *= c.decay3

        if c.env1 < 1e-4 && c.env2 < 1e-4 && c.env3 < 1e-4 {
            c.active = false
        }
        return s
    }
}
