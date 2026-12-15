import Foundation

/// 【职责说明】：定义用户自主设定的每周专注目标参数（每周总专注分钟目标 / 每周至少活跃天数目标 / 每周完成轮数目标），内置安全边界钳位。
/// 【设计模式】：不可变目标契约值对象（Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)与并发安全(`Sendable`)原则。
public struct WeeklyGoalTarget: Codable, Equatable, Hashable, Sendable {
    /// 每周累计专注分钟目标（钳位区间 `30...4200`，默认 300 分钟）
    public var targetFocusMinutes: Int
    /// 每周专注活跃天数目标（钳位区间 `1...7` 天，默认 5 天）
    public var targetActiveDays: Int
    /// 每周完成完整专注会话数目标（钳位区间 `1...50` 次，默认 10 次）
    public var targetSessionsCount: Int

    /// 推荐标准周目标（每周 300 分钟 · 5 天 · 10 轮）
    public static let standard = WeeklyGoalTarget(
        targetFocusMinutes: 300,
        targetActiveDays: 5,
        targetSessionsCount: 10
    )

    /// 高阶进阶周目标（每周 500 分钟 · 6 天 · 15 轮）
    public static let intensive = WeeklyGoalTarget(
        targetFocusMinutes: 500,
        targetActiveDays: 6,
        targetSessionsCount: 15
    )

    /// 轻量养成周目标（每周 150 分钟 · 3 天 · 5 轮）
    public static let gentle = WeeklyGoalTarget(
        targetFocusMinutes: 150,
        targetActiveDays: 3,
        targetSessionsCount: 5
    )

    /// 【业务意图】：构建经合理工程极值保护的每周专注目标对象。
    /// 【边界条件】：分钟限定 `30...4200`，天数 `1...7`，次数 `1...50`。
    /// 【副作用】：纯值构造。
    public init(
        targetFocusMinutes: Int = 300,
        targetActiveDays: Int = 5,
        targetSessionsCount: Int = 10
    ) {
        self.targetFocusMinutes = min(max(targetFocusMinutes, 30), 4_200)
        self.targetActiveDays = min(max(targetActiveDays, 1), 7)
        self.targetSessionsCount = min(max(targetSessionsCount, 1), 50)
    }
}

/// 【职责说明】：描述特定自然周（周一至周日）的目标追踪进度、三环达成比与达成态标志。
/// 【设计模式】：不可变目标进度快照（Weekly Goal Progress Snapshot）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct WeeklyGoalProgress: Equatable, Sendable {
    public let weekStartDate: Date
    public let weekEndDate: Date
    public let weekIdentifier: String
    public let target: WeeklyGoalTarget
    public let achievedFocusMinutes: Int
    public let achievedActiveDays: Int
    public let achievedSessionsCount: Int

    public var minutesProgress: Double {
        min(1.0, max(0.0, Double(achievedFocusMinutes) / Double(max(1, target.targetFocusMinutes))))
    }

    public var activeDaysProgress: Double {
        min(1.0, max(0.0, Double(achievedActiveDays) / Double(max(1, target.targetActiveDays))))
    }

    public var sessionsProgress: Double {
        min(1.0, max(0.0, Double(achievedSessionsCount) / Double(max(1, target.targetSessionsCount))))
    }

    /// 综合周目标完成度（取三环平均，`0.0...1.0`）
    public var overallProgress: Double {
        (minutesProgress + activeDaysProgress + sessionsProgress) / 3.0
    }

    /// 是否达成设定的所有关键周目标（分钟与活跃天均达标，或三项均 >= 100%）
    public var isGoalAchieved: Bool {
        achievedFocusMinutes >= target.targetFocusMinutes
            && achievedActiveDays >= target.targetActiveDays
    }
}

