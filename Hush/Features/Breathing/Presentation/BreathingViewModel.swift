import Foundation
import Observation

/// 【职责说明】：呼吸引导教练视图模型，驱动 `BreathingStateMachine` 高频节律心跳、相位触觉脉冲、可选声景潮汐音量联动及训练历史入库。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 状态机托管 + 依赖注入（DI）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与迪米特法则(LoD)。
@MainActor
@Observable
public final class BreathingViewModel {
    private let audioEngine: AudioEngineControlling
    private let sessionRepository: FocusSessionRepository
    private let preferencesRepository: PreferencesRepository
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let eventPublisher: DomainEventPublishing?
    private let clock: TimerClockProtocol

    /// 供关联记录展示的当前声景 ID（可选）
    public let activeSoundscapeID: UUID?
    /// 供界面与会话记录保存的当前声景名称
    public let activeSoundscapeName: String

    /// 供界面直接绑定的可选训练轮数预设
    public static let cyclePresets: [Int] = [4, 6, 8, 12, 16]

    /// 当前选定的呼吸流派
    public private(set) var selectedTechnique: BreathingTechnique = .box4444
    /// 设定目标轮数
    public private(set) var targetCycles: Int = 8
    /// 呼吸引导状态机实例
    public private(set) var machine = BreathingStateMachine()
    /// 是否将呼吸节律温和调制当前播放中的声景主音量
    public var syncSoundscapeVolume: Bool = true
    /// 完成呼吸训练后的仪式感摘要卡片
    public private(set) var completionSummary: BreathingSessionSummary?
    /// 顶部操作轻提示
    public private(set) var toastMessage: String?

    private var tickerTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var capturedBaseVolume: Double?
    private var sessionStartedAt: Date?
    private var lastAudioSyncTimestamp: Date = .distantPast

    /// 【业务意图】：注入音频引擎、会话仓储、偏好仓储、触觉反馈、事件总线与时钟依赖，构造呼吸训练协调器。
    /// 【边界条件】：默认使用 `SystemTimerClock()`；测试场景可传入自定义桩时钟。
    /// 【副作用】：从偏好仓库读取基础主音量作为默认潮汐基准。
    public init(
        audioEngine: AudioEngineControlling,
        sessionRepository: FocusSessionRepository,
        preferencesRepository: PreferencesRepository,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        eventPublisher: DomainEventPublishing? = nil,
        clock: TimerClockProtocol = SystemTimerClock(),
        activeSoundscapeID: UUID? = nil,
        activeSoundscapeName: String = "静谧环境音"
    ) {
        self.audioEngine = audioEngine
        self.sessionRepository = sessionRepository
        self.preferencesRepository = preferencesRepository
        self.sensoryFeedback = sensoryFeedback
        self.eventPublisher = eventPublisher
        self.clock = clock
        self.activeSoundscapeID = activeSoundscapeID
        self.activeSoundscapeName = activeSoundscapeName
    }

    // MARK: - 只读派生属性

    /// 是否正处于引导中或暂停状态
    public var isSessionActive: Bool {
        machine.state == .running || machine.state == .paused
    }

    /// 当前格式化预计总时长文本
    public var plannedDurationText: String {
        let totalSecs = Int((selectedTechnique.cycleDurationSeconds * Double(targetCycles)).rounded())
        return SleepTimerController.format(seconds: totalSecs)
    }

    // MARK: - 呼吸配置与控制命令

    /// 【业务意图】：切换呼吸方法并在待机态下重置到该方法推荐轮数。
    /// 【边界条件】：训练进行中禁止切换流派以保证相位连续性。
    /// 【副作用】：更新 `selectedTechnique` 与 `targetCycles`。
    public func selectTechnique(_ technique: BreathingTechnique) {
        guard !isSessionActive else { return }
        selectedTechnique = technique
        targetCycles = technique.recommendedCycles
        completionSummary = nil
        sensoryFeedback?.trigger(.dockSwitch)
    }

    /// 【业务意图】：设定目标呼吸轮数。
    /// 【边界条件】：仅在非运行态生效，轮数限制在 `1...30`。
    /// 【副作用】：更新 `targetCycles`。
    public func selectTargetCycles(_ cycles: Int) {
        guard !isSessionActive else { return }
        targetCycles = min(max(1, cycles), 30)
        sensoryFeedback?.trigger(.sliderDetent)
    }

