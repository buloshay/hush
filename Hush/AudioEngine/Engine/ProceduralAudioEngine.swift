import Foundation

/// 【职责说明】：生产级全功能程序化声景音频引擎，整合无锁混音内核、AVAudioEngine 宿主、后台会话与来电/外设打断自愈状态机。
/// 【设计模式】：状态模式（State）+ 观察者模式（Observer）+ 外观模式（Facade）+ 依赖注入（DI）。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)，与业务层彻底隔离平台音频实现细节。
public actor ProceduralAudioEngine: AudioEngineControlling {
    private let sessionManager: AudioSessionManaging
    private let registry: SoundSynthesizerRegistry
    private let graphHost: AudioGraphHosting
    private let mixerKernel: AudioMixerKernel

    private var lifecycleState: AudioEngineLifecycleState = .idle
    private var masterVolume: Double = 0.85
    private var activeLayers: [SoundLayer] = []
    private var reverbConfig: ReverbBusConfig = .off
    private var metronomeConfig: MetronomeKernelConfig = .stoppedDefault
    private var isMetronomeActive: Bool = false
    private var generationSeedCounter: UInt64 = 0x4855_5348_0000_0001
    private var snapshotContinuations: [UUID: AsyncStream<AudioEngineSnapshot>.Continuation] = [:]

    private var sessionMonitorTask: Task<Void, Never>?
    private var configMonitorTask: Task<Void, Never>?
    private var fadeMonitorTask: Task<Void, Never>?
    private var chimeTailTask: Task<Void, Never>?

    /// 【业务意图】：构建真实程序化声景引擎，注入会话管理、策略注册表与音频输出宿主。
    /// 【边界条件】：默认使用 `AVAudioEngineGraphHost()`，单元测试可替换为 `HeadlessAudioGraphHost`。
    /// 【副作用】：初始化混音内核，暂不抢占硬件音频设备。
    public init(
        sessionManager: AudioSessionManaging,
        registry: SoundSynthesizerRegistry,
        graphHost: AudioGraphHosting = AVAudioEngineGraphHost(),
        mixerKernel: AudioMixerKernel = AudioMixerKernel()
    ) {
        self.sessionManager = sessionManager
        self.registry = registry
        self.graphHost = graphHost
        self.mixerKernel = mixerKernel
    }

    deinit {
        sessionMonitorTask?.cancel()
        configMonitorTask?.cancel()
        fadeMonitorTask?.cancel()
        chimeTailTask?.cancel()
    }

    /// 【业务意图】：配置后台音频会话、同步活跃声层并启动实时程序化渲染输出，伴随平滑淡入避免硬启动咔嗒声。
    /// 【边界条件】：若已在 `.playing` 状态则幂等返回；若正处于 `.fadingOut` 则先取消淡出并无缝拉起输出；启动失败自动回退 `.idle`。
    /// 【副作用】：激活系统后台音频会话、启动渲染线程并开启中断/路由监听任务。
    public func start() async throws {
        ensureSystemMonitorsStarted()

        if lifecycleState == .playing {
            return
        }

        chimeTailTask?.cancel()
        chimeTailTask = nil

        if lifecycleState == .fadingOut {
            fadeMonitorTask?.cancel()
            fadeMonitorTask = nil
        }

        transition(to: .preparing)
        do {
            let strategies = await registry.allStrategies()
            guard !strategies.isEmpty else {
                transition(to: .idle)
                throw HushError.audioEngineUnavailable("未注册任何程序化声源合成策略")
            }

            try sessionManager.configureForAmbientPlayback()
            try graphHost.start(renderKernel: mixerKernel)

            generationSeedCounter &+= 1
            mixerKernel.syncLayers(
                activeLayers,
                strategies: strategies,
                sampleRate: graphHost.currentSampleRate,
                seedBase: generationSeedCounter
            )
            mixerKernel.setMasterVolume(masterVolume)
            mixerKernel.setReverbConfig(reverbConfig)
            mixerKernel.setMetronomeConfig(metronomeConfig)
            mixerKernel.setMasterOutputGate(active: true, fadeDurationSeconds: 0.14)

            transition(to: .playing)
        } catch let hushError as HushError {
            graphHost.stop()
            transition(to: .idle)
            throw hushError
        } catch {
            graphHost.stop()
            transition(to: .idle)
            throw HushError.audioEngineUnavailable(error.localizedDescription)
        }
    }

    /// 【业务意图】：执行短平滑淡出并挂起音频渲染，保留声景图层配置以便随时秒级恢复。
    /// 【边界条件】：仅在 `.playing` 或 `.fadingOut` 阶段生效，其余状态安全忽略。
    /// 【副作用】：暂停硬件输出宿主并将生命周期切换为 `.paused`。
    public func pause() async {
        guard lifecycleState == .playing || lifecycleState == .fadingOut else { return }
        fadeMonitorTask?.cancel()
        fadeMonitorTask = nil

        mixerKernel.setMasterOutputGate(active: false, fadeDurationSeconds: 0.06)
        try? await Task.sleep(for: .milliseconds(75))

        guard lifecycleState == .playing || lifecycleState == .fadingOut else { return }
        graphHost.pause()
        mixerKernel.drainRetiredGenerators()
        transition(to: .paused)
    }

    /// 【业务意图】：停止全部合成输出、拆解硬件音频图并礼貌释放系统音频会话。
    /// 【边界条件】：任意状态均可安全幂等调用；即使系统释放会话偶发异常仍会确保回到 `.idle`。
    /// 【副作用】：停止音频渲染线程、回收退役生成器并更新快照为 `.idle`。
    public func stop() async {
        fadeMonitorTask?.cancel()
        fadeMonitorTask = nil

        if lifecycleState == .playing || lifecycleState == .fadingOut {
            mixerKernel.setMasterOutputGate(active: false, fadeDurationSeconds: 0.04)
            try? await Task.sleep(for: .milliseconds(50))
        }

        graphHost.stop()
        isMetronomeActive = false
        let stoppedMetronome = MetronomeKernelConfig(
            isRunning: false,
            bpm: metronomeConfig.bpm,
            timeSignature: metronomeConfig.timeSignature,
            subdivision: metronomeConfig.subdivision,
            beatAccents: metronomeConfig.beatAccents,
            subdivisionVolume: metronomeConfig.subdivisionVolume,
            timbre: metronomeConfig.timbre,
            volume: metronomeConfig.volume,
            duckingEnabled: metronomeConfig.duckingEnabled,
            duckingDepth: metronomeConfig.duckingDepth
        )
        metronomeConfig = stoppedMetronome
        mixerKernel.setMetronomeConfig(stoppedMetronome)
        mixerKernel.drainRetiredGenerators()
        try? sessionManager.deactivateIfNeeded()
        transition(to: .idle)
    }

    /// 【业务意图】：实时同步最新声景混音图层配置到运行中内核，支持运行期平滑增删声层与独立启停调节。
    /// 【边界条件】：自动按 `sortOrder` 排序；不要求引擎处于播放态即可预装载。
    /// 【副作用】：更新引擎持有的声层拓扑并由内核平滑过渡参数。
    public func applyLayers(_ layers: [SoundLayer]) async {
        activeLayers = layers.sorted { $0.sortOrder < $1.sortOrder }
        let strategies = await registry.allStrategies()
        generationSeedCounter &+= 1
        mixerKernel.syncLayers(
            activeLayers,
            strategies: strategies,
            sampleRate: graphHost.currentSampleRate,
            seedBase: generationSeedCounter
        )
        broadcastSnapshot()
    }

    /// 【业务意图】：平滑调整全局主输出音量（0.0 ~ 1.0）。
    /// 【边界条件】：忽略 NaN，自动钳位并推送最新快照。
    /// 【副作用】：更新 `masterVolume` 并同步内核目标增益。
    public func setMasterVolume(_ volume: Double) async {
        guard volume.isFinite else { return }
        masterVolume = min(max(volume, 0.0), 1.0)
        mixerKernel.setMasterVolume(masterVolume)
        broadcastSnapshot()
    }

    /// 【业务意图】：实时下发全局 Schroeder 混响总线参数（湿声比、房间大小、预延时与高频阻尼）。
    /// 【边界条件】：任意生命周期态下均可预设并在下次启播或实时混音中平滑生效。
    /// 【副作用】：更新 `reverbConfig` 并推送至混音内核。
    public func setReverbConfig(_ config: ReverbBusConfig) async {
        reverbConfig = config
        mixerKernel.setReverbConfig(config)
    }

    /// 【业务意图】：实时更新节拍器总线参数（BPM、拍号、细分、音色、重音与闪避参数）。
    /// 【边界条件】：自动保持当前节拍器独立运行态与传入 `isRunning` 同步，无需重启音频图即可平滑变拍。
    /// 【副作用】：下发节拍配置至底层 `AudioMixerKernel`。
    public func applyMetronomeConfig(_ config: MetronomeKernelConfig) async {
        metronomeConfig = config
        isMetronomeActive = config.isRunning
        mixerKernel.setMetronomeConfig(config)
    }

    /// 【业务意图】：激活程序化节拍器总线，支持与正在运行的声景叠听或单独起播。
    /// 【边界条件】：当声景未处于播放态时保持环境声输出门控关闭，仅输出纯正节拍总线。
    /// 【副作用】：按需激活系统音频会话及底层 `AVAudioSourceNode` 渲染图。
    public func startMetronome() async throws {
        ensureSystemMonitorsStarted()
        let nextConfig = MetronomeKernelConfig(
            isRunning: true,
            bpm: metronomeConfig.bpm,
            timeSignature: metronomeConfig.timeSignature,
            subdivision: metronomeConfig.subdivision,
            beatAccents: metronomeConfig.beatAccents,
            subdivisionVolume: metronomeConfig.subdivisionVolume,
            timbre: metronomeConfig.timbre,
            volume: metronomeConfig.volume,
            duckingEnabled: metronomeConfig.duckingEnabled,
            duckingDepth: metronomeConfig.duckingDepth
        )
        metronomeConfig = nextConfig
        isMetronomeActive = true

        if lifecycleState != .playing && lifecycleState != .fadingOut {
            try sessionManager.configureForAmbientPlayback()
            try graphHost.start(renderKernel: mixerKernel)
            mixerKernel.setMasterVolume(masterVolume)
            mixerKernel.setMasterOutputGate(active: false, fadeDurationSeconds: 0.02)
        }
        mixerKernel.setMetronomeConfig(nextConfig)
    }

    /// 【业务意图】：平滑停止节拍器总线；若此时没有任何声景处于播放态，等待短暂余音后自动收回音频图省电。
    /// 【边界条件】：若声景仍在播放，绝不暂停或停止背景声景流。
    /// 【副作用】：停止节拍器时钟并在空闲时停用音频渲染宿主。
    public func stopMetronome() async {
        isMetronomeActive = false
        let stoppedConfig = MetronomeKernelConfig(
            isRunning: false,
            bpm: metronomeConfig.bpm,
            timeSignature: metronomeConfig.timeSignature,
            subdivision: metronomeConfig.subdivision,
            beatAccents: metronomeConfig.beatAccents,
            subdivisionVolume: metronomeConfig.subdivisionVolume,
            timbre: metronomeConfig.timbre,
            volume: metronomeConfig.volume,
            duckingEnabled: metronomeConfig.duckingEnabled,
            duckingDepth: metronomeConfig.duckingDepth
        )
        metronomeConfig = stoppedConfig
        mixerKernel.setMetronomeConfig(stoppedConfig)

        if lifecycleState == .idle || lifecycleState == .paused {
            try? await Task.sleep(for: .milliseconds(60))
            if !isMetronomeActive && (lifecycleState == .idle || lifecycleState == .paused) {
                graphHost.stop()
                try? sessionManager.deactivateIfNeeded()
            }
        }
    }

    /// 【业务意图】：直接从无锁内核读取最新一次节拍事件遥测。
    /// 【边界条件】：非隔离无锁调用，可供高频 UI 定时器读取。
    /// 【副作用】：无副作用。
    nonisolated public func latestMetronomeTelemetry() -> MetronomeBeatTelemetry {
        mixerKernel.latestMetronomeTelemetry()
    }

    /// 【业务意图】：按需启停底层混音 PCM 采样与手写 FFT 抽头。
    /// 【边界条件】：异步隔离转发给内核。
    /// 【副作用】：控制内核环形缓冲区写入开闭。
    public func setSpectrumAnalysisEnabled(_ enabled: Bool) async {
        mixerKernel.setSpectrumAnalysisEnabled(enabled)
    }

    /// 【业务意图】：从混音内核抽取实时立体声波形与 FFT 频谱分析帧。
    /// 【边界条件】：非隔离调用，直接命中无锁/微锁消费器，零 actor 调度排队延迟。
    /// 【副作用】：更新频谱视觉平滑包络。
    nonisolated public func captureSpectrumFrame(bandCount: Int = 48) -> AudioSpectrumFrame {
        mixerKernel.captureSpectrumFrame(bandCount: bandCount)
    }

    /// 【业务意图】：启动可被 `start()` / `stop()` 中断的定时平滑渐弱淡出，彻底静音后自动停机并释放会话。
    /// 【边界条件】：`durationSeconds <= 0` 或非播放态时直接调用 `stop()`；单元测试传入短秒数时同样真实走完平滑包络。
    /// 【副作用】：迁移至 `.fadingOut`，完成后自动执行 `stop()` 回到 `.idle`。
    public func fadeOutAndStop(durationSeconds: Int) async {
        guard lifecycleState == .playing, durationSeconds > 0 else {
            await stop()
            return
        }

        fadeMonitorTask?.cancel()
        transition(to: .fadingOut)
        mixerKernel.beginTimedFadeOut(durationSeconds: Double(durationSeconds))

        let deadline = ContinuousClock.now + .seconds(durationSeconds + 2)
        fadeMonitorTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let done = await self.checkTimedFadeCompleted()
                if done || ContinuousClock.now >= deadline {
                    await self.finalizeTimedFadeOut()
                    return
                }
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }

    /// 【业务意图】：触发一段程序化合成的专注完成禅意钵铃提示音。
    /// 【边界条件】：若引擎当前正处于 `.playing` 或 `.fadingOut` 则直接叠加提示音；若引擎为 `.idle` / `.paused` 则短暂拉起宿主（环境声门控保持静音）仅播放 3.2 秒提示音后自动归位。
    /// 【副作用】：触发混音内核提示音合成，待机态下短暂激活音频会话与渲染图。
    public func playCompletionChime() async {
        if lifecycleState == .playing || lifecycleState == .fadingOut {
            mixerKernel.triggerCompletionChime()
            return
        }

        chimeTailTask?.cancel()
        do {
            try sessionManager.configureForAmbientPlayback()
            try graphHost.start(renderKernel: mixerKernel)
            mixerKernel.setMasterVolume(masterVolume)
            mixerKernel.setMasterOutputGate(active: false, fadeDurationSeconds: 0.02)
            mixerKernel.triggerCompletionChime()

            let startedAtState = lifecycleState
            chimeTailTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(3_200))
                guard !Task.isCancelled, let self else { return }
                await self.cleanupTransientChimeIfStillIdle(expectedState: startedAtState)
            }
        } catch {
            // 提示音属于增强体验，如系统会话临时受阻应安全静默降级不崩溃
        }
    }

    /// 【业务意图】：异步读取当前音频引擎只读遥测快照。
    /// 【边界条件】：包含实时采样率与未静音活跃层数。
    /// 【副作用】：无副作用。
    public func currentSnapshot() async -> AudioEngineSnapshot {
        makeSnapshot()
    }

    /// 【业务意图】：创建并订阅引擎运行快照变更异步流。
    /// 【边界条件】：建立订阅后立即推送当前初始快照；任务结束时自动清理句柄。
    /// 【副作用】：注册流延续对象。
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

    /// 【业务意图】：惰性启动对 `AVAudioSession` 事件流与 `AVAudioEngine` 硬件配置变更流的后台监听。
    /// 【边界条件】：幂等保证仅启动一次。
    /// 【副作用】：生成两条常驻低开销后台监听任务。
    private func ensureSystemMonitorsStarted() {
        if sessionMonitorTask == nil {
            let stream = sessionManager.sessionEventStream()
            sessionMonitorTask = Task { [weak self] in
                for await event in stream {
                    guard !Task.isCancelled else { break }
                    await self?.handleSessionEvent(event)
                }
            }
        }

        if configMonitorTask == nil {
            let stream = graphHost.configurationChangeStream()
            configMonitorTask = Task { [weak self] in
                for await _ in stream {
                    guard !Task.isCancelled else { break }
                    await self?.handleGraphConfigurationChange()
                }
            }
        }
    }

    /// 【业务意图】：处理系统来电打断、外设断开与媒体服务重启事件，保证合规且优雅的恢复体验。
    /// 【边界条件】：仅在之前处于 `.playing` / `.fadingOut` 时因打断切至 `.interrupted`，并仅在系统允许 `.shouldResume` 时自动恢复。
    /// 【副作用】：迁移引擎状态机并操作音频出力宿主。
    private func handleSessionEvent(_ event: AudioSessionEvent) async {
        switch event {
        case .interruptionBegan:
            if lifecycleState == .playing || lifecycleState == .fadingOut {
                fadeMonitorTask?.cancel()
                fadeMonitorTask = nil
                mixerKernel.setMasterOutputGate(active: false, fadeDurationSeconds: 0.03)
                graphHost.pause()
                transition(to: .interrupted)
            }

        case .interruptionEnded(let shouldResume):
            guard lifecycleState == .interrupted else { return }
            if shouldResume {
                try? await start()
            } else {
                transition(to: .paused)
            }

        case .routeChangedHardwareUnavailable:
            if lifecycleState == .playing || lifecycleState == .fadingOut {
                await pause()
            }

        case .mediaServicesReset:
            let wasPlaying = lifecycleState == .playing
            graphHost.stop()
            transition(to: .idle)
            if wasPlaying {
                try? await start()
            }
        }
    }

    /// 【业务意图】：当系统音频硬件输出配置发生改变（如蓝牙设备切换采样率）时安全重建节点图。
    /// 【边界条件】：仅在运行中触发重建，空闲态仅更新快照。
    /// 【副作用】：重启音频渲染图并同步采样率。
    private func handleGraphConfigurationChange() async {
        if lifecycleState == .playing {
            graphHost.stop()
            try? await start()
        } else {
            broadcastSnapshot()
        }
    }

    /// 【业务意图】：仅当临时提示音播放完毕且用户期间未启动正式播放时，安静拆解短暂拉起的音频图。
    /// 【边界条件】：若用户在 3.2 秒内开始了新声景或专注计时，则绝不误停。
    /// 【副作用】：停止宿主并按需释放会话。
    private func cleanupTransientChimeIfStillIdle(expectedState: AudioEngineLifecycleState) async {
        guard lifecycleState == expectedState,
              lifecycleState == .idle || lifecycleState == .paused else {
            return
        }
        chimeTailTask = nil
        graphHost.stop()
        if lifecycleState == .idle {
            try? sessionManager.deactivateIfNeeded()
        }
    }

    /// 【业务意图】：轮询底层混音内核是否已完成睡眠定时淡出。
    /// 【边界条件】：仅作为内部辅助方法在淡出监控任务调用。
    /// 【副作用】：无副作用。
    private func checkTimedFadeCompleted() -> Bool {
        mixerKernel.hasTimedFadeCompleted()
    }

    /// 【业务意图】：在平滑淡出结束且仍处于 `.fadingOut` 状态时收尾停机并释放系统会话。
    /// 【边界条件】：若用户在淡出中途已手动恢复播放或停止，则放弃收尾以免误杀。
    /// 【副作用】：停止音频宿主、回收生成器并状态回 `.idle`。
    private func finalizeTimedFadeOut() async {
        guard lifecycleState == .fadingOut else { return }
        fadeMonitorTask = nil
        graphHost.stop()
        isMetronomeActive = false
        let stoppedMetronome = MetronomeKernelConfig(
            isRunning: false,
            bpm: metronomeConfig.bpm,
            timeSignature: metronomeConfig.timeSignature,
            subdivision: metronomeConfig.subdivision,
            beatAccents: metronomeConfig.beatAccents,
            subdivisionVolume: metronomeConfig.subdivisionVolume,
            timbre: metronomeConfig.timbre,
            volume: metronomeConfig.volume,
            duckingEnabled: metronomeConfig.duckingEnabled,
            duckingDepth: metronomeConfig.duckingDepth
        )
        metronomeConfig = stoppedMetronome
        mixerKernel.setMetronomeConfig(stoppedMetronome)
        mixerKernel.drainRetiredGenerators()
        try? sessionManager.deactivateIfNeeded()
        transition(to: .idle)
    }

    /// 【业务意图】：执行状态迁移并向订阅者推送最新遥测快照。
    /// 【边界条件】：内部受控状态转换。
    /// 【副作用】：变更 `lifecycleState` 并触发流广播。
    private func transition(to nextState: AudioEngineLifecycleState) {
        lifecycleState = nextState
        broadcastSnapshot()
    }

    /// 【业务意图】：构造实时引擎快照。
    /// 【边界条件】：统计当前未静音且已装载的活跃声层数量。
    /// 【副作用】：无副作用。
    private func makeSnapshot() -> AudioEngineSnapshot {
        let activeCount = activeLayers.filter { !$0.isMuted }.count
        return AudioEngineSnapshot(
            state: lifecycleState,
            masterVolume: masterVolume,
            activeLayerCount: activeCount,
            sampleRate: graphHost.currentSampleRate
        )
    }

    /// 【业务意图】：广播快照到所有订阅流。
    /// 【边界条件】：无订阅者时安全跳过。
    /// 【副作用】：向 `AsyncStream` 发送值。
    private func broadcastSnapshot() {
        let snapshot = makeSnapshot()
        for continuation in snapshotContinuations.values {
            continuation.yield(snapshot)
        }
    }

    /// 【业务意图】：移除已终止的快照订阅流句柄。
    /// 【边界条件】：幂等安全。
    /// 【副作用】：清理字典引用。
    private func removeContinuation(for token: UUID) {
        snapshotContinuations.removeValue(forKey: token)
    }
}
