import Foundation
import Observation

/// 【职责说明】：「我的声屿」个人统计中心与全局设置模块的状态协调器，负责拉取仓储数据、驱动统计计算、管理历史记录与全局偏好落盘。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 依赖注入（DI）+ 观察者订阅（Observer）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与迪米特法则(LoD)，全部统计与存储逻辑均隔离在 ViewModel 与纯函数服务内。
@MainActor
@Observable
public final class ProfileViewModel {
    private let soundscapeRepository: SoundscapeRepository
    private let sessionRepository: FocusSessionRepository
    private let preferencesRepository: PreferencesRepository
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let eventBus: DomainEventBusProtocol?
    private let calendar: Calendar
    private let achievementCoordinator: AchievementCoordinator?
    private let notificationSettingsBuilder: (() -> NotificationSettingsViewModel?)?
    private let achievementGalleryBuilder: (() -> AchievementGalleryViewModel?)?
    private let themeSelectionBuilder: (() -> ThemeSelectionViewModel?)?
    private let dataManagementBuilder: ((@escaping () -> URL?, @escaping () async -> Void) -> DataManagementViewModel?)?
    private let pdfReportBuilder: (() -> PDFReportViewModel?)?
    private let focusGrowthBuilder: (() -> FocusGrowthViewModel?)?
    private let yearInReviewBuilder: (() -> YearInReviewViewModel?)?
    private let helpCenterBuilder: ((HelpTopicAnchor?) -> HelpCenterViewModel?)?
    /// 可选注入创作者内购权益调度器
    public let entitlementManager: StoreEntitlementManager?
    /// 可选注入 Apple 健康同步协调器
    public let healthSyncCoordinator: HealthSyncCoordinator?
    /// 可选注入全局双语切换管理器
    public let languageManager: HushLanguageManager?

    /// 模态控制：打开全局设置抽屉
    public var isSettingsPresented: Bool = false
    /// 模态控制：打开成就收藏馆
    public var isAchievementGalleryPresented: Bool = false
    /// 模态控制：打开智能通知与提醒设置
    public var isNotificationSettingsPresented: Bool = false
    /// 模态控制：打开视觉主题中心
    public var isThemeCenterPresented: Bool = false
    /// 模态控制：打开创作者付费墙
    public var isPaywallPresented: Bool = false
    /// 模态控制：打开已购内容管理中心
    public var isPurchaseManagementPresented: Bool = false
    /// 模态控制：打开 Apple 健康权限引导页
    public var isHealthGuidePresented: Bool = false
    /// 模态控制：打开数据安全与备份管理中心
    public var isDataManagementPresented: Bool = false
    /// 模态控制：打开 Core Graphics 专注报告 PDF 生成与导出面板
    public var isPDFReportPresented: Bool = false
    /// 模态控制：打开「专注评分与个人成长中心」
    public var isFocusGrowthPresented: Bool = false
    /// 模态控制：打开「个人洞察周报」独立解析页
    public var isWeeklyInsightPresented: Bool = false
    /// 模态控制：打开全屏仪式感「年度回顾」
    public var isYearInReviewPresented: Bool = false
    /// 模态控制：打开应用内「帮助中心」
    public var isHelpCenterPresented: Bool = false
    /// 随弹窗生命周期创建的子视图模型
    public private(set) var activeAchievementGalleryViewModel: AchievementGalleryViewModel?
    /// 随弹窗生命周期创建的通知视图模型
    public private(set) var activeNotificationSettingsViewModel: NotificationSettingsViewModel?
    /// 随弹窗生命周期创建的主题中心视图模型
    public private(set) var activeThemeSelectionViewModel: ThemeSelectionViewModel?
    /// 随弹窗生命周期创建的数据管理中心视图模型
    public private(set) var activeDataManagementViewModel: DataManagementViewModel?
    /// 随弹窗生命周期创建的 PDF 报告工坊视图模型
    public private(set) var activePDFReportViewModel: PDFReportViewModel?
    /// 随弹窗生命周期创建的成长系统协调视图模型
    public private(set) var activeFocusGrowthViewModel: FocusGrowthViewModel?
    /// 随弹窗生命周期创建的年度回顾视图模型
    public private(set) var activeYearInReviewViewModel: YearInReviewViewModel?
    /// 随弹窗生命周期创建的帮助中心视图模型
    public private(set) var activeHelpCenterViewModel: HelpCenterViewModel?
    /// 二次确认：清空全部历史记录弹窗
    public var isClearAllConfirmationPresented: Bool = false

