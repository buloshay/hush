import XCTest
import os
@testable import Hush

/// 【职责说明】：全面验证程序化完成提示音、专注计时状态机、声景联动、防误触放弃、睡眠定时器淡出调度及 SwiftData 记录落库。
/// 【设计模式】：隔离测试夹具（快速虚拟时钟 + SwiftData 内存容器 + Spy 音频引擎）。
/// 【设计原则】：遵循单一职责原则(SRP)与高速确定性可重复测试原则。
final class FocusTimerAndSleepTimerTests: XCTestCase {
    /// 【业务意图】：验证纯代码完成提示音能生成有限、立体声、不削波且自然衰减殆尽的钵铃声波，并能独立叠加到静音混音内核。
    /// 【边界条件】：验证单合成器输出及挂载到 `AudioMixerKernel`（即使环境声门控关闭）的完整通路。
    /// 【副作用】：纯内存浮点缓冲区验证。
    func testCompletionChimeSynthesizerProducesAudibleFiniteStereoBell() {
        var chime = CompletionChimeSynthesizer()
        let sampleRate = 48_000.0
        chime.trigger(sampleRate: sampleRate)
        XCTAssertTrue(chime.isActive)

        let totalFrames = 170_000 // ~3.54 秒覆盖全部 3 声部起音与尾音衰减
        var left = [Float](repeating: 0.0, count: totalFrames)
        var right = [Float](repeating: 0.0, count: totalFrames)

        left.withUnsafeMutableBufferPointer { lBuf in
            right.withUnsafeMutableBufferPointer { rBuf in
                guard let lPtr = lBuf.baseAddress, let rPtr = rBuf.baseAddress else { return }
                chime.renderAddStereo(left: lPtr, right: rPtr, frameCount: totalFrames, sampleRate: sampleRate)
            }
        }

        var peak: Float = 0.0
        var sumSq: Double = 0.0
        var maxStereoDiff: Float = 0.0
        for i in 0..<totalFrames {
            let l = left[i]
            let r = right[i]
            XCTAssertTrue(l.isFinite && r.isFinite)
            peak = max(peak, max(abs(l), abs(r)))
            maxStereoDiff = max(maxStereoDiff, abs(l - r))
            sumSq += Double(l * l + r * r)
        }

        let rms = sqrt(sumSq / Double(totalFrames * 2))
        XCTAssertGreaterThan(rms, 0.01, "完成提示音应具有清晰可听的钵铃能量")
        XCTAssertLessThanOrEqual(peak, 0.95, "提示音叠加不应削波")
        XCTAssertGreaterThan(maxStereoDiff, 0.001, "三音阶提示音应具备立体声空间展开")
        XCTAssertFalse(chime.isActive, "3.5 秒后钵铃余振应自然衰减结束")

        // 验证混音内核在环境声门控关闭时依然能独立渲染提示音并受限幅保护
        let kernel = AudioMixerKernel()
        kernel.setMasterOutputGate(active: false, fadeDurationSeconds: 0.02)
        kernel.triggerCompletionChime()

        var mixL = [Float](repeating: 0.0, count: 8_192)
        var mixR = [Float](repeating: 0.0, count: 8_192)
        mixL.withUnsafeMutableBufferPointer { lBuf in
            mixR.withUnsafeMutableBufferPointer { rBuf in
                guard let lPtr = lBuf.baseAddress, let rPtr = rBuf.baseAddress else { return }
                kernel.render(left: lPtr, right: rPtr, frameCount: 8_192, sampleRate: sampleRate)
            }
        }
        let kernelRMS = sqrt(mixL.reduce(0.0) { $0 + Double($1 * $1) } / Double(mixL.count))
        XCTAssertGreaterThan(kernelRMS, 0.005, "混音内核应在环境声静音下依然输出提示音")
    }

