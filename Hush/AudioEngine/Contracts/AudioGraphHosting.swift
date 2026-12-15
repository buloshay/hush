import Foundation

/// 【职责说明】：抽象底层音频输出宿主（生产环境为 `AVAudioEngine` + `AVAudioSourceNode`，测试环境为无硬件头节点桩）。
/// 【设计模式】：适配器/桥接抽象（Adapter / Bridge）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与里氏替换原则(LSP)，使 `ProceduralAudioEngine` 状态机可在无声卡环境完整单测。
public protocol AudioGraphHosting: Sendable {
    /// 当前音频输出硬件或宿主节点的采样率（Hz）
    var currentSampleRate: Double { get }

    /// 【业务意图】：装配并启动音频输出图，将 `AudioMixerKernel` 绑定到实时音频渲染回调。
    /// 【边界条件】：若宿主启动失败或硬件格式异常应抛出 `HushError.audioEngineUnavailable`。
    /// 【副作用】：向系统音频引擎注册输入源节点并启动硬件渲染线程。
    func start(renderKernel: AudioMixerKernel) throws

    /// 【业务意图】：暂停音频输出图渲染，保留节点图以便快速恢复。
    /// 【边界条件】：在未启动状态下调用应幂等安全返回。
    /// 【副作用】：挂起底层硬件输出循环。
    func pause()

    /// 【业务意图】：停止并拆解音频输出图，解除源节点挂载。
    /// 【边界条件】：在任意状态下调用均可安全复位。
    /// 【副作用】：停止音频渲染线程并释放源节点引用。
    func stop()

    /// 【业务意图】：订阅底层硬件配置变更事件（例如插拔外设导致的采样率变化）。
    /// 【边界条件】：测试桩可返回立即结束或受控流。
    /// 【副作用】：注册 `AVAudioEngineConfigurationChange` 监听。
    func configurationChangeStream() -> AsyncStream<Void>
}
