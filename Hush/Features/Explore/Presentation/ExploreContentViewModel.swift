import Foundation
import Observation

/// 【职责说明】：探索中心内容类型分栏过滤器。
/// 【设计模式】：分段选择器枚举（Explore Segment Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与 `Sendable`。
public enum ExploreContentSegment: String, CaseIterable, Identifiable, Sendable {
    case all
    case soundscapes
    case stories
    case programs

    public var id: String { rawValue }

    /// 【业务意图】：返回双语探索分栏名称。
    /// 【边界条件】：全分支覆盖。
    /// 【副作用】：纯只读。
    public func displayName(language: HushAppLanguage) -> String {
        let isEn = language.effectiveLanguage() == .en
        switch self {
        case .all: return isEn ? "All" : "全部内容"
        case .soundscapes: return isEn ? "Soundscapes" : "精选声景"
        case .stories: return isEn ? "Stories & Guides" : "故事引导"
        case .programs: return isEn ? "Programs" : "多日课程"
        }
    }
}

/// 【职责说明】：统一内容发现与探索页「探索」视图模型，聚合全量 26 套声景、18 篇睡前故事与放松脚本及 9 套多日疗愈计划，支持情境、时长、全 20 路声源多维筛选与一键点播直达。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 依赖注入聚合门面（Discovery Facade）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与迪米特法则(LoD)。
@MainActor
@Observable
public final class ExploreContentViewModel {
    private let contentRegistry: HushContentPackRegistry
    private let favoritesStore: StoryFavoritesStoring
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let onSelectSoundscape: (Soundscape) async -> Void
    private let makeReaderViewModel: (BedtimeStoryItem) -> StoryReaderViewModel
    private let makeProgramsViewModel: (HealingProgram?) -> HealingProgramsViewModel
    private let makeMetronomeViewModel: (() -> MetronomeViewModel)?
    private let onRequestSplitMetronome: (() -> Void)?
    private let makeDailyRadioViewModel: (() -> DailyRadioViewModel)?
    private let onRequestSplitRadio: (() -> Void)?
    private let makeSoundBathViewModel: (() -> SoundBathViewModel)?
    private let onRequestSplitSoundBath: (() -> Void)?
    private let makeSoundscapeMarketViewModel: (() -> SoundscapeMarketViewModel)?
    private let onRequestSplitMarket: (() -> Void)?
    private let makeImportSheetViewModel: (() -> SoundscapeImportSheetViewModel)?
    private let makeSeasonalShowcaseViewModel: (() -> SeasonalShowcaseViewModel)?
    private let onRequestSplitSeasonal: (() -> Void)?

    /// 当前内容分类分段
    public var selectedSegment: ExploreContentSegment = .all
    /// 可选情境过滤标签
    public var selectedScenario: ContentScenarioTag?
    /// 可选时长区间过滤
    public var selectedDuration: ContentDurationFilter = .all
    /// 可选程序化声源过滤（支持全 20 路 `SoundKind`）
    public var selectedSoundKind: SoundKind?
    /// 中英实时检索关键词
    public var searchQuery: String = ""

    /// 当前打开的沉浸夜读器子视图模型
    public var activeReaderViewModel: StoryReaderViewModel?
    /// 当前打开的疗愈计划详情弹窗视图模型
    public var activeProgramsViewModel: HealingProgramsViewModel?
    /// 当前弹出的节拍器与节奏训练工作室视图模型（Compact/iPhone 弹窗使用）
    public var activeMetronomeViewModel: MetronomeViewModel?
    /// 当前弹出的每日混音电台视图模型（Compact/iPhone 弹窗使用）
    public var activeDailyRadioViewModel: DailyRadioViewModel?
    /// 当前弹出的声浴调音疗愈视图模型（Compact/iPhone 弹窗使用）
    public var activeSoundBathViewModel: SoundBathViewModel?
    /// 当前弹出的声景共创市场视图模型（Compact/iPhone 弹窗使用）
    public var activeMarketViewModel: SoundscapeMarketViewModel?
    /// 当前弹出的 HUSH1 分享码导入视图模型
    public var activeImportViewModel: SoundscapeImportSheetViewModel?
    /// 当前弹出的四季限定内容馆视图模型（Compact/iPhone 弹窗使用）
    public var activeSeasonalViewModel: SeasonalShowcaseViewModel?
    /// 最近在探索页点播的声景 UUID（用于高亮运行态）
    public private(set) var lastPlayedSoundscapeID: UUID?
    /// 轻提示文案
    public private(set) var toastMessage: String?

