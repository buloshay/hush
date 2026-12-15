import Foundation

/// 【职责说明】：专为实时音频线程设计的高质量零分配伪随机数生成器（Xoshiro256**），彻底避免 `arc4random` 或系统锁开销。
/// 【设计模式】：值类型状态机（Value-Type PRNG）。
/// 【设计原则】：遵循单一职责原则(SRP)与实时音频线程无锁零分配原则。
public struct FastPRNG: Sendable {
    private var s0: UInt64
    private var s1: UInt64
    private var s2: UInt64
    private var s3: UInt64

    /// 【业务意图】：使用 64 位种子经 SplitMix64 扩散初始化四路状态向量，保证即使输入种子为 0 亦不陷入全零死态。
    /// 【边界条件】：任意 `UInt64` 种子均合法。
    /// 【副作用】：纯值构造，无副作用。
    public init(seed: UInt64) {
        var z = seed &+ 0x9E37_79B9_7F4A_7C15
        @inline(__always)
        func nextSplitMix() -> UInt64 {
            z &+= 0x9E37_79B9_7F4A_7C15
            var t = z
            t = (t ^ (t >> 30)) &* 0xBF58_476D_1CE4_E5B9
            t = (t ^ (t >> 27)) &* 0x94D0_49BB_1331_11EB
            return t ^ (t >> 31)
        }
        let a = nextSplitMix()
        let b = nextSplitMix()
        let c = nextSplitMix()
        let d = nextSplitMix()
        self.s0 = a == 0 ? 0x1234_5678_9ABC_DEF0 : a
        self.s1 = b
        self.s2 = c
        self.s3 = d
    }

    /// 【业务意图】：生成均匀分布的 64 位无符号随机整数。
    /// 【边界条件】：零分配、恒定时间复杂度。
    /// 【副作用】：推进内部 256 位随机状态。
    @inline(__always)
    public mutating func nextUInt64() -> UInt64 {
        let result = Self.rotateLeft(s1 &* 5, by: 7) &* 9
        let t = s1 << 17
        s2 ^= s0
        s3 ^= s1
        s1 ^= s2
        s0 ^= s3
        s2 ^= t
        s3 = Self.rotateLeft(s3, by: 45)
        return result
    }

    /// 【业务意图】：生成 `[0.0, 1.0)` 区间单精度浮点随机数。
    /// 【边界条件】：严格落于半开区间 `[0, 1)`，不会产生 `1.0` 或 `NaN`。
    /// 【副作用】：推进内部随机状态。
    @inline(__always)
    public mutating func nextFloat() -> Float {
        let bits = nextUInt64() >> 40
        return Float(bits) * (1.0 / 16_777_216.0)
    }

    /// 【业务意图】：生成 `[-1.0, 1.0)` 双极性随机噪声样本。
    /// 【边界条件】：分布对称，均值为 0。
    /// 【副作用】：推进内部随机状态。
    @inline(__always)
    public mutating func nextBipolar() -> Float {
        nextFloat() * 2.0 - 1.0
    }

    /// 【业务意图】：生成指定闭区间 `[lower, upper]` 内的随机浮点值。
    /// 【边界条件】：若 `lower >= upper`，直接返回 `lower`。
    /// 【副作用】：推进内部随机状态。
    @inline(__always)
    public mutating func nextRange(_ lower: Float, _ upper: Float) -> Float {
        guard upper > lower else { return lower }
        return lower + (upper - lower) * nextFloat()
    }

    /// 【业务意图】：按泊松过程指数分布生成下一次随机事件的等待采样点数，避免机械固定周期疲劳感。
    /// 【边界条件】：输出限制在 `[1, sampleRate * 600]` 采样点内，防止极端长静默或零等待死循环。
    /// 【副作用】：推进内部随机状态。
    @inline(__always)
    public mutating func nextExponentialDelaySamples(meanSeconds: Double, sampleRate: Double) -> Int {
        let safeMean = max(0.005, meanSeconds)
        let safeSR = max(8_000.0, sampleRate)
        let u = max(1e-6, Double(nextFloat()))
        let seconds = -safeMean * log(u)
        let clampedSeconds = min(max(seconds, 0.002), 600.0)
        return max(1, Int(clampedSeconds * safeSR))
    }