    /// 最新专注综合评分剖析（0~100）
    public private(set) var focusScoreBreakdown: FocusScoreBreakdown = .zero
    /// 最新个人成长等级与 XP 进度快照
    public private(set) var growthSnapshot: GrowthProgressSnapshot = GrowthExperienceEngine.evaluate(
        sessions: [],
        customSoundscapesCount: 0,
        unlockedAchievementsCount: 0,
        achievedWeeksCount: 0
    )
    /// 最新个人洞察周报摘要
    public private(set) var weeklyInsightReport: PersonalWeeklyInsightReport?
    /// 兼容第 1 步基础摘要快照
    public private(set) var snapshot: ProfileOverviewSnapshot = .initial
    /// 当前选中趋势时间窗口（近 7 天 / 近 30 天）
    public private(set) var selectedTrendRange: TrendTimeRange = .sevenDays
    /// 核心统计概览（专注/伴眠时长、完成/放弃次数、Streak）
    public private(set) var overview: ProfileStatisticsOverview = .empty
    /// 趋势图表每日聚合点
    public private(set) var trendPoints: [DailyFocusPoint] = []
    /// 声景偏好洞察（Top 声景与声层频次分布）
    public private(set) var insights: SoundscapePreferenceInsights = .empty
    /// 按日期分组的历史明细列表
    public private(set) var historyGroups: [SessionHistoryDayGroup] = []
    /// 全量可用声景（供默认声景选择及洞察映射）
    public private(set) var allSoundscapes: [Soundscape] = []
    /// 当前生效的全局偏好设置
    public private(set) var preferences: AppPreferences
    /// 可供系统 `ShareLink` 直接分享的临时 CSV 文件地址
    public private(set) var csvExportURL: URL?
    /// 短时反馈轻提示文本
    public private(set) var toastMessage: String?

    private var cachedSessions: [FocusSession] = []
    private var eventMonitorTask: Task<Void, Never>?
    private var toastDismissTask: Task<Void, Never>?
    private var hasStartedMonitoring: Bool = false

    /// 【业务意图】：注入声景仓储、会话仓储、偏好仓储、触觉服务、事件总线与日历计算器。
    /// 【边界条件】：可选协作者支持单元测试轻量构造。
    /// 【副作用】：初始化即同步加载轻量偏好设置。
    public init(
        soundscapeRepository: SoundscapeRepository,
        sessionRepository: FocusSessionRepository,
        preferencesRepository: PreferencesRepository,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        eventBus: DomainEventBusProtocol? = nil,
        calendar: Calendar = .current,
        achievementCoordinator: AchievementCoordinator? = nil,
        entitlementManager: StoreEntitlementManager? = nil,
        healthSyncCoordinator: HealthSyncCoordinator? = nil,
        languageManager: HushLanguageManager? = nil,
        notificationSettingsBuilder: (() -> NotificationSettingsViewModel?)? = nil,
        achievementGalleryBuilder: (() -> AchievementGalleryViewModel?)? = nil,
        themeSelectionBuilder: (() -> ThemeSelectionViewModel?)? = nil,
        dataManagementBuilder: ((@escaping () -> URL?, @escaping () async -> Void) -> DataManagementViewModel?)? = nil,
        pdfReportBuilder: (() -> PDFReportViewModel?)? = nil,
        focusGrowthBuilder: (() -> FocusGrowthViewModel?)? = nil,
        yearInReviewBuilder: (() -> YearInReviewViewModel?)? = nil,
        helpCenterBuilder: ((HelpTopicAnchor?) -> HelpCenterViewModel?)? = nil
    ) {
        self.soundscapeRepository = soundscapeRepository
        self.sessionRepository = sessionRepository
        self.preferencesRepository = preferencesRepository
        self.sensoryFeedback = sensoryFeedback
        self.eventBus = eventBus
        self.calendar = calendar
        self.achievementCoordinator = achievementCoordinator
        self.entitlementManager = entitlementManager
        self.healthSyncCoordinator = healthSyncCoordinator
        self.languageManager = languageManager
        self.notificationSettingsBuilder = notificationSettingsBuilder
        self.achievementGalleryBuilder = achievementGalleryBuilder
        self.themeSelectionBuilder = themeSelectionBuilder
        self.dataManagementBuilder = dataManagementBuilder
        self.pdfReportBuilder = pdfReportBuilder
        self.focusGrowthBuilder = focusGrowthBuilder
        self.yearInReviewBuilder = yearInReviewBuilder
        self.helpCenterBuilder = helpCenterBuilder
        self.preferences = preferencesRepository.load()
    }

