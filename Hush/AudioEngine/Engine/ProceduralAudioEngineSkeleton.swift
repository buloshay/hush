import Foundation

/// 【职责说明】：第 1 步工程骨架的程序化音频引擎实现，负责维护状态机流转、图层拓扑快照与观察流推送，暂不执行真实 DSP 音频渲染。
/// 【设计模式】：状态模式（State）+ 观察者模式（Observer）+ 依赖注入（DI）。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)，通过注入 `AudioSessionManaging` 与 `SoundSynthesizerRegistry` 保持可测试性。
public actor ProceduralAudioEngineSkeleton: AudioEngineControlling {
    private let sessionManager: AudioSessionManaging
    private let registry: SoundSynthesizerRegistry

    private var lifecycleState: AudioEngineLifecycleState = .idle
    private var masterVolume: Double = 0.85
    private var activeLayers: [SoundLayer] = []
    private var sampleRate: Double = 48_000
    private var snapshotContinuations: [UUID: AsyncStream<AudioEngineSnapshot>.Continuation] = [:]

    /// 【业务意图】：构建程序化音频引擎骨架，挂载音频会话管理器与策略注册表。
    /// 【边界条件】：默认处于 `.idle` 待机状态，不抢占系统音频会话。
    /// 【副作用】：仅初始化内存状态，不启动任何音频线程。
    public init(
        sessionManager: AudioSessionManaging,
        registry: SoundSynthesizerRegistry
    ) {
        self.sessionManager = sessionManager
        self.registry = registry
    }

    /// 【业务意图】：执行引擎启动占位流转（准备会话并将生命周期切换为 `.playing`）。
    /// 【边界条件】：若当前已在 `.playing` 状态则幂等返回；若依赖的策略未注册或会话失败则回滚至 `.idle` 并抛错。
    /// 【副作用】：调用 `sessionManager.configureForAmbientPlayback()` 并广播状态快照。
    public func start() async throws {
        guard lifecycleState != .playing else { return }

        transition(to: .preparing)
        do {
            let registered = await registry.registeredKinds()
            guard !registered.isEmpty else {
                transition(to: .idle)
                throw HushError.audioEngineUnavailable("未注册任何程序化声源合成策略")
            }
            try sessionManager.configureForAmbientPlayback()
            transition(to: .playing)
        } catch let hushError as HushError {
            transition(to: .idle)
            throw hushError
        } catch {
            transition(to: .idle)
            throw HushError.audioEngineUnavailable(error.localizedDescription)
        }
    }

    /// 【业务意图】：暂停音频合成状态流转，保留已装载声层参数。
    /// 【边界条件】：仅在 `.playing` 或 `.fadingOut` 时切换至 `.paused`，其余状态忽略。
    /// 【副作用】：更新状态机并推送最新快照。
    public func pause() async {
        guard lifecycleState == .playing || lifecycleState == .fadingOut else { return }
        transition(to: .paused)
    }

    /// 【业务意图】：停止引擎并将生命周期状态恢复至 `.idle`。
    /// 【边界条件】：在任意状态均可安全调用；释放音频会话失败时仍保证状态回退至 `.idle`。
    /// 【副作用】：尝试停用系统音频会话并广播快照。
    public func stop() async {
        try? sessionManager.deactivateIfNeeded()
        transition(to: .idle)
    }

    /// 【业务意图】：同步最新声景混音图层配置到引擎骨架中，为第 2 步连接 `AVAudioSourceNode` 做准备。
    /// 【边界条件】：按 `sortOrder` 排序保存；空数组表示清空声层。
    /// 【副作用】：更新活跃声层列表并推送最新快照。
    public func applyLayers(_ layers: [SoundLayer]) async {
        activeLayers = layers.sorted { $0.sortOrder < $1.sortOrder }
        broadcastSnapshot()
    }

    /// 【业务意图】：更新全局主输出音量参数。
    /// 【边界条件】：自动钳位到 `0.0...1.0` 闭区间。
    /// 【副作用】：更新主音量并向所有状态观察者推送新快照。
    public func setMasterVolume(_ volume: Double) async {
        guard !volume.isNaN else { return }
        masterVolume = min(max(volume, 0.0), 1.0)
        broadcastSnapshot()
    }

    /// 【业务意图】：模拟睡眠或专注结束时的淡出停止契约占位。
    /// 【边界条件】：当 `durationSeconds <= 0` 或非活跃状态时直接调用 `stop()`。
    /// 【副作用】：先切至 `.fadingOut`，随后停止并回到 `.idle`。
    public func fadeOutAndStop(durationSeconds: Int) async {
        guard lifecycleState == .playing, durationSeconds > 0 else {
            await stop()
            return
        }
        transition(to: .fadingOut)
        await stop()
    }

    /// 【业务意图】：读取引擎当前的只读运行态快照。
    /// 【边界条件】：无任何限制，始终返回一致快照。
    /// 【副作用】：无副作用。
    public func currentSnapshot() async -> AudioEngineSnapshot {
        makeSnapshot()
    }

    /// 【业务意图】：创建并订阅引擎快照变更流。
    /// 【边界条件】：建立订阅后立即推送当前初始快照；任务取消时自动清理监听句柄。
    /// 【副作用】：注册流延续句柄。
    public func snapshotStream() async -> AsyncStream<AudioEngineSnapshot> {
        let token = UUID()
        let initial = makeSnapshot()
        return AsyncStream { continuation in
            snapshotContinuations[token] = continuation
            continuation.yield(initial)
            continuation.onTermination = { [weak self] _ in
                Task {
                    await self?.removeContinuation(for: token)
                }
            }
        }
    }

    /// 【业务意图】：迁移引擎内部状态并统一触发快照广播。
    /// 【边界条件】：内部受控调用。
    /// 【副作用】：变更 `lifecycleState` 并推送快照。
    private func transition(to nextState: AudioEngineLifecycleState) {
        lifecycleState = nextState
        broadcastSnapshot()
    }

    /// 【业务意图】：组装当前时刻的不可变引擎遥测快照。
    /// 【边界条件】：激活声层计数仅统计非静音层或展示总挂载层数，此处统计未静音活跃层。
    /// 【副作用】：无副作用。
    private func makeSnapshot() -> AudioEngineSnapshot {
        let unmutedCount = activeLayers.filter { !$0.isMuted }.count
        return AudioEngineSnapshot(
            state: lifecycleState,
            masterVolume: masterVolume,
            activeLayerCount: unmutedCount,
            sampleRate: sampleRate
        )
    }

    /// 【业务意图】：向所有已连接的异步流订阅者发送最新快照。
    /// 【边界条件】：无订阅者时安全跳过。
    /// 【副作用】：推送事件到异步流。
    private func broadcastSnapshot() {
        let snapshot = makeSnapshot()
        for continuation in snapshotContinuations.values {
            continuation.yield(snapshot)
        }
    }

    /// 【业务意图】：注销已终止的快照订阅流。
    /// 【边界条件】：幂等移除。
    /// 【副作用】：释放内存字典引用。
    private func removeContinuation(for token: UUID) {
        snapshotContinuations.removeValue(forKey: token)
    }
}
