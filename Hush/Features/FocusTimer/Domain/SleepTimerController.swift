import Foundation
import Observation

/// 【职责说明】：独立睡眠陪伴定时器控制器，支持从声景工作室与专注中心双入口共享状态，到时按淡出曲线平滑收声停机并归档睡眠记录。
/// 【设计模式】：状态模式（State Pattern）+ 共享协调控制器（Shared Domain Controller）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与迪米特法则(LoD)，与专注番茄钟状态彻底隔离、互不冲突。
@MainActor
@Observable
public final class SleepTimerController {
    /// 可选渐弱淡出曲线秒数预设
    public static let fadeOutOptions: [Int] = [5, 15, 30, 60]

    private let audioEngine: AudioEngineControlling
    private let sessionRepository: FocusSessionRepository
    private let preferencesRepository: PreferencesRepository
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let eventPublisher: DomainEventPublishing?
    private let clock: TimerClockProtocol
    private let liveActivityManager: LiveActivityManaging?

    /// 睡眠定时器当前阶段
    public private(set) var phase: SleepTimerPhase = .idle
    /// 用户选择的陪伴时长（分钟）
    public private(set) var selectedMinutes: Int
    /// 结束前平滑淡出时长（秒）
    public private(set) var fadeOutSeconds: Int
    /// 本次计划总秒数
    public private(set) var totalSeconds: Int = 0
    /// 剩余秒数
    public private(set) var remainingSeconds: Int = 0
    /// 当前陪伴声景 ID
    public private(set) var activeSoundscapeID: UUID?
    /// 当前陪伴声景名称
    public private(set) var activeSoundscapeName: String = "自由混音"

    private var timerTask: Task<Void, Never>?
    private var startedAt: Date?
    private var hasTriggeredFadeOut: Bool = false

    /// 【业务意图】：注入音频引擎、会话仓储、偏好仓储、触觉、事件发布器及可替换计时时钟。
    /// 【边界条件】：初始化时自动读取用户上次保存的默认睡眠分钟数与淡出曲线秒数。
    /// 【副作用】：读取 `PreferencesRepository`。
    public init(
        audioEngine: AudioEngineControlling,
        sessionRepository: FocusSessionRepository,
        preferencesRepository: PreferencesRepository,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        eventPublisher: DomainEventPublishing? = nil,
        clock: TimerClockProtocol = SystemTimerClock(),
        liveActivityManager: LiveActivityManaging? = nil
    ) {
        self.audioEngine = audioEngine
        self.sessionRepository = sessionRepository
        self.preferencesRepository = preferencesRepository
        self.sensoryFeedback = sensoryFeedback
        self.eventPublisher = eventPublisher
        self.clock = clock
        self.liveActivityManager = liveActivityManager

        let prefs = preferencesRepository.load()
        self.selectedMinutes = prefs.defaultSleepMinutes
        self.fadeOutSeconds = prefs.defaultFadeOutSeconds
        self.totalSeconds = prefs.defaultSleepMinutes * 60
        self.remainingSeconds = prefs.defaultSleepMinutes * 60
    }

    /// 【业务意图】：指示睡眠定时器当前是否正在倒计时或淡出阶段。
    /// 【边界条件】：覆盖 `.counting` 与 `.fadingOut`。
    /// 【副作用】：纯计算。
    public var isRunning: Bool {
        phase == .counting || phase == .fadingOut
    }

    /// 【业务意图】：返回当前已完成时间占总计划时长的进度比例（0.0 ~ 1.0）。
    /// 【边界条件】：待机时返回 0.0，完成时返回 1.0。
    /// 【副作用】：纯计算。
    public var progress: Double {
        guard totalSeconds > 0 else { return 0.0 }
        switch phase {
        case .idle:
            return 0.0
        case .completed:
            return 1.0
        case .counting, .fadingOut:
            let elapsed = max(0, totalSeconds - remainingSeconds)
            return min(max(Double(elapsed) / Double(totalSeconds), 0.0), 1.0)
        }
    }

    /// 【业务意图】：格式化 `HH:MM:SS` 或 `MM:SS` 倒计时读数，供双入口徽章与仪盘使用。
    /// 【边界条件】：超 60 分钟自动展示小时位。
    /// 【副作用】：纯字符串格式化。
    public var formattedRemainingTime: String {
        let displaySeconds = isRunning ? remainingSeconds : (selectedMinutes * 60)
        return Self.format(seconds: displaySeconds)
    }

