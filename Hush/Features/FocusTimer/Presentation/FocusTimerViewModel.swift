import Foundation
import Observation

/// 【职责说明】：专注计时中心（Tab 2）全量业务状态与声景联动协调器，管理番茄专注状态机、完成提示音、放弃二次确认、实时微调与 SwiftData 记录落库。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 状态模式（State）+ 观察者订阅（Observer）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与迪米特法则(LoD)，视图层不接触任何仓储或音频底层细节。
@MainActor
@Observable
public final class FocusTimerViewModel {
    private let sessionRepository: FocusSessionRepository
    private let soundscapeLibrary: SoundscapeLibraryManaging
    private let preferencesRepository: PreferencesRepository
    private let audioEngine: AudioEngineControlling
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let eventBus: DomainEventBusProtocol?
    private let clock: TimerClockProtocol
    private let liveActivityManager: LiveActivityManaging?
    private let healingProgramService: HealingProgramProgressService?
    private let storiesBuilder: (() -> BedtimeStoriesViewModel?)?

    /// 共享的独立睡眠陪伴定时器控制器
    public let sleepTimer: SleepTimerController

    /// 当前 Tab 内部模式分段（专注计时 / 睡眠定时）
    public var selectedMode: ChronoMode = .focus
    /// 是否打开声景选择弹窗
    public var isSoundscapePickerPresented: Bool = false
    /// 计时进行中是否展开实时声景微调抽屉
    public var isLiveMixerExpanded: Bool = false
    /// 是否展示放弃专注二次确认弹窗（防误触）
    public var isAbandonConfirmationPresented: Bool = false
    /// 是否全屏呈现「呼吸引导室」
    public var isBreathingStudioPresented: Bool = false
    /// 是否弹出「声景疗愈计划」抽屉
    public var isHealingProgramsPresented: Bool = false
    /// 是否弹出「睡前故事与放松引导」图书馆抽屉
    public var isStoriesPresented: Bool = false
    /// 是否弹出「专注完成海报分享」抽屉
    public var isCompletionSharePresented: Bool = false
    /// 随弹窗生命周期创建的呼吸视图模型
    public private(set) var activeBreathingViewModel: BreathingViewModel?
    /// 随弹窗生命周期创建的疗愈计划视图模型
    public private(set) var activeHealingProgramsViewModel: HealingProgramsViewModel?
    /// 随弹窗生命周期创建的故事图书馆视图模型
    public private(set) var activeStoriesViewModel: BedtimeStoriesViewModel?
    /// 用于完成分享海报展示的当前连胜天数
    public private(set) var currentStreakDaysForShare: Int = 0

    /// 专注计时状态机当前阶段
    public private(set) var phase: FocusTimerPhase = .idle
    /// 用户选择的专注预设或自定义时长（分钟）
    public private(set) var selectedFocusMinutes: Int
    /// 本次计时计划总秒数
    public private(set) var plannedSeconds: Int
    /// 本次计时剩余秒数
    public private(set) var remainingSeconds: Int
    /// 本次计时已逝去秒数
    public private(set) var elapsedSeconds: Int = 0
    /// 可选关联声景集合
    public private(set) var availableSoundscapes: [Soundscape] = []
    /// 当前关联声景 ID
    public private(set) var boundSoundscapeID: UUID?
    /// 当前关联声景显示名称
    public private(set) var boundSoundscapeName: String = "自由混音"
    /// 当前工作台声层参数（供开启自动带起及计时中微调使用）
    public private(set) var workingLayers: [SoundLayer] = []
    /// 当前主音量（0.0 ~ 1.0）
    public private(set) var masterVolume: Double = 0.85
    /// 最近已归档会话总数
    public private(set) var recordedSessionsCount: Int = 0
    /// 专注完成后的视觉庆祝摘要卡片数据
    public private(set) var completionSummary: FocusCompletionSummary?
    /// 简短操作反馈轻提示
    public private(set) var toastMessage: String?

    private var focusTask: Task<Void, Never>?
    private var eventMonitorTask: Task<Void, Never>?
    private var toastDismissTask: Task<Void, Never>?
    private var sessionStartedAt: Date?
    private var hasCompletedInitialLoad: Bool = false
    private var activeProgramContext: (programID: String, dayIndex: Int, expectedMode: SessionMode)?