    /// 【业务意图】：切换「声景呼吸联动」模式；关闭时立即无损归还原始基准音量。
    /// 【边界条件】：无外部状态破坏。
    /// 【副作用】：若曾临时调制主音量，立刻恢复到基线音量。
    public func setSyncSoundscapeVolume(_ enabled: Bool) async {
        syncSoundscapeVolume = enabled
        sensoryFeedback?.trigger(.layerToggle)
        if !enabled {
            await restoreBaseMasterVolumeIfNeeded()
        } else if machine.state == .running {
            await captureBaseVolumeIfNeeded()
        }
    }

    /// 【业务意图】：启动呼吸引导会话，开启 60Hz/20Hz 节律驱动循环与首批吸气触觉脉冲。
    /// 【边界条件】：清理旧摘要与旧定时任务；若声景正在播放且开启联动则记录原始主音量基线。
    /// 【副作用】：触发触觉脉冲并开启周期调度任务。
    public func startTraining() async {
        tickerTask?.cancel()
        completionSummary = nil
        sessionStartedAt = clock.now()

        let firstPhase = machine.start(technique: selectedTechnique, targetCycles: targetCycles)
        sensoryFeedback?.trigger(firstPhase.tactileEvent)

        if syncSoundscapeVolume {
            await captureBaseVolumeIfNeeded()
        }
        startTickerLoop()
    }

    /// 【业务意图】：暂停当前呼吸训练并在暂停态下平稳复位声景音量。
    /// 【边界条件】：仅 `.running` 状态响应。
    /// 【副作用】：停止时钟任务并恢复音频基线音量。
    public func pauseTraining() async {
        guard machine.state == .running else { return }
        tickerTask?.cancel()
        tickerTask = nil
        machine.pause()
        sensoryFeedback?.trigger(.dockSwitch)
        await restoreBaseMasterVolumeIfNeeded()
    }

    /// 【业务意图】：恢复暂停的呼吸训练并重新锁定声景潮汐基线音量。
    /// 【边界条件】：仅 `.paused` 状态响应。
    /// 【副作用】：重启动画时钟与声景联动。
    public func resumeTraining() async {
        guard machine.state == .paused else { return }
        if syncSoundscapeVolume {
            await captureBaseVolumeIfNeeded()
        }
        machine.resume()
        sensoryFeedback?.trigger(machine.currentStep.kind.tactileEvent)
        startTickerLoop()
    }

    /// 【业务意图】：提前结束并安全重置呼吸训练；若已至少练满 1 轮或超过 15 秒则作为部分记录入库。
    /// 【边界条件】：无论是否写入历史均绝对归还音频引擎基准音量。
    /// 【副作用】：取消后台时钟、可能持久化 `.breathing` 会话记录。
    public func stopAndResetTraining() async {
        tickerTask?.cancel()
        tickerTask = nil

        let cyclesDone = machine.completedCycles
        let secondsDone = Int(machine.totalElapsedSeconds.rounded())
        let plannedSecs = Int((selectedTechnique.cycleDurationSeconds * Double(targetCycles)).rounded())
        let wasActive = isSessionActive
        machine.reset()

        await restoreBaseMasterVolumeIfNeeded()

        if wasActive && (cyclesDone >= 1 || secondsDone >= 15) {
            await persistBreathingSession(
                plannedSeconds: plannedSecs,
                actualSeconds: max(1, secondsDone),
                completedCycles: cyclesDone,
                status: .cancelled
            )
            showToast("已记录 \(cyclesDone) 轮呼吸训练")
        }
    }

    /// 【业务意图】：收起完成庆祝卡并回到待机配置态。
    /// 【边界条件】：纯界面状态复位。
    /// 【副作用】：置空 `completionSummary` 并重置状态机。
    public func dismissCompletionSummary() {
        completionSummary = nil
        machine.reset()
        sensoryFeedback?.trigger(.dockSwitch)
    }