    /// 【业务意图】：更新用户待机态选中的睡眠陪伴时长（1 ~ 180 分钟）并持久化到偏好设置。
    /// 【边界条件】：运行中不覆盖正在运行的剩余倒计时；范围钳位至 `1...180`。
    /// 【副作用】：保存默认分钟数到 `PreferencesRepository`。
    public func selectDurationMinutes(_ minutes: Int) {
        let clamped = min(max(minutes, 1), 180)
        selectedMinutes = clamped
        if !isRunning {
            totalSeconds = clamped * 60
            remainingSeconds = clamped * 60
        }
        var prefs = preferencesRepository.load()
        prefs.defaultSleepMinutes = clamped
        preferencesRepository.save(prefs)
    }

    /// 【业务意图】：设置睡眠定时结束前的平滑淡出曲线时长（秒）并落盘保存。
    /// 【边界条件】：范围钳位至 `0...120` 秒。
    /// 【副作用】：更新偏好设置。
    public func selectFadeOutSeconds(_ seconds: Int) {
        let clamped = min(max(seconds, 0), 120)
        fadeOutSeconds = clamped
        var prefs = preferencesRepository.load()
        prefs.defaultFadeOutSeconds = clamped
        preferencesRepository.save(prefs)
    }

    /// 【业务意图】：按分钟启动睡眠陪伴定时，若音频引擎未播放且提供了候选声层则自动同步并拉起播放。
    /// 【边界条件】：最小 1 分钟，最大 180 分钟。
    /// 【副作用】：启动倒计时任务、可能启动音频引擎并触发触觉反馈。
    public func start(
        minutes: Int? = nil,
        soundscapeID: UUID? = nil,
        soundscapeName: String = "自由混音",
        fallbackLayers: [SoundLayer]? = nil
    ) async {
        let targetMinutes = min(max(minutes ?? selectedMinutes, 1), 180)
        selectDurationMinutes(targetMinutes)
        await start(
            totalSeconds: targetMinutes * 60,
            fadeOutSeconds: fadeOutSeconds,
            soundscapeID: soundscapeID,
            soundscapeName: soundscapeName,
            fallbackLayers: fallbackLayers
        )
    }

    /// 【业务意图】：按精确秒数启动睡眠定时（同时支撑生产分钟转换与单元测试秒级快速验证）。
    /// 【边界条件】：`totalSeconds` 至少 1 秒；淡出时长自动裁剪不超过 `totalSeconds`；仅在到达淡出阈值时触发一次 `fadeOutAndStop`。
    /// 【副作用】：启动音频（如有需要）与异步逐秒倒计时任务。
    public func start(
        totalSeconds: Int,
        fadeOutSeconds: Int,
        soundscapeID: UUID?,
        soundscapeName: String,
        fallbackLayers: [SoundLayer]? = nil
    ) async {
        timerTask?.cancel()
        timerTask = nil

        let safeTotal = max(1, totalSeconds)
        let safeFadeOut = min(max(fadeOutSeconds, 0), safeTotal)

        self.totalSeconds = safeTotal
        self.remainingSeconds = safeTotal
        self.fadeOutSeconds = safeFadeOut
        self.activeSoundscapeID = soundscapeID
        self.activeSoundscapeName = soundscapeName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "自由混音"
            : soundscapeName
        self.startedAt = clock.now()
        self.hasTriggeredFadeOut = false
        self.phase = .counting
        sensoryFeedback?.trigger(.sessionBoundary)

        await liveActivityManager?.startActivity(
            mode: .sleep,
            phaseLabel: SleepTimerPhase.counting.displayTitle,
            soundscapeName: self.activeSoundscapeName,
            remainingSeconds: safeTotal,
            totalSeconds: safeTotal
        )

        let engineSnapshot = await audioEngine.currentSnapshot()
        if engineSnapshot.state != .playing {
            if let fallbackLayers, engineSnapshot.activeLayerCount == 0 {
                await audioEngine.applyLayers(fallbackLayers)
            }
            try? await audioEngine.start()
        }

        if safeFadeOut >= safeTotal && safeFadeOut > 0 {
            await triggerFadeOutIfNeeded(durationSeconds: safeFadeOut)
        }

        timerTask = Task { [weak self] in
            await self?.runCountdownLoop(effectiveFadeOutSeconds: safeFadeOut)
        }
    }

