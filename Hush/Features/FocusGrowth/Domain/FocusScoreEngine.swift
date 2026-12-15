import Foundation

/// 【职责说明】：配置「专注评分（Focus Score）」四大维度的可调权重集合（会话完成度 / 连胜稳定性 / 时长结构多样性 / 声景探索广度），自动执行非负校验与归一化。
/// 【设计模式】：可配置评分策略权重值对象（Configurable Strategy Weights）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)，当全部权重无效或归零时安全回退官方标准比例。
public struct FocusScoreWeights: Codable, Equatable, Hashable, Sendable {
    /// 会话顺利完成度占比（默认 0.35）
    public let completionRateWeight: Double
    /// 连续打卡与规律性占比（默认 0.25）
    public let streakWeight: Double
    /// 单次专注时长多样性占比（短/中/深潜切换能力，默认 0.20）
    public let durationVarietyWeight: Double
    /// 声景/模块探索广度占比（默认 0.20）
    public let soundscapeExplorationWeight: Double

    /// 官方默认均衡权重配比（35% 完成度 + 25% 连胜 + 20% 多样性 + 20% 探索度）
    public static let standard = FocusScoreWeights(
        completionRateWeight: 0.35,
        streakWeight: 0.25,
        durationVarietyWeight: 0.20,
        soundscapeExplorationWeight: 0.20
    )

    /// 深度稳健冲刺模式权重（偏重完成率与连胜稳定性）
    public static let consistencyFocused = FocusScoreWeights(
        completionRateWeight: 0.45,
        streakWeight: 0.35,
        durationVarietyWeight: 0.10,
        soundscapeExplorationWeight: 0.10
    )

    /// 探索创意模式权重（偏重多声景与多时长跨度尝试）
    public static let explorationFocused = FocusScoreWeights(
        completionRateWeight: 0.25,
        streakWeight: 0.20,
        durationVarietyWeight: 0.25,
        soundscapeExplorationWeight: 0.30
    )

    /// 【业务意图】：构造权重对象，过滤负数、NaN 与无穷大并自动归一化至总和为 `1.0`。
    /// 【边界条件】：若输入四项全部 <= 0 或无效，直接回退 `35/25/20/20` 默认权重防止除零。
    /// 【副作用】：纯值构造。
    public init(
        completionRateWeight: Double = 0.35,
        streakWeight: Double = 0.25,
        durationVarietyWeight: Double = 0.20,
        soundscapeExplorationWeight: Double = 0.20
    ) {
        let sanitize: (Double) -> Double = { raw in
            guard raw.isFinite, raw > 0 else { return 0 }
            return raw
        }
        let c = sanitize(completionRateWeight)
        let s = sanitize(streakWeight)
        let d = sanitize(durationVarietyWeight)
        let e = sanitize(soundscapeExplorationWeight)
        let sum = c + s + d + e
        if sum <= 1e-9 {
            self.completionRateWeight = 0.35
            self.streakWeight = 0.25
            self.durationVarietyWeight = 0.20
            self.soundscapeExplorationWeight = 0.20
        } else {
            self.completionRateWeight = c / sum
            self.streakWeight = s / sum
            self.durationVarietyWeight = d / sum
            self.soundscapeExplorationWeight = e / sum
        }
    }
}

/// 【职责说明】：根据专注综合评分映射双语评级档位（待启航 → 渐入佳境 → 沉潜心流 → 声屿大师）。
/// 【设计模式】：值域映射枚举（Grade Tier Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum FocusScoreGrade: String, CaseIterable, Codable, Sendable {
    case nascent
    case steady
    case resonant
    case transcendent

    public static func from(score: Int) -> FocusScoreGrade {
        switch score {
        case ..<40: return .nascent
        case 40..<68: return .steady
        case 68..<86: return .resonant
        default: return .transcendent
        }
    }

    /// 双语称号标签
    public func displayTitle(isEnglish: Bool) -> String {
        switch self {
        case .nascent: return isEnglish ? "Warming Up" : "初入静流"
        case .steady: return isEnglish ? "Steady Cadence" : "稳健节律"
        case .resonant: return isEnglish ? "Resonant Focus" : "深度共鸣"
        case .transcendent: return isEnglish ? "Sanctuary Peak" : "声屿巅峰"
        }
    }
}