/// 【职责说明】：持久化归档的历史周目标结果记录条，支持多周档案追溯与达成连胜回顾。
/// 【设计模式】：可编码历史归档实体值对象（Archivable Entry DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct WeeklyGoalArchiveEntry: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String { weekIdentifier }
    public let weekIdentifier: String
    public let weekStartDate: Date
    public let weekEndDate: Date
    public let targetFocusMinutes: Int
    public let targetActiveDays: Int
    public let achievedFocusMinutes: Int
    public let achievedActiveDays: Int
    public let achievedSessionsCount: Int
    public let isAchieved: Bool

    public init(
        weekIdentifier: String,
        weekStartDate: Date,
        weekEndDate: Date,
        targetFocusMinutes: Int,
        targetActiveDays: Int,
        achievedFocusMinutes: Int,
        achievedActiveDays: Int,
        achievedSessionsCount: Int,
        isAchieved: Bool
    ) {
        self.weekIdentifier = weekIdentifier
        self.weekStartDate = weekStartDate
        self.weekEndDate = weekEndDate
        self.targetFocusMinutes = max(1, targetFocusMinutes)
        self.targetActiveDays = max(1, targetActiveDays)
        self.achievedFocusMinutes = max(0, achievedFocusMinutes)
        self.achievedActiveDays = max(0, achievedActiveDays)
        self.achievedSessionsCount = max(0, achievedSessionsCount)
        self.isAchieved = isAchieved
    }
}

/// 【职责说明】：无状态每周目标与历史档案计算引擎（严格按 ISO 周一为一周起始边界，确保跨日历与跨年份周次稳定一致）。
/// 【设计模式】：无状态领域计算引擎（Stateless Goal Engine）。
/// 【设计原则】：遵循单一职责原则(SRP)与纯函数时间边界可测性原则。
public enum WeeklyGoalEngine: Sendable {
    /// 【业务意图】：计算 `referenceDate` 所处自然周（周一 00:00 起算）的周目标实时进度。
    /// 【边界条件】：强制基于 Monday = 2 的公历日历切分周窗；非 `.focus` 或非 `.completed` 会话不计入周专注达标分钟数。
    /// 【副作用】：纯只读函数。
    public static func evaluateWeek(
        sessions: [FocusSession],
        target: WeeklyGoalTarget,
        referenceDate: Date = Date(),
        calendar baseCalendar: Calendar = .current
    ) -> WeeklyGoalProgress {
        let isoCal = mondayStartCalendar(from: baseCalendar)
        let (start, end) = weekBounds(containing: referenceDate, calendar: isoCal)
        let weekID = isoWeekIdentifier(for: start, calendar: isoCal)

        let completedInWeek = sessions.filter {
            $0.mode == .focus
                && $0.status == .completed
                && $0.startedAt >= start
                && $0.startedAt < end
        }
        let totalSec = completedInWeek.reduce(0) { $0 + min(max(0, $1.actualDurationSeconds), 86_400) }
        let daySet = Set(completedInWeek.map { isoCal.startOfDay(for: $0.startedAt) })

        return WeeklyGoalProgress(
            weekStartDate: start,
            weekEndDate: end.addingTimeInterval(-1),
            weekIdentifier: weekID,
            target: target,
            achievedFocusMinutes: totalSec / 60,
            achievedActiveDays: min(7, daySet.count),
            achievedSessionsCount: completedInWeek.count
        )
    }