    /// 【业务意图】：组装专注计时协调器，通过协议注入所有协作者与共享睡眠控制器。
    /// 【边界条件】：默认使用 `SystemTimerClock()`；单元测试可注入可控时钟。
    /// 【副作用】：从偏好仓储加载初始专注分钟数与主音量。
    public init(
        sessionRepository: FocusSessionRepository,
        soundscapeLibrary: SoundscapeLibraryManaging,
        preferencesRepository: PreferencesRepository,
        audioEngine: AudioEngineControlling,
        sleepTimer: SleepTimerController,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        eventBus: DomainEventBusProtocol? = nil,
        clock: TimerClockProtocol = SystemTimerClock(),
        liveActivityManager: LiveActivityManaging? = nil,
        healingProgramService: HealingProgramProgressService? = nil,
        storiesBuilder: (() -> BedtimeStoriesViewModel?)? = nil
    ) {
        self.sessionRepository = sessionRepository
        self.soundscapeLibrary = soundscapeLibrary
        self.preferencesRepository = preferencesRepository
        self.audioEngine = audioEngine
        self.sleepTimer = sleepTimer
        self.sensoryFeedback = sensoryFeedback
        self.eventBus = eventBus
        self.clock = clock
        self.liveActivityManager = liveActivityManager
        self.healingProgramService = healingProgramService
        self.storiesBuilder = storiesBuilder

        let prefs = preferencesRepository.load()
        self.selectedFocusMinutes = prefs.defaultFocusMinutes
        self.plannedSeconds = prefs.defaultFocusMinutes * 60
        self.remainingSeconds = prefs.defaultFocusMinutes * 60
        self.masterVolume = prefs.lastMasterVolume
    }

    // MARK: - 只读派生展示属性

    /// 【业务意图】：向外部提供只读快照（兼容第 1 步契约及跨模块遥测）。
    /// 【边界条件】：始终返回合法正数与状态值。
    /// 【副作用】：纯计算。
    public var snapshot: FocusTimerSnapshot {
        FocusTimerSnapshot(
            phase: phase,
            defaultFocusMinutes: selectedFocusMinutes,
            defaultSleepMinutes: sleepTimer.selectedMinutes,
            defaultFadeOutSeconds: sleepTimer.fadeOutSeconds,
            recordedSessionsCount: recordedSessionsCount
        )
    }

    /// 【业务意图】：计算当前专注计时进度百分比（0.0 ~ 1.0）。
    /// 【边界条件】：待机态归零，完成态为 1.0。
    /// 【副作用】：纯计算。
    public var progress: Double {
        guard plannedSeconds > 0 else { return 0.0 }
        switch phase {
        case .idle:
            return 0.0
        case .completed:
            return 1.0
        case .focusing, .paused, .fadingOut, .sleeping:
            return min(max(Double(elapsedSeconds) / Double(plannedSeconds), 0.0), 1.0)
        }
    }

    /// 【业务意图】：格式化等宽倒计时显示字符串。
    /// 【边界条件】：待机时展示选中总时长，运行或暂停时展示剩余秒数。
    /// 【副作用】：纯计算。
    public var formattedRemainingTime: String {
        let display = (phase == .idle) ? (selectedFocusMinutes * 60) : remainingSeconds
        return SleepTimerController.format(seconds: display)
    }

    /// 【业务意图】：返回当前处于未静音状态的活跃声层，供界面胶囊展示与实时微调。
    /// 【边界条件】：按 `sortOrder` 排序。
    /// 【副作用】：纯计算。
    public var activeWorkingLayers: [SoundLayer] {
        workingLayers.filter { !$0.isMuted && $0.volume > 0.001 }
    }

    /// 【业务意图】：指示是否正在运行或暂停专注会话（用于锁定部分冲突编辑按钮）。
    /// 【边界条件】：覆盖 `.focusing`、`.paused`、`.fadingOut`。
    /// 【副作用】：纯计算。
    public var isFocusSessionActive: Bool {
        phase == .focusing || phase == .paused || phase == .fadingOut
    }

    // MARK: - 初始化与跨模块同步

    /// 【业务意图】：加载声景列表、同步工作室最新混音配置与历史记录总数，并订阅跨模块领域事件。
    /// 【边界条件】：正在专注或暂停中绝不覆盖用户手头正在收听的声景拓扑。
    /// 【副作用】：刷新只读展示列表并开启异步事件流监听。
    public func loadInitialState() async {
        await refreshSoundscapesAndBinding(allowOverwriteWhenIdle: true)
        recordedSessionsCount = (try? await sessionRepository.fetchRecent(limit: 200).count) ?? 0

        if !hasCompletedInitialLoad {
            hasCompletedInitialLoad = true
            startEventSubscriptionIfNeeded()
        }
    }

