import Foundation
import Observation

/// 【职责说明】：watchOS「腕上呼吸教练」视图模型，离线自主驱动呼吸引导状态流转、精确在每轮相位切换瞬间激发 Taptic 脉搏，并在完成后直写 HealthKit 正念记录。
/// 【设计模式】：MVVM 视图模型 + 定时状态驱动器。
/// 【设计原则】：遵循单一职责原则(SRP)与 100% 离线可用原则。
@MainActor
@Observable
public final class WatchBreathingViewModel {
    private let sessionStore: WatchLocalSessionStore
    private let connectivity: WatchConnectivityCoordinator
    private let healthCoordinator: WatchHealthWriteCoordinator
    private let haptics: WatchHapticProviding
    private let languageManager: WatchLanguageManager

    /// 选中呼吸法
    public var selectedTechnique: WatchBreathingTechnique = .box4444
    /// 设定的循环轮数（支持表冠微调）
    public var targetCycles: Int = 6
    /// 是否正处于引导进行中
    public private(set) var isRunning: Bool = false
    /// 是否已顺利完成整组引导
    public private(set) var isCompleted: Bool = false
    /// 最新一帧状态估值
    public private(set) var evaluation: WatchBreathingEvaluation

    private var startedAt: Date?
    private var tickTask: Task<Void, Never>?
    private var lastTriggeredPhase: WatchBreathingPhase?
    private var lastTriggeredCycle: Int = 0

    /// 【业务意图】：构造手表呼吸训练教练控制器。
    /// 【边界条件】：离线无需手机连线即可直接启动。
    /// 【副作用】：初始化首帧评估参数。
    public init(
        sessionStore: WatchLocalSessionStore,
        connectivity: WatchConnectivityCoordinator,
        healthCoordinator: WatchHealthWriteCoordinator,
        haptics: WatchHapticProviding,
        languageManager: WatchLanguageManager
    ) {
        self.sessionStore = sessionStore
        self.connectivity = connectivity
        self.healthCoordinator = healthCoordinator
        self.haptics = haptics
        self.languageManager = languageManager
        let initialTechnique = WatchBreathingTechnique.box4444
        self.targetCycles = initialTechnique.defaultCycles
        self.evaluation = WatchBreathingStateMachine.evaluate(
            technique: initialTechnique,
            totalCycles: initialTechnique.defaultCycles,
            elapsedSeconds: 0
        )
    }

    public func selectTechnique(_ technique: WatchBreathingTechnique) {
        guard !isRunning else { return }
        selectedTechnique = technique
        targetCycles = technique.defaultCycles
        isCompleted = false
        evaluation = WatchBreathingStateMachine.evaluate(
            technique: technique,
            totalCycles: targetCycles,
            elapsedSeconds: 0
        )
        haptics.play(.crownDetent)
    }

    public func setTargetCycles(_ cycles: Int) {
        guard !isRunning else { return }
        let clamped = max(2, min(16, cycles))
        guard targetCycles != clamped else { return }
        targetCycles = clamped
        evaluation = WatchBreathingStateMachine.evaluate(
            technique: selectedTechnique,
            totalCycles: clamped,
            elapsedSeconds: 0
        )
        haptics.play(.crownDetent)
    }

    /// 【业务意图】：开启腕上呼吸引导，立即打响首拍吸气上行脉冲并高帧率跟踪每一相位过渡触发对应 Taptic。
    /// 【边界条件】：重复调用安全覆盖前次状态。
    /// 【副作用】：启动呼吸协程与 Taptic Engine。
    public func startSession() {
        isCompleted = false
        isRunning = true
        let now = Date()
        startedAt = now
        lastTriggeredPhase = .inhale
        lastTriggeredCycle = 1
        evaluation = WatchBreathingStateMachine.evaluate(
            technique: selectedTechnique,
            totalCycles: targetCycles,
            elapsedSeconds: 0
        )
        haptics.play(.breathInhale)

        tickTask?.cancel()
        tickTask = Task { @MainActor [weak self] in
            while let self, !Task.isCancelled, self.isRunning {
                let elapsed = Date().timeIntervalSince(now)
                let eval = WatchBreathingStateMachine.evaluate(
                    technique: self.selectedTechnique,
                    totalCycles: self.targetCycles,
                    elapsedSeconds: elapsed
                )
                self.evaluation = eval

                if eval.isCompleted {
                    await self.finishSession(elapsedSeconds: Int(round(elapsed)), completedFull: true)
                    break
                }

                // 当进入新的呼吸阶段或换轮时，准确下发 Taptic 相位信号实现闭眼引导
                if self.lastTriggeredPhase != eval.phase || self.lastTriggeredCycle != eval.currentCycle {
                    self.lastTriggeredPhase = eval.phase
                    self.lastTriggeredCycle = eval.currentCycle
                    self.haptics.play(eval.phase.hapticPattern)
                }

                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    /// 提前结束当前呼吸训练并按已训练秒数归档（满足 >=60s 即写入健康）
    public func stopSession() async {
        guard isRunning else { return }
        let elapsed = startedAt.map { Int(round(Date().timeIntervalSince($0))) } ?? 0
        await finishSession(elapsedSeconds: elapsed, completedFull: false)
    }

    private func finishSession(elapsedSeconds: Int, completedFull: Bool) async {
        tickTask?.cancel()
        tickTask = nil
        isRunning = false
        isCompleted = completedFull

        if completedFull {
            haptics.play(.breathCompleted)
        } else {
            haptics.play(.sleepFadeStop)
        }

        if elapsedSeconds >= 60 {
            let start = startedAt ?? Date().addingTimeInterval(TimeInterval(-elapsedSeconds))
            let title = selectedTechnique.localizedTitle(isEnglish: languageManager.isEnglish)
            let record = WatchSessionRecordSummary(
                kind: .breathing,
                origin: .watch,
                title: title,
                durationSeconds: elapsedSeconds,
                startedAt: start,
                endedAt: Date(),
                completedCycles: evaluation.currentCycle
            )
            sessionStore.appendWatchSession(
                record,
                activeSoundscapeName: sessionStore.todayStats.topSoundscapeName,
                isAudioPlaying: false
            )
            _ = await healthCoordinator.writeIfEligible(record: record)
            await connectivity.sendCommand(.reportWatchCompletedSession(record), queueIfOffline: true)
        }
    }
}
