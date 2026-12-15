import Foundation

/// 【职责说明】：单声层完整 DSP 效果链宿主，在控制线程随生成器同步预分配并由混音内核接管所有权，在音频线程按「参量 EQ -> 压缩/门 -> 双耳空间化」零分配串联运行。
/// 【设计模式】：责任链模式（Chain of Responsibility / Audio Processing Pipeline）。
/// 【设计原则】：遵循单一职责原则(SRP)与实时音频线程无锁、零堆分配原则。
public final class ChannelDSPChain {
    private var eqProcessor = ParametricEQProcessor()
    private var dynamicsProcessor = ChannelDynamicsProcessor()
    private let spatializer = BinauralSpatializerProcessor()

    /// 【业务意图】：在控制线程初始化一套独立的通道 DSP 处理链实例。
    /// 【边界条件】：禁止在音频渲染回调函数内调用此构造函数。
    /// 【副作用】：一次性预分配内部小型固定空间延迟缓冲。
    public init() {}

    /// 【业务意图】：对当前声层立体声缓冲原地串联执行「参量均衡 -> 动态压缩/门 -> 双耳空间化」。
    /// 【边界条件】：若所有模块与总旁路均为直通且已平滑收束，则接近零 CPU 开销。
    /// 【副作用】：原地修改 `left`、`right` 样本并推进链内全部滤波器与平滑器状态。
    public func process(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        config: ChannelDSPConfig
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }

        eqProcessor.process(
            left: left,
            right: right,
            frameCount: frameCount,
            sampleRate: sampleRate,
            config: config.eq,
            channelBypassed: config.isBypassed
        )

        dynamicsProcessor.process(
            left: left,
            right: right,
            frameCount: frameCount,
            sampleRate: sampleRate,
            config: config.dynamics,
            channelBypassed: config.isBypassed
        )

        spatializer.process(
            left: left,
            right: right,
            frameCount: frameCount,
            sampleRate: sampleRate,
            config: config.spatial,
            channelBypassed: config.isBypassed
        )
    }

    /// 【业务意图】：清空效果链全部模块的历史延迟线状态。
    /// 【边界条件】：无特殊限制。
    /// 【副作用】：状态归零。
    public func reset() {
        eqProcessor.reset()
        dynamicsProcessor.reset()
        spatializer.reset()
    }
}