    /// 【业务意图】：执行 64 位循环左移位运算。
    /// 【边界条件】：位移量范围 `0..<64`。
    /// 【副作用】：纯运算，无副作用。
    @inline(__always)
    private static func rotateLeft(_ x: UInt64, by k: Int) -> UInt64 {
        (x << k) | (x >> (64 - k))
    }
}

/// 【职责说明】：轻量级一阶指数平滑滤波器，用于高效率低通滚降、高通提取与包络平滑。
/// 【设计模式】：有状态 DSP 原语（Stateful DSP Primitive）。
/// 【设计原则】：遵循单一职责原则(SRP)与数值稳定性原则（内含 Denormal 清洗）。
public struct OnePoleFilter: Sendable {
    private var z1: Float = 0.0
    private var coeff: Float = 0.1

    /// 【业务意图】：初始化默认一阶滤波器。
    /// 【边界条件】：默认状态为零，截止系数安全有效。
    /// 【副作用】：纯值构造，无副作用。
    public init() {}

    /// 【业务意图】：根据截止频率与采样率配置低通/高通平滑系数。
    /// 【边界条件】：截止频率被钳位至 `[5.0, sampleRate * 0.45]`，保证极点严格位于单位圆内。
    /// 【副作用】：更新内部极点系数 `coeff`。
    @inline(__always)
    public mutating func setCutoff(frequencyHz: Double, sampleRate: Double) {
        let safeSR = max(8_000.0, sampleRate)
        let safeFreq = min(max(frequencyHz, 5.0), safeSR * 0.45)
        let alpha = 1.0 - exp(-2.0 * Double.pi * safeFreq / safeSR)
        coeff = Float(min(max(alpha, 0.00001), 0.9999))
    }

    /// 【业务意图】：对输入样本执行一阶低通滤波。
    /// 【边界条件】：自动抑制亚正规数（Denormal）以防 CPU 性能骤降。
    /// 【副作用】：更新内部单帧延迟状态 `z1`。
    @inline(__always)
    public mutating func processLowPass(_ input: Float) -> Float {
        z1 += coeff * (input - z1)
        if abs(z1) < 1e-24 || !z1.isFinite {
            z1 = 0.0
        }
        return z1
    }

    /// 【业务意图】：利用互补高通结构输出一阶高通滤波结果。
    /// 【边界条件】：与 `processLowPass` 共享状态，同一通道请勿混用。
    /// 【副作用】：更新内部单帧延迟状态 `z1`。
    @inline(__always)
    public mutating func processHighPass(_ input: Float) -> Float {
        input - processLowPass(input)
    }

    /// 【业务意图】：清零内部滤波记忆状态。
    /// 【边界条件】：无限制。
    /// 【副作用】：状态归零。
    public mutating func reset() {
        z1 = 0.0
    }
}

/// 【职责说明】：标准双二阶（Biquad）数字滤波器，采用 Direct Form II Transposed 拓扑实现高精度的低通、高通、带通与频响搁架滤波。
/// 【设计模式】：有状态 DSP 原语（Stateful DSP Primitive）。
/// 【设计原则】：遵循单一职责原则(SRP)与绝对数值安全原则（输入频率/Q值全钳位）。
public struct BiquadFilter: Sendable {
    /// 【职责说明】：支持的标准双二阶滤波拓扑模式。
    /// 【设计模式】：策略模式分支枚举。
    /// 【设计原则】：遵循单一职责原则(SRP)。
    public enum Mode: Sendable {
        /// 12dB/oct 低通
        case lowPass
        /// 12dB/oct 高通
        case highPass
        /// 恒定峰值增益带通（共振峰/风声哨音常用）
        case bandPass
        /// 高频搁架倾斜滤波
        case highShelf
        /// 低频搁架倾斜滤波
        case lowShelf
        /// 参量峰值均衡滤波（Peaking EQ）
        case peaking
    }

