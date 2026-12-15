import Foundation
import Observation

/// 【职责说明】：「四季内容馆（Seasonal Showcase）」视图模型，协调自动节气探测、四季限定声景试听/起播、关联故事拉起、足迹记录以及 4 枚应季成就实时判定。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 依赖注入（DI）。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)。
@MainActor
@Observable
public final class SeasonalShowcaseViewModel: Identifiable {
    public nonisolated let id = UUID()

    private let contentRegistry: HushContentPackRegistry
    private let seasonalStore: SeasonalHistoryStoring
    private let storyFavoritesStore: StoryFavoritesStoring
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let onPlaySoundscape: (Soundscape) async -> Void
    private let makeReaderViewModel: (BedtimeStoryItem) -> StoryReaderViewModel
    private let calendar: Calendar

    public private(set) var detectedCurrentSeason: HushSeason
    public private(set) var daysUntilNextSeason: Int
    public var selectedSeason: HushSeason
    public private(set) var playedSeasons: Set<HushSeason>
    public private(set) var achievementProgresses: [SeasonalAchievementProgress] = []
    public private(set) var toastMessage: String?

    public var activeReaderViewModel: StoryReaderViewModel?

    private var toastTask: Task<Void, Never>?

    /// 【业务意图】：构建四季内容馆交互协调器，自动检测当下真实自然季节并水合历史游玩足迹与应季成就。
    /// 【边界条件】：所有外部播放与阅读动作经注入闭包安全委派，不直接持有硬件音频对象。
    /// 【副作用】：初始化读取 `UserDefaults` 本地四季游玩历史。
    public init(
        contentRegistry: HushContentPackRegistry = .shared,
        seasonalStore: SeasonalHistoryStoring,
        storyFavoritesStore: StoryFavoritesStoring,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        calendar: Calendar = .current,
        referenceDate: Date = Date(),
        onPlaySoundscape: @escaping (Soundscape) async -> Void,
        makeReaderViewModel: @escaping (BedtimeStoryItem) -> StoryReaderViewModel
    ) {
        self.contentRegistry = contentRegistry
        self.seasonalStore = seasonalStore
        self.storyFavoritesStore = storyFavoritesStore
        self.sensoryFeedback = sensoryFeedback
        self.calendar = calendar
        self.onPlaySoundscape = onPlaySoundscape
        self.makeReaderViewModel = makeReaderViewModel

        let current = SeasonDetector.currentSeason(for: referenceDate, calendar: calendar)
        self.detectedCurrentSeason = current
        self.daysUntilNextSeason = SeasonDetector.daysUntilNextSeason(from: referenceDate, calendar: calendar)
        self.selectedSeason = seasonalStore.lastInspectedSeason() ?? current
        self.playedSeasons = seasonalStore.playedSeasons()
        refreshAchievements()
    }

    /// 四季完整合集目录
    public var collections: [SeasonalCollectionItem] {
        contentRegistry.catalog.seasonalPack.collections
    }

    /// 当前正在查看的季节合集对象
    public var selectedCollection: SeasonalCollectionItem? {
        contentRegistry.catalog.seasonalPack.collection(for: selectedSeason)
            ?? collections.first
    }

    /// 当前季节关联推荐的内置声景列表
    public var featuredSoundscapes: [SoundscapePackItem] {
        guard let ids = selectedCollection?.featuredSoundscapeIDs else { return [] }
        return ids.compactMap { contentRegistry.catalog.soundscapeItem(id: $0) }
    }

    /// 当前季节关联推荐的睡前故事与应季脚本
    public var featuredStories: [BedtimeStoryItem] {
        guard let ids = selectedCollection?.featuredStoryIDs else { return [] }
        return ids.compactMap { contentRegistry.catalog.storyItem(id: $0) }
    }

    /// 【业务意图】：在春/夏/秋/冬标签间切换预览。
    /// 【边界条件】：重复选中静默返回。
    /// 【副作用】：更新 `selectedSeason` 与本地记忆状态。
    public func selectSeason(_ season: HushSeason) {
        guard selectedSeason != season else { return }
        selectedSeason = season
        seasonalStore.saveLastInspectedSeason(season)
        sensoryFeedback?.trigger(.dockSwitch)
    }