    /// 【业务意图】：切换「专注计时」与「睡眠定时」模式分段。
    /// 【边界条件】：两者状态各自独立运行，互不干扰。
    /// 【副作用】：更新 `selectedMode` 并触发机械触觉反馈。
    public func selectMode(_ mode: ChronoMode) {
        guard selectedMode != mode else { return }
        selectedMode = mode
        sensoryFeedback?.trigger(.dockSwitch)
    }

    // MARK: - 专注配置与声景绑定

    /// 【业务意图】：在待机状态下点选预设专注时长（15/25/45/60/90 分钟）并持久化偏好。
    /// 【边界条件】：专注进行中或暂停态忽略变更，防止计时基准漂移。
    /// 【副作用】：更新 `selectedFocusMinutes`、`plannedSeconds`、`remainingSeconds` 并写入偏好仓储。
    public func selectFocusMinutes(_ minutes: Int) {
        guard !isFocusSessionActive else { return }
        let clamped = min(max(minutes, 1), 180)
        selectedFocusMinutes = clamped
        plannedSeconds = clamped * 60
        remainingSeconds = clamped * 60
        sensoryFeedback?.trigger(.layerToggle)
        persistFocusDefaultMinutes(clamped)
    }

    /// 【业务意图】：通过自定义声学推子调节任意 `1...180` 分钟专注时长。
    /// 【边界条件】：运行中不可变更。
    /// 【副作用】：刷新待机时长读数。
    public func setCustomFocusMinutes(_ minutes: Int) {
        guard !isFocusSessionActive else { return }
        let clamped = min(max(minutes, 1), 180)
        selectedFocusMinutes = clamped
        plannedSeconds = clamped * 60
        remainingSeconds = clamped * 60
    }

    /// 【业务意图】：松手确认自定义时长后持久化至用户偏好。
    /// 【边界条件】：仅在待机态落盘。
    /// 【副作用】：写入 `PreferencesRepository`。
    public func commitCustomFocusMinutes() {
        persistFocusDefaultMinutes(selectedFocusMinutes)
    }

    /// 【业务意图】：在专注开始前切换关联声景并同步给混音内核，同时更新冷启动工作台记录。
    /// 【边界条件】：选择弹窗自动收起。
    /// 【副作用】：修改绑定声景、`workingLayers` 与冷启动偏好，并同步至 `audioEngine`。
    public func selectSoundscapeForFocus(_ soundscape: Soundscape) async {
        sensoryFeedback?.trigger(.sessionBoundary)
        boundSoundscapeID = soundscape.id
        boundSoundscapeName = soundscape.name
        workingLayers = soundscape.layers
        isSoundscapePickerPresented = false

        await audioEngine.applyLayers(workingLayers)
        var prefs = preferencesRepository.load()
        prefs.lastActiveSoundscapeID = soundscape.id
        prefs.lastWorkingLayers = workingLayers
        preferencesRepository.save(prefs)
        showToast("已绑定声景「\(soundscape.name)」")
    }

    // MARK: - 专注计时状态机控制

    /// 【业务意图】：按当前选定分钟数启动番茄专注，自动带起关联声景播放。
    /// 【边界条件】：仅允许从 `.idle` 或 `.completed` 状态启动。
    /// 【副作用】：激活音频引擎并启动每秒倒计时。
    public func startFocus() async {
        let overrideSeconds = HushLaunchConfiguration.current.fastFocusDurationSeconds
        await startFocus(durationSeconds: overrideSeconds ?? (selectedFocusMinutes * 60))
    }

