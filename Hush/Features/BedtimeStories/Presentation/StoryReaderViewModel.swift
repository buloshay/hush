import Foundation
import Observation

/// 【职责说明】：睡前故事/引导放松沉浸阅读器视图模型，协调文本自动滚屏节律、屏幕降暗遮罩、配套声景自动点播、睡眠定时联动与完整睡眠会话落盘。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 状态推进器门面（Facade）。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)，所有纯计算委托给 `StoryReaderPaceEngine`。
@MainActor
@Observable
public final class StoryReaderViewModel {
    /// 目标故事或引导脚本实体
    public let story: BedtimeStoryItem
    /// 配套推荐声景（从内容包解析获得）
    public let pairedSoundscape: Soundscape?

    private let audioEngine: AudioEngineControlling
    private let sleepTimer: SleepTimerController
    private let sessionRepository: FocusSessionRepository
    private let favoritesStore: StoryFavoritesStoring
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let eventPublisher: DomainEventPublishing?
    private let language: HushAppLanguage

    /// 自动滚屏状态机快照
    public private(set) var paceEngine: StoryReaderPaceEngine
    /// 当前是否正在自动推进滚动
    public private(set) var isPlayingAutoScroll: Bool = false
    /// 是否伴随播放配套环境声景
    public private(set) var isAccompanimentEnabled: Bool = true
    /// 当前暗夜遮罩深度
    public private(set) var screenDimLevel: StoryScreenDimLevel = .dusk
    /// 当前是否已收藏本篇
    public private(set) var isFavorite: Bool
    /// 是否已记录完成（避免重复多次记录同一遍会话）
    public private(set) var hasLoggedCompletion: Bool = false
    /// 结束祝贺提示文案
    public private(set) var completionBannerMessage: String?

    private var tickTask: Task<Void, Never>?
    private var sessionStartedAt: Date?

    /// 【业务意图】：构造夜读播放与陪睡引导控制器。
    /// 【边界条件】：自动查找配套声景 UUID（缺失时回退内建默认声景）；不直接开始强行发声，待用户开始播放或开关伴奏后激活。
    /// 【副作用】：读取当前故事收藏态。
    public init(
        story: BedtimeStoryItem,
        contentRegistry: HushContentPackRegistry = .shared,
        audioEngine: AudioEngineControlling,
        sleepTimer: SleepTimerController,
        sessionRepository: FocusSessionRepository,
        favoritesStore: StoryFavoritesStoring,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        eventPublisher: DomainEventPublishing? = nil,
        language: HushAppLanguage = .zhHans
    ) {
        self.story = story
        self.pairedSoundscape = contentRegistry.catalog
            .soundscapeItem(id: story.recommendedSoundscapeID)?
            .toDomainSoundscape()
            ?? BuiltInSoundscapeCatalog.expandedPreset(id: story.recommendedSoundscapeID)
            ?? BuiltInSoundscapeCatalog.presets.first
        self.audioEngine = audioEngine
        self.sleepTimer = sleepTimer
        self.sessionRepository = sessionRepository
        self.favoritesStore = favoritesStore
        self.sensoryFeedback = sensoryFeedback
        self.eventPublisher = eventPublisher
        self.language = language
        self.paceEngine = StoryReaderPaceEngine(
            segments: story.segments,
            language: language,
            speed: .gentle
        )
        self.isFavorite = favoritesStore.favoriteIDs().contains(story.id)
    }

    // MARK: - 派生只读信息

    public var currentSegmentIndex: Int {
        paceEngine.currentSegmentIndex
    }

    public var overallProgress: Double {
        paceEngine.overallProgress
    }

    public var formattedRemainingTime: String {
        let secs = Int(ceil(paceEngine.remainingDuration))
        let mins = secs / 60
        let rem = secs % 60
        return String(format: "%02d:%02d", mins, rem)
    }