    private var b0: Float = 1.0
    private var b1: Float = 0.0
    private var b2: Float = 0.0
    private var a1: Float = 0.0
    private var a2: Float = 0.0

    private var z1: Float = 0.0
    private var z2: Float = 0.0

    /// 【业务意图】：构造直通状态双二阶滤波器。
    /// 【边界条件】：默认系数为全通直通（增益 1.0）。
    /// 【副作用】：纯值构造，无副作用。
    public init() {}

    /// 【业务意图】：依据 RBJ Audio EQ Cookbook 公式刷新双二阶滤波器系数。
    /// 【边界条件】：`frequencyHz` 限制于 `[20, min(sampleRate * 0.45, 20000)]`，`q` 限制于 `[0.3, 18.0]`，`gainDB` 限制于 `[-24, 24]`。
    /// 【副作用】：更新五组前馈/反馈系数，保留延迟状态实现平滑扫频。
    public mutating func configure(
        mode: Mode,
        frequencyHz: Double,
        q: Double,
        sampleRate: Double,
        gainDB: Double = 0.0
    ) {
        let safeSR = max(8_000.0, sampleRate)
        let safeFreq = min(max(frequencyHz, 20.0), min(safeSR * 0.45, 20_000.0))
        let safeQ = min(max(q, 0.3), 18.0)
        let safeGainDB = min(max(gainDB, -24.0), 24.0)

        let omega = 2.0 * Double.pi * safeFreq / safeSR
        let cosW = cos(omega)
        let sinW = sin(omega)
        let alpha = sinW / (2.0 * safeQ)

        var rb0 = 1.0
        var rb1 = 0.0
        var rb2 = 0.0
        var ra0 = 1.0
        var ra1 = 0.0
        var ra2 = 0.0

        switch mode {
        case .lowPass:
            rb0 = (1.0 - cosW) * 0.5
            rb1 = 1.0 - cosW
            rb2 = (1.0 - cosW) * 0.5
            ra0 = 1.0 + alpha
            ra1 = -2.0 * cosW
            ra2 = 1.0 - alpha

        case .highPass:
            rb0 = (1.0 + cosW) * 0.5
            rb1 = -(1.0 + cosW)
            rb2 = (1.0 + cosW) * 0.5
            ra0 = 1.0 + alpha
            ra1 = -2.0 * cosW
            ra2 = 1.0 - alpha

        case .bandPass:
            rb0 = alpha
            rb1 = 0.0
            rb2 = -alpha
            ra0 = 1.0 + alpha
            ra1 = -2.0 * cosW
            ra2 = 1.0 - alpha

        case .highShelf:
            let a = pow(10.0, safeGainDB / 40.0)
            let sqrtA2Alpha = 2.0 * sqrt(a) * alpha
            rb0 = a * ((a + 1.0) + (a - 1.0) * cosW + sqrtA2Alpha)
            rb1 = -2.0 * a * ((a - 1.0) + (a + 1.0) * cosW)
            rb2 = a * ((a + 1.0) + (a - 1.0) * cosW - sqrtA2Alpha)
            ra0 = (a + 1.0) - (a - 1.0) * cosW + sqrtA2Alpha
            ra1 = 2.0 * ((a - 1.0) - (a + 1.0) * cosW)
            ra2 = (a + 1.0) - (a - 1.0) * cosW - sqrtA2Alpha

        case .lowShelf:
            let a = pow(10.0, safeGainDB / 40.0)
            let sqrtA2Alpha = 2.0 * sqrt(a) * alpha
            rb0 = a * ((a + 1.0) - (a - 1.0) * cosW + sqrtA2Alpha)
            rb1 = 2.0 * a * ((a - 1.0) - (a + 1.0) * cosW)
            rb2 = a * ((a + 1.0) - (a - 1.0) * cosW - sqrtA2Alpha)
            ra0 = (a + 1.0) + (a - 1.0) * cosW + sqrtA2Alpha
            ra1 = -2.0 * ((a - 1.0) + (a + 1.0) * cosW)
            ra2 = (a + 1.0) + (a - 1.0) * cosW - sqrtA2Alpha

        case .peaking:
            let a = pow(10.0, safeGainDB / 40.0)
            let safeA = max(1e-6, a)
            rb0 = 1.0 + alpha * safeA
            rb1 = -2.0 * cosW
            rb2 = 1.0 - alpha * safeA
            ra0 = 1.0 + alpha / safeA
            ra1 = -2.0 * cosW
            ra2 = 1.0 - alpha / safeA
        }

        let invA0 = 1.0 / max(1e-9, ra0)
        b0 = Float(rb0 * invA0)
        b1 = Float(rb1 * invA0)
        b2 = Float(rb2 * invA0)
        a1 = Float(ra1 * invA0)
        a2 = Float(ra2 * invA0)
    }

