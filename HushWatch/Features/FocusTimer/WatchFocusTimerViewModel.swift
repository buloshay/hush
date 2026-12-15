import Foundation
import Observation

/// 【职责说明】：watchOS「专注计时」状态机与双端同步协调 ViewModel，支持独立离线起停、手表旋冠微调、联动带起 iPhone 声景、完成写入 Watch HealthKit 与补账同步。
/// 【设计模式】：MVVM 视图模型 + 状态机模式（Focus State Machine）。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)。
@MainActor
@Observable
public final class WatchFocusTimerViewModel {
    /// 手腕快捷预设时长（分钟）
    public static let presetMinutes: [Int] = [10, 15, 25, 45, 60]

    private let audioEngine: WatchAudioEngineProtocol
    private let sessionStore: WatchLocalSessionStore
    private let connectivity: WatchConnectivityCoordinator
    private let healthCoordinator: WatchHealthWriteCoordinator
    private let haptics: WatchHapticProviding
    private let languageManager: WatchLanguageManager

    /// 用户设定的腕上专注分钟数
    public var selectedMinutes: Int
    /// 若已联机，启动腕上专注时是否联动同时唤醒手机端背景声景（不开启则纯用手表本机/静音）
    public var triggerPhoneAudioWhenConnected: Bool = true
    /// 本机独立运行阶段
    public private(set) var localPhase: WatchTimerPhase = .idle
    /// 本机总秒数
    public private(set) var totalSeconds: Int
    /// 本机剩余秒数
    public private(set) var remainingSeconds: Int
    /// 本机预期终止时刻（支撑息屏重亮零延迟精准校准）
    public private(set) var targetEndDate: Date?
    /// 最近完成祝贺提示条
    public private(set) var completedBannerText: String?

    private var tickerTask: Task<Void, Never>?
    private var startedAt: Date?

    /// 【业务意图】：构造手表端专注计时视图模型，恢复上次偏好分钟数。
    /// 【边界条件】：默认 25 分钟标准番茄钟。
    /// 【副作用】：读取本地设置。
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