    // MARK: - 成就收藏馆与智能通知入口

    /// 【业务意图】：弹出「专注与声屿 PDF 报告」预览、打印与导出面板。
    /// 【边界条件】：无构造器时安全忽略。
    /// 【副作用】：构建 `activePDFReportViewModel` 并打开弹窗。
    public func presentPDFReport() {
        guard let vm = pdfReportBuilder?() else { return }
        activePDFReportViewModel = vm
        isPDFReportPresented = true
        sensoryFeedback?.trigger(.sessionBoundary)
    }

    public func handlePDFReportDismissed() {
        isPDFReportPresented = false
        activePDFReportViewModel = nil
    }

    /// 【业务意图】：打开「专注评分与个人成长中心」。
    /// 【边界条件】：无构造器时安全忽略。
    /// 【副作用】：创建 `activeFocusGrowthViewModel` 并弹出面板。
    public func presentFocusGrowth() {
        guard let vm = focusGrowthBuilder?() else { return }
        activeFocusGrowthViewModel = vm
        isFocusGrowthPresented = true
        sensoryFeedback?.trigger(.sessionBoundary)
    }

    public func handleFocusGrowthDismissed() {
        isFocusGrowthPresented = false
        activeFocusGrowthViewModel = nil
    }

    /// 【业务意图】：打开「个人年度回顾（Year in Review）」全屏仪式界面。
    /// 【边界条件】：无构造器时安全空返。
    /// 【副作用】：创建 `activeYearInReviewViewModel` 并弹出页面。
    public func presentYearInReview() {
        guard let vm = yearInReviewBuilder?() else { return }
        activeYearInReviewViewModel = vm
        isYearInReviewPresented = true
        sensoryFeedback?.trigger(.sessionBoundary)
    }

    public func handleYearInReviewDismissed() {
        isYearInReviewPresented = false
        activeYearInReviewViewModel = nil
    }

    /// 【业务意图】：打开「应用内帮助中心」，可选直达对应帮助议题文章。
    /// 【边界条件】：无构造器时安全忽略。
    /// 【副作用】：创建 `activeHelpCenterViewModel` 并弹出页面。
    public func presentHelpCenter(anchor: HelpTopicAnchor? = nil) {
        guard let vm = helpCenterBuilder?(anchor) else { return }
        activeHelpCenterViewModel = vm
        isHelpCenterPresented = true
        sensoryFeedback?.trigger(.layerToggle)
    }

    public func handleHelpCenterDismissed() {
        isHelpCenterPresented = false
        activeHelpCenterViewModel = nil
    }

    /// 【业务意图】：快速弹出当前周期的「个人洞察周报」。
    /// 【边界条件】：必要时现场生成确定性洞察摘要。
    /// 【副作用】：更新 `weeklyInsightReport` 并置 `isWeeklyInsightPresented = true`。
    public func presentWeeklyInsight(isEnglish: Bool) {
        let customCount = allSoundscapes.filter { !$0.isBuiltIn }.count
        let achievedWeeks = preferences.resolvedWeeklyGoalArchive.filter(\.isAchieved).count
        weeklyInsightReport = PersonalWeeklyInsightEngine.generate(
            sessions: cachedSessions,
            weeklyGoalTarget: preferences.resolvedWeeklyGoalTarget,
            customSoundscapesCount: customCount,
            unlockedAchievementsCount: unlockedAchievementsCount,
            achievedWeeksCount: achievedWeeks,
            weights: preferences.resolvedFocusScoreWeights,
            isEnglish: isEnglish,
            referenceDate: Date(),
            calendar: calendar
        )
        sensoryFeedback?.trigger(.layerToggle)
        isWeeklyInsightPresented = true
    }

    /// 【业务意图】：当前成就已解锁枚数
    public var unlockedAchievementsCount: Int {
        achievementCoordinator?.unlockedCount ?? 0
    }

