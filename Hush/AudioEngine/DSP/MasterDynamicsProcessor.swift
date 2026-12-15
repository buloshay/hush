import Foundation

/// 【职责说明】：主总线立体声动态保护器（隔直滤波 + 立体声联动软拐点压缩 + tanh 软饱和限幅），确保多声层同时开启自然混叠而不削波爆音。
/// 【设计模式】：DSP 管道处理器（Audio Bus Dynamics Processor）。
/// 【设计原则】：遵循单一职责原则(SRP)与零堆分配实时线程安全原则。
public struct MasterDynamicsProcessor: Sendable {
    private var dcLeft = DCBlocker()
    private var dcRight = DCBlocker()

    private var envelope: Float = 0.0
    private var attackCoeff: Float = 0.005
    private var releaseCoeff: Float = 0.0002
    private var configuredSampleRate: Double = 0.0

    /// 【业务意图】：初始化主输出动态处理器。
    /// 【边界条件】：在首次渲染或采样率变动时自动重算时间常数。
    /// 【副作用】：纯值构造，无副作用。
    public init() {
        configure(sampleRate: 48_000.0)
    }

    /// 【业务意图】：按目标采样率刷新隔直频率与压缩器包络响应时间常数（8ms Attack / 120ms Release）。
    /// 【边界条件】：当采样率未发生变化时直接返回，避免冗余指数计算。
    /// 【副作用】：更新 `dcLeft`、`dcRight` 与包络系数。
    public mutating func configure(sampleRate: Double) {
        let safeSR = max(8_000.0, sampleRate)
        guard abs(safeSR - configuredSampleRate) > 1.0 else { return }
        configuredSampleRate = safeSR

        dcLeft.configure(sampleRate: safeSR, cutoffHz: 18.0)
        dcRight.configure(sampleRate: safeSR, cutoffHz: 18.0)

        attackCoeff = Float(1.0 - exp(-1.0 / (0.008 * safeSR)))
        releaseCoeff = Float(1.0 - exp(-1.0 / (0.120 * safeSR)))
    }

    /// 【业务意图】：对主混音输出缓冲逐帧执行隔直、立体声联动压缩与软饱和限幅，防止多轨叠加削波。
    /// 【边界条件】：严格保证输出样本为有限值且绝对值不超过 `0.98`，不会在任意叠加场景产生数字削波爆音。
    /// 【副作用】：原地修改 `left` 与 `right` 样本缓冲，并更新包络检测状态。
    public mutating func process(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double
    ) {
        guard frameCount > 0 else { return }
        configure(sampleRate: sampleRate)

        // -8 dBFS 触发软拐点温和压缩，保留呼吸感并防止 9 轨叠加过载
        let threshold: Float = 0.398
        let softDriveThreshold: Float = 0.78

        for i in 0..<frameCount {
            var l = dcLeft.process(left[i].isFinite ? left[i] : 0.0)
            var r = dcRight.process(right[i].isFinite ? right[i] : 0.0)

            let peak = max(abs(l), abs(r))
            if peak > envelope {
                envelope += attackCoeff * (peak - envelope)
            } else {
                envelope += releaseCoeff * (peak - envelope)
            }

            var gain: Float = 1.0
            if envelope > threshold {
                // 3:1 温和压限增益折算
                let excess = envelope - threshold
                let targetLevel = threshold + excess / 3.0
                gain = targetLevel / max(envelope, 1e-6)
            }

            l *= gain
            r *= gain

            l = Self.softLimit(l, kneeStart: softDriveThreshold)
            r = Self.softLimit(r, kneeStart: softDriveThreshold)

            left[i] = l
            right[i] = r
        }
    }

    /// 【业务意图】：清零动态处理器包络与隔直记忆状态。
    /// 【边界条件】：在引擎完全停止时调用。
    /// 【副作用】：状态归零。
    public mutating func reset() {
        dcLeft.reset()
        dcRight.reset()
        envelope = 0.0
    }

    /// 【业务意图】：对超出拐点的瞬态峰值应用双曲正切（tanh）软饱和限制，将输出绝对安全收束在 `[-0.98, 0.98]`。
    /// 【边界条件】：低于拐点时完全线性直通，不损失低电平音质；非有限值归零。
    /// 【副作用】：纯数值映射，无副作用。
    @inline(__always)
    private static func softLimit(_ sample: Float, kneeStart: Float) -> Float {
        guard sample.isFinite else { return 0.0 }
        let absSample = abs(sample)
        guard absSample > kneeStart else { return sample }

        let sign: Float = sample >= 0.0 ? 1.0 : -1.0
        let excess = absSample - kneeStart
        let compressed = kneeStart + 0.17 * tanh(excess / 0.25)
        return sign * min(compressed, 0.98)
    }
}