    /// 【业务意图】：按指定秒数启动专注倒计时（支持生产分钟换算与单测秒级快速验证）。
    /// 【边界条件】：若当前工作台全部声层为空，自动回退绑定「深林雨夜」或「夜雨」保障声景顺利带起。
    /// 【副作用】：迁移状态至 `.focusing`、启动声景播放并触发触觉确认。
    public func startFocus(durationSeconds: Int) async {
        guard phase == .idle || phase == .completed else { return }

        focusTask?.cancel()
        focusTask = nil

        let safeTotal = max(1, durationSeconds)
        plannedSeconds = safeTotal
        remainingSeconds = safeTotal
        elapsedSeconds = 0
        completionSummary = nil
        isLiveMixerExpanded = false
        sessionStartedAt = clock.now()
        phase = .focusing
        sensoryFeedback?.trigger(.sessionBoundary)

        if activeWorkingLayers.isEmpty {
            if let fallback = availableSoundscapes.first(where: { $0.id == BuiltInSoundscapeCatalog.defaultPresetID }) ?? availableSoundscapes.first {
                boundSoundscapeID = fallback.id
                boundSoundscapeName = fallback.name
                workingLayers = fallback.layers
            } else {
                boundSoundscapeName = "夜雨伴读"
                workingLayers = [SoundLayer(kind: .rain, volume: 0.65, pan: 0.0, tone: 0.54, isMuted: false, sortOrder: 0)]
            }
        }

        await audioEngine.setMasterVolume(masterVolume)
        await audioEngine.applyLayers(workingLayers)
        try? await audioEngine.start()

        await liveActivityManager?.startActivity(
            mode: .focus,
            phaseLabel: FocusTimerPhase.focusing.displayTitle,
            soundscapeName: boundSoundscapeName,
            remainingSeconds: safeTotal,
            totalSeconds: safeTotal
        )

        focusTask = Task { [weak self] in
            await self?.runFocusCountdownLoop()
        }
    }

    /// 【业务意图】：暂停专注倒计时并同步暂停声景输出，保留剩余秒数。
    /// 【边界条件】：仅在 `.focusing` 状态生效。
    /// 【副作用】：取消计时循环、暂停音频引擎并迁移至 `.paused`。
    public func pauseFocus() async {
        guard phase == .focusing else { return }
        focusTask?.cancel()
        focusTask = nil
        phase = .paused
        sensoryFeedback?.trigger(.layerToggle)
        await audioEngine.pause()
        await liveActivityManager?.updateActivity(
            phaseLabel: FocusTimerPhase.paused.displayTitle,
            soundscapeName: boundSoundscapeName,
            isPaused: true,
            isCompleted: false,
            remainingSeconds: remainingSeconds,
            totalSeconds: plannedSeconds
        )
    }

    /// 【业务意图】：从暂停状态恢复专注倒计时与声景播放。
    /// 【边界条件】：仅在 `.paused` 且剩余秒数大于 0 时生效。
    /// 【副作用】：恢复音频输出并续跑计时循环。
    public func resumeFocus() async {
        guard phase == .paused, remainingSeconds > 0 else { return }
        phase = .focusing
        sensoryFeedback?.trigger(.sessionBoundary)
        try? await audioEngine.start()
        await liveActivityManager?.updateActivity(
            phaseLabel: FocusTimerPhase.focusing.displayTitle,
            soundscapeName: boundSoundscapeName,
            isPaused: false,
            isCompleted: false,
            remainingSeconds: remainingSeconds,
            totalSeconds: plannedSeconds
        )

        focusTask = Task { [weak self] in
            await self?.runFocusCountdownLoop()
        }
    }

    /// 【业务意图】：响应来自灵动岛或锁屏实时活动按钮的暂停/继续切换指令。
    /// 【边界条件】：仅在专注中或暂停态响应。
    /// 【副作用】：调用 `pauseFocus()` 或 `resumeFocus()`。
    public func togglePauseOrResumeFromExternal() async {
        switch phase {
        case .focusing:
            await pauseFocus()
        case .paused:
            await resumeFocus()
        default:
            break
        }
    }

    /// 【业务意图】：响应来自灵动岛按钮或 Siri 的外部结束指令，安全停机并归档已专注时长。
    /// 【边界条件】：若正在专注或暂停则立即归档取消会话并收尾实时活动。
    /// 【副作用】：停止计时与音频输出。
    public func stopFromExternal() async {
        if phase == .focusing || phase == .paused {
            await confirmAbandonFocus()
        } else {
            await audioEngine.stop()
            await liveActivityManager?.endActivity(
                finalPhaseLabel: "已结束",
                soundscapeName: boundSoundscapeName,
                isCompleted: false,
                dismissalDelaySeconds: 0.0
            )
        }
    }

