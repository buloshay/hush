import Foundation

/// 【职责说明】：单声层立体声三段参数化均衡处理器（Low Shelf + Mid Peaking + High Shelf），具备平滑参数过渡与零咔哒旁路切换。
/// 【设计模式】：DSP 管道节点（In-Place Stereo DSP Node）。
/// 【设计原则】：遵循单一职责原则(SRP)与音频渲染线程零堆内存分配原则。
public struct ParametricEQProcessor: Sendable {
    private var lowL = BiquadFilter()
    private var lowR = BiquadFilter()
    private var midL = BiquadFilter()
    private var midR = BiquadFilter()
    private var highL = BiquadFilter()
    private var highR = BiquadFilter()

    private var smoothBypassMix = SmoothParameter(initialValue: 0.0)
    private var smoothLowFreq = SmoothParameter(initialValue: 120.0)
    private var smoothLowGain = SmoothParameter(initialValue: 0.0)
    private var smoothMidFreq = SmoothParameter(initialValue: 1_000.0)
    private var smoothMidGain = SmoothParameter(initialValue: 0.0)
    private var smoothMidQ = SmoothParameter(initialValue: 1.2)
    private var smoothHighFreq = SmoothParameter(initialValue: 5_000.0)
    private var smoothHighGain = SmoothParameter(initialValue: 0.0)

    private var hasConfigured = false
    private var configuredSampleRate: Double = 0.0
    private var coeffRefreshCountdown: Int = 0

    /// 【业务意图】：初始化旁路直通的三段参量均衡处理器。
    /// 【边界条件】：首次处理时按真实采样率校准平滑时间常数。
    /// 【副作用】：纯值构造，无堆分配。
    public init() {}

    /// 【业务意图】：对输入立体声缓冲原地施加三段参数均衡滤波，并处理平滑参数更新与软旁路淡切。
    /// 【边界条件】：当配置处于旁路且平滑混合权重已收束至 0 时立即跳过全部计算，降低待机能耗。
    /// 【副作用】：修改 `left`、`right` 样本并推进滤波器与平滑器状态。
    public mutating func process(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        config: ChannelEQConfig,
        channelBypassed: Bool
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }
        ensureConfigured(sampleRate: sampleRate, initialConfig: config)

        let effectivelyActive = !channelBypassed && !config.isBypassed
        smoothBypassMix.setTarget(effectivelyActive ? 1.0 : 0.0)

        if !effectivelyActive && smoothBypassMix.value < 0.0002 {
            return
        }

        smoothLowFreq.setTarget(Float(config.lowShelfFreqHz))
        smoothLowGain.setTarget(Float(config.lowShelfGainDB))
        smoothMidFreq.setTarget(Float(config.midPeakFreqHz))
        smoothMidGain.setTarget(Float(config.midPeakGainDB))
        smoothMidQ.setTarget(Float(config.midPeakQ))
        smoothHighFreq.setTarget(Float(config.highShelfFreqHz))
        smoothHighGain.setTarget(Float(config.highShelfGainDB))

