import Foundation
import Observation

/// 【职责说明】：「专注评分与个人成长中心」视图模型，统一协调 `FocusScoreEngine`、`GrowthExperienceEngine`、`WeeklyGoalEngine` 与 `PersonalWeeklyInsightEngine`，负责会话加载、权重预设持久化、周目标编辑保存与升级庆贺调度。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 观察者同步。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与迪米特法则(LoD)。
@MainActor
@Observable
public final class FocusGrowthViewModel: Identifiable {
    public nonisolated let id = UUID()

    private let sessionRepository: FocusSessionRepository
    private let soundscapeRepository: SoundscapeRepository
    private let preferencesRepository: PreferencesRepository
    private let achievementCoordinator: AchievementCoordinator?
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let pdfReportBuilder: (() -> PDFReportViewModel?)?
    private let calendar: Calendar

    public private(set) var focusScoreBreakdown: FocusScoreBreakdown = .zero
    public private(set) var scoreSeries7D: [DailyFocusScorePoint] = []
    public private(set) var scoreSeries30D: [DailyFocusScorePoint] = []
    public private(set) var growthSnapshot: GrowthProgressSnapshot
    public private(set) var weeklyGoalTarget: WeeklyGoalTarget
    public private(set) var weeklyGoalProgress: WeeklyGoalProgress
    public private(set) var weeklyGoalArchive: [WeeklyGoalArchiveEntry] = []
    public private(set) var weeklyInsight: PersonalWeeklyInsightReport

    public var selectedTrendWindow: FocusScoreTrendWindow = .sevenDays
    public var activeWeightPreset: FocusScoreWeightPreset = .standard
    public var pendingLevelUpEvent: GrowthLevelUpEvent?
    public var isWeeklyGoalEditorPresented: Bool = false
    public var isInsightSheetPresented: Bool = false
    public var isPDFReportPresented: Bool = false
    public private(set) var activePDFReportViewModel: PDFReportViewModel?
    public private(set) var toastMessage: String?

    private var cachedSessions: [FocusSession] = []
    private var cachedCustomSoundscapesCount: Int = 0
    private var toastTask: Task<Void, Never>?
    private var currentLanguageIsEnglish: Bool = false

    /// 【业务意图】：构建专注成长中心协调器。
    /// 【边界条件】：初始化时同步构建空态基准快照，进入界面后由 `.task` 异步全量水合。
    /// 【副作用】：初始化读取偏好设置的权重与目标。
    public init(
        sessionRepository: FocusSessionRepository,
        soundscapeRepository: SoundscapeRepository,
        preferencesRepository: PreferencesRepository,
        achievementCoordinator: AchievementCoordinator? = nil,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        pdfReportBuilder: (() -> PDFReportViewModel?)? = nil,
        calendar: Calendar = .current
    ) {
        self.sessionRepository = sessionRepository
        self.soundscapeRepository = soundscapeRepository
        self.preferencesRepository = preferencesRepository
        self.achievementCoordinator = achievementCoordinator
        self.sensoryFeedback = sensoryFeedback
        self.pdfReportBuilder = pdfReportBuilder
        self.calendar = calendar

        let prefs = preferencesRepository.load()
        let initialWeights = prefs.resolvedFocusScoreWeights
        let initialTarget = prefs.resolvedWeeklyGoalTarget
        self.activeWeightPreset = FocusScoreWeightPreset.matching(weights: initialWeights)
        self.weeklyGoalTarget = initialTarget
        self.growthSnapshot = GrowthExperienceEngine.evaluate(
            sessions: [],
            customSoundscapesCount: 0,
            unlockedAchievementsCount: achievementCoordinator?.unlockedCount ?? 0,
            achievedWeeksCount: prefs.resolvedWeeklyGoalArchive.filter(\.isAchieved).count,
            calendar: calendar
        )
        self.weeklyGoalProgress = WeeklyGoalEngine.evaluateWeek(
            sessions: [],
            target: initialTarget,
            calendar: calendar
        )
        self.weeklyGoalArchive = prefs.resolvedWeeklyGoalArchive
        self.weeklyInsight = PersonalWeeklyInsightEngine.generate(
            sessions: [],
            weeklyGoalTarget: initialTarget,
            weights: initialWeights,
            isEnglish: false,
            calendar: calendar
        )
    }

    public var currentSeries: [DailyFocusScorePoint] {
        selectedTrendWindow == .sevenDays ? scoreSeries7D : scoreSeries30D
    }

    /// 【业务意图】：从持久层全量读取会话、声景与偏好并重新计算所有成长、评分、周目标及周度洞察。
    /// 【边界条件】：若检测到等级提升跨越历史已庆祝档位，拉起一次性升级仪式并立即回写最高等级防重触发。
    /// 【副作用】：可能更新本地 `AppPreferences.weeklyGoalArchive` 与 `lastCelebratedGrowthLevel`。
    public func refresh(isEnglish: Bool) async {
        currentLanguageIsEnglish = isEnglish
        cachedSessions = (try? await sessionRepository.fetchAll()) ?? []
        let allSoundscapes = (try? await soundscapeRepository.fetchAll()) ?? []
        cachedCustomSoundscapesCount = allSoundscapes.filter { !$0.isBuiltIn }.count

        recomputeAll(isEnglish: isEnglish, checkLevelUp: true)
    }