/// 【职责说明】：完整呈现用户当前时间窗口的专注综合评分（0~100 分）及四个正交子项得分（0.0~1.0）。
/// 【设计模式】：不可变评分剖析值对象（Score Breakdown Snapshot）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct FocusScoreBreakdown: Equatable, Sendable {
    /// 综合专注评分（0 ~ 100 整数）
    public let overallScore: Int
    /// 1. 完成度分值（0.0 ~ 1.0）：考虑完整完成占比与高专注总量缓冲
    public let completionScore: Double
    /// 2. 连续性分值（0.0 ~ 1.0）：综合当前连续打卡与窗口内活跃天数密度
    public let streakScore: Double
    /// 3. 时长结构多样性分值（0.0 ~ 1.0）：覆盖短冲刺（<20m）、标准段（20~44m）、长深潜（>=45m）三类区间熵与平均时长深度
    public let durationVarietyScore: Double
    /// 4. 声景与修习模式探索度分值（0.0 ~ 1.0）：不同声景配方与专注/呼吸/声浴/节奏多模态体验丰富度
    public let explorationScore: Double
    /// 所使用权重配置
    public let appliedWeights: FocusScoreWeights
    /// 评级档位
    public let grade: FocusScoreGrade
    /// 本评估窗内的已专注总分钟数
    public let totalFocusMinutes: Int
    /// 本评估窗内完成率百分比（0 ~ 100）
    public let completionRatePercent: Int
    /// 本评估窗内探索过的独立声景数
    public let uniqueSoundscapesCount: Int

    public static let zero = FocusScoreBreakdown(
        overallScore: 0,
        completionScore: 0,
        streakScore: 0,
        durationVarietyScore: 0,
        explorationScore: 0,
        appliedWeights: .standard,
        grade: .nascent,
        totalFocusMinutes: 0,
        completionRatePercent: 0,
        uniqueSoundscapesCount: 0
    )
}

/// 【职责说明】：单日专注评分时序点位，用于绘制 7 天与 30 天专注力波动曲线图。
/// 【设计模式】：时间序列点位值对象（Daily Score Data Point）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct DailyFocusScorePoint: Identifiable, Equatable, Sendable {
    public let id: String
    public let date: Date
    public let shortLabel: String
    public let score: Int
    public let focusMinutes: Int
    public let isToday: Bool
}