    /// 【业务意图】：验证专注计时完整状态机：启动自动带起声景 -> 暂停 -> 恢复 -> 完成自动播放提示音、淡出停机并持久化 `.completed` 会话。
    /// 【边界条件】：使用 `FastStepClock` 以毫秒级完成 3 秒专注周期验证。
    /// 【副作用】：写入内存 SwiftData 容器与测试专用 `UserDefaults`。
    @MainActor
    func testFocusTimerStateMachineStartPauseResumeAndCompletionFlow() async throws {
        let suiteName = "com.hush.tests.\(UUID().uuidString)"
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suiteName)
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let sessionRepo = SwiftDataFocusSessionRepository(modelContainer: container)
        let library = DefaultSoundscapeLibraryService(repository: SwiftDataSoundscapeRepository(modelContainer: container))
        let spyEngine = FocusSpyAudioEngine()
        let eventBus = AsyncDomainEventBus()
        let clock = FastStepClock(stepMilliseconds: 15)
        let sleepController = SleepTimerController(
            audioEngine: spyEngine,
            sessionRepository: sessionRepo,
            preferencesRepository: prefsRepo,
            clock: clock
        )

        let vm = FocusTimerViewModel(
            sessionRepository: sessionRepo,
            soundscapeLibrary: library,
            preferencesRepository: prefsRepo,
            audioEngine: spyEngine,
            sleepTimer: sleepController,
            eventBus: eventBus,
            clock: clock
        )
        await vm.loadInitialState()

        await vm.startFocus(durationSeconds: 3)
        XCTAssertEqual(vm.phase, .focusing)
        let starts1 = await spyEngine.startCallCount
        XCTAssertEqual(starts1, 1)

        try await Task.sleep(for: .milliseconds(20))
        await vm.pauseFocus()
        XCTAssertEqual(vm.phase, .paused)
        let pauses = await spyEngine.pauseCallCount
        XCTAssertEqual(pauses, 1)

        await vm.resumeFocus()
        XCTAssertEqual(vm.phase, .focusing)
        let starts2 = await spyEngine.startCallCount
        XCTAssertEqual(starts2, 2)

        try await waitUntil(timeoutSeconds: 2.0) { vm.phase == .completed }

        let chimes = await spyEngine.chimePlayCount
        let fades = await spyEngine.fadeOutDurations
        XCTAssertEqual(chimes, 1, "专注完成必须播放一次程序化完成提示音")
        XCTAssertEqual(fades, [4], "专注完成后应平滑淡出停止背景声景")
        XCTAssertEqual(vm.completionSummary?.completionPercentage, 100)
        XCTAssertEqual(vm.recordedSessionsCount, 1)