    /// 【业务意图】：回溯最近 `weekCount` 周的周目标档案，并将自定义或既有的每周快照与真实历史会话融合。
    /// 【边界条件】：最少返回 1 周，最多回溯 24 周，按时间倒序排列（最近周在前）。
    /// 【副作用】：纯计算，无磁盘 IO。
    public static func buildHistoricalArchive(
        sessions: [FocusSession],
        currentTarget: WeeklyGoalTarget,
        savedArchive: [WeeklyGoalArchiveEntry] = [],
        weekCount: Int = 8,
        referenceDate: Date = Date(),
        calendar baseCalendar: Calendar = .current
    ) -> [WeeklyGoalArchiveEntry] {
        let isoCal = mondayStartCalendar(from: baseCalendar)
        let safeCount = min(max(1, weekCount), 24)
        let savedByID = Dictionary(uniqueKeysWithValues: savedArchive.map { ($0.weekIdentifier, $0) })

        var results: [WeeklyGoalArchiveEntry] = []
        results.reserveCapacity(safeCount)

        for offset in 0..<safeCount {
            guard let probe = isoCal.date(byAdding: .day, value: -(offset * 7), to: referenceDate) else {
                continue
            }
            let weekTarget: WeeklyGoalTarget
            let (start, _) = weekBounds(containing: probe, calendar: isoCal)
            let weekID = isoWeekIdentifier(for: start, calendar: isoCal)
            if offset > 0, let historic = savedByID[weekID] {
                weekTarget = WeeklyGoalTarget(
                    targetFocusMinutes: historic.targetFocusMinutes,
                    targetActiveDays: historic.targetActiveDays,
                    targetSessionsCount: currentTarget.targetSessionsCount
                )
            } else {
                weekTarget = currentTarget
            }

            let progress = evaluateWeek(
                sessions: sessions,
                target: weekTarget,
                referenceDate: probe,
                calendar: isoCal
            )
            results.append(WeeklyGoalArchiveEntry(
                weekIdentifier: progress.weekIdentifier,
                weekStartDate: progress.weekStartDate,
                weekEndDate: progress.weekEndDate,
                targetFocusMinutes: weekTarget.targetFocusMinutes,
                targetActiveDays: weekTarget.targetActiveDays,
                achievedFocusMinutes: progress.achievedFocusMinutes,
                achievedActiveDays: progress.achievedActiveDays,
                achievedSessionsCount: progress.achievedSessionsCount,
                isAchieved: progress.isGoalAchieved
            ))
        }
        return results
    }

    /// 【业务意图】：计算 `referenceDate` 所在周是否跨过“新建达成”，用于生成持久化的历史归档集合并触发达成庆祝。
    /// 【边界条件】：若周 ID 已记录，刷新最新达标数字而不产生重复条目。
    /// 【副作用】：纯函数返回更新后归档数组。
    public static func upsertingArchive(
        progress: WeeklyGoalProgress,
        existingArchive: [WeeklyGoalArchiveEntry]
    ) -> [WeeklyGoalArchiveEntry] {
        let entry = WeeklyGoalArchiveEntry(
            weekIdentifier: progress.weekIdentifier,
            weekStartDate: progress.weekStartDate,
            weekEndDate: progress.weekEndDate,
            targetFocusMinutes: progress.target.targetFocusMinutes,
            targetActiveDays: progress.target.targetActiveDays,
            achievedFocusMinutes: progress.achievedFocusMinutes,
            achievedActiveDays: progress.achievedActiveDays,
            achievedSessionsCount: progress.achievedSessionsCount,
            isAchieved: progress.isGoalAchieved
        )
        var map = Dictionary(uniqueKeysWithValues: existingArchive.map { ($0.weekIdentifier, $0) })
        map[entry.weekIdentifier] = entry
        return map.values.sorted { $0.weekStartDate > $1.weekStartDate }
    }

    private static func mondayStartCalendar(from base: Calendar) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = base.timeZone
        cal.firstWeekday = 2 // Monday
        cal.minimumDaysInFirstWeek = 4
        return cal
    }

    private static func weekBounds(containing date: Date, calendar: Calendar) -> (Date, Date) {
        let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start.addingTimeInterval(7 * 86_400)
        return (start, end)
    }

    private static func isoWeekIdentifier(for start: Date, calendar: Calendar) -> String {
        let yr = calendar.component(.yearForWeekOfYear, from: start)
        let wk = calendar.component(.weekOfYear, from: start)
        return String(format: "%04d-W%02d", yr, wk)
    }
}