    private var toastTask: Task<Void, Never>?

    /// 【业务意图】：构建统一内容探索视图模型。
    /// 【边界条件】：所有子页面均通过工厂闭包延迟组装，保持模块松耦合。
    /// 【副作用】：初始化读取一次只读内容目录快照。
    public init(
        contentRegistry: HushContentPackRegistry = .shared,
        favoritesStore: StoryFavoritesStoring,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        onSelectSoundscape: @escaping (Soundscape) async -> Void,
        makeReaderViewModel: @escaping (BedtimeStoryItem) -> StoryReaderViewModel,
        makeProgramsViewModel: @escaping (HealingProgram?) -> HealingProgramsViewModel,
        makeMetronomeViewModel: (() -> MetronomeViewModel)? = nil,
        onRequestSplitMetronome: (() -> Void)? = nil,
        makeDailyRadioViewModel: (() -> DailyRadioViewModel)? = nil,
        onRequestSplitRadio: (() -> Void)? = nil,
        makeSoundBathViewModel: (() -> SoundBathViewModel)? = nil,
        onRequestSplitSoundBath: (() -> Void)? = nil,
        makeSoundscapeMarketViewModel: (() -> SoundscapeMarketViewModel)? = nil,
        onRequestSplitMarket: (() -> Void)? = nil,
        makeImportSheetViewModel: (() -> SoundscapeImportSheetViewModel)? = nil,
        makeSeasonalShowcaseViewModel: (() -> SeasonalShowcaseViewModel)? = nil,
        onRequestSplitSeasonal: (() -> Void)? = nil
    ) {
        self.contentRegistry = contentRegistry
        self.favoritesStore = favoritesStore
        self.sensoryFeedback = sensoryFeedback
        self.onSelectSoundscape = onSelectSoundscape
        self.makeReaderViewModel = makeReaderViewModel
        self.makeProgramsViewModel = makeProgramsViewModel
        self.makeMetronomeViewModel = makeMetronomeViewModel
        self.onRequestSplitMetronome = onRequestSplitMetronome
        self.makeDailyRadioViewModel = makeDailyRadioViewModel
        self.onRequestSplitRadio = onRequestSplitRadio
        self.makeSoundBathViewModel = makeSoundBathViewModel
        self.onRequestSplitSoundBath = onRequestSplitSoundBath
        self.makeSoundscapeMarketViewModel = makeSoundscapeMarketViewModel
        self.onRequestSplitMarket = onRequestSplitMarket
        self.makeImportSheetViewModel = makeImportSheetViewModel
        self.makeSeasonalShowcaseViewModel = makeSeasonalShowcaseViewModel
        self.onRequestSplitSeasonal = onRequestSplitSeasonal
    }

    // MARK: - 目录概览元数据

    public var catalog: LoadedContentCatalog {
        contentRegistry.catalog
    }

    public var totalSoundscapesCount: Int { catalog.soundscapes.count }
    public var totalStoriesCount: Int { catalog.stories.count }
    public var totalProgramsCount: Int { catalog.programs.count }

