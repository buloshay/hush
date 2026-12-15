import Foundation
import Observation

/// 【职责说明】：声浴与调音疗愈会话编排视图模型，统筹多阶段切换、432/440/528Hz 调音切换、与呼吸引导及睡眠定时器组合流程，并在完结后落库触发新成就。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 状态机包装（State Machine Facade）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与迪米特法则(LoD)。
@MainActor
@Observable
public final class SoundBathViewModel {
    private let audioEngine: AudioEngineControlling
    private let sessionRepository: FocusSessionRepository
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let eventPublisher: DomainEventPublishing?
    public let sleepTimer: SleepTimerController?
    private let makeBreathingViewModelClosure: ((UUID?, String) -> BreathingViewModel)?

    /// 当前选中的声浴疗愈处方
    public private(set) var selectedProgram: SoundBathProgram
    /// 实时基准调音标准（432Hz / 440Hz / 528Hz）
    public private(set) var tuningReference: SoundBathTuningReference
    /// 确定性多阶段编排状态机
    public private(set) var stateMachine: SoundBathSessionStateMachine
    /// 若用户组合了睡眠定时器伴随收尾，记录开启标记
    public var sleepFadeAfterIntegration: Bool = false
    /// 嵌入式呼吸训练教练视图模型（按需打开）
    public var activeBreathingViewModel: BreathingViewModel?
    /// 轻提示文案
    public private(set) var toastMessage: String?

    private var sessionStartedAt: Date = Date()
    private var tickTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    public init(
        audioEngine: AudioEngineControlling,
        sessionRepository: FocusSessionRepository,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        eventPublisher: DomainEventPublishing? = nil,
        sleepTimer: SleepTimerController? = nil,
        makeBreathingViewModel: ((UUID?, String) -> BreathingViewModel)? = nil
    ) {
        let initialProgram = BuiltInSoundBathCatalog.allPrograms[0]
        self.audioEngine = audioEngine
        self.sessionRepository = sessionRepository
        self.sensoryFeedback = sensoryFeedback
        self.eventPublisher = eventPublisher
        self.sleepTimer = sleepTimer
        self.makeBreathingViewModelClosure = makeBreathingViewModel
        self.selectedProgram = initialProgram
        self.tuningReference = initialProgram.defaultTuning
        self.sleepFadeAfterIntegration = initialProgram.recommendsSleepFadeEnd
        self.stateMachine = SoundBathSessionStateMachine(program: initialProgram, tuningReference: initialProgram.defaultTuning)
    }

    // MARK: - 处方与调音基准选择

    /// 【业务意图】：选择指定声浴疗愈处方并重置状态机到待命态。
    /// 【边界条件】：若当前正在运行旧会话则安全停止先。
    /// 【副作用】：停止旧任务、更新默认基准频点。
    public func selectProgram(_ program: SoundBathProgram) async {
        if stateMachine.status == .active || stateMachine.status == .paused {
            await stopSession(persistPartialIfSignificant: false)
        }
        selectedProgram = program
        tuningReference = program.defaultTuning
        sleepFadeAfterIntegration = program.recommendsSleepFadeEnd
        stateMachine = SoundBathSessionStateMachine(program: program, tuningReference: tuningReference)
        sensoryFeedback?.trigger(.dockSwitch)
    }

    /// 【业务意图】：运行前后随时即时切换调音叉基准频率（432Hz / 440Hz / 528Hz），音频平滑无缝跟频。
    /// 【边界条件】：实时下发带新频点参数的层配置至 `audioEngine`。
    /// 【副作用】：更新 `tuningReference` 与状态机参数并重载声层。
    public func selectTuningReference(_ ref: SoundBathTuningReference) async {
        tuningReference = ref
        let prevStatus = stateMachine.status
        let prevStage = stateMachine.currentStageIndex
        let prevElapsedStage = stateMachine.elapsedSecondsInStage
        let prevTotal = stateMachine.totalElapsedSeconds

        var updated = SoundBathSessionStateMachine(program: selectedProgram, tuningReference: ref)
        if prevStatus != .idle {
            updated.start()
            while updated.currentStageIndex < prevStage {
                _ = updated.advanceToNextStage()
            }
            if prevElapsedStage > 0 {
                _ = updated.tick(deltaSeconds: prevElapsedStage)
            }
            if prevStatus == .paused {
                updated.pause()
            }
            _ = prevTotal
        }
        stateMachine = updated
        sensoryFeedback?.trigger(.sliderDetent)

        if stateMachine.status == .active {
            await audioEngine.applyLayers(stateMachine.resolvedLayersForCurrentStage())
        }
    }

    // MARK: - 会话生命周期控制