    /// 【业务意图】：触发放弃专注的二次确认弹窗，防止专注中途误触丢失进度。
    /// 【边界条件】：仅在 `.focusing` 或 `.paused` 状态触发。
    /// 【副作用】：弹出确认对话框。
    public func requestAbandonFocus() {
        guard phase == .focusing || phase == .paused else { return }
        sensoryFeedback?.trigger(.layerToggle)
        isAbandonConfirmationPresented = true
    }

    /// 【业务意图】：用户确认放弃当前专注：停止声景、将 `.cancelled` 会话写入 SwiftData 并归位待机。
    /// 【边界条件】：实际专注时长记录 `elapsedSeconds`。
    /// 【副作用】：停止音频引擎、写入持久化记录并重置状态机。
    public func confirmAbandonFocus() async {
        isAbandonConfirmationPresented = false
        guard phase == .focusing || phase == .paused else { return }

        focusTask?.cancel()
        focusTask = nil
        let recordedActual = elapsedSeconds
        let startTime = sessionStartedAt ?? clock.now().addingTimeInterval(-Double(recordedActual))
        let endTime = clock.now()

        await audioEngine.stop()
        await liveActivityManager?.endActivity(
            finalPhaseLabel: "专注已结束",
            soundscapeName: boundSoundscapeName,
            isCompleted: false,
            dismissalDelaySeconds: 0.0
        )

        let cancelledSession = FocusSession(
            mode: .focus,
            soundscapeID: boundSoundscapeID,
            soundscapeName: boundSoundscapeName,
            plannedDurationSeconds: plannedSeconds,
            actualDurationSeconds: recordedActual,
            startedAt: startTime,
            endedAt: endTime,
            status: .cancelled
        )
        try? await sessionRepository.save(cancelledSession)
        recordedSessionsCount = (try? await sessionRepository.fetchRecent(limit: 200).count) ?? (recordedSessionsCount + 1)

        phase = .idle
        isLiveMixerExpanded = false
        elapsedSeconds = 0
        plannedSeconds = selectedFocusMinutes * 60
        remainingSeconds = selectedFocusMinutes * 60
        sensoryFeedback?.trigger(.sessionBoundary)
        showToast("已结束本次专注，记录已归档")
    }

    /// 【业务意图】：关闭放弃确认弹窗并继续保持原有计时状态。
    /// 【边界条件】：无限制。
    /// 【副作用】：收起弹窗。
    public func cancelAbandonFocus() {
        isAbandonConfirmationPresented = false
    }

    /// 【业务意图】：关闭完成庆祝卡片并返回干净的待机准备界面。
    /// 【边界条件】：仅在 `.completed` 态调用。
    /// 【副作用】：清理摘要并复位时长。
    public func dismissCompletionSummary() {
        completionSummary = nil
        phase = .idle
        elapsedSeconds = 0
        plannedSeconds = selectedFocusMinutes * 60
        remainingSeconds = selectedFocusMinutes * 60
    }

    /// 【业务意图】：在完成庆祝界面一键开启新一轮同配置专注。
    /// 【边界条件】：先复位完成态再启动。
    /// 【副作用】：直接启动下一轮计时。
    public func startAnotherRound() async {
        completionSummary = nil
        phase = .idle
        await startFocus()
    }

    // MARK: - 专注期间声景微调

    /// 【业务意图】：在计时期间实时微调主音量并立即应用到音频总线。
    /// 【边界条件】：参数自动钳位 `0.0...1.0`。
    /// 【副作用】：更新 `masterVolume` 并同步 `audioEngine`。
    public func setLiveMasterVolume(_ volume: Double) async {
        let clamped = min(max(volume.isFinite ? volume : 0.85, 0.0), 1.0)
        masterVolume = clamped
        await audioEngine.setMasterVolume(clamped)
    }

    /// 【业务意图】：在计时期间微调单个活跃声层的实时增益。
    /// 【边界条件】：仅更新已存在声层，不破坏通道结构。
    /// 【副作用】：刷新 `workingLayers` 并实时推送混音内核。
    public func setLiveLayerVolume(_ kind: SoundKind, volume: Double) async {
        guard let index = workingLayers.firstIndex(where: { $0.kind == kind }) else { return }
        workingLayers[index].volume = min(max(volume.isFinite ? volume : 0.5, 0.0), 1.0)
        await audioEngine.applyLayers(workingLayers)
    }

