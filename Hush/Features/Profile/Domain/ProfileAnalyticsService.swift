import Foundation

/// 【职责说明】：纯函数式个人数据分析与 CSV 导出服务，负责计算 Streak 连续天数、趋势日桶、声景偏好洞察与历史分组。
/// 【设计模式】：无状态纯函数服务（Stateless Pure Functional Domain Service）。
/// 【设计原则】：遵循单一职责原则(SRP)与高可测试性原则，所有日期相关运算显式注入 `now` 与 `calendar` 消除系统时钟隐式耦合。
public enum ProfileAnalyticsService: Sendable {
    /// 【业务意图】：计算个人核心四维统计概览，包括累计专注/伴眠时长、完成与放弃次数及连续专注天数（Streak）。
    /// 【边界条件】：仅 `mode == .focus && status == .completed` 计入连续专注天数；同日多条完成记录合并为 1 天；若今日尚未完成但昨日已完成，仍维持当前连续记录不归零。
    /// 【副作用】：纯计算，无副作用。
    public static func computeOverview(
        sessions: [FocusSession],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> ProfileStatisticsOverview {
        var totalFocusSeconds = 0
        var totalSleepSeconds = 0
        var completedFocusCount = 0
        var cancelledFocusCount = 0
        var completedSleepCount = 0
        var totalBreathingSeconds = 0
        var completedBreathingCount = 0
        var totalBreathingCycles = 0
        var totalRhythmSeconds = 0
        var completedRhythmCount = 0
        var rhythmScoreSum = 0
        var rhythmScoredCount = 0
        var totalSoundBathSeconds = 0
        var completedSoundBathCount = 0
        var completedFocusDays: Set<Date> = []

        for session in sessions {
            switch session.mode {
            case .focus:
                totalFocusSeconds += session.actualDurationSeconds
                switch session.status {
                case .completed:
                    completedFocusCount += 1
                    completedFocusDays.insert(calendar.startOfDay(for: session.startedAt))
                case .cancelled, .interrupted:
                    cancelledFocusCount += 1
                }
            case .sleep:
                totalSleepSeconds += session.actualDurationSeconds
                if session.status == .completed {
                    completedSleepCount += 1
                }
            case .breathing:
                totalBreathingSeconds += session.actualDurationSeconds
                if session.status == .completed {
                    completedBreathingCount += 1
                }
                totalBreathingCycles += session.breathingCycles ?? 0
            case .rhythm:
                totalRhythmSeconds += session.actualDurationSeconds
                if session.status == .completed {
                    completedRhythmCount += 1
                }
                if let score = session.rhythmAccuracyScore {
                    rhythmScoreSum += score
                    rhythmScoredCount += 1
                }
            case .soundBath:
                totalSoundBathSeconds += session.actualDurationSeconds
                if session.status == .completed {
                    completedSoundBathCount += 1
                }
            }
        }

        let streaks = calculateStreaks(
            completedDays: completedFocusDays,
            now: now,
            calendar: calendar
        )
        let averageRhythmAccuracy = rhythmScoredCount > 0 ? Int((Double(rhythmScoreSum) / Double(rhythmScoredCount)).rounded()) : 0

        return ProfileStatisticsOverview(
            totalFocusSeconds: totalFocusSeconds,
            totalSleepSeconds: totalSleepSeconds,
            completedFocusCount: completedFocusCount,
            cancelledFocusCount: cancelledFocusCount,
            completedSleepCount: completedSleepCount,
            currentStreakDays: streaks.current,
            longestStreakDays: streaks.longest,
            totalBreathingSeconds: totalBreathingSeconds,
            completedBreathingCount: completedBreathingCount,
            totalBreathingCycles: totalBreathingCycles,
            totalRhythmSeconds: totalRhythmSeconds,
            completedRhythmCount: completedRhythmCount,
            averageRhythmAccuracy: averageRhythmAccuracy,
            totalSoundBathSeconds: totalSoundBathSeconds,
            completedSoundBathCount: completedSoundBathCount
        )
    }

    /// 【业务意图】：按近 7 天或近 30 天时间窗口聚合每日专注分钟数与会话次数，生成按时间升序排列的连续日桶。
    /// 【边界条件】：窗口外历史会话被忽略；缺失记录的日期自动补零分钟以保持图表时间轴等距连续。
    /// 【副作用】：纯计算，无副作用。
    public static func computeFocusTrend(
        sessions: [FocusSession],
        range: TrendTimeRange,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [DailyFocusPoint] {
        let dayCount = range.dayCount
        let todayStart = calendar.startOfDay(for: now)

        var secondsByDay: [Date: Int] = [:]
        var countsByDay: [Date: Int] = [:]
        for session in sessions where session.mode == .focus {
            let day = calendar.startOfDay(for: session.startedAt)
            secondsByDay[day, default: 0] += session.actualDurationSeconds
            countsByDay[day, default: 0] += 1
        }

        var points: [DailyFocusPoint] = []
        points.reserveCapacity(dayCount)

        for offset in stride(from: -(dayCount - 1), through: 0, by: 1) {
            guard let dayDate = calendar.date(byAdding: .day, value: offset, to: todayStart) else {
                continue
            }
            let dayStart = calendar.startOfDay(for: dayDate)
            let isToday = offset == 0
            let secs = secondsByDay[dayStart] ?? 0
            let count = countsByDay[dayStart] ?? 0
            let label = isToday ? "今" : formatShortMonthDay(dayStart, calendar: calendar)

            points.append(
                DailyFocusPoint(
                    date: dayStart,
                    shortLabel: label,
                    focusMinutes: Double(secs) / 60.0,
                    sessionCount: count,
                    isToday: isToday
                )
            )
        }
        return points
    }

    /// 【业务意图】：统计用户最常使用的声景排行及各程序化声层（`SoundKind`）出现频次占比。
    /// 【边界条件】：优先通过 `soundscapeID` 匹配声层构成，若预设已删或为空则兜底按 `soundscapeName` 匹配内置/现存声景。
    /// 【副作用】：纯计算，无副作用。
    public static func computeInsights(
        sessions: [FocusSession],
        soundscapes: [Soundscape]
    ) -> SoundscapePreferenceInsights {
        guard !sessions.isEmpty else { return .empty }

        let soundscapesByID = Dictionary(uniqueKeysWithValues: soundscapes.map { ($0.id, $0) })
        let soundscapesByName = Dictionary(soundscapes.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })

        struct RankAccumulator {
            var id: UUID?
            var count: Int = 0
            var totalSeconds: Int = 0
        }

        var rankByName: [String: RankAccumulator] = [:]
        var layerCounts: [SoundKind: Int] = [:]

        for session in sessions {
            var acc = rankByName[session.soundscapeName] ?? RankAccumulator(id: session.soundscapeID)
            acc.count += 1
            acc.totalSeconds += session.actualDurationSeconds
            if acc.id == nil { acc.id = session.soundscapeID }
            rankByName[session.soundscapeName] = acc

            let resolvedSoundscape = session.soundscapeID.flatMap { soundscapesByID[$0] }
                ?? soundscapesByName[session.soundscapeName]

            if let resolvedSoundscape {
                for layer in resolvedSoundscape.layers where !layer.isMuted && layer.volume > 0.001 {
                    layerCounts[layer.kind, default: 0] += 1
                }
            }
        }

        let topSoundscapes = rankByName.map { name, acc in
            SoundscapeUsageRank(
                soundscapeName: name,
                soundscapeID: acc.id,
                sessionCount: acc.count,
                totalSeconds: acc.totalSeconds
            )
        }
        .sorted { lhs, rhs in
            if lhs.sessionCount != rhs.sessionCount {
                return lhs.sessionCount > rhs.sessionCount
            }
            if lhs.totalSeconds != rhs.totalSeconds {
                return lhs.totalSeconds > rhs.totalSeconds
            }
            return lhs.soundscapeName < rhs.soundscapeName
        }
        .prefix(5)

        let totalLayerMentions = max(1, layerCounts.values.reduce(0, +))
        let layerStats = layerCounts.map { kind, count in
            SoundLayerUsageStat(
                kind: kind,
                usageCount: count,
                shareRatio: Double(count) / Double(totalLayerMentions)
            )
        }
        .sorted { lhs, rhs in
            if lhs.usageCount != rhs.usageCount {
                return lhs.usageCount > rhs.usageCount
            }
            return lhs.kind.rawValue < rhs.kind.rawValue
        }

        return SoundscapePreferenceInsights(
            topSoundscapes: Array(topSoundscapes),
            layerStats: layerStats
        )
    }

    /// 【业务意图】：将全部会话记录按自然日倒序分组（今天 / 昨天 / 具体日期），组内按开始时间倒序排列。
    /// 【边界条件】：空输入返回空数组。
    /// 【副作用】：纯计算，无副作用。
    public static func groupHistoryByDate(
        sessions: [FocusSession],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [SessionHistoryDayGroup] {
        guard !sessions.isEmpty else { return [] }

        let todayStart = calendar.startOfDay(for: now)
        let yesterdayStart = calendar.date(byAdding: .day, value: -1, to: todayStart)

        let sortedSessions = sessions.sorted { $0.startedAt > $1.startedAt }
        var grouped: [Date: [FocusSession]] = [:]
        for session in sortedSessions {
            let day = calendar.startOfDay(for: session.startedAt)
            grouped[day, default: []].append(session)
        }

        return grouped.keys.sorted(by: >).map { dayStart in
            let title: String
            if calendar.isDate(dayStart, inSameDayAs: todayStart) {
                title = "今天"
            } else if let yesterdayStart, calendar.isDate(dayStart, inSameDayAs: yesterdayStart) {
                title = "昨天"
            } else {
                let comps = calendar.dateComponents([.year, .month, .day], from: dayStart)
                title = "\(comps.year ?? 2026)年\(comps.month ?? 1)月\(comps.day ?? 1)日"
            }
            return SessionHistoryDayGroup(
                dayStart: dayStart,
                title: title,
                sessions: grouped[dayStart] ?? []
            )
        }
    }

    /// 【业务意图】：将全部会话数据序列化为符合 RFC 4180 规范的 CSV 字符串，供导出备份与数据分析。
    /// 【边界条件】：对包含逗号、双引号、回车或换行符的字段执行标准双引号包裹与引号双写转义。
    /// 【副作用】：纯字符串生成，无磁盘副作用。
    public static func exportCSV(sessions: [FocusSession]) -> String {
        var lines: [String] = [
            "id,mode,status,soundscape_name,planned_seconds,actual_seconds,started_at,ended_at"
        ]
        let isoStyle = Date.ISO8601FormatStyle()
        let ordered = sessions.sorted { $0.startedAt > $1.startedAt }

        for session in ordered {
            let endedText = session.endedAt.map { $0.formatted(isoStyle) } ?? ""
            let row = [
                session.id.uuidString,
                session.mode.rawValue,
                session.status.rawValue,
                escapeCSVField(session.soundscapeName),
                String(session.plannedDurationSeconds),
                String(session.actualDurationSeconds),
                session.startedAt.formatted(isoStyle),
                endedText
            ].joined(separator: ",")
            lines.append(row)
        }
        return lines.joined(separator: "\n")
    }

    /// 【业务意图】：将秒数格式化为清晰易读的中文时长文本（如 `2 小时 15 分`、`45 分钟`、`30 秒`）。
    /// 【边界条件】：小于 60 秒时显示秒数；0 秒显示 `"0 分钟"`。
    /// 【副作用】：纯字符串计算。
    public static func formatDuration(seconds: Int) -> String {
        let clamped = max(0, seconds)
        if clamped == 0 {
            return "0 分钟"
        }
        if clamped < 60 {
            return "\(clamped) 秒"
        }
        let totalMinutes = clamped / 60
        let hours = totalMinutes / 60
        let mins = totalMinutes % 60
        if hours > 0 {
            return mins == 0 ? "\(hours) 小时" : "\(hours) 小时 \(mins) 分"
        }
        return "\(totalMinutes) 分钟"
    }

    // MARK: - 私有辅助算法

    /// 【业务意图】：计算当前连续专注天数（`current`）与历史最长连续专注天数（`longest`）。
    /// 【边界条件】：使用 `Calendar.date(byAdding: .day, ...)` 步进匹配以免疫夏令时 23/25 小时日边界偏差。
    /// 【副作用】：纯计算，无副作用。
    private static func calculateStreaks(
        completedDays: Set<Date>,
        now: Date,
        calendar: Calendar
    ) -> (current: Int, longest: Int) {
        guard !completedDays.isEmpty else { return (0, 0) }

        let sortedDays = completedDays.sorted()
        var longest = 1
        var running = 1

        for idx in 1..<sortedDays.count {
            let prev = sortedDays[idx - 1]
            let curr = sortedDays[idx]
            if let expectedNext = calendar.date(byAdding: .day, value: 1, to: prev),
               calendar.isDate(expectedNext, inSameDayAs: curr) {
                running += 1
                longest = max(longest, running)
            } else {
                running = 1
            }
        }

        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)

        let anchor: Date?
        if completedDays.contains(where: { calendar.isDate($0, inSameDayAs: today) }) {
            anchor = today
        } else if let yesterday, completedDays.contains(where: { calendar.isDate($0, inSameDayAs: yesterday) }) {
            anchor = yesterday
        } else {
            anchor = nil
        }

        var current = 0
        if var cursor = anchor {
            while completedDays.contains(where: { calendar.isDate($0, inSameDayAs: cursor) }) {
                current += 1
                guard let prevDay = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
                cursor = prevDay
            }
        }

        return (current, max(longest, current))
    }

    /// 【业务意图】：格式化短日期（`M/d`）。
    /// 【边界条件】：无限制。
    /// 【副作用】：纯格式化。
    private static func formatShortMonthDay(_ date: Date, calendar: Calendar) -> String {
        let comps = calendar.dateComponents([.month, .day], from: date)
        return "\(comps.month ?? 1)/\(comps.day ?? 1)"
    }

    /// 【业务意图】：遵循 RFC 4180 转义 CSV 单元格字段。
    /// 【边界条件】：含特殊字符时包裹双引号并将内部双引号翻倍。
    /// 【副作用】：纯字符串映射。
    private static func escapeCSVField(_ field: String) -> String {
        let needsQuotes = field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r")
        guard needsQuotes else { return field }
        let escaped = field.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }
}
