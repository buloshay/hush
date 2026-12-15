import Foundation

/// 【职责说明】：仅暴露音频引擎启停控制能力，供只需要播放/暂停按钮的调用方使用。
/// 【设计模式】：接口隔离控制契约（Segregated Control Interface）。
/// 【设计原则】：遵循接口隔离原则(ISP)，避免简单播放控制器依赖复杂的混音或淡出方法。
public protocol AudioPlaybackControlling: Sendable {
    /// 【业务意图】：预热并启动程序化音频合成引擎。
    /// 【边界条件】：已在播放态时应幂等返回；系统会话拒绝时抛出 `HushError.audioEngineUnavailable`。
    /// 【副作用】：迁移引擎状态并准备底层音频会话。
    func start() async throws

    /// 【业务意图】：暂停当前音频输出但保留声层拓扑快照。
    /// 【边界条件】：仅在播放或淡出态有效，其余状态安全忽略。
    /// 【副作用】：更新引擎生命周期状态至 `.paused`。
    func pause() async

    /// 【业务意图】：完全停止音频合成并释放运行态资源。
    /// 【边界条件】：在任意状态均可安全调用并回到 `.idle`。
    /// 【副作用】：重置运行态并通知会话管理器按需释权。
    func stop() async
}

/// 【职责说明】：仅暴露声景装载、单层调节与主音量控制能力，供声景工作室混音台使用。
/// 【设计模式】：接口隔离控制契约（Segregated Mixing Interface）。
/// 【设计原则】：遵循接口隔离原则(ISP)与单一职责原则(SRP)。
public protocol SoundLayerMixing: Sendable {
    /// 【业务意图】：将指定声景中的全部声层同步到音频引擎混音图。
    /// 【边界条件】：空声层数组合法，表示清空当前活动声层。
    /// 【副作用】：更新引擎持有的声层配置集合及快照计数。
    func applyLayers(_ layers: [SoundLayer]) async

    /// 【业务意图】：调整全局主输出音量增益。
    /// 【边界条件】：输入值会被裁剪到 `0.0...1.0`。
    /// 【副作用】：更新引擎主音量并推送最新快照。
    func setMasterVolume(_ volume: Double) async
}

/// 【职责说明】：仅暴露定时平滑淡出控制能力，供专注计时器与睡眠定时器模块使用。
/// 【设计模式】：接口隔离控制契约（Segregated Fade Interface）。
/// 【设计原则】：遵循接口隔离原则(ISP)与迪米特法则(LoD)，计时模块无需了解多声层参数结构。
public protocol AudioFadeControlling: Sendable {
    /// 【业务意图】：在指定秒数内执行渐弱淡出并最终停止引擎。
    /// 【边界条件】：当 `durationSeconds <= 0` 时应立即停止；处于非播放态时安全忽略。
    /// 【副作用】：将状态迁移为 `.fadingOut`，完成后进入 `.idle`。
    func fadeOutAndStop(durationSeconds: Int) async
}

/// 【职责说明】：提供音频引擎当前状态快照读取与状态流订阅能力。
/// 【设计模式】：观察者模式（Observer Pattern）状态发布端。
/// 【设计原则】：遵循接口隔离原则(ISP)与单向数据流原则。
public protocol AudioEngineObserving: Sendable {
    /// 【业务意图】：异步获取引擎当前瞬时运行快照。
    /// 【边界条件】：无副作用，始终返回有效 `AudioEngineSnapshot`。
    /// 【副作用】：无外部副作用。
    func currentSnapshot() async -> AudioEngineSnapshot

    /// 【业务意图】：订阅引擎快照变更异步流。
    /// 【边界条件】：订阅创建后立即收到当前最新快照，任务取消时自动清理。
    /// 【副作用】：在引擎内部注册监听流句柄。
    func snapshotStream() async -> AsyncStream<AudioEngineSnapshot>
}

/// 【职责说明】：提供程序化提示音效播放能力，供专注完成提示等短事件使用，零版权音频依赖。
/// 【设计模式】：接口隔离控制契约（Segregated Cue Interface）。
/// 【设计原则】：遵循接口隔离原则(ISP)，提供默认空实现以保持既有测试替身兼容性。
public protocol AudioCuePlaying: Sendable {
    /// 【业务意图】：触发一段程序化合成的专注完成钵铃提示音。
    /// 【边界条件】：可在引擎播放或待机任意状态下安全调用，不破坏现有环境声混音配置。
    /// 【副作用】：触发短时声学提示波形输出。
    func playCompletionChime() async
}

public extension AudioCuePlaying {
    /// 【业务意图】：为早先骨架及极简测试替身提供默认无操作兼容实现。
    /// 【边界条件】：无副作用。
    /// 【副作用】：无副作用。
    func playCompletionChime() async {}
}