    /// 【业务意图】：松手后将计时中微调的声景增益持久化到偏好设置，保障与声景工作室同步。
    /// 【边界条件】：保留用户原有其它偏好配置。
    /// 【副作用】：写入 `PreferencesRepository`。
    public func commitLiveMixChanges() {
        var prefs = preferencesRepository.load()
        prefs.lastMasterVolume = masterVolume
        prefs.lastWorkingLayers = workingLayers
        preferencesRepository.save(prefs)
    }

    /// 【业务意图】：触发推子四分位刻度触觉反馈。
    /// 【边界条件】：受系统触觉开关控制。
    /// 【副作用】：驱动触觉服务。
    public func triggerDetentHaptic() {
        sensoryFeedback?.trigger(.sliderDetent)
    }

    // MARK: - 私有协调逻辑

    /// 【业务意图】：逐秒推进专注倒计时，归零后执行程序化完成提示音、声景平滑淡出停机及完整记录落库。
    /// 【边界条件】：遇到取消信号立刻退出，绝不误发完成事件。
    /// 【副作用】：驱动音频引擎、写入 SwiftData 并更新 `completionSummary`。
    private func runFocusCountdownLoop() async {
        while remainingSeconds > 0, !Task.isCancelled {
            do {
                try await clock.sleep(seconds: 1.0)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }

            remainingSeconds = max(0, remainingSeconds - 1)
            elapsedSeconds = min(plannedSeconds, elapsedSeconds + 1)
        }

        guard !Task.isCancelled else { return }

        phase = .fadingOut
        isLiveMixerExpanded = false
        sensoryFeedback?.trigger(.sessionBoundary)

        // 先激发纯代码合成钵铃提示音，再平滑淡出背景声景（UI 测试模式下缩短淡出等待避免超时）
        await audioEngine.playCompletionChime()
        let fadeSeconds = HushLaunchConfiguration.current.isUITestMode ? 1 : 4
        await audioEngine.fadeOutAndStop(durationSeconds: fadeSeconds)

        let endTime = clock.now()
        let startTime = sessionStartedAt ?? endTime.addingTimeInterval(-Double(plannedSeconds))
        let completedSession = FocusSession(
            mode: .focus,
            soundscapeID: boundSoundscapeID,
            soundscapeName: boundSoundscapeName,
            plannedDurationSeconds: plannedSeconds,
            actualDurationSeconds: plannedSeconds,
            startedAt: startTime,
            endedAt: endTime,
            status: .completed,
            programID: activeProgramContext?.programID,
            programDayIndex: activeProgramContext?.dayIndex
        )
        try? await sessionRepository.save(completedSession)
        if let ctx = activeProgramContext, ctx.expectedMode == .focus {
            _ = try? await healingProgramService?.checkInDay(
                programID: ctx.programID,
                dayIndex: ctx.dayIndex,
                now: endTime
            )
            activeProgramContext = nil
        }
        if let allSessions = try? await sessionRepository.fetchAll() {
            currentStreakDaysForShare = ProfileAnalyticsService.computeOverview(sessions: allSessions, now: endTime).currentStreakDays
        }
        recordedSessionsCount = (try? await sessionRepository.fetchRecent(limit: 200).count) ?? (recordedSessionsCount + 1)
        await eventBus?.publish(.focusSessionCompleted(completedSession.id))

        completionSummary = FocusCompletionSummary(
            id: completedSession.id,
            soundscapeName: boundSoundscapeName,
            plannedSeconds: plannedSeconds,
            actualSeconds: plannedSeconds,
            completedAt: endTime
        )
        phase = .completed
        await liveActivityManager?.endActivity(
            finalPhaseLabel: "专注已完成",
            soundscapeName: boundSoundscapeName,
            isCompleted: true,
            dismissalDelaySeconds: 5.0
        )
    }

