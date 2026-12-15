import Foundation

/// 【职责说明】：承载一份完全脱离空话与套话的原创「个人洞察周报」，由确定性规则引擎基于真实周度统计切片、趋势环比与短板诊断生成。
/// 【设计模式】：不可变洞察周报值对象（Immutable Weekly Insight DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与纯函数可复现原则。
public struct PersonalWeeklyInsightReport: Equatable, Sendable {
    public let weekIdentifier: String
    public let generatedAt: Date
    public let focusScore: FocusScoreBreakdown
    public let previousWeekScore: FocusScoreBreakdown
    public let weeklyGoal: WeeklyGoalProgress
    public let growthSnapshot: GrowthProgressSnapshot
    /// 一句话本周定调大标题（双语精确输出）
    public let headline: String
    /// 本周关键亮点条目（含真实数字：累计分钟数、环比涨幅、最旺时段与招牌声景）
    public let highlights: [String]
    /// 趋势解读正文（分析本周 vs 上周波动与节律分布特征）
    public let trendInterpretation: String
    /// 精准靶向成长建议（直接瞄准评分四大子维度中最弱的一项或两项）
    public let growthSuggestions: [String]
    /// 黄金时段标签（如 "夜晚 (20:00–24:00)"）
    public let peakTimeBandLabel: String
}

/// 【职责说明】：纯确定性「个人洞察周报」文案与规则生成引擎：针对双周差分、黄金时段统计与四维评分最低短板执行确定性分支，拒绝空洞鼓励套话。
/// 【设计模式】：无状态规则推演引擎（Stateless Rule Engine）。
/// 【设计原则】：遵循单一职责原则(SRP)、开闭原则(OCP)与零随机数绝对确定性原则。
public enum PersonalWeeklyInsightEngine: Sendable {
    /// 【业务意图】：依据本周与上周真实会话、周目标及等级快照，确定性生成高质量中/英文洞察周报。
    /// 【边界条件】：相同输入必产出逐字符一致的结果；零数据时温和准确描述起航状态而非编造虚假数据。
    /// 【副作用】：纯只读规则推演，无副作用。
    public static func generate(
        sessions: [FocusSession],
        weeklyGoalTarget: WeeklyGoalTarget = .standard,
        customSoundscapesCount: Int = 0,
        unlockedAchievementsCount: Int = 0,
        achievedWeeksCount: Int = 0,
        weights: FocusScoreWeights = .standard,
        isEnglish: Bool = false,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> PersonalWeeklyInsightReport {
        let currentScore = FocusScoreEngine.evaluate(
            sessions: sessions,
            weights: weights,
            windowDays: 7,
            referenceDate: referenceDate,
            calendar: calendar
        )
        let prevDate = calendar.date(byAdding: .day, value: -7, to: referenceDate) ?? referenceDate
        let prevSessions = sessions.filter { $0.startedAt <= prevDate }
        let prevScore = FocusScoreEngine.evaluate(
            sessions: prevSessions,
            weights: weights,
            windowDays: 7,
            referenceDate: prevDate,
            calendar: calendar
        )
        let goalProgress = WeeklyGoalEngine.evaluateWeek(
            sessions: sessions,
            target: weeklyGoalTarget,
            referenceDate: referenceDate,
            calendar: calendar
        )
        let growth = GrowthExperienceEngine.evaluate(
            sessions: sessions,
            customSoundscapesCount: customSoundscapesCount,
            unlockedAchievementsCount: unlockedAchievementsCount,
            achievedWeeksCount: achievedWeeksCount,
            referenceDate: referenceDate,
            calendar: calendar
        )

        let weekStart = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: referenceDate)) ?? referenceDate
        let weekSessions = sessions.filter { $0.startedAt >= weekStart && $0.startedAt <= referenceDate.addingTimeInterval(60) }
        let weekCompletedFocus = weekSessions.filter { $0.mode == .focus && $0.status == .completed }

