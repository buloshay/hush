import Foundation

/// 【职责说明】：单声层双耳空间化处理器，融合基于 HRTF 声学原理的双耳时间差（ITD）、对侧头影低通滚降（ILD）、Mid/Side 宽度矩阵及双耳全通去相关。
/// 【设计模式】：零运行时分配固定环形延迟线控制器（Fixed-Ring Spatializer）。
/// 【设计原则】：遵循单一职责原则(SRP)与实时音频线程零堆分配原则，所有延迟缓冲均在初始化时一次性分配。
public final class BinauralSpatializerProcessor {
    private static let itdCapacity = 256
    private static let allpassCapL1 = 47
    private static let allpassCapL2 = 113
    private static let allpassCapR1 = 61
    private static let allpassCapR2 = 137

    private var itdRingLeft: ContiguousArray<Float>
    private var itdRingRight: ContiguousArray<Float>
    private var itdWriteIndex: Int = 0

    // 互质长度 Schroeder 全通去相关延迟线（左右耳结构非对称）
    private var apBufL1: ContiguousArray<Float>
    private var apBufL2: ContiguousArray<Float>
    private var apBufR1: ContiguousArray<Float>
    private var apBufR2: ContiguousArray<Float>
    private var apIdxL1 = 0
    private var apIdxL2 = 0
    private var apIdxR1 = 0
    private var apIdxR2 = 0

    // 对侧耳头影物理低通遮蔽滤波器
    private var contraShadowL = OnePoleFilter()
    private var contraShadowR = OnePoleFilter()

    private var smoothBypassMix = SmoothParameter(initialValue: 0.0)
    private var smoothAzimuth = SmoothParameter(initialValue: 0.0)
    private var smoothWidth = SmoothParameter(initialValue: 1.0)
    private var smoothDecorrelation = SmoothParameter(initialValue: 0.35)
    private var hasConfigured = false
    private var configuredSampleRate: Double = 0.0

    /// 【业务意图】：预分配全部固定尺寸延迟环形缓冲，保证音频线程全程零堆内存分配。
    /// 【边界条件】：所有数组容量固定，支持最高 `192 kHz` 下的 0.65ms 最大 ITD。
    /// 【副作用】：控制线程执行一次性定长小数组分配（< 4KB）。
    public init() {
        self.itdRingLeft = ContiguousArray(repeating: 0.0, count: Self.itdCapacity)
        self.itdRingRight = ContiguousArray(repeating: 0.0, count: Self.itdCapacity)
        self.apBufL1 = ContiguousArray(repeating: 0.0, count: Self.allpassCapL1)
        self.apBufL2 = ContiguousArray(repeating: 0.0, count: Self.allpassCapL2)
        self.apBufR1 = ContiguousArray(repeating: 0.0, count: Self.allpassCapR1)
        self.apBufR2 = ContiguousArray(repeating: 0.0, count: Self.allpassCapR2)
    }

    /// 【业务意图】：对立体声输入施加方位角 ITD/ILD 空间定位、声场宽度调节及双耳去相关。
    /// 【边界条件】：支持纯单声道输入经空间化后在耳机端生成真实立体纵深；旁路状态平滑过渡后自动跳过。
    /// 【副作用】：原地改写 `left`、`right` 样本并推进延迟环状态。
    public func process(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        config: ChannelSpatialConfig,
        channelBypassed: Bool
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }
        ensureConfigured(sampleRate: sampleRate, initial: config)

        let effectivelyActive = !channelBypassed && !config.isBypassed
        smoothBypassMix.setTarget(effectivelyActive ? 1.0 : 0.0)

        if !effectivelyActive && smoothBypassMix.value < 0.0002 {
            return
        }

        smoothAzimuth.setTarget(Float(config.azimuth))
        smoothWidth.setTarget(Float(config.stereoWidth))
        smoothDecorrelation.setTarget(Float(config.binauralDecorrelation))

        // 最大人耳间距约 0.65ms 声程延迟
        let maxITDSamples = min(Double(Self.itdCapacity - 4), 0.00065 * sampleRate)