/// 【职责说明】：暴露全局混响总线（Schroeder Reverb）与高级 DSP 参数下发能力。
/// 【设计模式】：接口隔离控制契约（Segregated DSP Control Interface）。
/// 【设计原则】：遵循接口隔离原则(ISP)与向后兼容原则，提供默认空实现避免破坏极简测试桩。
public protocol AudioDSPControlling: Sendable {
    /// 【业务意图】：实时下发并同步全局 Schroeder 混响总线参数。
    /// 【边界条件】：参数经安全区间校验；关闭时平滑清零混响湿声混合并允许自然尾音衰减。
    /// 【副作用】：更新混响处理器参数快照。
    func setReverbConfig(_ config: ReverbBusConfig) async
}

public extension AudioDSPControlling {
    /// 【业务意图】：为既有极简音频测试替身提供默认无操作实现。
    /// 【边界条件】：无副作用。
    /// 【副作用】：无副作用。
    func setReverbConfig(_ config: ReverbBusConfig) async {}
}

/// 【职责说明】：暴露程序化节拍器总线启停、配置下发与实时节拍遥测查询能力，可与声景并存叠听。
/// 【设计模式】：接口隔离控制契约（Segregated Metronome Control Interface）。
/// 【设计原则】：遵循接口隔离原则(ISP)与向后兼容原则，提供默认空实现避免破坏既有极简测试替身。
public protocol AudioMetronomeControlling: Sendable {
    /// 【业务意图】：实时下发并同步节拍器速度、拍号、细分、音色与 Ducking 策略配置。
    /// 【边界条件】：可在节拍器运行前后任意时刻调用，立即无爆音生效。
    /// 【副作用】：更新内核节拍总线状态。
    func applyMetronomeConfig(_ config: MetronomeKernelConfig) async

    /// 【业务意图】：启动独立节拍器总线（若主声景空闲，则以静音环境声门控安全拉起音频输出图）。
    /// 【边界条件】：幂等启动，不影响正在播放中的环境声景。
    /// 【副作用】：激活音频会话与节拍时钟渲染。
    func startMetronome() async throws

    /// 【业务意图】：平滑停止节拍器总线（若主声景未在播放则礼貌回收渲染图）。
    /// 【边界条件】：声景正处于播放态时仅关闭节拍脉冲，绝不中断声景。
    /// 【副作用】：停止节拍总线并按需释权。
    func stopMetronome() async

    /// 【业务意图】：非阻塞同步查询音频线程最新一次落拍遥测快照。
    /// 【边界条件】：纯值拷贝。
    /// 【副作用】：无副作用。
    nonisolated func latestMetronomeTelemetry() -> MetronomeBeatTelemetry
}

public extension AudioMetronomeControlling {
    func applyMetronomeConfig(_ config: MetronomeKernelConfig) async {}
    func startMetronome() async throws {}
    func stopMetronome() async {}
    nonisolated func latestMetronomeTelemetry() -> MetronomeBeatTelemetry { .initial }
}

/// 【职责说明】：暴露实时混音 PCM 抽头开关与手写 FFT 频谱帧捕获能力，供高级可视化套件消费。
/// 【设计模式】：接口隔离观测契约（Segregated Spectrum Provider Interface）。
/// 【设计原则】：遵循接口隔离原则(ISP)与按需节能原则。
public protocol AudioSpectrumProviding: Sendable {
    /// 【业务意图】：按需启停底层混音 PCM 采样抽头；离开可视化或进入后台时必须关闭以零耗能。
    /// 【边界条件】：幂等切换。
    /// 【副作用】：启用或关闭环形采样缓冲写入。
    func setSpectrumAnalysisEnabled(_ enabled: Bool) async

    /// 【业务意图】：提取当前最新立体声混音波形与手写 Radix-2 FFT 频谱快照。
    /// 【边界条件】：非阻塞同步返回；抽头禁用时返回 `.silent`。
    /// 【副作用】：消费端平滑包络更新。
    nonisolated func captureSpectrumFrame(bandCount: Int) -> AudioSpectrumFrame
}

public extension AudioSpectrumProviding {
    func setSpectrumAnalysisEnabled(_ enabled: Bool) async {}
    nonisolated func captureSpectrumFrame(bandCount: Int) -> AudioSpectrumFrame { .silent }
}

/// 【职责说明】：组合完整程序化音频引擎能力的总协议，由引擎实例实现并交由依赖注入容器分发。
/// 【设计模式】：聚合门面协议（Composed Facade Protocol）。
/// 【设计原则】：遵循依赖倒置原则(DIP)，具体业务模块可仅接收所需的子协议切片。
public protocol AudioEngineControlling:
    AudioPlaybackControlling,
    SoundLayerMixing,
    AudioFadeControlling,
    AudioEngineObserving,
    AudioCuePlaying,
    AudioDSPControlling,
    AudioMetronomeControlling,
    AudioSpectrumProviding {}