    /// 成就总数
    public var totalAchievementsCount: Int {
        achievementCoordinator?.snapshots.count ?? AchievementCatalog.all.count
    }

    /// 取前 3 枚用于「我的」页面入口卡片预览展示
    public var previewAchievementSnapshots: [AchievementProgressSnapshot] {
        let all = achievementCoordinator?.snapshots ?? []
        let unlocked = all.filter(\.isUnlocked)
        if !unlocked.isEmpty {
            return Array(unlocked.prefix(3))
        }
        return Array(all.prefix(3))
    }

    /// 【业务意图】：弹出「成就收藏馆」页面。
    /// 【边界条件】：无构造器时静默提示。
    /// 【副作用】：构建 `activeAchievementGalleryViewModel`。
    public func presentAchievementGallery() {
        guard let vm = achievementGalleryBuilder?() else {
            showToast("成就系统未就绪")
            return
        }
        sensoryFeedback?.trigger(.layerToggle)
        activeAchievementGalleryViewModel = vm
        isAchievementGalleryPresented = true
    }

    /// 【业务意图】：释放关闭后的成就收藏馆视图模型。
    /// 【边界条件】：安全幂等。
    /// 【副作用】：置空 `activeAchievementGalleryViewModel`。
    public func handleAchievementGalleryDismissed() {
        activeAchievementGalleryViewModel = nil
    }

    /// 【业务意图】：弹出「智能通知与提醒」设置页（或从全局设置跳转）。
    /// 【边界条件】：无构造器时轻提示。
    /// 【副作用】：构建 `activeNotificationSettingsViewModel`。
    public func presentNotificationSettings() {
        guard let vm = makeNotificationSettingsViewModelForSubPage() else {
            showToast("通知服务未就绪")
            return
        }
        sensoryFeedback?.trigger(.layerToggle)
        activeNotificationSettingsViewModel = vm
        isNotificationSettingsPresented = true
    }

    /// 【业务意图】：为嵌入式 `SettingsView` 内页栈按需生成 `NotificationSettingsViewModel`。
    /// 【边界条件】：可能返回 `nil`（如极简测试）。
    /// 【副作用】：新建独立 ViewModel。
    public func makeNotificationSettingsViewModelForSubPage() -> NotificationSettingsViewModel? {
        notificationSettingsBuilder?()
    }

    /// 【业务意图】：释放关闭后的通知设置视图模型。
    /// 【边界条件】：安全幂等。
    /// 【副作用】：置空 `activeNotificationSettingsViewModel`。
    public func handleNotificationSettingsDismissed() {
        activeNotificationSettingsViewModel = nil
    }

    /// 【业务意图】：弹出「视觉主题中心」切换抽屉。
    /// 【边界条件】：无构造器时轻提示。
    /// 【副作用】：构建 `activeThemeSelectionViewModel` 并置 `isThemeCenterPresented = true`。
    public func presentThemeCenter() {
        guard let vm = makeThemeSelectionViewModelForSubPage() else {
            showToast("主题引擎未就绪")
            return
        }
        sensoryFeedback?.trigger(.layerToggle)
        activeThemeSelectionViewModel = vm
        isThemeCenterPresented = true
    }

    /// 【业务意图】：为嵌入式 `SettingsView` 导航栈按需生成 `ThemeSelectionViewModel`。
    /// 【边界条件】：测试或精简环境中可能返回 `nil`。
    /// 【副作用】：新建主题中心 ViewModel。
    public func makeThemeSelectionViewModelForSubPage() -> ThemeSelectionViewModel? {
        themeSelectionBuilder?()
    }

    /// 【业务意图】：释放关闭后的视觉主题中心视图模型。
    /// 【边界条件】：安全幂等。
    /// 【副作用】：置空 `activeThemeSelectionViewModel`。
    public func handleThemeCenterDismissed() {
        activeThemeSelectionViewModel = nil
    }

    /// 【业务意图】：打开「数据安全与备份中心」弹窗。
    /// 【边界条件】：未配置构造器时弹出轻提示不崩溃。
    /// 【副作用】：构建 `activeDataManagementViewModel` 并激活模态弹窗。
    public func presentDataManagement() {
        guard let vm = makeDataManagementViewModelForSubPage() else {
            showToast("数据中心未就绪")
            return
        }
        sensoryFeedback?.trigger(.layerToggle)
        activeDataManagementViewModel = vm
        isDataManagementPresented = true
    }