        let prevWindowStart = calendar.date(byAdding: .day, value: -13, to: calendar.startOfDay(for: referenceDate)) ?? weekStart
        let prevCompletedMinutes = sessions
            .filter { $0.mode == .focus && $0.status == .completed && $0.startedAt >= prevWindowStart && $0.startedAt < weekStart }
            .reduce(0) { $0 + min(max(0, $1.actualDurationSeconds), 86_400) } / 60

        let currentFocusMinutes = weekCompletedFocus.reduce(0) { $0 + min(max(0, $1.actualDurationSeconds), 86_400) } / 60
        let deltaMinutes = currentFocusMinutes - prevCompletedMinutes
        let scoreDelta = currentScore.overallScore - prevScore.overallScore
        let peakBand = computePeakTimeBand(from: weekCompletedFocus, calendar: calendar, isEnglish: isEnglish)

        // 1. 规则判定主标题
        let headline: String = {
            if weekCompletedFocus.isEmpty {
                return isEnglish
                    ? "Quiet Runway Ready — Log Your First 25-Minute Block This Week"
                    : "声屿待发：本周尚未归档完整专注，可从 25 分钟声景轮次起步"
            }
            if goalProgress.isGoalAchieved {
                return isEnglish
                    ? "Weekly Sanctuary Target Cleared — \(currentFocusMinutes)m Locked at Score \(currentScore.overallScore)"
                    : "周目标全额达成：本周稳稳沉淀 \(currentFocusMinutes) 分钟（评分 \(currentScore.overallScore)）"
            }
            if scoreDelta >= 10 {
                return isEnglish
                    ? "Momentum Surge (+\(scoreDelta) pts) — Entering Deep Resonance"
                    : "心流显著爬升（+\(scoreDelta) 分）：进入高确定性专注节奏"
            }
            return isEnglish
                ? "Steady Weekly Cadence — \(currentFocusMinutes)m Focused Across \(goalProgress.achievedActiveDays) Days"
                : "稳步耕耘周报：在 \(goalProgress.achievedActiveDays) 个活跃日完成 \(currentFocusMinutes) 分钟专注"
        }()

        // 2. 本周真实量化亮点（最多 3 条精确事实）
        let insights = ProfileAnalyticsService.computeInsights(sessions: weekSessions, soundscapes: [])
        let signatureSound = insights.topSoundscapes.first?.soundscapeName ?? (isEnglish ? "Rain Sanctuary" : "深林雨夜")
        var highlights: [String] = []
        if weekCompletedFocus.isEmpty {
            highlights.append(isEnglish
                ? "Current rank: Lv.\(growth.currentTier.level) \(growth.currentTier.title(isEnglish: true)) (\(growth.totalXP) XP)."
                : "当前成长段位：Lv.\(growth.currentTier.level)「\(growth.currentTier.title(isEnglish: false))」（累计 \(growth.totalXP) XP）。")
            highlights.append(isEnglish
                ? "Weekly Goal stands at \(goalProgress.target.targetFocusMinutes)m across \(goalProgress.target.targetActiveDays) days."
                : "当前已设定本周目标：累计 \(goalProgress.target.targetFocusMinutes) 分钟 · 活跃 \(goalProgress.target.targetActiveDays) 天。")
        } else {
            highlights.append(isEnglish
                ? "Delivered \(weekCompletedFocus.count) completed focus blocks totaling \(currentFocusMinutes) min (\(currentScore.completionRatePercent)% finish rate)."
                : "本周圆满完成 \(weekCompletedFocus.count) 轮专注共计 \(currentFocusMinutes) 分钟，会话完成率达 \(currentScore.completionRatePercent)%。")
            highlights.append(isEnglish
                ? "Peak immersion window falls in \(peakBand), most paired with “\(signatureSound)”."
                : "你的高产出黄金时段集中在「\(peakBand)」，最常伴随「\(signatureSound)」进入心流。")
            let pctGoal = Int((goalProgress.minutesProgress * 100.0).rounded())
            highlights.append(isEnglish
                ? "Weekly goal \(pctGoal)% complete · \(growth.currentTier.title(isEnglish: true)) (Lv.\(growth.currentTier.level), \(growth.totalXP) XP)."
                : "周专注分钟目标达成 \(pctGoal)%；当前段位 Lv.\(growth.currentTier.level)「\(growth.currentTier.title(isEnglish: false))」。")
        }