        let savedSessions = try await sessionRepo.fetchRecent(limit: 10)
        XCTAssertEqual(savedSessions.count, 1)
        XCTAssertEqual(savedSessions.first?.mode, .focus)
        XCTAssertEqual(savedSessions.first?.status, .completed)
        XCTAssertEqual(savedSessions.first?.actualDurationSeconds, 3)
    }

    /// 【业务意图】：验证放弃专注防误触确认流及 `.cancelled` 专注记录准确落库。
    /// 【边界条件】：调用 `requestAbandonFocus()` 时仅弹窗不停止计时；确认后才停止音频并落库。
    /// 【副作用】：写入内存 SwiftData 容器。
    @MainActor
    func testFocusTimerAbandonPersistsCancelledSessionAndStopsCleanly() async throws {
        let suiteName = "com.hush.tests.\(UUID().uuidString)"
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suiteName)
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let sessionRepo = SwiftDataFocusSessionRepository(modelContainer: container)
        let library = DefaultSoundscapeLibraryService(repository: SwiftDataSoundscapeRepository(modelContainer: container))
        let spyEngine = FocusSpyAudioEngine()
        let clock = FastStepClock(stepMilliseconds: 15)
        let sleepController = SleepTimerController(
            audioEngine: spyEngine,
            sessionRepository: sessionRepo,
            preferencesRepository: prefsRepo,
            clock: clock
        )

        let vm = FocusTimerViewModel(
            sessionRepository: sessionRepo,
            soundscapeLibrary: library,
            preferencesRepository: prefsRepo,
            audioEngine: spyEngine,
            sleepTimer: sleepController,
            clock: clock
        )
        await vm.loadInitialState()

        await vm.startFocus(durationSeconds: 20)
        try await waitUntil(timeoutSeconds: 1.5) { vm.elapsedSeconds >= 2 }

        vm.requestAbandonFocus()
        XCTAssertTrue(vm.isAbandonConfirmationPresented)
        XCTAssertEqual(vm.phase, .focusing, "弹出确认框前不应擅自中止专注")

        await vm.confirmAbandonFocus()
        XCTAssertFalse(vm.isAbandonConfirmationPresented)
        XCTAssertEqual(vm.phase, .idle)

        let stopCount = await spyEngine.stopCallCount
        XCTAssertEqual(stopCount, 1)

        let sessions = try await sessionRepo.fetchRecent(limit: 10)
        XCTAssertEqual(sessions.count, 1)
        XCTAssertEqual(sessions.first?.status, .cancelled)
        XCTAssertEqual(sessions.first?.plannedDurationSeconds, 20)
        XCTAssertGreaterThanOrEqual(sessions.first?.actualDurationSeconds ?? 0, 2)
    }

    /// 【业务意图】：验证专注进行中微调主音量与声层增益能实时下发音频引擎并同步持久化偏好。
    /// 【边界条件】：不中断进行中的倒计时状态。
    /// 【副作用】：修改 `PreferencesRepository` 测试实例。
    @MainActor
    func testFocusTimerLiveMixAdjustmentUpdatesEngineAndPreferences() async throws {
        let suiteName = "com.hush.tests.\(UUID().uuidString)"
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suiteName)
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let sessionRepo = SwiftDataFocusSessionRepository(modelContainer: container)
        let library = DefaultSoundscapeLibraryService(repository: SwiftDataSoundscapeRepository(modelContainer: container))
        let spyEngine = FocusSpyAudioEngine()
        let clock = FastStepClock(stepMilliseconds: 40)
        let sleepController = SleepTimerController(
            audioEngine: spyEngine,
            sessionRepository: sessionRepo,
            preferencesRepository: prefsRepo,
            clock: clock
        )

        let vm = FocusTimerViewModel(
            sessionRepository: sessionRepo,
            soundscapeLibrary: library,
            preferencesRepository: prefsRepo,
            audioEngine: spyEngine,
            sleepTimer: sleepController,
            clock: clock
        )
        await vm.loadInitialState()
        await vm.startFocus(durationSeconds: 30)

        await vm.setLiveMasterVolume(0.38)
        let firstKind = try XCTUnwrap(vm.activeWorkingLayers.first?.kind)
        await vm.setLiveLayerVolume(firstKind, volume: 0.91)
        vm.commitLiveMixChanges()

        let engineSnapshot = await spyEngine.currentSnapshot()
        XCTAssertEqual(engineSnapshot.masterVolume, 0.38, accuracy: 0.001)

        let persisted = prefsRepo.load()
        XCTAssertEqual(persisted.lastMasterVolume, 0.38, accuracy: 0.001)
        let savedLayer = try XCTUnwrap(persisted.lastWorkingLayers?.first(where: { $0.kind == firstKind }))
        XCTAssertEqual(savedLayer.volume, 0.91, accuracy: 0.001)

        await vm.confirmAbandonFocus()
    }

    /// 【业务意图】：验证睡眠定时器在到达淡出阈值秒数时准确调度一次平滑淡出停机，并在归零后写入 `.sleep` 完成记录。
    /// 【边界条件】：总长 5 秒、淡出阈值 2 秒，核实仅触发一次 `fadeOutAndStop(durationSeconds: 2)`。
    /// 【副作用】：写入内存 SwiftData 容器。
    @MainActor
    func testSleepTimerSchedulesFadeOutAtThresholdAndPersistsSleepSession() async throws {
        let suiteName = "com.hush.tests.\(UUID().uuidString)"
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suiteName)
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let sessionRepo = SwiftDataFocusSessionRepository(modelContainer: container)
        let spyEngine = FocusSpyAudioEngine()
        let clock = FastStepClock(stepMilliseconds: 15)

        let sleepController = SleepTimerController(
            audioEngine: spyEngine,
            sessionRepository: sessionRepo,
            preferencesRepository: prefsRepo,
            clock: clock
        )

        await sleepController.start(
            totalSeconds: 5,
            fadeOutSeconds: 2,
            soundscapeID: BuiltInSoundscapeCatalog.defaultPresetID,
            soundscapeName: "深林雨夜",
            fallbackLayers: [SoundLayer(kind: .rain, volume: 0.7, isMuted: false, sortOrder: 0)]
        )
        XCTAssertEqual(sleepController.phase, .counting)

        try await waitUntil(timeoutSeconds: 2.0) { sleepController.phase == .completed }

        let fadeCalls = await spyEngine.fadeOutDurations
        XCTAssertEqual(fadeCalls, [2], "睡眠定时器应在剩余秒数进入阈值时精确触发一次平滑淡出")

        let sessions = try await sessionRepo.fetchRecent(limit: 10)
        XCTAssertEqual(sessions.count, 1)
        XCTAssertEqual(sessions.first?.mode, .sleep)
        XCTAssertEqual(sessions.first?.status, .completed)
        XCTAssertEqual(sessions.first?.soundscapeName, "深林雨夜")
        XCTAssertEqual(sessions.first?.actualDurationSeconds, 5)
    }

    /// 【业务意图】：验证专注计时与独立睡眠定时器并发/交替存在时互不冲突、状态独立隔离。
    /// 【边界条件】：同时激活专注状态与睡眠倒计时后取消睡眠定时，专注态应保持正常运行不受影响。
    /// 【副作用】：操作内存控制器状态。
    @MainActor
    func testSleepTimerAndFocusTimerOperateIndependentlyWithoutConflict() async throws {
        let suiteName = "com.hush.tests.\(UUID().uuidString)"
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suiteName)
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let sessionRepo = SwiftDataFocusSessionRepository(modelContainer: container)
        let library = DefaultSoundscapeLibraryService(repository: SwiftDataSoundscapeRepository(modelContainer: container))
        let spyEngine = FocusSpyAudioEngine()
        let clock = FastStepClock(stepMilliseconds: 50)

        let sleepController = SleepTimerController(
            audioEngine: spyEngine,
            sessionRepository: sessionRepo,
            preferencesRepository: prefsRepo,
            clock: clock
        )
        let focusVM = FocusTimerViewModel(
            sessionRepository: sessionRepo,
            soundscapeLibrary: library,
            preferencesRepository: prefsRepo,
            audioEngine: spyEngine,
            sleepTimer: sleepController,
            clock: clock
        )
        await focusVM.loadInitialState()

        await focusVM.startFocus(durationSeconds: 30)
        await sleepController.start(
            totalSeconds: 40,
            fadeOutSeconds: 10,
            soundscapeID: nil,
            soundscapeName: "自由混音"
        )

        XCTAssertEqual(focusVM.phase, .focusing)
        XCTAssertTrue(sleepController.isRunning)

        // 取消睡眠定时器（尚处于 counting 态）不应破坏运行中的专注会话
        await sleepController.cancel()
        XCTAssertEqual(sleepController.phase, .idle)
        XCTAssertEqual(focusVM.phase, .focusing)

        await focusVM.confirmAbandonFocus()
    }

    // MARK: - 异步条件等待工具

    /// 【业务意图】：以极短轮询间隔等待条件成立，避免硬编码长延时。
    /// 【边界条件】：超时自动失败断言。
    /// 【副作用】：挂起当前测试任务。
    @MainActor
    private func waitUntil(timeoutSeconds: Double, condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .milliseconds(Int(timeoutSeconds * 1_000))
        while ContinuousClock.now < deadline {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("异步状态未能于 \(timeoutSeconds) 秒内达到预期")
    }
}

