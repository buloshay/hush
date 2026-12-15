import Foundation
import Observation

/// 【职责说明】：watchOS 端独立伴眠定时器控制器，支持表冠自定义入睡时长与末段渐弱收声窗口，自动联动手表本机平滑淡出及 HealthKit 卧床直写。
/// 【设计模式】：MVVM 视图模型 + 状态机（Sleep Timer Controller）。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)。
@MainActor
@Observable
public final class WatchSleepTimerViewModel {
    /// 伴眠快捷预设时长（分钟）
    public static let presetMinutes: [Int] = [10, 15, 30, 45, 60]
    /// 末段渐弱平滑窗口（分钟）
    public static let fadeWindowOptions: [Int] = [1, 3, 5]

    private let audioEngine: WatchAudioEngineProtocol
    private let sessionStore: WatchLocalSessionStore
    private let connectivity: WatchConnectivityCoordinator
    private let healthCoordinator: WatchHealthWriteCoordinator
    private let haptics: WatchHapticProviding
    private let languageManager: WatchLanguageManager

    /// 用户设定的伴眠总时长（分钟）
    public var selectedMinutes: Int
    /// 末段渐弱时长（分钟）
    public var fadeMinutes: Int = 3
    /// 联机时是否同时指示 iPhone 启动助眠渐弱
    public var mirrorToPhone: Bool = false

    /// 当前伴眠状态阶段（`.idle` / `.sleeping` / `.fadingOut`）
    public private(set) var phase: WatchTimerPhase = .idle
    public private(set) var totalSeconds: Int
    public private(set) var remainingSeconds: Int
    public private(set) var targetEndDate: Date?

    private var timerTask: Task<Void, Never>?
    private var startedAt: Date?

    /// 【业务意图】：构造手表伴眠定时器视图模型，恢复默认伴眠时长。
    /// 【边界条件】：默认 30 分钟入睡倒计时。
    /// 【副作用】：读取本地缓存设置。
    public init(
        audioEngine: WatchAudioEngineProtocol,
        sessionStore: WatchLocalSessionStore,
        connectivity: WatchConnectivityCoordinator,
        healthCoordinator: WatchHealthWriteCoordinator,
        haptics: WatchHapticProviding,
        languageManager: WatchLanguageManager
    ) {
        self.audioEngine = audioEngine
        self.sessionStore = sessionStore
        self.connectivity = connectivity
        self.healthCoordinator = healthCoordinator
        self.haptics = haptics
        self.languageManager = languageManager

        let saved = sessionStore.savedSleepMinutes
        self.selectedMinutes = saved
        self.totalSeconds = saved * 60
        self.remainingSeconds = saved * 60
    }

    public func effectiveRemainingSeconds(at referenceDate: Date = Date()) -> Int {
        guard phase == .sleeping || phase == .fadingOut, let targetEndDate else {
            return selectedMinutes * 60
        }
        return max(0, Int(ceil(targetEndDate.timeIntervalSince(referenceDate))))
    }

    public func progress(at referenceDate: Date = Date()) -> Double {
        guard phase == .sleeping || phase == .fadingOut, totalSeconds > 0 else { return 0 }
        let rem = Double(effectiveRemainingSeconds(at: referenceDate))
        return min(1.0, max(0.0, 1.0 - rem / Double(totalSeconds)))
    }

    public func setMinutes(_ minutes: Int) {
        let clamped = max(5, min(90, minutes))
        guard selectedMinutes != clamped else { return }
        selectedMinutes = clamped
        sessionStore.savedSleepMinutes = clamped
        if phase == .idle {
            totalSeconds = clamped * 60
            remainingSeconds = clamped * 60
        }
        haptics.play(.crownDetent)
    }

    public func cycleFadeMinutes() {
        haptics.play(.crownDetent)
        guard let idx = Self.fadeWindowOptions.firstIndex(of: fadeMinutes) else {
            fadeMinutes = 3
            return
        }
        fadeMinutes = Self.fadeWindowOptions[(idx + 1) % Self.fadeWindowOptions.count]
    }