        // 3. 趋势解读
        let trendText: String
        if weekCompletedFocus.isEmpty {
            trendText = isEnglish
                ? "Zero completed blocks recorded over the past 7 days (last week baseline: \(prevCompletedMinutes) min). Pick a lightweight 15-minute preset in Studio to re-establish momentum without friction."
                : "近 7 日尚未形成有效专注记录（上周参考值 \(prevCompletedMinutes) 分钟）。建议从 15 分钟微启动配合雨声或粉噪建立第一块锚点。"
        } else {
            let deltaLabel = deltaMinutes >= 0 ? "+\(deltaMinutes)" : "\(deltaMinutes)"
            let scoreDeltaLabel = scoreDelta >= 0 ? "+\(scoreDelta)" : "\(scoreDelta)"
            if deltaMinutes > 15 {
                trendText = isEnglish
                    ? "Total focus volume climbed \(deltaLabel) min vs. the prior 7 days while Focus Score shifted \(scoreDeltaLabel) pts to \(currentScore.overallScore). Your prime window (\(peakBand)) anchored consistent completion."
                    : "相比上一个 7 天周期，本周有效专注总时长提升 \(deltaLabel) 分钟，综合评分同步变化 \(scoreDeltaLabel) 分至 \(currentScore.overallScore) 分；「\(peakBand)」成为你最稳定的高完成度主力窗口。"
            } else if deltaMinutes < -15 {
                trendText = isEnglish
                    ? "Focus time softened by \(deltaMinutes) min compared to the previous week (\(prevCompletedMinutes) min). Protecting one fixed \(peakBand) slot with a shorter 25-minute preset will stabilize your streak."
                    : "本周专注时长较上周（\(prevCompletedMinutes) 分钟）回落了 \(-deltaMinutes) 分钟。建议优先守住「\(peakBand)」这一个固定切片，用 25 分钟中段预设维持连胜温度。"
            } else {
                trendText = isEnglish
                    ? "Focus output remained steady (\(deltaLabel) min vs. last week, Score \(currentScore.overallScore)/100). Steady cadence outperforms erratic marathon sprints over multi-week horizons."
                    : "本周产出与上周基本持平（波动 \(deltaLabel) 分钟，专注评分 \(currentScore.overallScore)/100），正在形成低疲惫、可持续的稳定心流曲线。"
            }
        }

        // 4. 基于最小短板子维度的精确成长建议
        let suggestions = buildTargetedSuggestions(
            score: currentScore,
            goal: goalProgress,
            isEnglish: isEnglish
        )