// MARK: - 测试替身与虚拟时钟

/// 【职责说明】：可调速确定性测试时钟，将真实 1 秒推进压缩为数毫秒，加速并稳定计时单测。
/// 【设计模式】：测试替身（Fake Clock）。
/// 【设计原则】：遵循里氏替换原则(LSP)，完整履行 `TimerClockProtocol` 契约。
private final class FastStepClock: TimerClockProtocol, @unchecked Sendable {
    private let stepNanoseconds: UInt64
    private let lock = OSAllocatedUnfairLock(initialState: Date(timeIntervalSince1970: 1_730_000_000))

    /// 【业务意图】：初始化可控步进速率的测试时钟。
    /// 【边界条件】：最小步进 `1ms`。
    /// 【副作用】：无副作用。
    init(stepMilliseconds: UInt64 = 15) {
        self.stepNanoseconds = max(1, stepMilliseconds) * 1_000_000
    }

    /// 【业务意图】：读取当前虚拟时间点。
    /// 【边界条件】：线程安全加锁读取。
    /// 【副作用】：无副作用。
    func now() -> Date {
        lock.withLock { $0 }
    }

    /// 【业务意图】：按压缩后的毫秒数休眠并将虚拟壁钟前进相应秒数。
    /// 【边界条件】：响应任务取消。
    /// 【副作用】：推进虚拟时钟。
    func sleep(seconds: Double) async throws {
        try await Task.sleep(nanoseconds: stepNanoseconds)
        lock.withLock { date in
            date = date.addingTimeInterval(seconds)
        }
    }
}

