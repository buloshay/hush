import Foundation
import Observation

/// 【职责说明】：电台模式选择枚举（每日算法轮播台 / 手动心情调台）。
/// 【设计模式】：模式枚举（Radio Station Mode Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum RadioStationMode: String, CaseIterable, Identifiable, Sendable {
    case dailySchedule
    case manualCurator

    public var id: String { rawValue }

    public func displayTitle(isEnglish: Bool) -> String {
        switch self {
        case .dailySchedule: return isEnglish ? "Daily 24h Broadcast" : "每日 24h 确定电台"
        case .manualCurator: return isEnglish ? "Mood & Sound Curator" : "手动心情调台"
        }
    }
}

/// 【职责说明】：每日混音电台视图模型（独立于专注计时的第三播放模式），管理确定性 24 小时节目单、手动心情点歌、等功率平滑交叉淡变切歌、睡眠定时联动与本周最爱统计。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 状态协调者。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与迪米特法则(LoD)。
@MainActor
@Observable
public final class DailyRadioViewModel {
    private let audioEngine: AudioEngineControlling
    private let historyStore: RadioHistoryStoring
    private let sensoryFeedback: SensoryFeedbackProviding?
    public let sleepTimer: SleepTimerController?

    /// 当日确定性 24 小时电台节目单
    public private(set) var dailySchedule: DailyRadioSchedule
    /// 手动点选生成的当前电台曲目单
    public private(set) var manualPlaylist: [RadioTrackItem] = []
    /// 当前电台模式
    public private(set) var stationMode: RadioStationMode = .dailySchedule
    /// 手动调台请求配置（心情 + 期望声源）
    public var manualRequest: ManualRadioRequest = ManualRadioRequest()

    /// 电台是否处于独立连续播控状态
    public private(set) var isPlaying: Bool = false
    /// 是否正在执行跨曲目交叉淡入淡出过渡（0.0 ~ 1.0）
    public private(set) var isCrossfading: Bool = false
    public private(set) var crossfadeProgress: Double = 0.0
    /// 当前播放队列中的游标序号
    public private(set) var currentTrackIndex: Int = 0
    /// 距离下一首自动交叉切换的剩余秒数
    public private(set) var remainingSecondsInTrack: Int = 1_800
    /// 已收藏的手动电台列表
    public private(set) var savedStations: [SavedRadioStation] = []
    /// 近期收听历史流水
    public private(set) var listeningHistory: [RadioListeningRecord] = []
    /// 本周最爱 TOP 5 汇总
    public private(set) var weeklyFavorites: [RadioWeeklyFavorite] = []
    /// 轻提示文案
    public private(set) var toastMessage: String?

    private var trackAdvanceTask: Task<Void, Never>?
    private var crossfadeTask: Task<Void, Never>?
    private var currentTrackStartedAt: Date?
    private var toastTask: Task<Void, Never>?

    /// 【业务意图】：初始化每日混音电台视图模型，以当前公历日期生成 24 小时确定性电台队列并定位到当前小时节目。
    /// 【边界条件】：未按下播放前绝不擅自启动音频引擎；所有历史读自注入仓储。
    /// 【副作用】：生成今日节目单并读取历史档案。
    public init(
        audioEngine: AudioEngineControlling,
        historyStore: RadioHistoryStoring,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        sleepTimer: SleepTimerController? = nil,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) {
        self.audioEngine = audioEngine
        self.historyStore = historyStore
        self.sensoryFeedback = sensoryFeedback
        self.sleepTimer = sleepTimer

        let schedule = DailyRadioScheduleEngine.buildDailySchedule(for: referenceDate, calendar: calendar)
        self.dailySchedule = schedule
        let hour = calendar.component(.hour, from: referenceDate)
        self.currentTrackIndex = max(0, min(23, hour))
        if let initialTrack = schedule.track(atHour: hour) {
            self.remainingSecondsInTrack = initialTrack.durationMinutes * 60
        }
        self.manualPlaylist = DailyRadioScheduleEngine.buildManualPlaylist(request: ManualRadioRequest())
        refreshHistoryAndFavorites()
    }

    // MARK: - 派生展示属性

    /// 当前激活播放清单（每日 24 小时曲库或手动定制序列）
    public var activePlaylist: [RadioTrackItem] {
        stationMode == .dailySchedule ? dailySchedule.tracks : manualPlaylist
    }

