import Foundation

/// 【职责说明】：watchOS 实时音频线程专用的 Xoshiro256** 零分配伪随机数发生器，保证表端低功耗采样回调绝不阻塞。
/// 【设计模式】：值类型状态机（Value-Type PRNG）。
/// 【设计原则】：遵循单一职责原则(SRP)与音频渲染线程零分配规范。
public struct WatchFastPRNG: Sendable {
    private var s0: UInt64
    private var s1: UInt64
    private var s2: UInt64
    private var s3: UInt64

    /// 【业务意图】：经 SplitMix64 扩散种子构造独立白噪发生器。
    /// 【边界条件】：拒绝全零死态。
    /// 【副作用】：纯值构造。
    public init(seed: UInt64) {
        var z = seed &+ 0x9E37_79B9_7F4A_7C15
        @inline(__always)
        func nextSplit() -> UInt64 {
            z &+= 0x9E37_79B9_7F4A_7C15
            var t = z
            t = (t ^ (t >> 30)) &* 0xBF58_476D_1CE4_E5B9
            t = (t ^ (t >> 27)) &* 0x94D0_49BB_1331_11EB
            return t ^ (t >> 31)
        }
        let a = nextSplit()
        self.s0 = a == 0 ? 0x1234_5678_9ABC_DEF0 : a
        self.s1 = nextSplit()
        self.s2 = nextSplit()
        self.s3 = nextSplit()
    }

    @inline(__always)
    public mutating func nextUnitDouble() -> Double {
        let result = rotateLeft(s1 &* 5, by: 7) &* 9
        let t = s1 << 17
        s2 ^= s0
        s3 ^= s1
        s1 ^= s2
        s0 ^= s3
        s2 ^= t
        s3 = rotateLeft(s3, by: 45)
        return Double(result >> 11) * (1.0 / Double(1 << 53))
    }

    @inline(__always)
    public mutating func nextBipolarFloat() -> Float {
        Float(nextUnitDouble() * 2.0 - 1.0)
    }

    @inline(__always)
    private func rotateLeft(_ x: UInt64, by k: Int) -> UInt64 {
        (x << k) | (x >> (64 - k))
    }
}

/// 【职责说明】：watchOS 实时音轨单通道双二阶滤波器（低通 / 带通 / 高通），用于快速雕刻雨声、海浪与山风共鸣。
/// 【设计模式】：零分配值类型滤波器（Real-Time Biquad DSP）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct WatchBiquad: Sendable {
    private var b0: Float = 1
    private var b1: Float = 0
    private var b2: Float = 0
    private var a1: Float = 0
    private var a2: Float = 0
    private var z1: Float = 0
    private var z2: Float = 0

    public init() {}

    /// 配置低通响应
    public mutating func configureLowPass(cutoffHz: Float, q: Float = 0.707, sampleRate: Float) {
        let clampedHz = min(sampleRate * 0.45, max(25.0, cutoffHz))
        let w0 = 2.0 * Float.pi * clampedHz / sampleRate
        let cosW = cosf(w0)
        let alpha = sinf(w0) / (2.0 * max(0.1, q))
        let invA0 = 1.0 / (1.0 + alpha)
        b0 = ((1.0 - cosW) * 0.5) * invA0
        b1 = (1.0 - cosW) * invA0
        b2 = b0
        a1 = (-2.0 * cosW) * invA0
        a2 = (1.0 - alpha) * invA0
    }

    /// 配置带通响应（用于山谷风啸与虫鸣共鸣）
    public mutating func configureBandPass(centerHz: Float, q: Float = 1.6, sampleRate: Float) {
        let clampedHz = min(sampleRate * 0.45, max(40.0, centerHz))
        let w0 = 2.0 * Float.pi * clampedHz / sampleRate
        let cosW = cosf(w0)
        let alpha = sinf(w0) / (2.0 * max(0.1, q))
        let invA0 = 1.0 / (1.0 + alpha)
        b0 = alpha * invA0
        b1 = 0
        b2 = -alpha * invA0
        a1 = (-2.0 * cosW) * invA0
        a2 = (1.0 - alpha) * invA0
    }

    @inline(__always)
    public mutating func process(_ x: Float) -> Float {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y.isFinite ? y : 0
    }
}

/// 【职责说明】：在 `AVAudioSourceNode` 音频渲染线程内部运行的无锁零堆分配立体声生成器协议。
/// 【设计模式】：策略模式（Real-Time Synthesis Strategy）。
/// 【设计原则】：遵循开闭原则(OCP)与里氏替换原则(LSP)。
public protocol WatchProceduralVoice: Sendable {
    var voiceKind: WatchSoundKind { get }