        for i in 0..<frameCount {
            let dryL = left[i].isFinite ? left[i] : 0.0
            let dryR = right[i].isFinite ? right[i] : 0.0

            let az = smoothAzimuth.next()
            let width = smoothWidth.next()
            let decorr = smoothDecorrelation.next()
            let wetMix = smoothBypassMix.next()

            // 1. Mid / Side 声场宽度矩阵
            let mid = (dryL + dryR) * 0.5
            let side = (dryL - dryR) * 0.5 * width
            var sL = mid + side
            var sR = mid - side

            // 2. 双耳互质 Schroeder 全通去相关（在宽度 > 0 时将单/立体声分散为宽广耳道空间）
            if decorr > 0.001 {
                let apFeedbackL = 0.42 * decorr
                let apFeedbackR = -0.42 * decorr
                let dL = Self.processAllpass(&apBufL1, index: &apIdxL1, input: sL, feedback: apFeedbackL)
                let dL2 = Self.processAllpass(&apBufL2, index: &apIdxL2, input: dL, feedback: apFeedbackL * 0.7)
                let dR = Self.processAllpass(&apBufR1, index: &apIdxR1, input: sR, feedback: apFeedbackR)
                let dR2 = Self.processAllpass(&apBufR2, index: &apIdxR2, input: dR, feedback: apFeedbackR * 0.7)
                sL = sL + (dL2 - sL) * decorr
                sR = sR + (dR2 - sR) * decorr
            }

            // 3. 写入 ITD 环形延迟线
            itdRingLeft[itdWriteIndex] = sL
            itdRingRight[itdWriteIndex] = sR

            // 4. HRTF 近似方位定位：偏右 (az > 0) 则左耳产生 ITD 延时 + 头影衰减滤波，右耳获得轻微同侧增益
            let delaySamplesL = az > 0 ? Double(az) * maxITDSamples : 0.0
            let delaySamplesR = az < 0 ? Double(-az) * maxITDSamples : 0.0

            let delayedL = readInterpolated(ring: itdRingLeft, writeIndex: itdWriteIndex, delaySamples: delaySamplesL)
            let delayedR = readInterpolated(ring: itdRingRight, writeIndex: itdWriteIndex, delaySamples: delaySamplesR)

            itdWriteIndex = (itdWriteIndex + 1) % Self.itdCapacity

            // 对侧耳高频头影遮蔽（越向一侧偏，对侧高频略微柔暗，模拟头部衍射物理效果）
            let shadowedL = contraShadowL.processLowPass(delayedL)
            let shadowedR = contraShadowR.processLowPass(delayedR)
            let shadowBlendL = max(0.0, az) * 0.72
            let shadowBlendR = max(0.0, -az) * 0.72

            let shapedL = delayedL + (shadowedL - delayedL) * shadowBlendL
            let shapedR = delayedR + (shadowedR - delayedR) * shadowBlendR

            // ILD 两耳声级差（最大对侧衰减约 -7.5dB，同侧温和提升 +1.5dB）
            let ildGainL: Float = az >= 0 ? max(0.42, 1.0 - az * 0.58) : (1.0 + (-az) * 0.18)
            let ildGainR: Float = az <= 0 ? max(0.42, 1.0 + az * 0.58) : (1.0 + az * 0.18)

            let spatialL = shapedL * ildGainL
            let spatialR = shapedR * ildGainR

            left[i] = dryL + (spatialL - dryL) * wetMix
            right[i] = dryR + (spatialR - dryR) * wetMix
        }
    }

    /// 【业务意图】：清零全部环形延迟与头影滤波器延迟状态。
    /// 【边界条件】：不释放已分配缓冲容量。
    /// 【副作用】：缓冲归零。
    public func reset() {
        for idx in 0..<Self.itdCapacity {
            itdRingLeft[idx] = 0.0
            itdRingRight[idx] = 0.0
        }
        for idx in 0..<apBufL1.count { apBufL1[idx] = 0.0 }
        for idx in 0..<apBufL2.count { apBufL2[idx] = 0.0 }
        for idx in 0..<apBufR1.count { apBufR1[idx] = 0.0 }
        for idx in 0..<apBufR2.count { apBufR2[idx] = 0.0 }
        contraShadowL.reset()
        contraShadowR.reset()
        hasConfigured = false
    }

    // MARK: - 内部声学辅助

    private func ensureConfigured(sampleRate: Double, initial: ChannelSpatialConfig) {
        if !hasConfigured {
            hasConfigured = true
            configuredSampleRate = sampleRate
            smoothBypassMix.configure(timeConstantSeconds: 0.015, sampleRate: sampleRate)
            smoothAzimuth.configure(timeConstantSeconds: 0.025, sampleRate: sampleRate)
            smoothWidth.configure(timeConstantSeconds: 0.025, sampleRate: sampleRate)
            smoothDecorrelation.configure(timeConstantSeconds: 0.025, sampleRate: sampleRate)
            smoothAzimuth.snap(to: Float(initial.azimuth))
            smoothWidth.snap(to: Float(initial.stereoWidth))
            smoothDecorrelation.snap(to: Float(initial.binauralDecorrelation))
            contraShadowL.setCutoff(frequencyHz: 2_100.0, sampleRate: sampleRate)
            contraShadowR.setCutoff(frequencyHz: 2_100.0, sampleRate: sampleRate)
        } else if abs(sampleRate - configuredSampleRate) > 1.0 {
            configuredSampleRate = sampleRate
            smoothBypassMix.configure(timeConstantSeconds: 0.015, sampleRate: sampleRate)
            smoothAzimuth.configure(timeConstantSeconds: 0.025, sampleRate: sampleRate)
            smoothWidth.configure(timeConstantSeconds: 0.025, sampleRate: sampleRate)
            smoothDecorrelation.configure(timeConstantSeconds: 0.025, sampleRate: sampleRate)
            contraShadowL.setCutoff(frequencyHz: 2_100.0, sampleRate: sampleRate)
            contraShadowR.setCutoff(frequencyHz: 2_100.0, sampleRate: sampleRate)
        }
    }

    @inline(__always)
    private func readInterpolated(ring: ContiguousArray<Float>, writeIndex: Int, delaySamples: Double) -> Float {
        let clamped = max(0.0, min(Double(Self.itdCapacity - 2), delaySamples))
        let intDelay = Int(clamped)
        let frac = Float(clamped - Double(intDelay))
        let idx0 = (writeIndex - intDelay + Self.itdCapacity) % Self.itdCapacity
        let idx1 = (idx0 - 1 + Self.itdCapacity) % Self.itdCapacity
        return ring[idx0] + frac * (ring[idx1] - ring[idx0])
    }

    @inline(__always)
    private static func processAllpass(
        _ buffer: inout ContiguousArray<Float>,
        index: inout Int,
        input: Float,
        feedback: Float
    ) -> Float {
        let delayed = buffer[index]
        let v = input - feedback * delayed
        buffer[index] = (abs(v) < 1e-24 || !v.isFinite) ? 0.0 : v
        index = (index + 1) % buffer.count
        let out = delayed + feedback * v
        return out.isFinite ? out : 0.0
    }
}