    /// 【业务意图】：主动取消当前睡眠定时器，复位为空闲待机态（若已进入淡出期或需立即停机则停止引擎）。
    /// 【边界条件】：任意状态均可安全调用。
    /// 【副作用】：取消计时任务、更新 `phase = .idle` 并停止正在淡出的音频。
    public func cancel() async {
        let wasFading = phase == .fadingOut
        timerTask?.cancel()
        timerTask = nil
        hasTriggeredFadeOut = false
        phase = .idle
        remainingSeconds = selectedMinutes * 60
        totalSeconds = selectedMinutes * 60
        sensoryFeedback?.trigger(.layerToggle)

        if wasFading {
            await audioEngine.stop()
        }
        await liveActivityManager?.endActivity(
            finalPhaseLabel: "助眠已取消",
            soundscapeName: activeSoundscapeName,
            isCompleted: false,
            dismissalDelaySeconds: 0.0
        )
    }

    /// 【业务意图】：从睡眠完成态复位回待机态，准备下一次定时。
    /// 【边界条件】：仅在 `.completed` 状态有效。
    /// 【副作用】：状态迁回 `.idle`。
    public func dismissCompletion() {
        guard phase == .completed else { return }
        phase = .idle
        remainingSeconds = selectedMinutes * 60
        totalSeconds = selectedMinutes * 60
    }

    /// 【业务意图】：逐秒推进倒计时循环，在进入淡出阈值时调度平滑收声，并在归零时持久化睡眠记录。
    /// 【边界条件】：响应任务取消立即退出，绝不误触发完成落库。
    /// 【副作用】：周期性更新 `remainingSeconds`、调度音频淡出并写入 `FocusSessionRepository`。
    private func runCountdownLoop(effectiveFadeOutSeconds: Int) async {
        while remainingSeconds > 0, !Task.isCancelled {
            do {
                try await clock.sleep(seconds: 1.0)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }

            remainingSeconds = max(0, remainingSeconds - 1)

            if effectiveFadeOutSeconds > 0,
               !hasTriggeredFadeOut,
               remainingSeconds > 0,
               remainingSeconds <= effectiveFadeOutSeconds {
                await triggerFadeOutIfNeeded(durationSeconds: remainingSeconds)
            }
        }

        guard !Task.isCancelled else { return }

        if !hasTriggeredFadeOut {
            await audioEngine.stop()
        }

        phase = .completed
        sensoryFeedback?.trigger(.sessionBoundary)

        let endTime = clock.now()
        let startTime = startedAt ?? endTime.addingTimeInterval(-Double(totalSeconds))
        let session = FocusSession(
            mode: .sleep,
            soundscapeID: activeSoundscapeID,
            soundscapeName: activeSoundscapeName,
            plannedDurationSeconds: totalSeconds,
            actualDurationSeconds: totalSeconds,
            startedAt: startTime,
            endedAt: endTime,
            status: .completed
        )
        try? await sessionRepository.save(session)
        await eventPublisher?.publish(.focusSessionCompleted(session.id))
        await liveActivityManager?.endActivity(
            finalPhaseLabel: SleepTimerPhase.completed.displayTitle,
            soundscapeName: activeSoundscapeName,
            isCompleted: true,
            dismissalDelaySeconds: 4.0
        )
    }

    /// 【业务意图】：保证整个睡眠定时周期内只触发一次 `audioEngine.fadeOutAndStop`。
    /// 【边界条件】：通过 `hasTriggeredFadeOut` 锁位保护。
    /// 【副作用】：将 `phase` 切换为 `.fadingOut` 并调用音频引擎平滑淡出。
    private func triggerFadeOutIfNeeded(durationSeconds: Int) async {
        guard !hasTriggeredFadeOut else { return }
        hasTriggeredFadeOut = true
        phase = .fadingOut
        await liveActivityManager?.updateActivity(
            phaseLabel: SleepTimerPhase.fadingOut.displayTitle,
            soundscapeName: activeSoundscapeName,
            isPaused: false,
            isCompleted: false,
            remainingSeconds: remainingSeconds,
            totalSeconds: totalSeconds
        )
        await audioEngine.fadeOutAndStop(durationSeconds: max(1, durationSeconds))
    }

    /// 【业务意图】：将秒数格式化为等宽友好倒计时字符串。
    /// 【边界条件】：非负整数输入。
    /// 【副作用】：纯计算。
    public static func format(seconds: Int) -> String {
        let clamped = max(0, seconds)
        let hrs = clamped / 3_600
        let mins = (clamped % 3_600) / 60
        let secs = clamped % 60
        if hrs > 0 {
            return String(format: "%d:%02d:%02d", hrs, mins, secs)
        }
        return String(format: "%02d:%02d", mins, secs)
    }
}