    /// 【业务意图】：对单采样点执行转置直接 II 型（TDF-II）双二阶滤波。
    /// 【边界条件】：发现非有限数或亚正规数立即重置状态，确保绝对不会产生爆炸信号。
    /// 【副作用】：推进内部状态寄存器 `z1`、`z2`。
    @inline(__always)
    public mutating func process(_ input: Float) -> Float {
        let y = b0 * input + z1
        z1 = b1 * input - a1 * y + z2
        z2 = b2 * input - a2 * y

        if !y.isFinite || !z1.isFinite || !z2.isFinite {
            z1 = 0.0
            z2 = 0.0
            return 0.0
        }
        if abs(z1) < 1e-24 { z1 = 0.0 }
        if abs(z2) < 1e-24 { z2 = 0.0 }
        return y
    }

    /// 【业务意图】：清空双二阶滤波延迟记忆。
    /// 【边界条件】：无限制。
    /// 【副作用】：`z1`、`z2` 归零。
    public mutating func reset() {
        z1 = 0.0
        z2 = 0.0
    }
}

/// 【职责说明】：基于 Paul Kellet 七阶经典滤波器的零分配粉红噪声（-3dB/oct）成型器。
/// 【设计模式】：有状态 DSP 滤波器（Stateful Filter）。
/// 【设计原则】：遵循单一职责原则(SRP)与零分配原则。
public struct VossPinkNoise: Sendable {
    private var b0: Float = 0.0
    private var b1: Float = 0.0
    private var b2: Float = 0.0
    private var b3: Float = 0.0
    private var b4: Float = 0.0
    private var b5: Float = 0.0
    private var b6: Float = 0.0

    /// 【业务意图】：初始化粉红噪声成形器状态。
    /// 【边界条件】：初始状态全零。
    /// 【副作用】：纯值构造，无副作用。
    public init() {}

    /// 【业务意图】：将均匀白噪声转换为近似 -3 dB/oct 的温和粉红噪声。
    /// 【边界条件】：输入范围建议 `[-1, 1]`，输出经过 0.11 倍归一化缩放防止削波。
    /// 【副作用】：更新 7 个内部滤波累加器。
    @inline(__always)
    public mutating func process(white: Float) -> Float {
        b0 = 0.99886 * b0 + white * 0.0555179
        b1 = 0.99332 * b1 + white * 0.0750759
        b2 = 0.96900 * b2 + white * 0.1538520
        b3 = 0.86650 * b3 + white * 0.3104856
        b4 = 0.55000 * b4 + white * 0.5329522
        b5 = -0.7616 * b5 - white * 0.0168980
        let pink = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + white * 0.5362) * 0.11
        b6 = white * 0.115926
        return pink
    }

    /// 【业务意图】：清零全部粉红滤波状态。
    /// 【边界条件】：无限制。
    /// 【副作用】：所有延迟状态归零。
    public mutating func reset() {
        b0 = 0.0
        b1 = 0.0
        b2 = 0.0
        b3 = 0.0
        b4 = 0.0
        b5 = 0.0
        b6 = 0.0
    }
}

/// 【职责说明】：一阶直流隔直滤波器（~18Hz 高通），消除低频积分器（棕噪、远雷）积累的直流偏置与扬声器底冲。
/// 【设计模式】：有状态 DSP 原语（Stateful DSP Primitive）。
/// 【设计原则】：遵循单一职责原则(SRP)与数值安全性原则。
public struct DCBlocker: Sendable {
    private var x1: Float = 0.0
    private var y1: Float = 0.0
    private var r: Float = 0.9975