        return PersonalWeeklyInsightReport(
            weekIdentifier: goalProgress.weekIdentifier,
            generatedAt: referenceDate,
            focusScore: currentScore,
            previousWeekScore: prevScore,
            weeklyGoal: goalProgress,
            growthSnapshot: growth,
            headline: headline,
            highlights: highlights,
            trendInterpretation: trendText,
            growthSuggestions: suggestions,
            peakTimeBandLabel: peakBand
        )
    }

    private static func buildTargetedSuggestions(
        score: FocusScoreBreakdown,
        goal: WeeklyGoalProgress,
        isEnglish: Bool
    ) -> [String] {
        if score.totalFocusMinutes == 0 && score.completionRatePercent == 0 {
            return [
                isEnglish
                    ? "Schedule a single 15-minute trial block today using the Studio default rain preset to calibrate your baseline."
                    : "今天先以 15 分钟短轮次搭配默认「夜雨」开启第一笔基线数据，再视精力逐步延长至 25 分钟。",
                isEnglish
                    ? "Pair bedtime stories or a 4-cycle box breathing warmup before evening sessions to smooth task switching."
                    : "进入晚间桌面工作前，可先运行 4 轮箱式呼吸引导以缩短切入专注的启动摩擦。"
            ]
        }

        let dims: [(String, Double)] = [
            ("completion", score.completionScore),
            ("streak", score.streakScore),
            ("variety", score.durationVarietyScore),
            ("exploration", score.explorationScore)
        ].sorted { $0.1 < $1.1 }

        var advice: [String] = []
        for (dim, _) in dims.prefix(2) {
            switch dim {
            case "completion":
                advice.append(isEnglish
                    ? "Completion score lags at \(score.completionRatePercent)% — trim target timer presets by 5–10 minutes to lock higher finish reliability."
                    : "当前会话完成度（\(score.completionRatePercent)%）仍有提升空间：若单段经常中途打断，尝试把默认分钟数下调 5~10 分钟确保次次完赛。")
            case "streak":
                advice.append(isEnglish
                    ? "Consistency is the main bottleneck (\(goal.achievedActiveDays)/\(goal.target.targetActiveDays) active days) — aim for a short 10-minute check-in on rest days to protect streak continuity."
                    : "连续性是当前最大杠杆（本周活跃 \(goal.achievedActiveDays)/\(goal.target.targetActiveDays) 天）：在繁忙日改跑 10 分钟短轮次即可护住连胜不断档。")
            case "variety":
                advice.append(isEnglish
                    ? "Duration variety is narrow — alternate quick 15m sprints with one 45m deep-dive block to exercise different attention gears."
                    : "时长结构略单一：建议尝试「15 分钟快启 + 45 分钟深潜」交替搭配，提升不同强度任务的切换弹性。")
            default:
                advice.append(isEnglish
                    ? "Acoustic exploration (\(score.uniqueSoundscapesCount) soundscape(s) used) has room to grow — test a fresh recipe from the Co-Creation Market to counter ear fatigue."
                    : "声景探索度仅涉足 \(score.uniqueSoundscapesCount) 套配方：不妨在「声景市场」导入一套高频或调音配方，防止单一音色长期产生听觉钝化。")
            }
        }
        return advice
    }

    private static func computePeakTimeBand(
        from sessions: [FocusSession],
        calendar: Calendar,
        isEnglish: Bool
    ) -> String {
        guard !sessions.isEmpty else {
            return isEnglish ? "Evening (20:00–24:00)" : "夜间 (20:00–24:00)"
        }
        var buckets = [0, 0, 0, 0] // 0: 凌晨/晨间 5-11, 1: 午后 12-17, 2: 傍晚与夜晚 18-23, 3: 深夜 0-4
        for s in sessions {
            let hr = calendar.component(.hour, from: s.startedAt)
            let secs = max(1, s.actualDurationSeconds)
            if (5...11).contains(hr) { buckets[0] += secs }
            else if (12...17).contains(hr) { buckets[1] += secs }
            else if (18...23).contains(hr) { buckets[2] += secs }
            else { buckets[3] += secs }
        }
        let maxIdx = buckets.enumerated().max(by: { $0.element < $1.element })?.offset ?? 2
        switch maxIdx {
        case 0: return isEnglish ? "Morning (05:00–12:00)" : "晨间 (05:00–12:00)"
        case 1: return isEnglish ? "Afternoon (12:00–18:00)" : "午后 (12:00–18:00)"
        case 2: return isEnglish ? "Evening (18:00–24:00)" : "晚间 (18:00–24:00)"
        default: return isEnglish ? "Late Night (00:00–05:00)" : "深夜 (00:00–05:00)"
        }
    }
}