        let saved = sessionStore.savedFocusMinutes
        self.selectedMinutes = saved
        self.totalSeconds = saved * 60
        self.remainingSeconds = saved * 60
    }

    /// 是否正在镜像显示由 iPhone 侧主导的专注会话（且手表本地并未自行启动独立专注）
    public var isMirroringPhoneSession: Bool {
        guard localPhase == .idle || localPhase == .completed else { return false }
        guard let remote = connectivity.mirroredPhoneSession, remote.kind == .focus else { return false }
        return remote.phase == .focusing || remote.phase == .paused
    }

    /// 对 UI 统一呈现的权威当前计时阶段（本地活跃优先，否则映射 iPhone 镜像）
    public var displayPhase: WatchTimerPhase {
        if localPhase.isSessionActive || localPhase == .completed {
            return localPhase
        }
        if let remote = connectivity.mirroredPhoneSession, remote.kind == .focus {
            return remote.phase
        }
        return localPhase
    }

    /// 计算用于显示的实时剩余秒数（参考抬腕瞬间的 `referenceDate`）
    public func effectiveRemainingSeconds(at referenceDate: Date = Date()) -> Int {
        if localPhase == .focusing, let targetEndDate {
            return max(0, Int(ceil(targetEndDate.timeIntervalSince(referenceDate))))
        }
        if localPhase == .paused {
            return remainingSeconds
        }
        if isMirroringPhoneSession, let remote = connectivity.mirroredPhoneSession {
            return remote.effectiveRemainingSeconds(at: referenceDate)
        }
        return selectedMinutes * 60
    }

    /// 计算用于环形表盘绘制的完成进度（0.0 ~ 1.0）
    public func progress(at referenceDate: Date = Date()) -> Double {
        if isMirroringPhoneSession, let remote = connectivity.mirroredPhoneSession {
            return remote.progress(at: referenceDate)
        }
        guard displayPhase == .focusing || displayPhase == .paused || displayPhase == .completed else {
            return 0
        }
        guard totalSeconds > 0 else { return 0 }
        let rem = Double(effectiveRemainingSeconds(at: referenceDate))
        return min(1.0, max(0.0, 1.0 - rem / Double(totalSeconds)))
    }

    /// 更新专注预设时长（仅空闲或已完成时允许调整）
    public func setMinutes(_ minutes: Int) {
        let clamped = max(5, min(90, minutes))
        guard selectedMinutes != clamped else { return }
        selectedMinutes = clamped
        sessionStore.savedFocusMinutes = clamped
        if !localPhase.isSessionActive {
            totalSeconds = clamped * 60
            remainingSeconds = clamped * 60
            completedBannerText = nil
        }
        haptics.play(.crownDetent)
    }

    /// 【业务意图】：在手腕端发起专注会话；若已连接且开关启用则同时通知 iPhone 带起主引擎声景并同步会话状态，否则纯用手表独立计时与本机声景。
    /// 【边界条件】：当前正镜像手机活跃会话时不重复开新，防止双端会话冲突。
    /// 【副作用】：启动倒计时任务、触觉与音频触发、刷新复杂功能及同步对端。
    public func startFocus() async {
        guard !isMirroringPhoneSession else { return }
        completedBannerText = nil
        haptics.play(.focusStarted)

        let seconds = selectedMinutes * 60
        totalSeconds = seconds
        remainingSeconds = seconds
        let now = Date()
        startedAt = now
        targetEndDate = now.addingTimeInterval(TimeInterval(seconds))
        localPhase = .focusing

        let activePreset = currentActiveSoundscapePreset()
        let presetName = activePreset.localizedName(isEnglish: languageManager.isEnglish)

        if connectivity.connectionPhase == .connected && triggerPhoneAudioWhenConnected {
            await connectivity.sendCommand(.startFocus(
                minutes: selectedMinutes,
                soundscapeID: activePreset.id,
                soundscapeName: presetName
            ))
        } else if !audioEngine.isPlaying {
            await audioEngine.loadSoundscape(activePreset, autoPlay: true)
        }

        publishFocusComplicationAndEnvelope(phase: .focusing, endDate: targetEndDate, name: presetName)
        startTickerLoop()
    }

    /// 暂停（自动分流遥控 iPhone 或暂停腕上本地计时）
    public func pause() async {
        haptics.play(.crownDetent)
        if isMirroringPhoneSession {
            await connectivity.sendCommand(.pauseFocus)
            return
        }
        guard localPhase == .focusing else { return }
        remainingSeconds = effectiveRemainingSeconds()
        targetEndDate = nil
        localPhase = .paused
        tickerTask?.cancel()
        tickerTask = nil

        if audioEngine.isPlaying {
            await audioEngine.stopPlayback()
        }
        publishFocusComplicationAndEnvelope(
            phase: .paused,
            endDate: nil,
            name: currentActiveSoundscapePreset().localizedName(isEnglish: languageManager.isEnglish)
        )
    }

    /// 继续恢复计时
    public func resume() async {
        haptics.play(.focusStarted)
        if isMirroringPhoneSession {
            await connectivity.sendCommand(.resumeFocus)
            return
        }
        guard localPhase == .paused else { return }
        targetEndDate = Date().addingTimeInterval(TimeInterval(remainingSeconds))
        localPhase = .focusing
        if !(connectivity.connectionPhase == .connected && triggerPhoneAudioWhenConnected) {
            await audioEngine.startPlayback()
        }
        publishFocusComplicationAndEnvelope(
            phase: .focusing,
            endDate: targetEndDate,
            name: currentActiveSoundscapePreset().localizedName(isEnglish: languageManager.isEnglish)
        )
        startTickerLoop()
    }

    /// 提前结束或完成归档
    public func stop() async {
        if isMirroringPhoneSession {
            haptics.play(.sleepFadeStop)
            await connectivity.sendCommand(.stopFocus)
            return
        }
        guard localPhase == .focusing || localPhase == .paused else { return }
        let rem = effectiveRemainingSeconds()
        let elapsed = max(0, totalSeconds - rem)
        await finishLocalSession(elapsedSeconds: elapsed, didCompleteFullDuration: false)
    }

    private func startTickerLoop() {
        tickerTask?.cancel()
        tickerTask = Task { @MainActor [weak self] in
            while let self, !Task.isCancelled, self.localPhase == .focusing {
                let rem = self.effectiveRemainingSeconds()
                self.remainingSeconds = rem
                if rem <= 0 {
                    await self.finishLocalSession(elapsedSeconds: self.totalSeconds, didCompleteFullDuration: true)
                    break
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func finishLocalSession(elapsedSeconds: Int, didCompleteFullDuration: Bool) async {
        tickerTask?.cancel()
        tickerTask = nil
        targetEndDate = nil

        if audioEngine.isPlaying {
            await audioEngine.fadeOutAndStop(durationSeconds: 1.8)
        }
        if connectivity.connectionPhase == .connected && triggerPhoneAudioWhenConnected && !didCompleteFullDuration {
            await connectivity.sendCommand(.stopFocus)
        }

        if didCompleteFullDuration {
            localPhase = .completed
            haptics.play(.focusCompleted)
            completedBannerText = WatchL10n.text(.focusCompletedTitle, language: languageManager.selectedLanguage)
        } else {
            localPhase = .idle
            haptics.play(.sleepFadeStop)
        }

        let activePreset = currentActiveSoundscapePreset()
        let name = activePreset.localizedName(isEnglish: languageManager.isEnglish)

        // 满 60 秒即记录到腕上统计、直写 HealthKit，并向 iPhone 队列补账同步
        if elapsedSeconds >= 60 {
            let start = startedAt ?? Date().addingTimeInterval(TimeInterval(-elapsedSeconds))
            let record = WatchSessionRecordSummary(
                kind: .focus,
                origin: .watch,
                title: name,
                durationSeconds: elapsedSeconds,
                startedAt: start,
                endedAt: Date()
            )
            sessionStore.appendWatchSession(
                record,
                activeSoundscapeName: name,
                isAudioPlaying: false
            )
            _ = await healthCoordinator.writeIfEligible(record: record)
            await connectivity.sendCommand(.reportWatchCompletedSession(record), queueIfOffline: true)
        } else {
            publishFocusComplicationAndEnvelope(phase: localPhase, endDate: nil, name: name)
        }

        remainingSeconds = selectedMinutes * 60
        totalSeconds = selectedMinutes * 60
    }

    private func publishFocusComplicationAndEnvelope(phase: WatchTimerPhase, endDate: Date?, name: String) {
        let preset = currentActiveSoundscapePreset()
        let activeState: WatchActiveSessionState? = phase.isSessionActive
            ? WatchActiveSessionState(
                kind: .focus,
                phase: phase,
                origin: .watch,
                totalSeconds: totalSeconds,
                remainingSeconds: effectiveRemainingSeconds(),
                targetEndDate: endDate,
                soundscapeID: preset.id,
                soundscapeName: name
            )
            : nil

        sessionStore.publishComplicationState(
            activeSoundscapeName: name,
            isAudioPlaying: audioEngine.isPlaying || connectivity.isPhonePlaying,
            activeTimerPhase: phase,
            activeTimerEndDate: endDate,
            preferredLanguageCode: languageManager.selectedLanguage.rawValue,
            reloadWidgets: true
        )
        connectivity.pushWatchEnvelope(
            activeSoundscapeID: preset.id,
            activeSoundscapeName: name,
            activeSession: activeState
        )
    }

    private func currentActiveSoundscapePreset() -> WatchSoundscapePresetDTO {
        if let activeID = audioEngine.activeSoundscapeID,
           let matched = sessionStore.soundscapes.first(where: { $0.id == activeID }) {
            return matched
        }
        return sessionStore.soundscapes.first ?? WatchSoundscapeCatalog.builtInPresets[0]
    }
}