    /// 【业务意图】：页面离开或释放时务必撤销计时器并无条件恢复主音量为原始值。
    /// 【边界条件】：任何状态下退出全屏封面均应调用，防止主音量长期停留在呼吸调制位置。
    /// 【副作用】：终止定时器并复位音频音量。
    public func cleanupOnExit() async {
        tickerTask?.cancel()
        tickerTask = nil
        await restoreBaseMasterVolumeIfNeeded()
        if isSessionActive {
            machine.reset()
        }
    }

    // MARK: - 内部节律驱动、音频联动与落库

    private func startTickerLoop() {
        tickerTask?.cancel()
        tickerTask = Task { [weak self] in
            guard let self else { return }
            let tickSeconds = 0.05
            while !Task.isCancelled && self.machine.state == .running {
                do {
                    try await self.clock.sleep(seconds: tickSeconds)
                } catch {
                    break
                }
                guard !Task.isCancelled, self.machine.state == .running else { break }

                let result = self.machine.advance(deltaSeconds: tickSeconds)
                if let enteredPhase = result.enteredPhase {
                    self.sensoryFeedback?.trigger(enteredPhase.tactileEvent)
                }

                if self.syncSoundscapeVolume && !result.didCompleteSession {
                    await self.applySoundscapeBreathingModulationIfNeeded()
                }

                if result.didCompleteSession {
                    await self.handleSessionCompleted()
                    break
                }
            }
        }
    }

    private func handleSessionCompleted() async {
        tickerTask = nil
        await restoreBaseMasterVolumeIfNeeded()
        sensoryFeedback?.trigger(.sessionBoundary)

        let plannedSecs = Int((selectedTechnique.cycleDurationSeconds * Double(targetCycles)).rounded())
        let actualSecs = max(plannedSecs, Int(machine.totalElapsedSeconds.rounded()))

        await persistBreathingSession(
            plannedSeconds: plannedSecs,
            actualSeconds: actualSecs,
            completedCycles: machine.completedCycles,
            status: .completed
        )

        completionSummary = BreathingSessionSummary(
            technique: selectedTechnique,
            completedCycles: machine.completedCycles,
            durationSeconds: actualSecs,
            syncedWithSoundscape: syncSoundscapeVolume,
            completedAt: clock.now()
        )
    }

    private func persistBreathingSession(
        plannedSeconds: Int,
        actualSeconds: Int,
        completedCycles: Int,
        status: SessionCompletionStatus
    ) async {
        let session = FocusSession(
            mode: .breathing,
            soundscapeID: activeSoundscapeID,
            soundscapeName: "\(selectedTechnique.title) · \(activeSoundscapeName)",
            plannedDurationSeconds: plannedSeconds,
            actualDurationSeconds: actualSeconds,
            startedAt: sessionStartedAt ?? clock.now(),
            endedAt: clock.now(),
            status: status,
            breathingCycles: completedCycles
        )
        try? await sessionRepository.save(session)
        await eventPublisher?.publish(.focusSessionCompleted(session.id))
    }

    private func captureBaseVolumeIfNeeded() async {
        guard capturedBaseVolume == nil else { return }
        let snap = await audioEngine.currentSnapshot()
        if snap.state == .playing || snap.state == .preparing {
            capturedBaseVolume = snap.masterVolume
        } else {
            capturedBaseVolume = preferencesRepository.load().lastMasterVolume
        }
    }

    private func applySoundscapeBreathingModulationIfNeeded() async {
        let now = clock.now()
        guard now.timeIntervalSince(lastAudioSyncTimestamp) >= 0.08 else { return }
        lastAudioSyncTimestamp = now

        let snap = await audioEngine.currentSnapshot()
        guard snap.state == .playing else { return }
        let base = capturedBaseVolume ?? preferencesRepository.load().lastMasterVolume
        let mult = machine.currentStep.kind.soundscapeVolumeMultiplier(phaseProgress: machine.phaseProgress)
        let modulated = min(max(base * mult, 0.05), 1.0)
        await audioEngine.setMasterVolume(modulated)
    }

    private func restoreBaseMasterVolumeIfNeeded() async {
        guard let base = capturedBaseVolume else { return }
        capturedBaseVolume = nil
        await audioEngine.setMasterVolume(base)
    }

    private func showToast(_ text: String) {
        toastTask?.cancel()
        toastMessage = text
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }
}