/// 【职责说明】：记录专注与睡眠定时器测试中引擎启停、提示音与淡出调用的 Spy 替身。
/// 【设计模式】：测试替身（Spy）。
/// 【设计原则】：遵循里氏替换原则(LSP)，实现完整 `AudioEngineControlling`。
private actor FocusSpyAudioEngine: AudioEngineControlling {
    private(set) var startCallCount: Int = 0
    private(set) var pauseCallCount: Int = 0
    private(set) var stopCallCount: Int = 0
    private(set) var chimePlayCount: Int = 0
    private(set) var fadeOutDurations: [Int] = []

    private var state: AudioEngineLifecycleState = .idle
    private var masterVolume: Double = 0.85
    private var layers: [SoundLayer] = []
    private var continuations: [UUID: AsyncStream<AudioEngineSnapshot>.Continuation] = [:]

    func start() async throws {
        startCallCount += 1
        state = .playing
        emit()
    }

    func pause() async {
        pauseCallCount += 1
        state = .paused
        emit()
    }

    func stop() async {
        stopCallCount += 1
        state = .idle
        emit()
    }

    func applyLayers(_ layers: [SoundLayer]) async {
        self.layers = layers
        emit()
    }

    func setMasterVolume(_ volume: Double) async {
        masterVolume = min(max(volume, 0.0), 1.0)
        emit()
    }

    func fadeOutAndStop(durationSeconds: Int) async {
        fadeOutDurations.append(durationSeconds)
        state = .idle
        emit()
    }

    func playCompletionChime() async {
        chimePlayCount += 1
    }

    func currentSnapshot() async -> AudioEngineSnapshot {
        AudioEngineSnapshot(
            state: state,
            masterVolume: masterVolume,
            activeLayerCount: layers.filter { !$0.isMuted }.count,
            sampleRate: 48_000
        )
    }

    func snapshotStream() async -> AsyncStream<AudioEngineSnapshot> {
        let token = UUID()
        let initial = await currentSnapshot()
        return AsyncStream { continuation in
            continuations[token] = continuation
            continuation.yield(initial)
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeContinuation(token) }
            }
        }
    }

    private func removeContinuation(_ token: UUID) {
        continuations.removeValue(forKey: token)
    }

    private func emit() {
        let snap = AudioEngineSnapshot(
            state: state,
            masterVolume: masterVolume,
            activeLayerCount: layers.filter { !$0.isMuted }.count,
            sampleRate: 48_000
        )
        for continuation in continuations.values {
            continuation.yield(snap)
        }
    }
}