/// 【职责说明】：纯粹无状态的「专注评分（Focus Score）」核心算法引擎：根据真实会话完成率、连胜稳定性、时长结构多样性及声景探索广度确定性计算综合分值与逐日历史曲线。
/// 【设计模式】：无状态策略计算引擎（Stateless Scoring Engine）。
/// 【设计原则】：遵循单一职责原则(SRP)、开闭原则(OCP)与零硬件/磁盘副作用纯函数可测性原则。
public enum FocusScoreEngine: Sendable {
    /// 【业务意图】：计算给定时间窗内（默认近 7 天，但 Streak 参考全量历史连续性）的专注综合评分与子项明细。
    /// 【边界条件】：
    /// - 空会话集合恒返回 `.zero`（`overallScore == 0`）；
    /// - 全部为放弃状态（无一成功）时 `completionScore` 为 `0` 且综合得分严格低于及格线；
    /// - 极端超大单次时长（如手动注入百万秒）通过软饱和与上限钳位严格保证各子项在 `0.0...1.0`、总分在 `0...100`。
    /// 【副作用】：纯计算，无副作用。
    public static func evaluate(
        sessions: [FocusSession],
        totalCatalogSoundscapes: Int = 26,
        weights: FocusScoreWeights = .standard,
        windowDays: Int = 7,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> FocusScoreBreakdown {
        guard !sessions.isEmpty else { return .zero }

        let safeWindowDays = max(1, min(90, windowDays))
        let todayStart = calendar.startOfDay(for: referenceDate)
        let windowStart = calendar.date(byAdding: .day, value: -(safeWindowDays - 1), to: todayStart) ?? todayStart

        let windowSessions = sessions.filter { $0.startedAt >= windowStart && $0.startedAt <= referenceDate.addingTimeInterval(60) }
        guard !windowSessions.isEmpty else { return .zero }

        let focusAttempts = windowSessions.filter { $0.mode == .focus }
        let completedFocus = focusAttempts.filter { $0.status == .completed }
        let completedWellness = windowSessions.filter { $0.mode != .focus && $0.status == .completed }
        let allCompleted = completedFocus + completedWellness

        // 如果窗口内存在尝试但没有任何完成记录，仅给予微弱活跃度而非虚高分数
        let rawCompletionRatio: Double
        if !focusAttempts.isEmpty {
            rawCompletionRatio = Double(completedFocus.count) / Double(focusAttempts.count)
        } else {
            rawCompletionRatio = allCompleted.isEmpty ? 0.0 : 0.72
        }
        // 完成量充分度（达到 3 次完成专注即消除小样本单次偶然性惩罚）
        let volumeConfidence = min(1.0, Double(max(completedFocus.count, allCompleted.count)) / 3.0)
        let completionScore = clamp01(rawCompletionRatio * (0.78 + 0.22 * volumeConfidence))

        // 2. 连胜与规律性：结合全量 Streak 与当前窗口活跃天数比例
        let allOverview = ProfileAnalyticsService.computeOverview(sessions: sessions, now: referenceDate, calendar: calendar)
        let activeDaySet = Set(allCompleted.map { calendar.startOfDay(for: $0.startedAt) })
        let windowCoverage = min(1.0, Double(activeDaySet.count) / Double(min(safeWindowDays, 7)))
        let streakFactor = min(1.0, Double(allOverview.currentStreakDays) / 7.0)
        let streakScore = allCompleted.isEmpty ? 0.0 : clamp01(0.55 * windowCoverage + 0.45 * streakFactor)

        // 3. 时长结构多样性：短(<20m) / 中(20..<45m) / 深潜(>=45m) + 单段投入深度
        let completedDurationsMin = allCompleted.map { Double(max(0, $0.actualDurationSeconds)) / 60.0 }
        let varietyScore: Double
        if completedDurationsMin.isEmpty {
            varietyScore = 0.0
        } else {
            var bucketCounts = [0, 0, 0]
            for mins in completedDurationsMin {
                if mins < 20.0 {
                    bucketCounts[0] += 1
                } else if mins < 45.0 {
                    bucketCounts[1] += 1
                } else {
                    bucketCounts[2] += 1
                }
            }
            let coveredBuckets = bucketCounts.filter { $0 > 0 }.count
            let coverageFrac = Double(coveredBuckets) / 3.0
            let cappedTotalMins = completedDurationsMin.reduce(0.0) { $0 + min(max($1, 0.0), 240.0) }
            let meanMinutes = cappedTotalMins / Double(completedDurationsMin.count)
            let depthScore = min(1.0, meanMinutes / 35.0)
            varietyScore = clamp01(0.65 * coverageFrac + 0.35 * depthScore)
        }

        // 4. 声景与多模态探索广度：窗口内尝试过的独立声景 ID/名 + 不同修习模式（专注/睡眠/呼吸/节奏/声浴）
        let uniqueSoundscapeKeys = Set(allCompleted.map { s in
            s.soundscapeID?.uuidString ?? s.soundscapeName
        }.filter { !$0.isEmpty })
        let safeCatalogCount = max(3, min(totalCatalogSoundscapes, 10))
        let soundBreadth = min(1.0, Double(uniqueSoundscapeKeys.count) / Double(min(5, safeCatalogCount)))
        let uniqueModes = Set(allCompleted.map(\.mode)).count
        let modeBreadth = min(1.0, Double(uniqueModes) / 3.0)
        let explorationScore = allCompleted.isEmpty ? 0.0 : clamp01(0.68 * soundBreadth + 0.32 * modeBreadth)

        // 综合加权计算（并对齐到 0...100 整数）
        let normalized = weights
        let rawWeighted =
            completionScore * normalized.completionRateWeight
            + streakScore * normalized.streakWeight
            + varietyScore * normalized.durationVarietyWeight
            + explorationScore * normalized.soundscapeExplorationWeight

        let finalIntScore = Int((clamp01(rawWeighted) * 100.0).rounded())
        let windowFocusSec = completedFocus.reduce(0) { $0 + min(max(0, $1.actualDurationSeconds), 86_400) }

        return FocusScoreBreakdown(
            overallScore: min(max(finalIntScore, 0), 100),
            completionScore: completionScore,
            streakScore: streakScore,
            durationVarietyScore: varietyScore,
            explorationScore: explorationScore,
            appliedWeights: normalized,
            grade: FocusScoreGrade.from(score: finalIntScore),
            totalFocusMinutes: windowFocusSec / 60,
            completionRatePercent: Int((rawCompletionRatio * 100.0).rounded()),
            uniqueSoundscapesCount: uniqueSoundscapeKeys.count
        )
    }

    /// 【业务意图】：生成近 `days` 天每日滚动专注评分序列（每日取截止当天末刻的 7 日滚动窗口得分），构建平滑且忠实于当日专注表现的曲线。
    /// 【边界条件】：无数据时全序列返回零分；单日截断只保留 `<= endOfDay` 会话避免未来数据泄漏。
    /// 【副作用】：纯只读。
    public static func dailyScoreSeries(
        sessions: [FocusSession],
        days: Int = 7,
        weights: FocusScoreWeights = .standard,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> [DailyFocusScorePoint] {
        let safeDays = max(1, min(90, days))
        let todayStart = calendar.startOfDay(for: referenceDate)
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "M/d"

        let idFormatter = DateFormatter()
        idFormatter.calendar = calendar
        idFormatter.locale = Locale(identifier: "en_US_POSIX")
        idFormatter.dateFormat = "yyyy-MM-dd"

        var output: [DailyFocusScorePoint] = []
        output.reserveCapacity(safeDays)

        for offset in stride(from: -(safeDays - 1), through: 0, by: 1) {
            guard let dayStart = calendar.date(byAdding: .day, value: offset, to: todayStart),
                  let nextDayStart = calendar.date(byAdding: .day, value: 1, to: dayStart) else {
                continue
            }
            let daySessions = sessions.filter { $0.startedAt >= dayStart && $0.startedAt < nextDayStart }
            let dayFocusMinutes = daySessions
                .filter { $0.mode == .focus && $0.status == .completed }
                .reduce(0) { $0 + max(0, $1.actualDurationSeconds) } / 60

            // 若当天已有真实会话或全历史非空，计算截止当天末刻的 7 日滚动评分
            let endCutoff = nextDayStart.addingTimeInterval(-1)
            let historyUpToDay = sessions.filter { $0.startedAt <= endCutoff }
            let eval = evaluate(
                sessions: historyUpToDay,
                weights: weights,
                windowDays: 7,
                referenceDate: endCutoff,
                calendar: calendar
            )

            output.append(DailyFocusScorePoint(
                id: idFormatter.string(from: dayStart),
                date: dayStart,
                shortLabel: formatter.string(from: dayStart),
                score: historyUpToDay.isEmpty ? 0 : eval.overallScore,
                focusMinutes: dayFocusMinutes,
                isToday: offset == 0
            ))
        }

        return output
    }

    private static func clamp01(_ value: Double) -> Double {
        guard value.isFinite else { return 0.0 }
        return min(max(value, 0.0), 1.0)
    }
}