    /// 【业务意图】：刷新可用声景库，并在待机状态下对齐工作台最新的声景与混音参数。
    /// 【边界条件】：若 `isFocusSessionActive` 且 `allowOverwriteWhenIdle` 为真，仍保护当前进行中的会话不被打断。
    /// 【副作用】：更新 `availableSoundscapes` 与绑定声景信息。
    private func refreshSoundscapesAndBinding(allowOverwriteWhenIdle: Bool) async {
        do {
            availableSoundscapes = try await soundscapeLibrary.seedBuiltInPresetsIfNeeded()
        } catch {
            availableSoundscapes = []
        }

        guard allowOverwriteWhenIdle, !isFocusSessionActive else { return }

        let prefs = preferencesRepository.load()
        masterVolume = prefs.lastMasterVolume

        if let savedID = prefs.lastActiveSoundscapeID,
           let matched = availableSoundscapes.first(where: { $0.id == savedID }) {
            boundSoundscapeID = matched.id
            boundSoundscapeName = matched.name
            if let savedLayers = prefs.lastWorkingLayers, !savedLayers.isEmpty {
                workingLayers = savedLayers
            } else {
                workingLayers = matched.layers
            }
        } else if let savedLayers = prefs.lastWorkingLayers,
                  savedLayers.contains(where: { !$0.isMuted && $0.volume > 0.001 }) {
            boundSoundscapeID = nil
            boundSoundscapeName = "自由混音"
            workingLayers = savedLayers
        } else if let defaultPreset = availableSoundscapes.first(where: { $0.id == BuiltInSoundscapeCatalog.defaultPresetID }) ?? availableSoundscapes.first {
            boundSoundscapeID = defaultPreset.id
            boundSoundscapeName = defaultPreset.name
            workingLayers = defaultPreset.layers
        }
    }

    /// 【业务意图】：订阅跨模块领域事件，自动同步声景工作室发起的声景切换与外部会话统计刷新。
    /// 【边界条件】：幂等保证仅启动一次监听任务。
    /// 【副作用】：启动后台异步流消费任务。
    private func startEventSubscriptionIfNeeded() {
        guard eventMonitorTask == nil, let eventBus else { return }
        eventMonitorTask = Task { [weak self] in
            let stream = await eventBus.events()
            for await event in stream {
                guard !Task.isCancelled, let self else { break }
                switch event {
                case .soundscapeSelected:
                    await self.refreshSoundscapesAndBinding(allowOverwriteWhenIdle: true)
                case .focusSessionCompleted:
                    self.recordedSessionsCount = (try? await self.sessionRepository.fetchRecent(limit: 200).count) ?? self.recordedSessionsCount
                    if let ctx = self.activeProgramContext, ctx.expectedMode == .sleep {
                        _ = try? await self.healingProgramService?.checkInDay(
                            programID: ctx.programID,
                            dayIndex: ctx.dayIndex,
                            now: self.clock.now()
                        )
                        self.activeProgramContext = nil
                    }
                default:
                    break
                }
            }
        }
    }

    /// 【业务意图】：保存默认专注时长到轻量偏好仓库。
    /// 【边界条件】：仅修改 `defaultFocusMinutes`。
    /// 【副作用】：写入 `PreferencesRepository`。
    private func persistFocusDefaultMinutes(_ minutes: Int) {
        var prefs = preferencesRepository.load()
        prefs.defaultFocusMinutes = minutes
        preferencesRepository.save(prefs)
    }

    // MARK: - 呼吸训练、疗愈计划与完成海报联动入口

    /// 【业务意图】：开启独立全屏「呼吸引导室」，预带当前声景信息以支持潮汐联动与记录归档。
    /// 【边界条件】：专注计时正在进行时不允许启动呼吸调制冲突，避免音量抢占。
    /// 【副作用】：创建 `activeBreathingViewModel` 并呈递全屏封面。
    public func presentBreathingStudio() {
        if isFocusSessionActive {
            showToast("请先结束或暂停当前专注后再进行呼吸引导")
            return
        }
        sensoryFeedback?.trigger(.layerToggle)
        activeBreathingViewModel = BreathingViewModel(
            audioEngine: audioEngine,
            sessionRepository: sessionRepository,
            preferencesRepository: preferencesRepository,
            sensoryFeedback: sensoryFeedback,
            eventPublisher: eventBus,
            clock: clock,
            activeSoundscapeID: boundSoundscapeID,
            activeSoundscapeName: boundSoundscapeName
        )
        isBreathingStudioPresented = true
    }

    /// 【业务意图】：释放已关闭的呼吸工作台视图模型并确保音量归位。
    /// 【边界条件】：安全幂等。
    /// 【副作用】：置空 `activeBreathingViewModel`。
    public func handleBreathingStudioDismissed() {
        activeBreathingViewModel = nil
    }

