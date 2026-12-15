import Foundation
import Observation

/// 【职责说明】：PDF 专注报告工坊视图模型，负责拉取全仓储快照、切换周报/月报与四主题纸张样式、实时渲染 PDF 二进制流并生成临时分享文件。
/// 【设计模式】：MVVM 视图模型（ViewModel）。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)。
@MainActor
@Observable
public final class PDFReportViewModel {
    private let sessionRepository: FocusSessionRepository
    private let soundscapeRepository: SoundscapeRepository
    private let achievementRepository: AchievementRepository
    private let programProgressRepository: HealingProgramProgressRepository
    private let storyFavoritesStore: StoryFavoritesStoring
    private let radioHistoryStore: RadioHistoryStoring
    private let sensoryFeedback: SensoryFeedbackProviding?

    /// 报告周期（周报 7 天 / 月报 30 天）
    public private(set) var selectedPeriod: FocusReportPeriod = .weekly
    /// PDF 渲染选用的主题风格（默认跟随主应用主题）
    public private(set) var selectedThemeID: HushThemeID
    /// 当前生效渲染语言
    public private(set) var currentLanguage: HushAppLanguage
    /// 聚合统计结构
    public private(set) var reportData: FocusReportData?
    /// 最新渲染的矢量 PDF 字节数据
    public private(set) var pdfData: Data = Data()
    /// 供 `ShareLink` 使用的临时持久化 PDF 文件 URL
    public private(set) var shareFileURL: URL?
    /// 控制 `.fileExporter` 原生文件保存面板展示
    public var isFileExporterPresented: Bool = false

    public init(
        sessionRepository: FocusSessionRepository,
        soundscapeRepository: SoundscapeRepository,
        achievementRepository: AchievementRepository,
        programProgressRepository: HealingProgramProgressRepository,
        storyFavoritesStore: StoryFavoritesStoring,
        radioHistoryStore: RadioHistoryStoring,
        initialThemeID: HushThemeID = .nocturnalAtelier,
        initialLanguage: HushAppLanguage = .zhHans,
        sensoryFeedback: SensoryFeedbackProviding? = nil
    ) {
        self.sessionRepository = sessionRepository
        self.soundscapeRepository = soundscapeRepository
        self.achievementRepository = achievementRepository
        self.programProgressRepository = programProgressRepository
        self.storyFavoritesStore = storyFavoritesStore
        self.radioHistoryStore = radioHistoryStore
        self.selectedThemeID = initialThemeID
        self.currentLanguage = initialLanguage
        self.sensoryFeedback = sensoryFeedback
    }

    /// 生成标准文件名（如 `Hush-Focus-Weekly-2026-12-07.pdf`）
    public var suggestedFilename: String {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        let stamp = fmt.string(from: Date())
        let tag = selectedPeriod == .weekly ? "Weekly" : "Monthly"
        return "Hush-Focus-\(tag)-\(stamp).pdf"
    }

    /// 【业务意图】：异步聚合全量仓储快照并生成 PDF 数据与临时导出路径。
    /// 【边界条件】：仓储为空或部分异常时安全降级为空统计完整 PDF。
    /// 【副作用】：生成临时 `.pdf` 文件以支持 `ShareLink`。
    public func loadAndRender(language: HushAppLanguage? = nil) async {
        if let language {
            currentLanguage = language
        }

        let sessions = (try? await sessionRepository.fetchAll()) ?? []
        let soundscapes = (try? await soundscapeRepository.fetchAll()) ?? []
        let unlocks = (try? await achievementRepository.fetchAllUnlocks()) ?? []
        let programRecords = (try? await programProgressRepository.fetchAll()) ?? []
        let completedStories = storyFavoritesStore.completedBedtimeStoryIDs()
            .union(storyFavoritesStore.completedRelaxationScriptIDs())
            .count

        let programs: [HealingProgram] = HushContentPackRegistry.shared.catalog.programs.compactMap {
            $0.toDomainProgram(language: currentLanguage)
        }
        let completedDays = programRecords.reduce(0) { acc, rec in
            acc + Set(rec.completedDayIndices).count
        }
        let graduatedCount = programRecords.filter { rec in
            guard let prog = programs.first(where: { $0.id == rec.programID }) else { return false }
            return HealingProgramProgressService.computeStats(for: prog, record: rec).isFinished
        }.count

        let radioFavorites = RadioAnalyticsService.computeWeeklyFavorites(records: radioHistoryStore.loadHistory())

        let report = FocusReportBuilder.build(
            period: selectedPeriod,
            sessions: sessions,
            soundscapes: soundscapes,
            unlockedAchievementIDs: unlocks.map(\.achievementID),
            completedStoriesCount: completedStories,
            completedProgramsDaysCount: completedDays,
            completedProgramsCount: graduatedCount,
            weeklyRadioFavorites: radioFavorites
        )
        self.reportData = report
        regeneratePDFBytes(for: report)
    }

    public func selectPeriod(_ period: FocusReportPeriod) async {
        guard selectedPeriod != period else { return }
        selectedPeriod = period
        sensoryFeedback?.trigger(.dockSwitch)
        await loadAndRender()
    }

    public func selectTheme(_ themeID: HushThemeID) {
        guard selectedThemeID != themeID else { return }
        selectedThemeID = themeID
        sensoryFeedback?.trigger(.sliderDetent)
        if let reportData {
            regeneratePDFBytes(for: reportData)
        }
    }

    public func triggerSystemPrint() {
        guard !pdfData.isEmpty else { return }
        HushPDFPrintService.printPDF(data: pdfData, jobName: suggestedFilename)
    }

    private func regeneratePDFBytes(for report: FocusReportData) {
        let data = FocusReportPDFRenderer.renderPDFData(
            report: report,
            themeID: selectedThemeID,
            language: currentLanguage
        )
        self.pdfData = data

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(suggestedFilename)
        try? data.write(to: url, options: .atomic)
        self.shareFileURL = url
    }
}