    /// 正在播出曲目（无曲目时返回 `nil`）
    public var currentTrack: RadioTrackItem? {
        guard !activePlaylist.isEmpty else { return nil }
        let idx = max(0, min(currentTrackIndex, activePlaylist.count - 1))
        return activePlaylist[idx]
    }

    /// 下一曲预告
    public var nextTrack: RadioTrackItem? {
        guard activePlaylist.count > 1 else { return nil }
        let nextIdx = (currentTrackIndex + 1) % activePlaylist.count
        return activePlaylist[nextIdx]
    }

    // MARK: - 播控与平滑交叉切歌

    /// 【业务意图】：启停电台独立连续播控（第三播放模式，不依赖专注计时开关）。
    /// 【边界条件】：兼容正在运行的睡眠定时器，平滑淡出时同步停机。
    /// 【副作用】：启动或暂停 `AudioEngineControlling`。
    public func togglePlayback() async {
        if isPlaying {
            await pauseRadio()
        } else {
            await startOrResumeRadio()
        }
    }

    /// 【业务意图】：启动电台并下发当前曲目混音图层与空间混响，随后开启倒计时自动续播任务。
    /// 【边界条件】：曲目为空时安全返回。
    /// 【副作用】：激活音频引擎并记录收听起始时间戳。
    public func startOrResumeRadio() async {
        guard let track = currentTrack else { return }
        sensoryFeedback?.trigger(.sessionBoundary)
        await audioEngine.setReverbConfig(track.reverbConfig)
        await audioEngine.applyLayers(track.layers)
        do {
            try await audioEngine.start()
            isPlaying = true
            if currentTrackStartedAt == nil {
                currentTrackStartedAt = Date()
            }
            if remainingSecondsInTrack <= 0 {
                remainingSecondsInTrack = track.durationMinutes * 60
            }
            startCountdownLoop()
        } catch {
            isPlaying = false
            showToast(zh: "音频引擎暂不可用", en: "Audio engine unavailable")
        }
    }

    /// 【业务意图】：暂停电台播放并结清当前片段收听历史分钟数。
    /// 【边界条件】：可重复幂等调用。
    /// 【副作用】：暂停引擎并写入历史记录。
    public func pauseRadio() async {
        trackAdvanceTask?.cancel()
        trackAdvanceTask = nil
        crossfadeTask?.cancel()
        crossfadeTask = nil
        isCrossfading = false
        recordElapsedTrackIfNeeded()
        await audioEngine.pause()
        isPlaying = false
        sensoryFeedback?.trigger(.layerToggle)
    }

    /// 【业务意图】：切换到播放列表指定曲目并在播放态下自动执行 4.5 秒等功率交叉淡入淡出无缝过渡。
    /// 【边界条件】：索引自动循环越界安全取模。
    /// 【副作用】：结清前一首收听记录、触发平滑混音协程与新曲目启播。
    public func selectTrack(at index: Int) async {
        guard !activePlaylist.isEmpty else { return }
        let previousTrack = currentTrack
        let safeIdx = ((index % activePlaylist.count) + activePlaylist.count) % activePlaylist.count
        let targetTrack = activePlaylist[safeIdx]

        if isPlaying {
            recordElapsedTrackIfNeeded()
        }

        currentTrackIndex = safeIdx
        remainingSecondsInTrack = targetTrack.durationMinutes * 60
        currentTrackStartedAt = isPlaying ? Date() : nil
        sensoryFeedback?.trigger(.dockSwitch)

        if isPlaying {
            await performCrossfade(from: previousTrack?.layers ?? [], to: targetTrack)
        } else {
            await startOrResumeRadio()
        }
    }

    /// 【业务意图】：切往下一首曲目（触发平滑交叉淡入淡出）。
    /// 【边界条件】：循环播放 24 首队列。
    /// 【副作用】：切歌并更新预告。
    public func skipToNextTrack() async {
        await selectTrack(at: currentTrackIndex + 1)
    }

    /// 【业务意图】：切回上一首曲目。
    /// 【边界条件】：首曲目向上回环。
    /// 【副作用】：切歌并刷新播放状态。
    public func skipToPreviousTrack() async {
        await selectTrack(at: currentTrackIndex - 1)
    }

    // MARK: - 模式切换、手动编排与电台收藏

