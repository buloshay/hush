import Foundation

/// 【职责说明】：专注总结 PDF 报告时间维度枚举（周报近 7 天 / 月报近 30 天）。
/// 【设计模式】：时间跨度枚举（Report Period Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 并发安全原则(`Sendable`)。
public enum FocusReportPeriod: String, CaseIterable, Identifiable, Sendable {
    case weekly
    case monthly

    public var id: String { rawValue }

    public var trendRange: TrendTimeRange {
        switch self {
        case .weekly: return .sevenDays
        case .monthly: return .thirtyDays
        }
    }

    public func displayTitle(isEnglish: Bool) -> String {
        switch self {
        case .weekly: return isEnglish ? "Weekly Focus Report (7 Days)" : "每周专注声屿报告（近 7 天）"
        case .monthly: return isEnglish ? "Monthly Focus Report (30 Days)" : "月度专注声屿报告（近 30 天）"
        }
    }

    public func shortChipTitle(isEnglish: Bool) -> String {
        switch self {
        case .weekly: return isEnglish ? "Weekly (7D)" : "本周报告 (7 天)"
        case .monthly: return isEnglish ? "Monthly (30D)" : "本月报告 (30 天)"
        }
    }
}

/// 【职责说明】：承载一份完整 PDF 专注与疗愈总结报告所需的全部聚合指标、趋势序列、声景偏好、故事/课程/节奏/声浴及成就快照。
/// 【设计模式】：不可变报告数据荷载（Immutable Report Snapshot）。
/// 【设计原则】：遵循单一职责原则(SRP)与纯数据构建解耦原则。
public struct FocusReportData: Equatable, Sendable {
    public let period: FocusReportPeriod
    public let generatedAt: Date
    public let periodStartDate: Date
    public let periodEndDate: Date
    public let periodOverview: ProfileStatisticsOverview
    public let allTimeOverview: ProfileStatisticsOverview
    public let trendPoints: [DailyFocusPoint]
    public let insights: SoundscapePreferenceInsights
    public let unlockedAchievements: [AchievementDefinition]
    public let totalAchievementsCount: Int
    public let completedStoriesCount: Int
    public let completedProgramsDaysCount: Int
    public let completedProgramsCount: Int
    public let weeklyRadioFavorites: [RadioWeeklyFavorite]
    /// 专注综合评分（Step 21 集成，默认 `nil` 兼容历史调用）
    public let focusScore: FocusScoreBreakdown?
    /// 成长等级快照（Step 21 集成）
    public let growthSnapshot: GrowthProgressSnapshot?
    /// 个人周报洞察（Step 21 集成）
    public let weeklyInsight: PersonalWeeklyInsightReport?

    public init(
        period: FocusReportPeriod,
        generatedAt: Date,
        periodStartDate: Date,
        periodEndDate: Date,
        periodOverview: ProfileStatisticsOverview,
        allTimeOverview: ProfileStatisticsOverview,
        trendPoints: [DailyFocusPoint],
        insights: SoundscapePreferenceInsights,
        unlockedAchievements: [AchievementDefinition],
        totalAchievementsCount: Int,
        completedStoriesCount: Int,
        completedProgramsDaysCount: Int,
        completedProgramsCount: Int,
        weeklyRadioFavorites: [RadioWeeklyFavorite],
        focusScore: FocusScoreBreakdown? = nil,
        growthSnapshot: GrowthProgressSnapshot? = nil,
        weeklyInsight: PersonalWeeklyInsightReport? = nil
    ) {
        self.period = period
        self.generatedAt = generatedAt
        self.periodStartDate = periodStartDate
        self.periodEndDate = periodEndDate
        self.periodOverview = periodOverview
        self.allTimeOverview = allTimeOverview
        self.trendPoints = trendPoints
        self.insights = insights
        self.unlockedAchievements = unlockedAchievements
        self.totalAchievementsCount = max(1, totalAchievementsCount)
        self.completedStoriesCount = max(0, completedStoriesCount)
        self.completedProgramsDaysCount = max(0, completedProgramsDaysCount)
        self.completedProgramsCount = max(0, completedProgramsCount)
        self.weeklyRadioFavorites = weeklyRadioFavorites
        self.focusScore = focusScore
        self.growthSnapshot = growthSnapshot
        self.weeklyInsight = weeklyInsight
    }
}

