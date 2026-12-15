import Foundation

/// 【职责说明】：单声层立体声联动动态处理器，整合平滑软拐点压缩器（Threshold / Ratio / Attack / Release）与向下扩展噪声门。
/// 【设计模式】：DSP 管道节点（In-Place Stereo Dynamics Node）。
/// 【设计原则】：遵循单一职责原则(SRP)与音频渲染线程零分配原则。
public struct ChannelDynamicsProcessor: Sendable {
    private var envelope: Float = 0.0
    private var gainFollower: Float = 1.0
    private var smoothBypassMix = SmoothParameter(initialValue: 0.0)
    private var configuredSampleRate: Double = 0.0

    /// 【业务意图】：初始化通道动态处理器。
    /// 【边界条件】：默认包络归零、增益平滑为直通 1.0。
    /// 【副作用】：纯值构造，无堆分配。
    public init() {}

    /// 【业务意图】：对输入立体声缓冲原地施加压缩器增益衰减与可选噪声门控。
    /// 【边界条件】：支持 4dB 软拐点平滑过渡与噪声门下限（-60dB）防喘息抖动；完全旁路收束后跳过计算。
    /// 【副作用】：修改 `left`、`right` 样本并更新包络检测器状态。
    public mutating func process(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        config: ChannelDynamicsConfig,
        channelBypassed: Bool
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }
        if abs(sampleRate - configuredSampleRate) > 1.0 {
            configuredSampleRate = sampleRate
            smoothBypassMix.configure(timeConstantSeconds: 0.015, sampleRate: sampleRate)
        }

        let effectivelyActive = !channelBypassed && !config.isBypassed
        smoothBypassMix.setTarget(effectivelyActive ? 1.0 : 0.0)

        if !effectivelyActive && smoothBypassMix.value < 0.0002 {
            return
        }

        let attackSec = max(0.001, config.attackMs * 0.001)
        let releaseSec = max(0.020, config.releaseMs * 0.001)
        let attackCoeff = Float(1.0 - exp(-1.0 / (attackSec * sampleRate)))
        let releaseCoeff = Float(1.0 - exp(-1.0 / (releaseSec * sampleRate)))
        let gainFollowCoeff = Float(1.0 - exp(-1.0 / (0.005 * sampleRate)))

        let compThreshDB = Float(config.compressorThresholdDB)
        let ratio = Float(max(1.0, config.compressorRatio))
        let kneeDB: Float = 4.0
        let halfKnee = kneeDB * 0.5
        let slope = 1.0 - (1.0 / ratio)

        let gateEnabled = config.gateEnabled
        let gateThreshDB = Float(config.gateThresholdDB)

        for i in 0..<frameCount {
            let dryL = left[i].isFinite ? left[i] : 0.0
            let dryR = right[i].isFinite ? right[i] : 0.0

            let detector = max(abs(dryL), abs(dryR))
            if detector > envelope {
                envelope += attackCoeff * (detector - envelope)
            } else {
                envelope += releaseCoeff * (detector - envelope)
            }
            if envelope < 1e-24 || !envelope.isFinite {
                envelope = 0.0
            }

            let levelDB: Float = envelope > 1e-6 ? 20.0 * log10(envelope) : -120.0
            var targetGainDB: Float = 0.0

            // 1. 软拐点压缩增益计算
            let overshoot = levelDB - compThreshDB
            if overshoot <= -halfKnee {
                targetGainDB = 0.0
            } else if overshoot >= halfKnee {
                targetGainDB = -slope * overshoot
            } else {
                let x = overshoot + halfKnee
                targetGainDB = -slope * (x * x) / (2.0 * kneeDB)
            }

            // 2. 平滑向下扩展噪声门（避免硬削波切断余音）
            if gateEnabled && levelDB < gateThreshDB {
                let deficit = gateThreshDB - levelDB
                // 4:1 向下扩展衰减，最大压低 48 dB
                let gateAttenDB = min(48.0, deficit * 3.0)
                targetGainDB -= gateAttenDB
            }

            let linearTarget = pow(10.0, targetGainDB / 20.0)
            gainFollower += gainFollowCoeff * (linearTarget - gainFollower)
            let wetMix = smoothBypassMix.next()
            let appliedGain = 1.0 + (gainFollower - 1.0) * wetMix

            left[i] = dryL * appliedGain
            right[i] = dryR * appliedGain
        }
    }

    /// 【业务意图】：清空检测器包络与增益跟随状态。
    /// 【边界条件】：无特殊限制。
    /// 【副作用】：状态归零。
    public mutating func reset() {
        envelope = 0.0
        gainFollower = 1.0
    }
}