    /// 【业务意图】：逐帧生成左右双声道采样（不发生内存分配）。
    /// 【边界条件】：输出样本保持有限且安全范围之内。
    /// 【副作用】：更新内部振荡与滤波状态。
    mutating func nextStereoSample(sampleRate: Float) -> (left: Float, right: Float)
}

/// 【职责说明】：封装 8 路精选自然与白噪物理建模合成器的工厂与各自状态体（夜雨/海浪/篝火/山风/粉噪/深棕噪/颂钵/林鸟）。
/// 【设计模式】：具体策略族 + 注册构建器（Concrete Voice Synthesizers）。
/// 【设计原则】：遵循单一职责原则(SRP)与实时线程零分配原则。
public struct WatchVoiceSynthesizerBox: @unchecked Sendable {
    private let kind: WatchSoundKind
    private var prngL: WatchFastPRNG
    private var prngR: WatchFastPRNG

    // Paul Kellet 粉噪 & 棕噪积分状态
    private var pk0L: Float = 0, pk1L: Float = 0, pk2L: Float = 0, pk3L: Float = 0
    private var pk0R: Float = 0, pk1R: Float = 0, pk2R: Float = 0, pk3R: Float = 0
    private var brownL: Float = 0
    private var brownR: Float = 0

    // 滤波器组
    private var filterL = WatchBiquad()
    private var filterR = WatchBiquad()
    private var filter2L = WatchBiquad()
    private var filter2R = WatchBiquad()

    // 时变包络与瞬态激励
    private var lfoPhase: Float = 0
    private var lfoPhase2: Float = 0
    private var dropEnvL: Float = 0
    private var dropEnvR: Float = 0
    private var cracklePhase: Float = 0
    private var crackleFreq: Float = 1800
    private var strikeTimer: Int = 0
    private var bowlPhase1: Float = 0
    private var bowlPhase2: Float = 0
    private var bowlEnv: Float = 0.35
    private var birdChirpPhase: Float = 0
    private var birdEnv: Float = 0
    private var birdFreqStart: Float = 2600
    private var birdFreqSpan: Float = 1200

    /// 【业务意图】：为指定 watchOS 声源构造预配置的实时合成器盒。
    /// 【边界条件】：不同 `seed` 使多开或左右耳拥有天然去相关相位。
    /// 【副作用】：初始化一次滤波器系数。
    public init(kind: WatchSoundKind, seed: UInt64 = 0x5741_5443_4801, sampleRate: Float = 48_000) {
        self.kind = kind
        self.prngL = WatchFastPRNG(seed: seed ^ UInt64(abs(kind.rawValue.hashValue)))
        self.prngR = WatchFastPRNG(seed: (seed &* 0x9E37_79B1) ^ 0xA5A5_1234)

        switch kind {
        case .rain:
            filterL.configureLowPass(cutoffHz: 3200, q: 0.72, sampleRate: sampleRate)
            filterR.configureLowPass(cutoffHz: 3100, q: 0.72, sampleRate: sampleRate)
            filter2L.configureBandPass(centerHz: 1150, q: 1.4, sampleRate: sampleRate)
            filter2R.configureBandPass(centerHz: 1220, q: 1.4, sampleRate: sampleRate)
        case .oceanWaves:
            filterL.configureLowPass(cutoffHz: 950, q: 0.68, sampleRate: sampleRate)
            filterR.configureLowPass(cutoffHz: 920, q: 0.68, sampleRate: sampleRate)
        case .campfire:
            filterL.configureLowPass(cutoffHz: 420, q: 0.70, sampleRate: sampleRate)
            filterR.configureLowPass(cutoffHz: 430, q: 0.70, sampleRate: sampleRate)
            filter2L.configureBandPass(centerHz: 2300, q: 1.8, sampleRate: sampleRate)
            filter2R.configureBandPass(centerHz: 2450, q: 1.8, sampleRate: sampleRate)
        case .wind:
            filterL.configureBandPass(centerHz: 420, q: 2.2, sampleRate: sampleRate)
            filterR.configureBandPass(centerHz: 460, q: 2.1, sampleRate: sampleRate)
            filter2L.configureLowPass(cutoffHz: 1100, q: 0.7, sampleRate: sampleRate)
            filter2R.configureLowPass(cutoffHz: 1100, q: 0.7, sampleRate: sampleRate)
        case .pinkNoise:
            filterL.configureLowPass(cutoffHz: 5400, q: 0.65, sampleRate: sampleRate)
            filterR.configureLowPass(cutoffHz: 5400, q: 0.65, sampleRate: sampleRate)
        case .brownNoise:
            filterL.configureLowPass(cutoffHz: 620, q: 0.72, sampleRate: sampleRate)
            filterR.configureLowPass(cutoffHz: 600, q: 0.72, sampleRate: sampleRate)
        case .singingBowl:
            filterL.configureLowPass(cutoffHz: 2400, q: 0.7, sampleRate: sampleRate)
            filterR.configureLowPass(cutoffHz: 2400, q: 0.7, sampleRate: sampleRate)
            strikeTimer = Int(sampleRate * 0.2)
        case .morningBirds:
            filterL.configureBandPass(centerHz: 3100, q: 1.2, sampleRate: sampleRate)
            filterR.configureBandPass(centerHz: 3100, q: 1.2, sampleRate: sampleRate)
            strikeTimer = Int(sampleRate * 0.15)
        }
    }

