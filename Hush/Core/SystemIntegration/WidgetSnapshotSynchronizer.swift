import Foundation

/// 【职责说明】：主应用向 App Groups 共享容器同步小组件快照的聚合与调度服务。
/// 【设计模式】：纯函数构建器 + 异步事件观察同步器（Snapshot Builder + Observer Synchronizer）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与可测试性原则（时间点与日历可注入）。
public enum WidgetSnapshotBuilder: Sendable {
    /// 【业务意图】：由全量声景、历史会话及当前引擎播放态纯函数构建桌面小组件所需快照。
    /// 【边界条件】：优先精选已收藏声景置顶展示（最多 3 组）；今日专注分钟数按 `calendar.startOfDay(for: now)` 精确统计。
    /// 【副作用】：纯计算，无 I/O 或存储副作用。
    public static func buildSnapshot(
        soundscapes: [Soundscape],
        sessions: [FocusSession],
        activeSoundscapeID: UUID?,
        isAudioPlaying: Bool,
        activeThemeID: String = HushThemeID.nocturnalAtelier.rawValue,
        preferredLanguageCode: String? = nil,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> SharedWidgetSnapshot {
        let sourceSoundscapes = soundscapes.isEmpty ? BuiltInSoundscapeCatalog.presets : soundscapes
        let sortedForWidget = sourceSoundscapes.sorted { lhs, rhs in
            if lhs.isFavorite != rhs.isFavorite {
                return lhs.isFavorite && !rhs.isFavorite
            }
            if lhs.isBuiltIn != rhs.isBuiltIn {
                return !lhs.isBuiltIn && rhs.isBuiltIn
            }
            return lhs.updatedAt > rhs.updatedAt
        }

        let summaryMapper: (Soundscape) -> SharedSoundscapeSummary = { item in
            let activeLayers = item.layers.filter { !$0.isMuted && $0.volume > 0.001 }
            return SharedSoundscapeSummary(
                id: item.id,
                name: item.name,
                subtitle: item.subtitle,
                isFavorite: item.isFavorite,
                layerSymbols: activeLayers.map(\.kind.semanticSymbolName),
                layerCount: activeLayers.count
            )
        }
        let featured = sortedForWidget.prefix(3).map(summaryMapper)
        let recommendedPool = sourceSoundscapes.prefix(6).map(summaryMapper)

        let overview = ProfileAnalyticsService.computeOverview(
            sessions: sessions,
            now: now,
            calendar: calendar
        )
        let insights = ProfileAnalyticsService.computeInsights(
            sessions: sessions,
            soundscapes: sourceSoundscapes
        )

        let todaySeconds = sessions
            .filter { $0.mode == .focus && calendar.isDate($0.startedAt, inSameDayAs: now) }
            .reduce(0) { $0 + $1.actualDurationSeconds }
        let todayMinutes = todaySeconds / 60

        let activeName = activeSoundscapeID
            .flatMap { id in sourceSoundscapes.first(where: { $0.id == id })?.name }
            ?? featured.first?.name
            ?? "深林雨夜"

        let statsSummary = SharedFocusStatsSummary(
            todayFocusMinutes: todayMinutes,
            currentStreakDays: overview.currentStreakDays,
            longestStreakDays: overview.longestStreakDays,
            totalCompletedFocusCount: overview.completedFocusCount,
            topSoundscapeName: insights.topSoundscapes.first?.soundscapeName ?? activeName
        )

        return SharedWidgetSnapshot(
            updatedAt: now,
            activeSoundscapeID: activeSoundscapeID ?? featured.first?.id,
            activeSoundscapeName: activeName,
            isAudioPlaying: isAudioPlaying,
            featuredSoundscapes: featured,
            focusStats: statsSummary,
            activeThemeID: activeThemeID,
            preferredLanguageCode: preferredLanguageCode,
            recommendedSoundscapes: recommendedPool
        )
    }
}

/// 【职责说明】：负责监听领域事件与生命周期切换，及时把最新数据写入 App Groups 共享容器并通知 WidgetKit 刷新。
/// 【设计模式】：观察者同步器（Observer Synchronizer Actor）。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)。
public actor WidgetSnapshotSynchronizer {
    private let soundscapeRepository: SoundscapeRepository
    private let sessionRepository: FocusSessionRepository
    private let preferencesRepository: PreferencesRepository
    private let audioEngine: AudioEngineObserving
    private let sharedStore: SharedDataStoring
    private let eventSubscribing: DomainEventSubscribing?

    private var monitorTask: Task<Void, Never>?

    /// 【业务意图】：装配跨进程共享快照同步器。
    /// 【边界条件】：默认使用 `AppGroupSharedStore.shared`，测试可传入独立存储桩。
    /// 【副作用】：不立即开启监听，待 `startObservingIfNeeded()` 触发。
    public init(
        soundscapeRepository: SoundscapeRepository,
        sessionRepository: FocusSessionRepository,
        preferencesRepository: PreferencesRepository,
        audioEngine: AudioEngineObserving,
        sharedStore: SharedDataStoring = AppGroupSharedStore.shared,
        eventSubscribing: DomainEventSubscribing? = nil
    ) {
        self.soundscapeRepository = soundscapeRepository
        self.sessionRepository = sessionRepository
        self.preferencesRepository = preferencesRepository
        self.audioEngine = audioEngine
        self.sharedStore = sharedStore
        self.eventSubscribing = eventSubscribing
    }

    deinit {
        monitorTask?.cancel()
    }

    /// 【业务意图】：主动拉取当前本地库最新状态并刷新到 App Groups，供启动、前后台切换时即时调用。
    /// 【边界条件】：数据库读取失败时回退内置预设目录保证小组件不空窗。
    /// 【副作用】：写入共享容器并通知 WidgetCenter。
    public func syncNow(reloadTimelines: Bool = true) async {
        let soundscapes = (try? await soundscapeRepository.fetchAll()) ?? BuiltInSoundscapeCatalog.presets
        let sessions = (try? await sessionRepository.fetchAll()) ?? []
        let prefs = preferencesRepository.load()
        let engineSnapshot = await audioEngine.currentSnapshot()

        let snapshot = WidgetSnapshotBuilder.buildSnapshot(
            soundscapes: soundscapes,
            sessions: sessions,
            activeSoundscapeID: prefs.lastActiveSoundscapeID,
            isAudioPlaying: engineSnapshot.state == .playing,
            activeThemeID: prefs.themeID,
            preferredLanguageCode: prefs.preferredLanguageCode
        )
        sharedStore.saveSnapshot(snapshot, reloadTimelines: reloadTimelines)
    }

    /// 【业务意图】：启动领域事件与音频状态订阅，在声景切换、会话完成、播放启停时自动刷新桌面小组件。
    /// 【边界条件】：幂等保证仅启动一次。
    /// 【副作用】：启动后台订阅任务。
    public func startObservingIfNeeded() async {
        guard monitorTask == nil else { return }
        await syncNow(reloadTimelines: false)

        guard let eventSubscribing else { return }
        monitorTask = Task { [weak self] in
            let stream = await eventSubscribing.events()
            for await event in stream {
                guard !Task.isCancelled, let self else { break }
                switch event {
                case .soundscapeSelected, .focusSessionCompleted, .preferencesUpdated, .audioEngineStateChanged, .programDayCompleted, .customSoundSaved:
                    await self.syncNow(reloadTimelines: true)
                }
            }
        }
    }
}
