import Foundation
import Observation

/// 【职责说明】：「年度回顾（Year in Review）」全屏仪式感回顾与 4 页高清 PDF 年报导出调度视图模型，统筹年份切换、逐章动画推进、PDF 渲染、文件保存及系统打印。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 依赖注入（DI）。
/// 【设计原则】：遵循单一职责原则(SRP)与纯内存 PDF 渲染零副作用原则。
@MainActor
@Observable
public final class YearInReviewViewModel: Identifiable {
    public nonisolated let id = UUID()

    private let sessionRepository: FocusSessionRepository
    private let soundscapeRepository: SoundscapeRepository
    private let preferencesRepository: PreferencesRepository
    private let achievementCoordinator: AchievementCoordinator?
    private let seasonalStore: SeasonalHistoryStoring?
    private let contentRegistry: HushContentPackRegistry
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let calendar: Calendar

    public private(set) var availableYears: [Int] = []
    public private(set) var selectedYear: Int
    public private(set) var report: YearInReviewReport
    public var currentChapterIndex: Int = 0
    public private(set) var pdfData: Data = Data()
    public private(set) var shareFileURL: URL?
    public var isPDFPreviewPresented: Bool = false
    public var isFileExporterPresented: Bool = false

    private var cachedSessions: [FocusSession] = []
    private var cachedSoundscapes: [Soundscape] = []

    /// 【业务意图】：构建年度回顾协调器并预初始化当年空态安全快照，随后经 `.task` 异步水合真实历史档案。
    /// 【边界条件】：零数据年份仍显示优雅「静气初醒」初始回顾页。
    /// 【副作用】：纯初始化构造。
    public init(
        sessionRepository: FocusSessionRepository,
        soundscapeRepository: SoundscapeRepository,
        preferencesRepository: PreferencesRepository,
        achievementCoordinator: AchievementCoordinator? = nil,
        seasonalStore: SeasonalHistoryStoring? = nil,
        contentRegistry: HushContentPackRegistry = .shared,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        calendar: Calendar = .current,
        referenceDate: Date = Date()
    ) {
        self.sessionRepository = sessionRepository
        self.soundscapeRepository = soundscapeRepository
        self.preferencesRepository = preferencesRepository
        self.achievementCoordinator = achievementCoordinator
        self.seasonalStore = seasonalStore
        self.contentRegistry = contentRegistry
        self.sensoryFeedback = sensoryFeedback
        self.calendar = calendar

        let currentYear = calendar.component(.year, from: referenceDate)
        self.selectedYear = currentYear
        self.availableYears = [currentYear]
        self.report = YearInReviewEngine.generate(
            year: currentYear,
            sessions: [],
            soundscapes: [],
            calendar: calendar
        )
    }

    public var suggestedPDFFilename: String {
        "Hush-YearInReview-\(selectedYear)"
    }

    /// 【业务意图】：读取全部持久层历史会话与声景并按当前界面语言与主题刷新年报与 PDF 数据。
    /// 【边界条件】：兼容任意本地语言、主题与多年度数据。
    /// 【副作用】：更新 `availableYears`、`report` 与 `pdfData`。
    public func load(themeID: HushThemeID, isEnglish: Bool) async {
        cachedSessions = (try? await sessionRepository.fetchAll()) ?? []
        cachedSoundscapes = (try? await soundscapeRepository.fetchAll()) ?? []

        let years = YearInReviewEngine.availableYears(from: cachedSessions, calendar: calendar)
        availableYears = years
        if !years.contains(selectedYear), let latest = years.first {
            selectedYear = latest
        }
        rebuildReportAndPDF(themeID: themeID, isEnglish: isEnglish)
    }

    /// 【业务意图】：切换回溯的公历年份并即时重新渲染年报与 PDF。
    /// 【边界条件】：重置章节步进至第 1 章。
    /// 【副作用】：触发轻微触觉反馈与数据刷新。
    public func selectYear(_ year: Int, themeID: HushThemeID, isEnglish: Bool) {
        guard selectedYear != year else { return }
        selectedYear = year
        currentChapterIndex = 0
        sensoryFeedback?.trigger(.dockSwitch)
        rebuildReportAndPDF(themeID: themeID, isEnglish: isEnglish)
    }

    /// 逐章推进或回退浏览仪式感章节
    public func advanceChapter() {
        let count = max(1, report.chapters.count)
        currentChapterIndex = (currentChapterIndex + 1) % count
        sensoryFeedback?.trigger(.layerToggle)
    }

    public func selectChapter(_ index: Int) {
        guard index >= 0, index < report.chapters.count else { return }
        currentChapterIndex = index
        sensoryFeedback?.trigger(.layerToggle)
    }

    /// 【业务意图】：生成 4 页高清矢量年度 PDF 报告并唤起预览导出工作台。
    /// 【边界条件】：强制确保 `pdfData` 始终处于最新主题与语言态。
    /// 【副作用】：重新绘制 PDF 二进制并设置 `isPDFPreviewPresented = true`。
    public func openPDFEdition(themeID: HushThemeID, isEnglish: Bool) {
        rebuildReportAndPDF(themeID: themeID, isEnglish: isEnglish)
        sensoryFeedback?.trigger(.sessionBoundary)
        isPDFPreviewPresented = true
    }

    public func triggerPrint() {
        guard !pdfData.isEmpty else { return }
        HushPDFPrintService.printPDF(data: pdfData, jobName: suggestedPDFFilename)
    }

    private func rebuildReportAndPDF(themeID: HushThemeID, isEnglish: Bool) {
        let prefs = preferencesRepository.load()
        let customCount = cachedSoundscapes.filter { !$0.isBuiltIn }.count
        let achievedWeeks = prefs.resolvedWeeklyGoalArchive.filter(\.isAchieved).count
        let unlockedAchievements = achievementCoordinator?.unlockedCount ?? 0
        let seasonalUnlocked = seasonalStore?.playedSeasons().count ?? 0

        report = YearInReviewEngine.generate(
            year: selectedYear,
            sessions: cachedSessions,
            soundscapes: cachedSoundscapes,
            unlockedAchievementsCount: unlockedAchievements,
            seasonalAchievementsUnlocked: seasonalUnlocked,
            customSoundscapesCount: customCount,
            achievedWeeksCount: achievedWeeks,
            isEnglish: isEnglish,
            calendar: calendar
        )

        pdfData = YearInReviewPDFRenderer.renderPDFData(
            report: report,
            themeID: themeID,
            language: isEnglish ? .en : .zhHans
        )
        let exportURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(suggestedPDFFilename).pdf")
        if (try? pdfData.write(to: exportURL, options: .atomic)) != nil {
            shareFileURL = exportURL
        } else {
            shareFileURL = nil
        }
    }
}