/// 【职责说明】：无状态 PDF 报告数据组装器，复用现有 `ProfileAnalyticsService`、`AchievementEvaluationEngine` 与电台统计产出标准报告模型。
/// 【设计模式】：构建器服务（Stateless Report Data Builder）。
/// 【设计原则】：遵循单一职责原则(SRP)与干原则(DRY，完全复用既有统计引擎，不重复计算逻辑)。
public enum FocusReportBuilder: Sendable {
    /// 【业务意图】：依据时间窗截取会话数据、计算核心指标与趋势图桶并整合多模块修习摘要。
    /// 【边界条件】：零数据时依然安全产出完整结构供美化空态 PDF 展示。
    /// 【副作用】：纯计算，无副作用。
    public static func build(
        period: FocusReportPeriod,
        sessions: [FocusSession],
        soundscapes: [Soundscape],
        unlockedAchievementIDs: [AchievementID],
        completedStoriesCount: Int,
        completedProgramsDaysCount: Int,
        completedProgramsCount: Int,
        weeklyRadioFavorites: [RadioWeeklyFavorite],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> FocusReportData {
        let dayCount = period.trendRange.dayCount
        let todayStart = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day, value: -(dayCount - 1), to: todayStart) ?? todayStart
        let windowSessions = sessions.filter { $0.startedAt >= windowStart }

        let periodOverview = ProfileAnalyticsService.computeOverview(
            sessions: windowSessions,
            now: now,
            calendar: calendar
        )
        let allTimeOverview = ProfileAnalyticsService.computeOverview(
            sessions: sessions,
            now: now,
            calendar: calendar
        )
        let trendPoints = ProfileAnalyticsService.computeFocusTrend(
            sessions: windowSessions,
            range: period.trendRange,
            now: now,
            calendar: calendar
        )
        let insights = ProfileAnalyticsService.computeInsights(
            sessions: windowSessions.isEmpty ? sessions : windowSessions,
            soundscapes: soundscapes
        )

        let unlockedSet = Set(unlockedAchievementIDs)
        let unlockedDefs = AchievementCatalog.all.filter { unlockedSet.contains($0.id) }
        let customCount = soundscapes.filter { !$0.isBuiltIn }.count

        let focusScore = FocusScoreEngine.evaluate(
            sessions: sessions,
            totalCatalogSoundscapes: max(26, soundscapes.count),
            windowDays: dayCount,
            referenceDate: now,
            calendar: calendar
        )
        let growth = GrowthExperienceEngine.evaluate(
            sessions: sessions,
            customSoundscapesCount: customCount,
            unlockedAchievementsCount: unlockedDefs.count,
            achievedWeeksCount: 0,
            referenceDate: now,
            calendar: calendar
        )
        let insightZH = PersonalWeeklyInsightEngine.generate(
            sessions: sessions,
            weeklyGoalTarget: .standard,
            customSoundscapesCount: customCount,
            unlockedAchievementsCount: unlockedDefs.count,
            achievedWeeksCount: 0,
            isEnglish: false,
            referenceDate: now,
            calendar: calendar
        )

        return FocusReportData(
            period: period,
            generatedAt: now,
            periodStartDate: windowStart,
            periodEndDate: now,
            periodOverview: periodOverview,
            allTimeOverview: allTimeOverview,
            trendPoints: trendPoints,
            insights: insights,
            unlockedAchievements: unlockedDefs,
            totalAchievementsCount: AchievementCatalog.all.count,
            completedStoriesCount: completedStoriesCount,
            completedProgramsDaysCount: completedProgramsDaysCount,
            completedProgramsCount: completedProgramsCount,
            weeklyRadioFavorites: weeklyRadioFavorites,
            focusScore: focusScore,
            growthSnapshot: growth,
            weeklyInsight: insightZH
        )
    }
}