    public func selectTrendWindow(_ window: FocusScoreTrendWindow) {
        guard selectedTrendWindow != window else { return }
        selectedTrendWindow = window
        sensoryFeedback?.trigger(.dockSwitch)
    }

    public func selectWeightPreset(_ preset: FocusScoreWeightPreset, isEnglish: Bool) {
        guard activeWeightPreset != preset else { return }
        activeWeightPreset = preset
        sensoryFeedback?.trigger(.layerToggle)

        var prefs = preferencesRepository.load()
        prefs.focusScoreWeights = preset.weights
        preferencesRepository.save(prefs)

        recomputeAll(isEnglish: isEnglish, checkLevelUp: false)
    }

    public func updateWeeklyGoalTarget(_ newTarget: WeeklyGoalTarget, isEnglish: Bool) {
        weeklyGoalTarget = newTarget
        sensoryFeedback?.trigger(.sessionBoundary)

        var prefs = preferencesRepository.load()
        prefs.weeklyGoalTarget = newTarget
        let evaluated = WeeklyGoalEngine.evaluateWeek(sessions: cachedSessions, target: newTarget, calendar: calendar)
        prefs.weeklyGoalArchive = WeeklyGoalEngine.upsertingArchive(
            progress: evaluated,
            existingArchive: prefs.resolvedWeeklyGoalArchive
        )
        preferencesRepository.save(prefs)

        recomputeAll(isEnglish: isEnglish, checkLevelUp: true)
        showToast(isEnglish ? "Weekly goal updated" : "已更新本周专注目标")
    }

    public func dismissLevelUpCelebration() {
        pendingLevelUpEvent = nil
    }

    public func openPDFReport() {
        guard let vm = pdfReportBuilder?() else { return }
        isInsightSheetPresented = false
        activePDFReportViewModel = vm
        isPDFReportPresented = true
        sensoryFeedback?.trigger(.sessionBoundary)
    }

    public func handlePDFReportDismissed() {
        isPDFReportPresented = false
        activePDFReportViewModel = nil
    }

    private func recomputeAll(isEnglish: Bool, checkLevelUp: Bool) {
        let now = Date()
        var prefs = preferencesRepository.load()
        let weights = prefs.resolvedFocusScoreWeights
        let target = prefs.resolvedWeeklyGoalTarget
        weeklyGoalTarget = target
        activeWeightPreset = FocusScoreWeightPreset.matching(weights: weights)

        let totalCatalog = max(26, SoundscapeMarketCatalog.featuredListings.count + BuiltInSoundscapeCatalog.presets.count)
        focusScoreBreakdown = FocusScoreEngine.evaluate(
            sessions: cachedSessions,
            totalCatalogSoundscapes: totalCatalog,
            weights: weights,
            windowDays: 7,
            referenceDate: now,
            calendar: calendar
        )
        scoreSeries7D = FocusScoreEngine.dailyScoreSeries(
            sessions: cachedSessions,
            days: 7,
            weights: weights,
            referenceDate: now,
            calendar: calendar
        )
        scoreSeries30D = FocusScoreEngine.dailyScoreSeries(
            sessions: cachedSessions,
            days: 30,
            weights: weights,
            referenceDate: now,
            calendar: calendar
        )

        weeklyGoalProgress = WeeklyGoalEngine.evaluateWeek(
            sessions: cachedSessions,
            target: target,
            referenceDate: now,
            calendar: calendar
        )
        let mergedArchive = WeeklyGoalEngine.upsertingArchive(
            progress: weeklyGoalProgress,
            existingArchive: prefs.resolvedWeeklyGoalArchive
        )
        weeklyGoalArchive = WeeklyGoalEngine.buildHistoricalArchive(
            sessions: cachedSessions,
            currentTarget: target,
            savedArchive: mergedArchive,
            weekCount: 8,
            referenceDate: now,
            calendar: calendar
        )
        if prefs.weeklyGoalArchive != mergedArchive {
            prefs.weeklyGoalArchive = Array(mergedArchive.prefix(24))
            preferencesRepository.save(prefs)
        }

        let achievedCount = weeklyGoalArchive.filter(\.isAchieved).count
        let unlockedCount = achievementCoordinator?.unlockedCount ?? 0

        growthSnapshot = GrowthExperienceEngine.evaluate(
            sessions: cachedSessions,
            customSoundscapesCount: cachedCustomSoundscapesCount,
            unlockedAchievementsCount: unlockedCount,
            achievedWeeksCount: achievedCount,
            referenceDate: now,
            calendar: calendar
        )

        weeklyInsight = PersonalWeeklyInsightEngine.generate(
            sessions: cachedSessions,
            weeklyGoalTarget: target,
            customSoundscapesCount: cachedCustomSoundscapesCount,
            unlockedAchievementsCount: unlockedCount,
            achievedWeeksCount: achievedCount,
            weights: weights,
            isEnglish: isEnglish,
            referenceDate: now,
            calendar: calendar
        )

        if checkLevelUp,
           let event = GrowthExperienceEngine.detectLevelUp(
               lastCelebratedLevel: prefs.lastCelebratedGrowthLevel,
               snapshot: growthSnapshot
           ) {
            prefs.lastCelebratedGrowthLevel = growthSnapshot.currentTier.level
            preferencesRepository.save(prefs)
            pendingLevelUpEvent = event
            sensoryFeedback?.trigger(.sessionBoundary)
        }
    }

    private func showToast(_ text: String) {
        toastMessage = text
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }
}
