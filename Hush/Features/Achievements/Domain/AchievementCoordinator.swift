import Foundation
import Observation

/// 【职责说明】：成就判定与庆祝编排中枢，实时订阅领域事件，触发纯函数引擎计算、写库落盘与解锁横幅动画调度。
/// 【设计模式】：观察者协调器（Event-Driven Achievement Coordinator）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与迪米特法则(LoD)。
@MainActor
@Observable
public final class AchievementCoordinator {
    private let achievementRepository: AchievementRepository
    private let sessionRepository: FocusSessionRepository
    private let soundscapeRepository: SoundscapeRepository
    private let customSoundRepository: CustomSoundRepository
    private let programProgressRepository: HealingProgramProgressRepository
    private let storyFavoritesStore: StoryFavoritesStoring?
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let eventSubscribing: DomainEventSubscribing?

    /// 当前全量 30 枚成就展示快照
    public private(set) var snapshots: [AchievementProgressSnapshot] = AchievementCatalog.all.map {
        AchievementProgressSnapshot(definition: $0, currentValue: 0, unlockedAt: nil)
    }
    /// 已解锁枚数
    public private(set) var unlockedCount: Int = 0
    /// 正在顶部展示的新成就解锁祝贺横幅
    public private(set) var activeBannerAchievement: AchievementDefinition?

    private var bannerQueue: [AchievementDefinition] = []
    private var bannerDismissTask: Task<Void, Never>?
    private var monitorTask: Task<Void, Never>?
    private var hasStartedMonitoring: Bool = false

    /// 【业务意图】：注入全套数据源仓储与事件订阅总线，初始化成就状态协调器。
    /// 【边界条件】：无外部阻塞 I/O。
    /// 【副作用】：等待调用 `startMonitoringIfNeeded()` 或 `evaluateNow()`。
    public init(
        achievementRepository: AchievementRepository,
        sessionRepository: FocusSessionRepository,
        soundscapeRepository: SoundscapeRepository,
        customSoundRepository: CustomSoundRepository,
        programProgressRepository: HealingProgramProgressRepository,
        storyFavoritesStore: StoryFavoritesStoring? = nil,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        eventSubscribing: DomainEventSubscribing? = nil
    ) {
        self.achievementRepository = achievementRepository
        self.sessionRepository = sessionRepository
        self.soundscapeRepository = soundscapeRepository
        self.customSoundRepository = customSoundRepository
        self.programProgressRepository = programProgressRepository
        self.storyFavoritesStore = storyFavoritesStore
        self.sensoryFeedback = sensoryFeedback
        self.eventSubscribing = eventSubscribing
    }

    /// 【业务意图】：开启跨模块领域事件监听流并执行首次冷启动核查。
    /// 【边界条件】：幂等防重复订阅。
    /// 【副作用】：拉取数据核验成就，并建立异步流消费者。
    public func startMonitoringIfNeeded() async {
        await evaluateNow(suppressCelebrationIfBulk: true)
        guard !hasStartedMonitoring, let eventSubscribing else { return }
        hasStartedMonitoring = true

        monitorTask = Task { [weak self] in
            let stream = await eventSubscribing.events()
            for await event in stream {
                guard !Task.isCancelled, let self else { break }
                switch event {
                case .focusSessionCompleted, .soundscapeSelected, .programDayCompleted, .customSoundSaved, .preferencesUpdated:
                    await self.evaluateNow(suppressCelebrationIfBulk: false)
                case .audioEngineStateChanged:
                    break
                }
            }
        }
    }

    /// 【业务意图】：立即汇总最新持久化数据、运行成就判定引擎、写入增量解锁并排队播放庆祝横幅与触觉反馈。
    /// 【边界条件】：任意子仓储异常均优雅降级为空阵列而不崩溃；若冷启动前已有未庆祝历史则合并安静展示以免连续刷屏。
    /// 【副作用】：可能写入 `AchievementRepository` 并激活 `activeBannerAchievement`。
    @discardableResult
    public func evaluateNow(suppressCelebrationIfBulk: Bool = false) async -> [AchievementDefinition] {
        async let sessionsTask = (try? await sessionRepository.fetchAll()) ?? []
        async let soundscapesTask = (try? await soundscapeRepository.fetchAll()) ?? []
        async let customSoundsTask = (try? await customSoundRepository.fetchAll()) ?? []
        async let programRecordsTask = (try? await programProgressRepository.fetchAll()) ?? []
        async let existingUnlocksTask = (try? await achievementRepository.fetchAllUnlocks()) ?? []

        let (sessions, soundscapes, customSounds, programRecords, existingUnlocks) = await (
            sessionsTask,
            soundscapesTask,
            customSoundsTask,
            programRecordsTask,
            existingUnlocksTask
        )

        let input = AchievementEvaluationInput(
            sessions: sessions,
            soundscapes: soundscapes,
            customSounds: customSounds,
            programRecords: programRecords,
            programs: BuiltInHealingProgramCatalog.expandedPrograms,
            completedStoriesCount: storyFavoritesStore?.completedBedtimeStoryIDs().count ?? 0,
            completedRelaxationScriptsCount: storyFavoritesStore?.completedRelaxationScriptIDs().count ?? 0
        )

        let report = AchievementEvaluationEngine.evaluate(
            input: input,
            existingUnlocks: existingUnlocks
        )

        snapshots = report.snapshots
        unlockedCount = report.unlockedCount

        for var record in report.newlyCreatedRecords {
            if suppressCelebrationIfBulk {
                record.hasBeenCelebrated = true
            }
            try? await achievementRepository.saveUnlock(record)
        }

        if !suppressCelebrationIfBulk && !report.newlyUnlocked.isEmpty {
            enqueueCelebrations(report.newlyUnlocked)
        }
        return report.newlyUnlocked
    }

    /// 【业务意图】：用户手动关闭当前顶部祝贺横幅并推进队列中的下一条新解锁徽章。
    /// 【边界条件】：无待展示项目时直接置空。
    /// 【副作用】：取消延时任务并标记已庆祝状态。
    public func dismissActiveBanner() {
        bannerDismissTask?.cancel()
        bannerDismissTask = nil
        if let shown = activeBannerAchievement {
            let id = shown.id
            Task { try? await self.achievementRepository.markCelebrated(id: id) }
        }
        activeBannerAchievement = nil
        presentNextQueuedBannerIfNeeded()
    }

    private func enqueueCelebrations(_ unlocked: [AchievementDefinition]) {
        for badge in unlocked where !bannerQueue.contains(where: { $0.id == badge.id }) && activeBannerAchievement?.id != badge.id {
            bannerQueue.append(badge)
        }
        if activeBannerAchievement == nil {
            presentNextQueuedBannerIfNeeded()
        }
    }

    private func presentNextQueuedBannerIfNeeded() {
        guard !bannerQueue.isEmpty else { return }
        let next = bannerQueue.removeFirst()
        activeBannerAchievement = next
        sensoryFeedback?.trigger(.achievementUnlocked)

        let badgeID = next.id
        Task { try? await self.achievementRepository.markCelebrated(id: badgeID) }

        bannerDismissTask?.cancel()
        bannerDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4.0))
            guard !Task.isCancelled else { return }
            self?.dismissActiveBanner()
        }
    }
}