    /// 【业务意图】：为嵌入式 `SettingsView` 导航栈构建 `DataManagementViewModel`。
    /// 【边界条件】：支持 CSV 与清空全部历史代理操作。
    /// 【副作用】：新建数据中心 ViewModel。
    public func makeDataManagementViewModelForSubPage() -> DataManagementViewModel? {
        dataManagementBuilder?(
            { [weak self] in self?.csvExportURL },
            { [weak self] in await self?.confirmClearAllSessions() }
        )
    }

    /// 【业务意图】：释放关闭后的数据管理视图模型。
    /// 【边界条件】：安全幂等。
    /// 【副作用】：置空引用并触发刷新个人档案统计。
    public func handleDataManagementDismissed() {
        activeDataManagementViewModel = nil
        Task { await loadProfileData() }
    }

    // MARK: - 数据加载与统计重算

    /// 【业务意图】：兼容第 1 步调用名，代理转发至完整数据加载流程。
    /// 【边界条件】：无特殊限制。
    /// 【副作用】：触发完整统计加载。
    public func loadSkeletonOverview() async {
        await loadProfileData()
    }

    /// 【业务意图】：拉取全部历史会话、声景预设与偏好配置，计算统计卡片/趋势/洞察/分组并刷新 CSV 导出文件。
    /// 【边界条件】：仓储查询失败时安全降级为空集合而不阻断界面。
    /// 【副作用】：更新全部可观察统计属性，写入最新导出 CSV 缓存文件，并启动跨模块事件订阅。
    public func loadProfileData() async {
        preferences = preferencesRepository.load()
        let loadedSoundscapes = (try? await soundscapeRepository.fetchAll()) ?? []
        let loadedSessions = (try? await sessionRepository.fetchAll()) ?? []

        allSoundscapes = loadedSoundscapes.isEmpty ? BuiltInSoundscapeCatalog.presets : loadedSoundscapes
        cachedSessions = loadedSessions

        recomputeAnalytics(now: Date())
        refreshCSVExportArtifact()

        if !hasStartedMonitoring {
            hasStartedMonitoring = true
            startEventSubscriptionIfNeeded()
        }
    }

    /// 【业务意图】：切换专注趋势图时间窗口（近 7 天 / 近 30 天）并即时重算图表序列。
    /// 【边界条件】：重复点击同一项不产生多余震动。
    /// 【副作用】：更新 `selectedTrendRange` 与 `trendPoints`。
    public func selectTrendRange(_ range: TrendTimeRange) {
        guard selectedTrendRange != range else { return }
        selectedTrendRange = range
        sensoryFeedback?.trigger(.dockSwitch)
        trendPoints = ProfileAnalyticsService.computeFocusTrend(
            sessions: cachedSessions,
            range: range,
            now: Date(),
            calendar: calendar
        )
    }

    // MARK: - 历史记录管理与 CSV 导出