    public var pairedSoundscapeTitle: String {
        guard let pairedSoundscape else { return language.effectiveLanguage() == .en ? "Calm Rain" : "柔和雨声" }
        return HushBilingualContentCatalog.soundscapeTitle(for: pairedSoundscape, language: language)
    }

    public var sleepTimerActiveText: String? {
        guard sleepTimer.isRunning else { return nil }
        return sleepTimer.formattedRemainingTime
    }

    // MARK: - 播放与滚屏控制

    /// 【业务意图】：一键开始或暂停自动滚屏陪睡；首次启动且伴奏开启时自动淡入配套声景。
    /// 【边界条件】：若已经读至末尾再点开始，自动复位至第 0 段重读。
    /// 【副作用】：启停高频小步进任务与音频引擎。
    public func toggleAutoScrollPlayback() async {
        if isPlayingAutoScroll {
            pauseAutoScroll()
        } else {
            if paceEngine.isCompleted {
                paceEngine.reset()
                hasLoggedCompletion = false
                completionBannerMessage = nil
            }
            if sessionStartedAt == nil {
                sessionStartedAt = Date()
            }
            isPlayingAutoScroll = true
            sensoryFeedback?.trigger(.sessionBoundary)
            await syncPairedSoundscapeIfNeeded()
            startTickLoop()
        }
    }

    /// 【业务意图】：暂停自动滚屏，保留当前声景继续温和伴奏。
    /// 【边界条件】：安全取消协程定时器。
    /// 【副作用】：修改 `isPlayingAutoScroll`。
    public func pauseAutoScroll() {
        isPlayingAutoScroll = false
        tickTask?.cancel()
        tickTask = nil
        sensoryFeedback?.trigger(.layerToggle)
    }

    /// 【业务意图】：向前或向后翻动一段文本。
    /// 【边界条件】：索引钳位在 `0..<segments.count`。
    /// 【副作用】：重置段内计时并触发轻触觉刻度感。
    public func stepSegment(delta: Int) {
        paceEngine.jumpToSegment(paceEngine.currentSegmentIndex + delta)
        sensoryFeedback?.trigger(.sliderDetent)
    }

    /// 【业务意图】：点击正文段落直接将该段设为焦点并继续自动滚动或停留阅读。
    /// 【边界条件】：越界安全忽略。
    /// 【副作用】：移动当前段落聚光位置。
    public func selectSegment(at index: Int) {
        paceEngine.jumpToSegment(index)
        sensoryFeedback?.trigger(.sliderDetent)
    }

    /// 【业务意图】：切换阅读滚动速度（慢读 / 轻缓 / 稳速）。
    /// 【边界条件】：保持当前段阅读完成比例平滑过渡。
    /// 【副作用】：调整状态机流速。
    public func setReadingSpeed(_ speed: StoryReadingSpeed) {
        paceEngine.setSpeed(speed)
        sensoryFeedback?.trigger(.dockSwitch)
    }

    /// 【业务意图】：循环切换夜间护眼暗屏遮罩强度（全亮 / 暮色 35% / 深夜 65%）。
    /// 【边界条件】：纯界面表现调整。
    /// 【副作用】：变更 `screenDimLevel`。
    public func cycleScreenDimLevel() {
        screenDimLevel = screenDimLevel.next
        sensoryFeedback?.trigger(.layerToggle)
    }

    /// 【业务意图】：开关伴随故事的背景程序化声景输出。
    /// 【边界条件】：开启时立即加载推荐声景并起播，关闭时暂停音频输出。
    /// 【副作用】：操作 `AudioEngineControlling`。
    public func toggleAccompaniment() async {
        isAccompanimentEnabled.toggle()
        sensoryFeedback?.trigger(.layerToggle)
        if isAccompanimentEnabled {
            await syncPairedSoundscapeIfNeeded()
        } else {
            await audioEngine.pause()
        }
    }

