import Foundation

/// 【职责说明】：表示程序化音频引擎当前所处的生命周期阶段，用于驱动状态机流转与 UI 遥测展示。
/// 【设计模式】：状态模式（State Pattern）的枚举状态标识。
/// 【设计原则】：遵循单一职责原则(SRP)与值语义并发安全原则(`Sendable`)。
public enum AudioEngineLifecycleState: String, Sendable, Equatable, CaseIterable {
    /// 空闲待机（未挂载节点或已完全停止）
    case idle
    /// 正在初始化音频会话与渲染节点图
    case preparing
    /// 正在实时程序化合成并输出音频
    case playing
    /// 已暂停合成（保留当前声层拓扑结构）
    case paused
    /// 正在执行定时平滑淡出
    case fadingOut
    /// 被系统电话或外部会话打断
    case interrupted

    /// 【业务意图】：提供用于仪器状态铭牌展示的中文状态文本。
    /// 【边界条件】：覆盖所有枚举分支。
    /// 【副作用】：纯计算属性，无副作用。
    public var displayTitle: String {
        switch self {
        case .idle:
            return "待机"
        case .preparing:
            return "预热中"
        case .playing:
            return "合成中"
        case .paused:
            return "已暂停"
        case .fadingOut:
            return "淡出中"
        case .interrupted:
            return "已中断"
        }
    }
}

/// 【职责说明】：封装某一时刻音频引擎对外发布的只读运行遥测快照。
/// 【设计模式】：快照值对象（Snapshot Value Object）。
/// 【设计原则】：遵循迪米特法则(LoD)与不可变性原则，UI 层无需窥探引擎内部节点图结构。
public struct AudioEngineSnapshot: Sendable, Equatable {
    /// 引擎当前生命周期状态
    public let state: AudioEngineLifecycleState
    /// 主输出增益（0.0 ~ 1.0）
    public let masterVolume: Double
    /// 当前挂载的激活声层数量
    public let activeLayerCount: Int
    /// 目标采样率（Hz）
    public let sampleRate: Double

    /// 【业务意图】：提供初始空载引擎快照，供首次启动前占位展示。
    /// 【边界条件】：采样率默认为标准 48000 Hz。
    /// 【副作用】：静态只读常量，无副作用。
    public static let initial = AudioEngineSnapshot(
        state: .idle,
        masterVolume: 0.85,
        activeLayerCount: 0,
        sampleRate: 48_000
    )

    /// 【业务意图】：构建合法区间内的音频引擎运行快照。
    /// 【边界条件】：`masterVolume` 裁剪到 `0.0...1.0`，`activeLayerCount` 最小为 `0`，`sampleRate` 最小为 `8000`。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        state: AudioEngineLifecycleState,
        masterVolume: Double,
        activeLayerCount: Int,
        sampleRate: Double = 48_000
    ) {
        self.state = state
        self.masterVolume = min(max(masterVolume, 0.0), 1.0)
        self.activeLayerCount = max(0, activeLayerCount)
        self.sampleRate = max(8_000, sampleRate)
    }
}