    /// 【业务意图】：删除单条历史会话记录并即时刷新全部统计维度与 CSV 文件。
    /// 【边界条件】：记录不存在时安全跳过。
    /// 【副作用】：从 SwiftData 删除记录并重算统计。
    public func deleteSession(id: UUID) async {
        sensoryFeedback?.trigger(.layerToggle)
        do {
            try await sessionRepository.delete(id: id)
            cachedSessions.removeAll { $0.id == id }
            recomputeAnalytics(now: Date())
            refreshCSVExportArtifact()
            showToast("已删除该条记录")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    /// 【业务意图】：唤起清空全部专注与伴眠记录的二次确认弹窗。
    /// 【边界条件】：当前无记录时给出友好提示。
    /// 【副作用】：置 `isClearAllConfirmationPresented = true`。
    public func requestClearAllSessions() {
        guard !cachedSessions.isEmpty else {
            showToast("当前尚无历史记录")
            return
        }
        sensoryFeedback?.trigger(.layerToggle)
        isClearAllConfirmationPresented = true
    }

    /// 【业务意图】：确认永久清空全部历史记录并刷新统计中心为空态。
    /// 【边界条件】：仅在二次确认后执行。
    /// 【副作用】：调用 `sessionRepository.deleteAll()` 清库并重建统计视图状态。
    public func confirmClearAllSessions() async {
        isClearAllConfirmationPresented = false
        do {
            try await sessionRepository.deleteAll()
            cachedSessions = []
            recomputeAnalytics(now: Date())
            refreshCSVExportArtifact()
            sensoryFeedback?.trigger(.sessionBoundary)
            showToast("已清空全部历史记录")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    /// 【业务意图】：取消清空确认弹窗。
    /// 【边界条件】：无限制。
    /// 【副作用】：关闭弹窗。
    public func cancelClearAllSessions() {
        isClearAllConfirmationPresented = false
    }

    /// 【业务意图】：按需生成并返回最新 RFC 4180 CSV 导出字符串，供单元测试及文件导出共享使用。
    /// 【边界条件】：即使暂无记录亦输出标准 CSV 表头行。
    /// 【副作用】：无磁盘副作用。
    public func buildCSVExportString() -> String {
        ProfileAnalyticsService.exportCSV(sessions: cachedSessions)
    }

    /// 【业务意图】：获取当前可用的默认声景展示名称，供设置项右侧摘要使用。
    /// 【边界条件】：未显式绑定或目标声景已被删时展示 `"跟随工作室当前"`。
    /// 【副作用】：纯查询。
    public var defaultSoundscapeDisplayName: String {
        guard let id = preferences.defaultSoundscapeID,
              let matched = allSoundscapes.first(where: { $0.id == id }) else {
            return "跟随工作室当前"
        }
        return matched.name
    }

    /// 【业务意图】：指示当前是否存在可导出的数据记录。
    /// 【边界条件】：布尔计算。
    /// 【副作用】：无副作用。
    public var hasExportableSessions: Bool {
        !cachedSessions.isEmpty
    }

    // MARK: - 全局设置持久化动作

    /// 【业务意图】：开关全局机械触觉反馈。
    /// 【边界条件】：若由关闭转为开启，立即反馈一次轻触觉确认。
    /// 【副作用】：落盘更新偏好设置并发布配置变更事件。
    public func setHapticsEnabled(_ enabled: Bool) {
        updatePreferences { prefs in
            prefs.hapticsEnabled = enabled
        }
        if enabled {
            sensoryFeedback?.trigger(.layerToggle)
        }
    }

    /// 【业务意图】：开关专注完成程序化钵铃提示音偏好。
    /// 【边界条件】：立即落盘生效。
    /// 【副作用】：写入偏好仓储并发布变更通知。
    public func setCompletionChimeEnabled(_ enabled: Bool) {
        sensoryFeedback?.trigger(.layerToggle)
        updatePreferences { prefs in
            prefs.completionChimeEnabled = enabled
        }
    }

    /// 【业务意图】：设定计时结束或助眠定时器的默认音频淡出曲线时长（秒）。
    /// 【边界条件】：限制为非负整数秒。
    /// 【副作用】：写入偏好仓储。
    public func setDefaultFadeOutSeconds(_ seconds: Int) {
        sensoryFeedback?.trigger(.layerToggle)
        updatePreferences { prefs in
            prefs.defaultFadeOutSeconds = max(0, seconds)
        }
    }

    /// 【业务意图】：设定新专注或伴眠会话优先带起的默认声景 ID（传入 `nil` 表示跟随工作室）。
    /// 【边界条件】：立即落盘保存。
    /// 【副作用】：写入偏好仓储并触发轻提示。
    public func setDefaultSoundscape(id: UUID?) {
        sensoryFeedback?.trigger(.sessionBoundary)
        updatePreferences { prefs in
            prefs.defaultSoundscapeID = id
        }
        showToast("已更新默认声景偏好")
    }

    /// 【业务意图】：修改默认专注时长（分钟）。
    /// 【边界条件】：范围限制 `1...180` 分钟。
    /// 【副作用】：写入偏好仓储。
    public func setDefaultFocusMinutes(_ minutes: Int) {
        updatePreferences { prefs in
            prefs.defaultFocusMinutes = min(max(minutes, 1), 180)
        }
    }

    /// 【业务意图】：修改默认睡眠定时时长（分钟）。
    /// 【边界条件】：范围限制 `1...180` 分钟。
    /// 【副作用】：写入偏好仓储。
    public func setDefaultSleepMinutes(_ minutes: Int) {
        updatePreferences { prefs in
            prefs.defaultSleepMinutes = min(max(minutes, 1), 180)
        }
    }

    /// 【业务意图】：新增一条自定义专注时长快捷预设（1 ~ 180 分钟）。
    /// 【边界条件】：自动去重、升序并校验合法区间；超出范围或已存在给出温和提示。
    /// 【副作用】：更新 `preferences.customFocusPresets` 并落盘。
    public func addCustomFocusPreset(_ minutes: Int) {
        guard (1...180).contains(minutes) else {
            showToast("时长需在 1 ~ 180 分钟之间")
            return
        }
        guard !preferences.customFocusPresets.contains(minutes) else {
            showToast("\(minutes) 分钟预设已存在")
            return
        }
        sensoryFeedback?.trigger(.layerToggle)
        updatePreferences { prefs in
            prefs.customFocusPresets = (prefs.customFocusPresets + [minutes]).sorted()
        }
    }

    /// 【业务意图】：删除指定的专注时长预设，至少保留 1 个预设保证计时页可用。
    /// 【边界条件】：仅剩 1 项时拦截删除并提示。
    /// 【副作用】：更新持久化预设列表。
    public func removeCustomFocusPreset(_ minutes: Int) {
        guard preferences.customFocusPresets.count > 1 else {
            showToast("至少保留一项专注预设")
            return
        }
        sensoryFeedback?.trigger(.layerToggle)
        updatePreferences { prefs in
            prefs.customFocusPresets.removeAll { $0 == minutes }
        }
    }

    /// 【业务意图】：新增一条自定义睡眠时长快捷预设（1 ~ 180 分钟）。
    /// 【边界条件】：自动去重、升序并校验区间。
    /// 【副作用】：更新 `preferences.customSleepPresets` 并落盘。
    public func addCustomSleepPreset(_ minutes: Int) {
        guard (1...180).contains(minutes) else {
            showToast("时长需在 1 ~ 180 分钟之间")
            return
        }
        guard !preferences.customSleepPresets.contains(minutes) else {
            showToast("\(minutes) 分钟预设已存在")
            return
        }
        sensoryFeedback?.trigger(.layerToggle)
        updatePreferences { prefs in
            prefs.customSleepPresets = (prefs.customSleepPresets + [minutes]).sorted()
        }
    }

    /// 【业务意图】：删除指定的睡眠时长预设，至少保留 1 项。
    /// 【边界条件】：仅剩 1 项时拦截删除并提示。
    /// 【副作用】：更新持久化预设列表。
    public func removeCustomSleepPreset(_ minutes: Int) {
        guard preferences.customSleepPresets.count > 1 else {
            showToast("至少保留一项睡眠预设")
            return
        }
        sensoryFeedback?.trigger(.layerToggle)
        updatePreferences { prefs in
            prefs.customSleepPresets.removeAll { $0 == minutes }
        }
    }

    /// 【业务意图】：将专注与睡眠时长预设恢复为出厂推荐配置。
    /// 【边界条件】：无限制。
    /// 【副作用】：覆写预设列表并落盘。
    public func resetDurationPresetsToDefault() {
        sensoryFeedback?.trigger(.sessionBoundary)
        updatePreferences { prefs in
            prefs.customFocusPresets = AppPreferences.defaultFocusPresets
            prefs.customSleepPresets = AppPreferences.defaultSleepPresets
        }
        showToast("已恢复默认时长预设")
    }

    /// 【业务意图】：触发推子刻度机械触觉反馈。
    /// 【边界条件】：受全局触觉开关控制。
    /// 【副作用】：调用触觉服务。
    public func triggerDetentHaptic() {
        sensoryFeedback?.trigger(.sliderDetent)
    }

    // MARK: - 私有聚合与工具方法

    /// 【业务意图】：集中使用纯函数分析服务重算全部 UI 统计板块。
    /// 【边界条件】：可传入固定时间点便于校准。
    /// 【副作用】：更新 `overview`、`trendPoints`、`insights`、`historyGroups` 与 `snapshot`。
    private func recomputeAnalytics(now: Date) {
        overview = ProfileAnalyticsService.computeOverview(
            sessions: cachedSessions,
            now: now,
            calendar: calendar
        )
        trendPoints = ProfileAnalyticsService.computeFocusTrend(
            sessions: cachedSessions,
            range: selectedTrendRange,
            now: now,
            calendar: calendar
        )
        insights = ProfileAnalyticsService.computeInsights(
            sessions: cachedSessions,
            soundscapes: allSoundscapes
        )
        historyGroups = ProfileAnalyticsService.groupHistoryByDate(
            sessions: cachedSessions,
            now: now,
            calendar: calendar
        )
        snapshot = ProfileOverviewSnapshot(
            activeThemeID: preferences.themeID,
            hapticsStatusText: preferences.hapticsEnabled ? "已开启" : "已关闭",
            totalSoundscapes: allSoundscapes.count,
            totalSessions: cachedSessions.count
        )
        let customCount = allSoundscapes.filter { !$0.isBuiltIn }.count
        let achievedWeeks = preferences.resolvedWeeklyGoalArchive.filter(\.isAchieved).count
        focusScoreBreakdown = FocusScoreEngine.evaluate(
            sessions: cachedSessions,
            totalCatalogSoundscapes: max(26, allSoundscapes.count),
            weights: preferences.resolvedFocusScoreWeights,
            windowDays: 7,
            referenceDate: now,
            calendar: calendar
        )
        growthSnapshot = GrowthExperienceEngine.evaluate(
            sessions: cachedSessions,
            customSoundscapesCount: customCount,
            unlockedAchievementsCount: unlockedAchievementsCount,
            achievedWeeksCount: achievedWeeks,
            referenceDate: now,
            calendar: calendar
        )
    }

    /// 【业务意图】：在系统临时目录生成可由 `ShareLink` 共享的 `HushFocusRecords.csv` 文件。
    /// 【边界条件】：UTF-8 编码含 BOM 以兼容 Excel / Numbers 中文直接双击打开不乱码。
    /// 【副作用】：向 `FileManager.default.temporaryDirectory` 写入临时 CSV 文件。
    private func refreshCSVExportArtifact() {
        let csvContent = "\u{FEFF}" + ProfileAnalyticsService.exportCSV(sessions: cachedSessions)
        let targetURL = FileManager.default.temporaryDirectory.appendingPathComponent("HushFocusRecords.csv")
        do {
            try csvContent.write(to: targetURL, atomically: true, encoding: .utf8)
            csvExportURL = targetURL
        } catch {
            csvExportURL = nil
        }
    }

    /// 【业务意图】：统一执行偏好读取-修改-保存-广播四步事务，避免配置不同步。
    /// 【边界条件】：仅修改闭包内指定字段，保留其余工作台快照字段完整。
    /// 【副作用】：写入 `PreferencesRepository` 并广播 `.preferencesUpdated`。
    private func updatePreferences(_ mutate: (inout AppPreferences) -> Void) {
        var latest = preferencesRepository.load()
        mutate(&latest)
        preferencesRepository.save(latest)
        preferences = latest
        snapshot = ProfileOverviewSnapshot(
            activeThemeID: latest.themeID,
            hapticsStatusText: latest.hapticsEnabled ? "已开启" : "已关闭",
            totalSoundscapes: allSoundscapes.count,
            totalSessions: cachedSessions.count
        )
        Task { [eventBus] in
            await eventBus?.publish(.preferencesUpdated)
        }
    }

    /// 【业务意图】：订阅跨模块会话完成与声景变更事件，保证回到「我的」页时数据始终最新。
    /// 【边界条件】：幂等保证仅启动一次监听任务。
    /// 【副作用】：启动后台异步流消费任务。
    private func startEventSubscriptionIfNeeded() {
        guard eventMonitorTask == nil, let eventBus else { return }
        eventMonitorTask = Task { [weak self] in
            let stream = await eventBus.events()
            for await event in stream {
                guard !Task.isCancelled, let self else { break }
                switch event {
                case .focusSessionCompleted, .soundscapeSelected:
                    await self.loadProfileData()
                default:
                    break
                }
            }
        }
    }

    /// 【业务意图】：展示顶部短时反馈胶囊并在 2.2 秒后收起。
    /// 【边界条件】：连续触发自动重置倒计时。
    /// 【副作用】：更新 `toastMessage`。
    private func showToast(_ message: String) {
        toastDismissTask?.cancel()
        toastMessage = message
        toastDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }
}