    /// 【业务意图】：开启「声景疗愈计划」目录页，支持挑选并启动任意一天的声景+计时课程。
    /// 【边界条件】：未注入 `healingProgramService` 时轻提示。
    /// 【副作用】：构造 `activeHealingProgramsViewModel` 并弹出抽屉。
    public func presentHealingPrograms() {
        guard let healingProgramService else {
            showToast("疗愈计划服务未就绪")
            return
        }
        sensoryFeedback?.trigger(.layerToggle)
        activeHealingProgramsViewModel = HealingProgramsViewModel(
            progressService: healingProgramService,
            sensoryFeedback: sensoryFeedback,
            onLaunchDay: { [weak self] payload in
                guard let self else { return }
                Task { @MainActor in
                    await self.launchProgramDay(payload)
                }
            }
        )
        isHealingProgramsPresented = true
    }

    /// 【业务意图】：释放关闭后的疗愈计划视图模型。
    /// 【边界条件】：安全幂等。
    /// 【副作用】：置空 `activeHealingProgramsViewModel`。
    public func handleHealingProgramsDismissed() {
        activeHealingProgramsViewModel = nil
    }

    /// 【业务意图】：开启「睡前故事与放松引导」图书馆，随时阅读伴眠。
    /// 【边界条件】：未注入构建闭包时安全轻提示。
    /// 【副作用】：构建 `activeStoriesViewModel` 并弹出抽屉。
    public func presentBedtimeStories() {
        guard let vm = storiesBuilder?() else {
            showToast("故事图书馆服务未就绪")
            return
        }
        sensoryFeedback?.trigger(.layerToggle)
        activeStoriesViewModel = vm
        isStoriesPresented = true
    }

    /// 【业务意图】：释放关闭后的故事图书馆视图模型。
    /// 【边界条件】：安全幂等。
    /// 【副作用】：置空 `activeStoriesViewModel`。
    public func handleStoriesDismissed() {
        activeStoriesViewModel = nil
    }

    /// 【业务意图】：接收来自疗愈计划的当日课程载荷，自动装配声层/混响并拉起专注或睡眠倒计时，完成后自动打卡当次计划日。
    /// 【边界条件】：若当日已有其它计时在运行，先重置后再切换课程流。
    /// 【副作用】：更新声景绑定、混响配置、启动倒计时与实时活动。
    public func launchProgramDay(_ payload: HealingProgramLaunchPayload) async {
        isHealingProgramsPresented = false
        boundSoundscapeID = payload.day.recommendedSoundscapeID
        boundSoundscapeName = "\(payload.programTitle) · \(payload.day.title)"
        workingLayers = payload.resolvedLayers

        await audioEngine.setReverbConfig(payload.day.reverbConfig)
        await audioEngine.applyLayers(payload.resolvedLayers)

        if payload.day.isSleepSession {
            activeProgramContext = (programID: payload.programID, dayIndex: payload.day.dayIndex, expectedMode: .sleep)
            selectedMode = .sleep
            sleepTimer.selectDurationMinutes(payload.day.suggestedDurationMinutes)
            await sleepTimer.start(
                minutes: payload.day.suggestedDurationMinutes,
                soundscapeID: nil,
                soundscapeName: boundSoundscapeName,
                fallbackLayers: payload.resolvedLayers
            )
        } else {
            activeProgramContext = (programID: payload.programID, dayIndex: payload.day.dayIndex, expectedMode: .focus)
            selectedMode = .focus
            completionSummary = nil
            phase = .idle
            setCustomFocusMinutes(payload.day.suggestedDurationMinutes)
            await startFocus()
        }
        showToast("已开启疗愈课程：\(payload.day.title)")
    }

    /// 【业务意图】：打开专注完成庆祝摘要海报分享面板，加载最新连胜天数以丰富卡片内容。
    /// 【边界条件】：无 `completionSummary` 时安全忽略。
    /// 【副作用】：刷新连胜值并置位 `isCompletionSharePresented`。
    public func presentCompletionShareSheet() async {
        guard completionSummary != nil else { return }
        if let all = try? await sessionRepository.fetchAll() {
            currentStreakDaysForShare = ProfileAnalyticsService.computeOverview(sessions: all, now: clock.now()).currentStreakDays
        }
        sensoryFeedback?.trigger(.layerToggle)
        isCompletionSharePresented = true
    }

    /// 【业务意图】：展示短时反馈提示并在 2.2 秒后收起。
    /// 【边界条件】：自动取消前序提示定时器。
    /// 【副作用】：更新 `toastMessage`。
    private func showToast(_ message: String) {
        toastDismissTask?.cancel()
        toastMessage = message
        toastDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }
}