        for i in 0..<frameCount {
            let lf = Double(smoothLowFreq.next())
            let lg = Double(smoothLowGain.next())
            let mf = Double(smoothMidFreq.next())
            let mg = Double(smoothMidGain.next())
            let mq = Double(smoothMidQ.next())
            let hf = Double(smoothHighFreq.next())
            let hg = Double(smoothHighGain.next())
            let wetMix = smoothBypassMix.next()

            coeffRefreshCountdown -= 1
            if coeffRefreshCountdown <= 0 {
                coeffRefreshCountdown = 32
                lowL.configure(mode: .lowShelf, frequencyHz: lf, q: 0.707, sampleRate: sampleRate, gainDB: lg)
                lowR.configure(mode: .lowShelf, frequencyHz: lf, q: 0.707, sampleRate: sampleRate, gainDB: lg)
                midL.configure(mode: .peaking, frequencyHz: mf, q: mq, sampleRate: sampleRate, gainDB: mg)
                midR.configure(mode: .peaking, frequencyHz: mf, q: mq, sampleRate: sampleRate, gainDB: mg)
                highL.configure(mode: .highShelf, frequencyHz: hf, q: 0.707, sampleRate: sampleRate, gainDB: hg)
                highR.configure(mode: .highShelf, frequencyHz: hf, q: 0.707, sampleRate: sampleRate, gainDB: hg)
            }

            let dryL = left[i].isFinite ? left[i] : 0.0
            let dryR = right[i].isFinite ? right[i] : 0.0

            let eqL = highL.process(midL.process(lowL.process(dryL)))
            let eqR = highR.process(midR.process(lowR.process(dryR)))

            left[i] = dryL + (eqL - dryL) * wetMix
            right[i] = dryR + (eqR - dryR) * wetMix
        }
    }

    /// 【业务意图】：清空六个双二阶滤波器延迟线并重置平滑态。
    /// 【边界条件】：在通道彻底停止时调用。
    /// 【副作用】：状态归零。
    public mutating func reset() {
        lowL.reset()
        lowR.reset()
        midL.reset()
        midR.reset()
        highL.reset()
        highR.reset()
        hasConfigured = false
    }

    private mutating func ensureConfigured(sampleRate: Double, initialConfig: ChannelEQConfig) {
        if !hasConfigured {
            hasConfigured = true
            configuredSampleRate = sampleRate
            smoothBypassMix.configure(timeConstantSeconds: 0.015, sampleRate: sampleRate)
            smoothLowFreq.configure(timeConstantSeconds: 0.025, sampleRate: sampleRate)
            smoothLowGain.configure(timeConstantSeconds: 0.025, sampleRate: sampleRate)
            smoothMidFreq.configure(timeConstantSeconds: 0.025, sampleRate: sampleRate)
            smoothMidGain.configure(timeConstantSeconds: 0.025, sampleRate: sampleRate)
            smoothMidQ.configure(timeConstantSeconds: 0.025, sampleRate: sampleRate)
            smoothHighFreq.configure(timeConstantSeconds: 0.025, sampleRate: sampleRate)
            smoothHighGain.configure(timeConstantSeconds: 0.025, sampleRate: sampleRate)

            smoothLowFreq.snap(to: Float(initialConfig.lowShelfFreqHz))
            smoothLowGain.snap(to: Float(initialConfig.lowShelfGainDB))
            smoothMidFreq.snap(to: Float(initialConfig.midPeakFreqHz))
            smoothMidGain.snap(to: Float(initialConfig.midPeakGainDB))
            smoothMidQ.snap(to: Float(initialConfig.midPeakQ))
            smoothHighFreq.snap(to: Float(initialConfig.highShelfFreqHz))
            smoothHighGain.snap(to: Float(initialConfig.highShelfGainDB))
            coeffRefreshCountdown = 0
        } else if abs(sampleRate - configuredSampleRate) > 1.0 {
            configuredSampleRate = sampleRate
            smoothBypassMix.configure(timeConstantSeconds: 0.015, sampleRate: sampleRate)
            smoothLowFreq.configure(timeConstantSeconds: 0.025, sampleRate: sampleRate)
            smoothLowGain.configure(timeConstantSeconds: 0.025, sampleRate: sampleRate)
            smoothMidFreq.configure(timeConstantSeconds: 0.025, sampleRate: sampleRate)
            smoothMidGain.configure(timeConstantSeconds: 0.025, sampleRate: sampleRate)
            smoothMidQ.configure(timeConstantSeconds: 0.025, sampleRate: sampleRate)
            smoothHighFreq.configure(timeConstantSeconds: 0.025, sampleRate: sampleRate)
            smoothHighGain.configure(timeConstantSeconds: 0.025, sampleRate: sampleRate)
            coeffRefreshCountdown = 0
        }
    }
}