    @inline(__always)
    private mutating func nextPinkSample(white: Float, isLeft: Bool) -> Float {
        if isLeft {
            pk0L = 0.99765 * pk0L + white * 0.0990460
            pk1L = 0.96300 * pk1L + white * 0.2965164
            pk2L = 0.57000 * pk2L + white * 1.0526913
            pk3L = 0.18480 * white
            return (pk0L + pk1L + pk2L + pk3L) * 0.16
        } else {
            pk0R = 0.99765 * pk0R + white * 0.0990460
            pk1R = 0.96300 * pk1R + white * 0.2965164
            pk2R = 0.57000 * pk2R + white * 1.0526913
            pk3R = 0.18480 * white
            return (pk0R + pk1R + pk2R + pk3R) * 0.16
        }
    }

    @inline(__always)
    public mutating func renderNextStereo(sampleRate: Float) -> (Float, Float) {
        let sr = max(8_000, sampleRate)
        switch kind {
        case .rain:
            let wL = prngL.nextBipolarFloat()
            let wR = prngR.nextBipolarFloat()
            let baseL = filterL.process(nextPinkSample(white: wL, isLeft: true))
            let baseR = filterR.process(nextPinkSample(white: wR, isLeft: false))

            if prngL.nextUnitDouble() < 0.0022 { dropEnvL = min(1.0, dropEnvL + 0.55) }
            if prngR.nextUnitDouble() < 0.0022 { dropEnvR = min(1.0, dropEnvR + 0.55) }
            dropEnvL *= 0.9965
            dropEnvR *= 0.9965
            let dropL = filter2L.process(wL) * dropEnvL * 0.65
            let dropR = filter2R.process(wR) * dropEnvR * 0.65
            return (baseL * 0.55 + dropL, baseR * 0.55 + dropR)

        case .oceanWaves:
            lfoPhase += 0.115 / sr
            if lfoPhase >= 1.0 { lfoPhase -= 1.0 }
            lfoPhase2 += 0.071 / sr
            if lfoPhase2 >= 1.0 { lfoPhase2 -= 1.0 }

            let tide = 0.35 + 0.65 * powf(0.5 + 0.5 * sinf(lfoPhase * 2 * .pi), 1.6)
            let secondary = 0.5 + 0.5 * sinf(lfoPhase2 * 2 * .pi + 0.9)
            let ampL = 0.30 + 0.70 * (tide * 0.72 + secondary * 0.28)
            let ampR = 0.30 + 0.70 * (tide * 0.68 + (1.0 - secondary) * 0.32)

            let pL = nextPinkSample(white: prngL.nextBipolarFloat(), isLeft: true)
            let pR = nextPinkSample(white: prngR.nextBipolarFloat(), isLeft: false)
            return (filterL.process(pL) * ampL * 0.85, filterR.process(pR) * ampR * 0.85)

        case .campfire:
            let wL = prngL.nextBipolarFloat()
            let wR = prngR.nextBipolarFloat()
            brownL = max(-1.0, min(1.0, brownL * 0.995 + wL * 0.032))
            brownR = max(-1.0, min(1.0, brownR * 0.995 + wR * 0.032))
            let rumbleL = filterL.process(brownL) * 0.85
            let rumbleR = filterR.process(brownR) * 0.85

            if prngL.nextUnitDouble() < 0.0007 {
                dropEnvL = Float(0.45 + 0.50 * prngL.nextUnitDouble())
                crackleFreq = Float(1400 + 2600 * prngL.nextUnitDouble())
            }
            if prngR.nextUnitDouble() < 0.0007 {
                dropEnvR = Float(0.45 + 0.50 * prngR.nextUnitDouble())
            }
            cracklePhase += crackleFreq / sr
            if cracklePhase >= 1.0 { cracklePhase -= 1.0 }
            let popWave = sinf(cracklePhase * 2 * .pi)
            dropEnvL *= 0.985
            dropEnvR *= 0.985
            let sparkL = filter2L.process(wL * 0.4 + popWave * 0.6) * dropEnvL * 0.55
            let sparkR = filter2R.process(wR * 0.4 + popWave * 0.6) * dropEnvR * 0.55
            return (rumbleL + sparkL, rumbleR + sparkR)

        case .wind:
            lfoPhase += 0.14 / sr
            if lfoPhase >= 1.0 { lfoPhase -= 1.0 }
            let gust = 0.45 + 0.55 * sinf(lfoPhase * 2 * .pi)
            let centerL = 310.0 + gust * 290.0
            let centerR = 340.0 + (1.0 - gust) * 260.0
            if Int(lfoPhase * 1000) % 24 == 0 {
                filterL.configureBandPass(centerHz: centerL, q: 2.3, sampleRate: sr)
                filterR.configureBandPass(centerHz: centerR, q: 2.3, sampleRate: sr)
            }
            let pL = nextPinkSample(white: prngL.nextBipolarFloat(), isLeft: true)
            let pR = nextPinkSample(white: prngR.nextBipolarFloat(), isLeft: false)
            let outL = filter2L.process(filterL.process(pL)) * (0.45 + 0.55 * gust)
            let outR = filter2R.process(filterR.process(pR)) * (0.45 + 0.55 * gust)
            return (outL * 0.9, outR * 0.9)

        case .pinkNoise:
            let pL = filterL.process(nextPinkSample(white: prngL.nextBipolarFloat(), isLeft: true))
            let pR = filterR.process(nextPinkSample(white: prngR.nextBipolarFloat(), isLeft: false))
            return (pL * 0.65, pR * 0.65)

        case .brownNoise:
            let wL = prngL.nextBipolarFloat()
            let wR = prngR.nextBipolarFloat()
            brownL = max(-1.0, min(1.0, brownL * 0.996 + wL * 0.028))
            brownR = max(-1.0, min(1.0, brownR * 0.996 + wR * 0.028))
            return (filterL.process(brownL) * 0.95, filterR.process(brownR) * 0.95)

        case .singingBowl:
            strikeTimer -= 1
            if strikeTimer <= 0 {
                bowlEnv = 0.88
                strikeTimer = Int(sr * Float(5.2 + 2.4 * prngL.nextUnitDouble()))
            }
            bowlPhase1 += 216.0 / sr
            bowlPhase2 += 598.4 / sr
            if bowlPhase1 >= 1.0 { bowlPhase1 -= 1.0 }
            if bowlPhase2 >= 1.0 { bowlPhase2 -= 1.0 }
            bowlEnv *= 0.999935
            let fundamental = sinf(bowlPhase1 * 2 * .pi)
            let overtone = sinf(bowlPhase2 * 2 * .pi) * 0.34
            let body = (fundamental + overtone) * bowlEnv * 0.36
            let air = nextPinkSample(white: prngL.nextBipolarFloat(), isLeft: true) * 0.04
            return (filterL.process(body + air), filterR.process(body * 0.96 - air))

        case .morningBirds:
            strikeTimer -= 1
            if strikeTimer <= 0 {
                birdEnv = 0.78
                birdChirpPhase = 0
                birdFreqStart = Float(2100 + 1300 * prngL.nextUnitDouble())
                birdFreqSpan = Float(650 + 950 * prngR.nextUnitDouble())
                strikeTimer = Int(sr * Float(1.1 + 1.9 * prngL.nextUnitDouble()))
            }
            let instFreq = birdFreqStart + birdFreqSpan * sinf(birdEnv * 10.0)
            birdChirpPhase += instFreq / sr
            if birdChirpPhase >= 1.0 { birdChirpPhase -= 1.0 }
            birdEnv *= 0.9987
            let chirp = sinf(birdChirpPhase * 2 * .pi) * birdEnv * 0.28
            let leavesL = nextPinkSample(white: prngL.nextBipolarFloat(), isLeft: true) * 0.14
            let leavesR = nextPinkSample(white: prngR.nextBipolarFloat(), isLeft: false) * 0.14
            return (chirp * 0.9 + leavesL, chirp * 0.7 + leavesR)
        }
    }
}