    /// 【业务意图】：开启多阶段声浴流程，自动装载第 1 阶段调音叉声景与混响并启动秒级推进定时器；若勾选睡前衔接同步开启睡眠定时器。
    /// 【边界条件】：若音频引擎不可用安全回退 `.idle` 并提示用户。
    /// 【副作用】：启动音频流、写入开始时间戳、可选带起 `SleepTimerController`。
    public func startSession() async {
        stateMachine.start()
        sessionStartedAt = Date()
        sensoryFeedback?.trigger(.sessionBoundary)

        if let stage = stateMachine.currentStage {
            await audioEngine.setReverbConfig(stage.reverbConfig)
            await audioEngine.applyLayers(stateMachine.resolvedLayersForCurrentStage())
        }

        do {
            try await audioEngine.start()
            if sleepFadeAfterIntegration, let sleepTimer {
                let targetMinutes = max(5, selectedProgram.totalDurationMinutes)
                await sleepTimer.start(
                    minutes: targetMinutes,
                    soundscapeID: nil,
                    soundscapeName: selectedProgram.titleZh,
                    fallbackLayers: stateMachine.resolvedLayersForCurrentStage()
                )
            }
            startTickLoop()
        } catch {
            stateMachine = SoundBathSessionStateMachine(program: selectedProgram, tuningReference: tuningReference)
            showToast(zh: "音频引擎暂不可用", en: "Audio engine unavailable")
        }
    }

    public func togglePauseResume() async {
        if stateMachine.status == .active {
            tickTask?.cancel()
            tickTask = nil
            stateMachine.pause()
            await audioEngine.pause()
            sensoryFeedback?.trigger(.layerToggle)
        } else if stateMachine.status == .paused {
            stateMachine.resume()
            try? await audioEngine.start()
            startTickLoop()
            sensoryFeedback?.trigger(.layerToggle)
        }
    }

    /// 手动推进到下一阶段（如调音入静完成提前进入核心声浴）
    public func skipToNextStage() async {
        guard stateMachine.status == .active || stateMachine.status == .paused else { return }
        let moved = stateMachine.advanceToNextStage()
        sensoryFeedback?.trigger(.dockSwitch)

        if moved, let stage = stateMachine.currentStage {
            await audioEngine.setReverbConfig(stage.reverbConfig)
            await audioEngine.applyLayers(stateMachine.resolvedLayersForCurrentStage())
        } else if stateMachine.status == .completed {
            await finalizeCompletedSession()
        }
    }

    /// 提前终止会话（如累计 >= 60s 可记录或清理重置）
    public func stopSession(persistPartialIfSignificant: Bool = true) async {
        tickTask?.cancel()
        tickTask = nil
        let elapsed = stateMachine.totalElapsedSeconds
        if persistPartialIfSignificant && elapsed >= 60 {
            await persistSessionRecord(status: .cancelled, actualSeconds: elapsed)
        }
        await audioEngine.stop()
        stateMachine = SoundBathSessionStateMachine(program: selectedProgram, tuningReference: tuningReference)
        sensoryFeedback?.trigger(.layerToggle)
    }

    /// 组合启动同步「呼吸引导教练」，在当前泛音共振声场上叠合呼吸律动训练
    public func launchCompanionBreathingCoach() {
        guard let closure = makeBreathingViewModelClosure else { return }
        sensoryFeedback?.trigger(.sessionBoundary)
        activeBreathingViewModel = closure(nil, selectedProgram.titleZh)
    }

    // MARK: - 私有协程与入库归档

    private func startTickLoop() {
        tickTask?.cancel()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self, self.stateMachine.status == .active else { return }

                let (advanced, completed) = self.stateMachine.tick(deltaSeconds: 1)
                if advanced, let stage = self.stateMachine.currentStage {
                    self.sensoryFeedback?.trigger(.sessionBoundary)
                    await self.audioEngine.setReverbConfig(stage.reverbConfig)
                    await self.audioEngine.applyLayers(self.stateMachine.resolvedLayersForCurrentStage())
                } else if completed {
                    await self.finalizeCompletedSession()
                    return
                }
            }
        }
    }

    private func finalizeCompletedSession() async {
        tickTask?.cancel()
        tickTask = nil
        sensoryFeedback?.trigger(.achievementUnlocked)
        await audioEngine.playCompletionChime()
        await audioEngine.fadeOutAndStop(durationSeconds: 3)
        await persistSessionRecord(
            status: .completed,
            actualSeconds: max(selectedProgram.totalDurationSeconds, stateMachine.totalElapsedSeconds)
        )
        showToast(zh: "声浴疗愈已完成并归档", en: "Sound bath healing session archived")
    }

    private func persistSessionRecord(status: SessionCompletionStatus, actualSeconds: Int) async {
        let session = FocusSession(
            mode: .soundBath,
            soundscapeID: nil,
            soundscapeName: selectedProgram.titleZh,
            plannedDurationSeconds: selectedProgram.totalDurationSeconds,
            actualDurationSeconds: actualSeconds,
            startedAt: sessionStartedAt,
            endedAt: Date(),
            status: status,
            soundBathTuningHz: tuningReference.rawValue
        )
        try? await sessionRepository.save(session)
        await eventPublisher?.publish(.focusSessionCompleted(session.id))
    }

    private func showToast(zh: String, en: String) {
        let isEn = Locale.preferredLanguages.first?.lowercased().hasPrefix("en") == true
        toastMessage = isEn ? en : zh
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled {
                self?.toastMessage = nil
            }
        }
    }
}
