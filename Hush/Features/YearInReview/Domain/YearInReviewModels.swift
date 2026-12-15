import Foundation

/// 【职责说明】：描述单个月度（1 月~12 月）在年度视角下的专注/伴眠总分钟数、轮次及平均专注评分点位。
/// 【设计模式】：不可变月度聚合值对象（Monthly Summary DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与并发安全(`Sendable`)。
public struct MonthlyFocusSummary: Identifiable, Equatable, Sendable {
    public var id: Int { month }
    /// 月份编号（1...12）
    public let month: Int
    public let shortLabel: String
    public let focusMinutes: Int
    public let sleepMinutes: Int
    public let completedSessionsCount: Int
    public let averageScore: Int
}

/// 【职责说明】：刻画用户在特定年度的听觉声音画像（头号伴侣声景、出现最多的声源种类与季节倾听偏好）。
/// 【设计模式】：不可变画像值对象（Annual Sonic Portrait DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct AnnualSoundscapePortrait: Equatable, Sendable {
    public let topSoundscapeName: String
    public let topSoundscapeSessions: Int
    public let dominantSoundKind: SoundKind
    public let dominantSoundName: String
    public let topSoundscapeLayerSummary: String
    public let favoriteSeason: HushSeason
}

/// 【职责说明】：由纯函数规则引擎根据真实全年活跃节律提炼出的个人年度关键词（零模板空话、双语原创释义）。
/// 【设计模式】：值对象与原型枚举（Keyword Archetype DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct AnnualPersonalKeyword: Equatable, Sendable {
    public enum Archetype: String, CaseIterable, Sendable {
        case quietAwakening
        case midnightLighthouse
        case sonicSculptor
        case deepCurrent
        case dawnStroller
        case balancedCurator
    }

    public let archetype: Archetype
    public let keywordZH: String
    public let keywordEN: String
    public let manifestoZH: String
    public let manifestoEN: String

    public func title(isEnglish: Bool) -> String { isEnglish ? keywordEN : keywordZH }
    public func manifesto(isEnglish: Bool) -> String { isEnglish ? manifestoEN : manifestoZH }
}

/// 【职责说明】：记录全年值得铭记的关键成长大事件（如首次突破百分钟、达到等级段位、解锁成就数与四季探索足迹）。
/// 【设计模式】：不可变里程碑条目（Milestone DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct AnnualMilestoneEvent: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    public let symbolName: String
}

/// 【职责说明】：描述年度回顾展示流程中按章逐页揭示的仪式感叙事章节。
/// 【设计模式】：章节视图描述符（Review Chapter Descriptor）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct YearInReviewChapter: Identifiable, Equatable, Sendable {
    public let index: Int
    public let eyebrow: String
    public let title: String
    public let narrative: String
    public let highlightMetric: String

    public var id: Int { index }
}

/// 【职责说明】：承载一份完整、确定性生成的个人年度回顾（Year in Review）全量数据快照，同时供应用内 5 章逐页展示与 Core Graphics 4 页矢量年报 PDF 消费。
/// 【设计模式】：年度汇总只读快照（Immutable Annual Review Snapshot）。
/// 【设计原则】：遵循单一职责原则(SRP)与纯函数可测试性原则。
public struct YearInReviewReport: Equatable, Sendable {
    public let year: Int
    public let generatedAt: Date
    public let isZeroDataFallback: Bool
    public let totalFocusMinutes: Int
    public let totalSleepMinutes: Int
    public let totalCompletedSessions: Int
    public let totalBreathingAndWellnessSessions: Int
    public let activeDaysCount: Int
    public let longestStreakDays: Int
    public let annualFocusScore: FocusScoreBreakdown
    public let growthSnapshot: GrowthProgressSnapshot
    public let unlockedAchievementsCount: Int
    public let seasonalAchievementsUnlocked: Int
    public let peakMonth: MonthlyFocusSummary
    public let peakTimeBandLabel: String
    public let monthlySummaries: [MonthlyFocusSummary]
    public let sonicPortrait: AnnualSoundscapePortrait
    public let personalKeyword: AnnualPersonalKeyword
    public let milestones: [AnnualMilestoneEvent]
    public let chapters: [YearInReviewChapter]
}