    /// 【业务意图】：切换每日确定性电台与手动心情编排模式。
    /// 【边界条件】：切换时对齐合法索引并在播控中自动交叉过渡到首曲目。
    /// 【副作用】：重置曲线游标或直接平滑接续。
    public func switchStationMode(_ mode: RadioStationMode) async {
        guard stationMode != mode else { return }
        let prevLayers = currentTrack?.layers ?? []
        stationMode = mode
        if mode == .dailySchedule {
            let hour = Calendar.current.component(.hour, from: Date())
            currentTrackIndex = max(0, min(23, hour))
        } else {
            manualPlaylist = DailyRadioScheduleEngine.buildManualPlaylist(request: manualRequest)
            currentTrackIndex = 0
        }

        if let track = currentTrack {
            remainingSecondsInTrack = track.durationMinutes * 60
            if isPlaying {
                recordElapsedTrackIfNeeded()
                currentTrackStartedAt = Date()
                await performCrossfade(from: prevLayers, to: track)
            }
        }
        sensoryFeedback?.trigger(.dockSwitch)
    }

    /// 【业务意图】：切换手动心情预设并即时生成个性化推荐序列。
    /// 【边界条件】：若当前在每日模式下操作，会自动切换进入手动模式并准备启播。
    /// 【副作用】：重新计算 `manualPlaylist`。
    public func selectMoodPreset(_ mood: RadioMoodPreset) async {
        manualRequest.mood = mood
        stationMode = .manualCurator
        let prevLayers = currentTrack?.layers ?? []
        manualPlaylist = DailyRadioScheduleEngine.buildManualPlaylist(request: manualRequest)
        currentTrackIndex = 0
        if let first = currentTrack {
            remainingSecondsInTrack = first.durationMinutes * 60
            if isPlaying {
                await performCrossfade(from: prevLayers, to: first)
            }
        }
        sensoryFeedback?.trigger(.layerToggle)
    }

    /// 【业务意图】：多选切换用户期望听到的核心声源（如“夜雨 + 清晨鸟鸣”），上限 3 路，实时重排手工电台歌单。
    /// 【边界条件】：若已达 3 路新选声源则移除最早选择。
    /// 【副作用】：更新 `manualRequest.desiredSounds` 并即时重排。
    public func toggleDesiredSound(_ kind: SoundKind) {
        if let idx = manualRequest.desiredSounds.firstIndex(of: kind) {
            manualRequest.desiredSounds.remove(at: idx)
        } else {
            if manualRequest.desiredSounds.count >= 3 {
                manualRequest.desiredSounds.removeFirst()
            }
            manualRequest.desiredSounds.append(kind)
        }
        stationMode = .manualCurator
        manualPlaylist = DailyRadioScheduleEngine.buildManualPlaylist(request: manualRequest)
        currentTrackIndex = 0
        if let first = currentTrack {
            remainingSecondsInTrack = first.durationMinutes * 60
        }
        sensoryFeedback?.trigger(.sliderDetent)
    }

    /// 【业务意图】：收藏当前手动调制的个性化电台组合。
    /// 【边界条件】：使用选中心情与期望声源名称自动组合精致双语电台台名。
    /// 【副作用】：持久化新收藏电台并刷新列表。
    public func saveCurrentManualStation() {
        let soundSuffixZh = manualRequest.desiredSounds.isEmpty
            ? ""
            : " · " + manualRequest.desiredSounds.map(\.displayName).joined(separator: " + ")
        let soundSuffixEn = manualRequest.desiredSounds.isEmpty
            ? ""
            : " · " + manualRequest.desiredSounds.map { HushBilingualContentCatalog.soundDisplayName(for: $0, language: .en) }.joined(separator: " + ")

        let station = SavedRadioStation(
            titleZh: manualRequest.mood.displayTitle(isEnglish: false) + soundSuffixZh,
            titleEn: manualRequest.mood.displayTitle(isEnglish: true) + soundSuffixEn,
            mood: manualRequest.mood,
            desiredSounds: manualRequest.desiredSounds
        )
        historyStore.saveStation(station)
        savedStations = historyStore.loadSavedStations()
        sensoryFeedback?.trigger(.achievementUnlocked)
        showToast(zh: "已收藏定制电台", en: "Custom station saved")
    }