    public var hasActiveFilters: Bool {
        selectedSegment != .all
            || selectedScenario != nil
            || selectedDuration != .all
            || selectedSoundKind != nil
            || !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - 多维筛选计算结果

    /// 过滤后的声景列表
    public var filteredSoundscapes: [SoundscapePackItem] {
        guard selectedSegment == .all || selectedSegment == .soundscapes else { return [] }
        let query = normalizedQuery
        return catalog.soundscapes.filter { item in
            if let selectedScenario, !item.scenarios.contains(selectedScenario) {
                return false
            }
            if !selectedDuration.matches(minutes: item.recommendedMinutes) {
                return false
            }
            if let selectedSoundKind, !item.soundKinds.contains(selectedSoundKind) {
                return false
            }
            if !query.isEmpty {
                let textHit = item.name.zhHans.lowercased().contains(query)
                    || item.name.en.lowercased().contains(query)
                    || item.subtitle.zhHans.lowercased().contains(query)
                    || item.subtitle.en.lowercased().contains(query)
                if !textHit { return false }
            }
            return true
        }
    }

    /// 过滤后的睡前故事与放松引导脚本列表
    public var filteredStories: [BedtimeStoryItem] {
        guard selectedSegment == .all || selectedSegment == .stories else { return [] }
        let query = normalizedQuery
        return catalog.stories.filter { item in
            if let selectedScenario, !item.scenarios.contains(selectedScenario) {
                return false
            }
            if !selectedDuration.matches(minutes: item.estimatedMinutes) {
                return false
            }
            if let selectedSoundKind {
                let pairedKinds = catalog.soundscapeItem(id: item.recommendedSoundscapeID)?.soundKinds ?? []
                if !pairedKinds.contains(selectedSoundKind) {
                    return false
                }
            }
            if !query.isEmpty {
                let textHit = item.title.zhHans.lowercased().contains(query)
                    || item.title.en.lowercased().contains(query)
                    || item.subtitle.zhHans.lowercased().contains(query)
                    || item.subtitle.en.lowercased().contains(query)
                if !textHit { return false }
            }
            return true
        }
    }

    /// 过滤后的多日疗愈计划列表
    public var filteredPrograms: [HealingProgramPackItem] {
        guard selectedSegment == .all || selectedSegment == .programs else { return [] }
        let query = normalizedQuery
        return catalog.programs.filter { item in
            if let selectedScenario, !item.scenarios.contains(selectedScenario) {
                return false
            }
            if !selectedDuration.matches(minutes: item.averageDailyMinutes) {
                return false
            }
            if let selectedSoundKind, !item.soundKinds.contains(selectedSoundKind) {
                return false
            }
            if !query.isEmpty {
                let textHit = item.title.zhHans.lowercased().contains(query)
                    || item.title.en.lowercased().contains(query)
                    || item.subtitle.zhHans.lowercased().contains(query)
                    || item.subtitle.en.lowercased().contains(query)
                if !textHit { return false }
            }
            return true
        }
    }

    /// 全部滤镜命中结果总数
    public var totalMatchCount: Int {
        filteredSoundscapes.count + filteredStories.count + filteredPrograms.count
    }

    public func isStoryCompleted(_ story: BedtimeStoryItem) -> Bool {
        favoritesStore.completedBedtimeStoryIDs().contains(story.id)
            || favoritesStore.completedRelaxationScriptIDs().contains(story.id)
    }

    // MARK: - 交互指令

    public func selectSegment(_ segment: ExploreContentSegment) {
        guard selectedSegment != segment else { return }
        selectedSegment = segment
        sensoryFeedback?.trigger(.dockSwitch)
    }

    public func toggleScenario(_ tag: ContentScenarioTag) {
        selectedScenario = (selectedScenario == tag) ? nil : tag
        sensoryFeedback?.trigger(.dockSwitch)
    }

    public func selectDuration(_ filter: ContentDurationFilter) {
        selectedDuration = (selectedDuration == filter) ? .all : filter
        sensoryFeedback?.trigger(.dockSwitch)
    }

    public func toggleSoundKind(_ kind: SoundKind) {
        selectedSoundKind = (selectedSoundKind == kind) ? nil : kind
        sensoryFeedback?.trigger(.dockSwitch)
    }

    /// 【业务意图】：一键清除所有筛选维度恢复完整目录展示。
    /// 【边界条件】：幂等重置全部条件并触发轻触觉提示。
    /// 【副作用】：清空各筛选器字段。
    public func resetAllFilters() {
        selectedSegment = .all
        selectedScenario = nil
        selectedDuration = .all
        selectedSoundKind = nil
        searchQuery = ""
        sensoryFeedback?.trigger(.layerToggle)
    }

    /// 【业务意图】：点播探索页选中的声景预设，将其立即装入音频工作室并启动发声。
    /// 【边界条件】：转换失败时安全忽略不崩溃。
    /// 【副作用】：切换活跃声景、启动音频引擎并展示操作提示。
    public func playSoundscape(_ item: SoundscapePackItem, language: HushAppLanguage = .zhHans) async {
        guard let domain = item.toDomainSoundscape() else { return }
        lastPlayedSoundscapeID = domain.id
        sensoryFeedback?.trigger(.sessionBoundary)
        await onSelectSoundscape(domain)
        let title = item.name.localized(for: language)
        showToast(language.effectiveLanguage() == .en ? "Playing \(title)" : "正在播放「\(title)」")
    }

    /// 【业务意图】：直接从探索页拉开指定睡前故事或身体扫描夜读器。
    /// 【边界条件】：无外部状态限制。
    /// 【副作用】：赋值 `activeReaderViewModel`。
    public func openStory(_ story: BedtimeStoryItem) {
        sensoryFeedback?.trigger(.sessionBoundary)
        activeReaderViewModel = makeReaderViewModel(story)
    }

    /// 【业务意图】：直接从探索页打开疗愈计划面板并定位到所选课程详情页。
    /// 【边界条件】：课程转换失败时打开目录总览。
    /// 【副作用】：赋值 `activeProgramsViewModel`。
    public func openProgram(_ programItem: HealingProgramPackItem, language: HushAppLanguage = .zhHans) {
        sensoryFeedback?.trigger(.sessionBoundary)
        let domain = programItem.toDomainProgram(language: language)
        activeProgramsViewModel = makeProgramsViewModel(domain)
    }

    /// 【业务意图】：从「探索」中心直达「节拍器与节奏训练工作室」（宽屏自动切入右侧工作室，窄屏拉起全屏工作台）。
    /// 【边界条件】：无外部注入构建器时安全空操作。
    /// 【副作用】：触发触觉反馈并切换窗口或展示弹窗。
    public func openMetronomeStudio(prefersSplitColumn: Bool) {
        sensoryFeedback?.trigger(.sessionBoundary)
        if prefersSplitColumn, let onRequestSplitMetronome {
            onRequestSplitMetronome()
            return
        }
        if let makeMetronomeViewModel {
            activeMetronomeViewModel = makeMetronomeViewModel()
        }
    }

    public func openDailyRadio(prefersSplitColumn: Bool) {
        sensoryFeedback?.trigger(.sessionBoundary)
        if prefersSplitColumn, let onRequestSplitRadio {
            onRequestSplitRadio()
            return
        }
        if let makeDailyRadioViewModel {
            activeDailyRadioViewModel = makeDailyRadioViewModel()
        }
    }

    public func openSoundBath(prefersSplitColumn: Bool) {
        sensoryFeedback?.trigger(.sessionBoundary)
        if prefersSplitColumn, let onRequestSplitSoundBath {
            onRequestSplitSoundBath()
            return
        }
        if let makeSoundBathViewModel {
            activeSoundBathViewModel = makeSoundBathViewModel()
        }
    }

    public func openSoundscapeMarket(prefersSplitColumn: Bool) {
        sensoryFeedback?.trigger(.sessionBoundary)
        if prefersSplitColumn, let onRequestSplitMarket {
            onRequestSplitMarket()
            return
        }
        if let makeSoundscapeMarketViewModel {
            activeMarketViewModel = makeSoundscapeMarketViewModel()
        }
    }

    public func openImportShareCode() {
        sensoryFeedback?.trigger(.layerToggle)
        if let makeImportSheetViewModel {
            activeImportViewModel = makeImportSheetViewModel()
        }
    }

    /// 【业务意图】：计算当前真实日期所属的应季推荐合集（随季节自然轮换更新）。
    /// 【边界条件】：无外部状态修改，优先匹配 `SeasonDetector.currentSeason` 对应的季节合集。
    /// 【副作用】：纯只读。
    public var currentSeasonalCollection: SeasonalCollectionItem? {
        let season = SeasonDetector.currentSeason()
        return catalog.seasonalPack.collection(for: season) ?? catalog.seasonalPack.collections.first
    }

    /// 【业务意图】：直达「四季声屿特辑」展示页（宽屏切入分栏工作区，窄屏拉起全屏界面）。
    /// 【边界条件】：无注入构建器时安全忽略。
    /// 【副作用】：触发触觉反馈并切换路由。
    public func openSeasonalShowcase(prefersSplitColumn: Bool) {
        sensoryFeedback?.trigger(.sessionBoundary)
        if prefersSplitColumn, let onRequestSplitSeasonal {
            onRequestSplitSeasonal()
            return
        }
        if let makeSeasonalShowcaseViewModel {
            activeSeasonalViewModel = makeSeasonalShowcaseViewModel()
        }
    }

    /// 【业务意图】：从「探索 > 今日应季推荐」一键直接奏响本季节限定签名声景。
    /// 【边界条件】：转换失败时安全空返回。
    /// 【副作用】：切换活跃声景并启动引擎播控。
    public func playCurrentSeasonSignatureMix(isEnglish: Bool) async {
        guard let collection = currentSeasonalCollection,
              let domain = collection.makeSignatureSoundscape(isEnglish: isEnglish) else {
            return
        }
        sensoryFeedback?.trigger(.sessionBoundary)
        await onSelectSoundscape(domain)
        let title = collection.title.localized(for: isEnglish ? .en : .zhHans)
        showToast(isEnglish ? "Playing Seasonal: \(title)" : "正在播放应季声景「\(title)」")
    }

    private var normalizedQuery: String {
        searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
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