    /// 【业务意图】：刷新实时季节检测与应季成就（例如在用户刚刚读完应季故事回来后刷新进度）。
    /// 【边界条件】：无外部状态破坏。
    /// 【副作用】：刷新内部计算快照。
    public func refresh(referenceDate: Date = Date()) {
        detectedCurrentSeason = SeasonDetector.currentSeason(for: referenceDate, calendar: calendar)
        daysUntilNextSeason = SeasonDetector.daysUntilNextSeason(from: referenceDate, calendar: calendar)
        playedSeasons = seasonalStore.playedSeasons()
        refreshAchievements()
    }

    /// 【业务意图】：一键奏响当前季节限定特调声景，自动记录本季节足迹并检测是否新解锁「四季旅人」等成就。
    /// 【边界条件】：签名混音无法生成时安全忽略。
    /// 【副作用】：触发混音台切歌、写入 `seasonalStore` 并按需展示新勋章祝贺横幅。
    public func playSignatureSoundscape(for collection: SeasonalCollectionItem, isEnglish: Bool) async {
        guard let domain = collection.makeSignatureSoundscape(isEnglish: isEnglish) else { return }
        sensoryFeedback?.trigger(.sessionBoundary)

        let before = achievementProgresses
        playedSeasons = seasonalStore.markSeasonPlayed(collection.season)
        refreshAchievements()
        let newlyUnlocked = SeasonalAchievementEngine.newlyUnlockedDefinitions(before: before, after: achievementProgresses)

        await onPlaySoundscape(domain)

        if let firstUnlocked = newlyUnlocked.first {
            let badgeTitle = firstUnlocked.title.localized(for: isEnglish ? .en : .zhHans)
            showToast(isEnglish ? "Unlocked: \(badgeTitle)" : "解锁应季成就「\(badgeTitle)」")
        } else {
            let title = collection.title.localized(for: isEnglish ? .en : .zhHans)
            showToast(isEnglish ? "Playing \(title)" : "正在聆听「\(title)」")
        }
    }

    /// 【业务意图】：从四季合集点播关联精选声景，同步计入本季节探索足迹。
    /// 【边界条件】：安全转换为领域对象后起播。
    /// 【副作用】：触发播放、记录季节足迹与成就检测。
    public func playFeaturedSoundscape(_ item: SoundscapePackItem, season: HushSeason, isEnglish: Bool) async {
        guard let domain = item.toDomainSoundscape() else { return }
        let before = achievementProgresses
        playedSeasons = seasonalStore.markSeasonPlayed(season)
        refreshAchievements()
        let newlyUnlocked = SeasonalAchievementEngine.newlyUnlockedDefinitions(before: before, after: achievementProgresses)

        sensoryFeedback?.trigger(.sessionBoundary)
        await onPlaySoundscape(domain)

        if let badge = newlyUnlocked.first {
            let badgeTitle = badge.title.localized(for: isEnglish ? .en : .zhHans)
            showToast(isEnglish ? "Unlocked: \(badgeTitle)" : "解锁应季成就「\(badgeTitle)」")
        } else {
            let title = item.name.localized(for: isEnglish ? .en : .zhHans)
            showToast(isEnglish ? "Playing \(title)" : "正在播放「\(title)」")
        }
    }

    /// 【业务意图】：拉开应季精选睡前故事或引导脚本夜读器。
    /// 【边界条件】：无限制。
    /// 【副作用】：赋值 `activeReaderViewModel`。
    public func openStory(_ story: BedtimeStoryItem) {
        sensoryFeedback?.trigger(.sessionBoundary)
        activeReaderViewModel = makeReaderViewModel(story)
    }

    public func refreshAchievements() {
        let completedStories = storyFavoritesStore.completedBedtimeStoryIDs()
            .union(storyFavoritesStore.completedRelaxationScriptIDs())
        achievementProgresses = SeasonalAchievementEngine.evaluateAll(
            definitions: contentRegistry.catalog.seasonalPack.achievements,
            playedSeasons: playedSeasons,
            completedStoryIDs: completedStories
        )
    }

    private func showToast(_ message: String) {
        toastMessage = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }
}