    /// 【业务意图】：启动手表伴眠倒计时，自动唤醒本机助眠声景并在最后数分钟平滑余弦淡出直至安静停机。
    /// 【边界条件】：淡出时长始终不大于总时长；触发时轻触一次启动反馈，避免过强振动。
    /// 【副作用】：驱动本机音频、刷新复杂功能并按开关联动手机伴眠。
    public func startSleep() async {
        haptics.play(.focusStarted)
        let seconds = selectedMinutes * 60
        totalSeconds = seconds
        remainingSeconds = seconds
        let now = Date()
        startedAt = now
        targetEndDate = now.addingTimeInterval(TimeInterval(seconds))
        phase = .sleeping

        let preset = currentSoundscapePreset()
        let presetName = preset.localizedName(isEnglish: languageManager.isEnglish)

        if !audioEngine.isPlaying {
            await audioEngine.loadSoundscape(preset, autoPlay: true)
        }
        if mirrorToPhone && connectivity.connectionPhase == .connected {
            await connectivity.sendCommand(.startSleep(
                minutes: selectedMinutes,
                soundscapeID: preset.id,
                soundscapeName: presetName
            ))
        }

        publishState(phase: .sleeping, name: presetName)
        runSleepLoop(presetName: presetName)
    }

    /// 手动取消伴眠
    public func cancelSleep() async {
        haptics.play(.sleepFadeStop)
        timerTask?.cancel()
        timerTask = nil
        targetEndDate = nil
        phase = .idle
        remainingSeconds = selectedMinutes * 60

        await audioEngine.stopPlayback()
        if mirrorToPhone && connectivity.connectionPhase == .connected {
            await connectivity.sendCommand(.stopSleep)
        }
        publishState(phase: .idle, name: currentSoundscapePreset().localizedName(isEnglish: languageManager.isEnglish))
    }

    private func runSleepLoop(presetName: String) {
        timerTask?.cancel()
        let fadeTriggerSeconds = min(totalSeconds / 2, fadeMinutes * 60)

        timerTask = Task { @MainActor [weak self] in
            var hasStartedFade = false
            while let self, !Task.isCancelled, (self.phase == .sleeping || self.phase == .fadingOut) {
                let rem = self.effectiveRemainingSeconds()
                self.remainingSeconds = rem

                if !hasStartedFade && rem <= fadeTriggerSeconds && rem > 0 {
                    hasStartedFade = true
                    self.phase = .fadingOut
                    self.publishState(phase: .fadingOut, name: presetName)
                    Task { @MainActor [weak self] in
                        await self?.audioEngine.fadeOutAndStop(durationSeconds: TimeInterval(max(2, rem)))
                    }
                }

                if rem <= 0 {
                    await self.finishSleepCompleted(presetName: presetName)
                    break
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func finishSleepCompleted(presetName: String) async {
        timerTask?.cancel()
        timerTask = nil
        targetEndDate = nil
        phase = .idle

        if audioEngine.isPlaying {
            await audioEngine.stopPlayback()
        }

        if totalSeconds >= 60 {
            let start = startedAt ?? Date().addingTimeInterval(TimeInterval(-totalSeconds))
            let record = WatchSessionRecordSummary(
                kind: .sleep,
                origin: .watch,
                title: presetName,
                durationSeconds: totalSeconds,
                startedAt: start,
                endedAt: Date()
            )
            sessionStore.appendWatchSession(
                record,
                activeSoundscapeName: presetName,
                isAudioPlaying: false
            )
            _ = await healthCoordinator.writeIfEligible(record: record)
            await connectivity.sendCommand(.reportWatchCompletedSession(record), queueIfOffline: true)
        } else {
            publishState(phase: .idle, name: presetName)
        }

        remainingSeconds = selectedMinutes * 60
    }

    private func publishState(phase: WatchTimerPhase, name: String) {
        sessionStore.publishComplicationState(
            activeSoundscapeName: name,
            isAudioPlaying: audioEngine.isPlaying,
            activeTimerPhase: phase,
            activeTimerEndDate: targetEndDate,
            preferredLanguageCode: languageManager.selectedLanguage.rawValue,
            reloadWidgets: true
        )
    }

    private func currentSoundscapePreset() -> WatchSoundscapePresetDTO {
        if let activeID = audioEngine.activeSoundscapeID,
           let matched = sessionStore.soundscapes.first(where: { $0.id == activeID }) {
            return matched
        }
        return sessionStore.soundscapes.first ?? WatchSoundscapeCatalog.builtInPresets[0]
    }
}