    /// 【业务意图】：创建隔直高通滤波器。
    /// 【边界条件】：默认极点对应约 48kHz 下的 18Hz 截止频率。
    /// 【副作用】：纯值构造，无副作用。
    public init() {}

    /// 【业务意图】：按真实采样率重新计算 18Hz 隔直极点半径 `R`。
    /// 【边界条件】：`sampleRate` 钳位至最小 `8000 Hz`。
    /// 【副作用】：更新 `r`。
    public mutating func configure(sampleRate: Double, cutoffHz: Double = 18.0) {
        let safeSR = max(8_000.0, sampleRate)
        let safeCutoff = min(max(cutoffHz, 4.0), 80.0)
        r = Float(exp(-2.0 * Double.pi * safeCutoff / safeSR))
    }

    /// 【业务意图】：滤除直流与超低频漂移分量。
    /// 【边界条件】：自动清零异常非有限输出与亚正规数。
    /// 【副作用】：更新 `x1` 与 `y1`。
    @inline(__always)
    public mutating func process(_ input: Float) -> Float {
        let y = input - x1 + r * y1
        x1 = input
        y1 = abs(y) < 1e-24 || !y.isFinite ? 0.0 : y
        return y1
    }

    /// 【业务意图】：重置隔直滤波器状态。
    /// 【边界条件】：无限制。
    /// 【副作用】：`x1` 与 `y1` 归零。
    public mutating func reset() {
        x1 = 0.0
        y1 = 0.0
    }
}

/// 【职责说明】：对高频更新的控制参数（音量、声像、滤波明暗）执行逐样本平滑过渡，消除拉链噪声与阶跃爆音。
/// 【设计模式】：有状态平滑插值器（Parameter Smoother）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct SmoothParameter: Sendable {
    private var current: Float
    private var target: Float
    private var coeff: Float = 0.002

    /// 【业务意图】：以指定初始值构造平滑参数。
    /// 【边界条件】：初始状态即已稳定收敛，无初始过渡。
    /// 【副作用】：纯值构造，无副作用。
    public init(initialValue: Float = 0.0) {
        self.current = initialValue
        self.target = initialValue
    }

    /// 【业务意图】：设置时间常数（秒）与采样率以控制平滑响应速度。
    /// 【边界条件】：`timeConstantSeconds` 限制最小 `0.001s`。
    /// 【副作用】：更新内部指数步进系数。
    public mutating func configure(timeConstantSeconds: Double, sampleRate: Double) {
        let safeSR = max(8_000.0, sampleRate)
        let safeTau = max(0.001, timeConstantSeconds)
        coeff = Float(1.0 - exp(-1.0 / (safeTau * safeSR)))
    }

    /// 【业务意图】：更新平滑器的目标值。
    /// 【边界条件】：任意有限浮点均可。
    /// 【副作用】：修改 `target`。
    @inline(__always)
    public mutating func setTarget(_ value: Float) {
        if value.isFinite {
            target = value
        }
    }

    /// 【业务意图】：跳过过渡直接瞬间锁定到目标值（仅用于初始化或完全复位后）。
    /// 【边界条件】：无限制。
    /// 【副作用】：同时覆盖 `current` 与 `target`。
    public mutating func snap(to value: Float) {
        let safe = value.isFinite ? value : 0.0
        current = safe
        target = safe
    }

    /// 【业务意图】：推进一步并返回当前平滑值。
    /// 【边界条件】：差值极小时直接锁定目标，避免无穷微震。
    /// 【副作用】：更新 `current`。
    @inline(__always)
    public mutating func next() -> Float {
        let diff = target - current
        if abs(diff) < 1e-6 {
            current = target
        } else {
            current += coeff * diff
        }
        return current
    }

    /// 【业务意图】：读取当前瞬时平滑值但不推进状态。
    /// 【边界条件】：纯读。
    /// 【副作用】：无副作用。
    public var value: Float { current }
}