    /// 【业务意图】：从阅读器底部一键开启/关闭指定分钟数的睡眠定时淡出（与工作室、专注中心共享同一 `SleepTimerController`）。
    /// 【边界条件】：传入 `0` 表示取消当前倒计时。
    /// 【副作用】：写入/停止 `SleepTimerController` 并伴随配套声景继续淡出收声。
    public func triggerSleepFadeMinutes(_ minutes: Int) async {
        sensoryFeedback?.trigger(.sessionBoundary)
        if minutes <= 0 {
            await sleepTimer.cancel()
        } else {
            await sleepTimer.start(
                minutes: minutes,
                soundscapeID: pairedSoundscape?.id,
                soundscapeName: pairedSoundscapeTitle,
                fallbackLayers: pairedSoundscape?.layers
            )
        }
    }

    /// 【业务意图】：收藏/取消收藏当前故事篇目。
    /// 【边界条件】：立即同步写入存储。
    /// 【副作用】：更新 `isFavorite` 与 `StoryFavoritesStoring`。
    public func toggleFavorite() {
        isFavorite = favoritesStore.toggleFavorite(storyID: story.id)
        sensoryFeedback?.trigger(.layerToggle)
    }

    /// 【业务意图】：手动或自动读完末段时标记本次睡前故事/放松引导完成，生成 `.sleep` 历史记录并派发成就评估事件。
    /// 【边界条件】：同一次开启会话幂等防重复记账。
    /// 【副作用】：写入 `StoryFavoritesStoring`、`FocusSessionRepository` 及 `DomainEventPublishing`。
    public func completeStorySessionIfNeeded() async {
        guard !hasLoggedCompletion else { return }
        hasLoggedCompletion = true
        isPlayingAutoScroll = false
        tickTask?.cancel()
        tickTask = nil

        favoritesStore.markCompleted(storyID: story.id, kind: story.kind)

        let planned = max(120, story.estimatedMinutes * 60)
        let actual = max(180, Int(max(paceEngine.totalElapsed, Double(story.estimatedMinutes * 45))))
        let start = sessionStartedAt ?? Date().addingTimeInterval(-Double(actual))
        let session = FocusSession(
            mode: .sleep,
            soundscapeID: pairedSoundscape?.id,
            soundscapeName: story.title.localized(for: language),
            plannedDurationSeconds: planned,
            actualDurationSeconds: actual,
            startedAt: start,
            endedAt: Date(),
            status: .completed
        )
        try? await sessionRepository.save(session)
        await eventPublisher?.publish(.focusSessionCompleted(session.id))
        sensoryFeedback?.trigger(.sessionBoundary)

        completionBannerMessage = language.effectiveLanguage() == .en
            ? "Night session saved · Sweet dreams"
            : "已归档本次伴眠 · 祝你整夜安睡"
    }

    /// 【业务意图】：视图消失时回收后台协程定时任务（若未开启睡眠定时则不强行打断正在平滑淡出的声景）。
    /// 【边界条件】：幂等安全。
    /// 【副作用】：释放 `tickTask`。
    public func cleanupOnDismiss() {
        isPlayingAutoScroll = false
        tickTask?.cancel()
        tickTask = nil
    }

    // MARK: - 内部协程驱动

    private func startTickLoop() {
        tickTask?.cancel()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled, let self, self.isPlayingAutoScroll else { break }
                self.paceEngine.advance(by: 0.1)
                if self.paceEngine.isCompleted {
                    await self.completeStorySessionIfNeeded()
                    break
                }
            }
        }
    }

    private func syncPairedSoundscapeIfNeeded() async {
        guard isAccompanimentEnabled, let pairedSoundscape else { return }
        await audioEngine.setReverbConfig(pairedSoundscape.resolvedReverbConfig)
        await audioEngine.applyLayers(pairedSoundscape.layers)
        let snap = await audioEngine.currentSnapshot()
        if snap.state != .playing {
            try? await audioEngine.start()
        }
    }
}