    /// 【业务意图】：载入并立即播放一个已收藏的手动电台配方。
    /// 【边界条件】：直接装配心情和声源过滤条件并平滑淡入播放。
    /// 【副作用】：切换入手动模式并起播。
    public func loadSavedStation(_ station: SavedRadioStation) async {
        manualRequest.mood = station.mood
        manualRequest.desiredSounds = station.desiredSounds
        stationMode = .manualCurator
        manualPlaylist = DailyRadioScheduleEngine.buildManualPlaylist(request: manualRequest)
        currentTrackIndex = 0
        if let first = currentTrack {
            remainingSecondsInTrack = first.durationMinutes * 60
        }
        await startOrResumeRadio()
    }

    /// 【业务意图】：取消收藏指定自定义电台。
    /// 【边界条件】：幂等删除。
    /// 【副作用】：更新本地仓储。
    public func removeSavedStation(id: UUID) {
        historyStore.removeStation(id: id)
        savedStations = historyStore.loadSavedStations()
    }

    /// 【业务意图】：刷新今日电台节目单（在跨自然日后或测试验证时调用）并同步最近 7 日最爱排行。
    /// 【边界条件】：保持安全只读聚合。
    /// 【副作用】：刷新状态属性。
    public func refreshHistoryAndFavorites() {
        savedStations = historyStore.loadSavedStations()
        listeningHistory = historyStore.loadHistory()
        weeklyFavorites = RadioAnalyticsService.computeWeeklyFavorites(records: listeningHistory)
    }

    // MARK: - 私有协程（交叉淡变与自动连播）

    private func startCountdownLoop() {
        trackAdvanceTask?.cancel()
        trackAdvanceTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self, self.isPlaying else { return }

                // 检测睡眠定时器若已经完成静音停机，同步让电台归位暂停
                if let sleep = self.sleepTimer, sleep.phase == .completed {
                    await self.pauseRadio()
                    return
                }

                if self.remainingSecondsInTrack > 1 {
                    self.remainingSecondsInTrack -= 1
                } else {
                    await self.skipToNextTrack()
                    return
                }
            }
        }
    }

    private func performCrossfade(from oldLayers: [SoundLayer], to track: RadioTrackItem) async {
        crossfadeTask?.cancel()
        isCrossfading = true
        crossfadeProgress = 0.0
        await audioEngine.setReverbConfig(track.reverbConfig)

        // 若无旧声层或无需融合，直接瞬时装配
        if oldLayers.isEmpty {
            await audioEngine.applyLayers(track.layers)
            isCrossfading = false
            crossfadeProgress = 1.0
            startCountdownLoop()
            return
        }

        let totalSteps = 18 // 约 2.16 秒丝滑等功率交叉渐变
        crossfadeTask = Task { [weak self] in
            for step in 1...totalSteps {
                guard !Task.isCancelled, let self else { return }
                let progress = Double(step) / Double(totalSteps)
                self.crossfadeProgress = progress
                let blended = RadioCrossfadePlanner.blendLayers(
                    from: oldLayers,
                    to: track.layers,
                    progress: progress
                )
                await self.audioEngine.applyLayers(blended)
                try? await Task.sleep(for: .milliseconds(120))
            }
            guard !Task.isCancelled, let self else { return }
            self.isCrossfading = false
            self.crossfadeProgress = 1.0
            self.startCountdownLoop()
        }
    }

    private func recordElapsedTrackIfNeeded() {
        guard let started = currentTrackStartedAt, let track = currentTrack else {
            currentTrackStartedAt = nil
            return
        }
        let elapsed = max(1, Int(Date().timeIntervalSince(started).rounded()))
        currentTrackStartedAt = nil
        // 至少收听 5 秒记入历史档案（避免快速盲按切歌产生大量噪声日志）
        guard elapsed >= 5 else { return }
        let record = RadioListeningRecord(
            soundscapeID: track.soundscapeID,
            titleZh: track.titleZh,
            titleEn: track.titleEn,
            listenedSeconds: elapsed,
            listenedAt: Date(),
            isManualStation: stationMode == .manualCurator
        )
        historyStore.appendHistory(record)
        refreshHistoryAndFavorites()
    }

    private func showToast(zh: String, en: String) {
        let isEn = Locale.preferredLanguages.first?.lowercased().hasPrefix("en") == true
        toastMessage = isEn ? en : zh
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.4))
            if !Task.isCancelled {
                self?.toastMessage = nil
            }
        }
    }
}
