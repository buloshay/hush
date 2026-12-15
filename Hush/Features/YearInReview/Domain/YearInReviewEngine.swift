import Foundation

/// 【职责说明】：纯无状态「个人年度回顾（Year in Review）」计算引擎：严格按公历年份切片真实会话，确定性演算 12 个月度分布、年度声音画像、成长里程碑、个人年度关键词与五章双语叙事。
/// 【设计模式】：无状态领域规则引擎（Stateless Annual Aggregation Engine）。
/// 【设计原则】：遵循单一职责原则(SRP)、零随机数可复现原则与零数据优雅兜底原则。
public enum YearInReviewEngine: Sendable {
    /// 【业务意图】：提取历史会话涵盖的所有可回顾公历年份列表（至少包含当前年份），按时间倒序去重排列。
    /// 【边界条件】：无历史数据时返回 `[currentYear]` 保证界面有有效年度选项。
    /// 【副作用】：纯只读集合计算。
    public static func availableYears(
        from sessions: [FocusSession],
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> [Int] {
        let greg = gregorianCalendar(from: calendar)
        var years = Set(sessions.map { greg.component(.year, from: $0.startedAt) })
        years.insert(greg.component(.year, from: referenceDate))
        return years.sorted(by: >)
    }

    /// 【业务意图】：生成指定自然年的完整双语年度回顾快照，零数据时自动切换温柔启航引导态而非返回空列表。
    /// 【边界条件】：跨年时仅纳入落在 `[year/01/01 00:00, (year+1)/01/01 00:00)` 的真实会话；极端大单次时长安全钳位防溢出。
    /// 【副作用】：纯只读函数，无持久化或硬件副作用。
    public static func generate(
        year: Int,
        sessions: [FocusSession],
        soundscapes: [Soundscape],
        unlockedAchievementsCount: Int = 0,
        seasonalAchievementsUnlocked: Int = 0,
        customSoundscapesCount: Int = 0,
        achievedWeeksCount: Int = 0,
        isEnglish: Bool = false,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> YearInReviewReport {
        let greg = gregorianCalendar(from: calendar)
        let yearSessions = sessions.filter { greg.component(.year, from: $0.startedAt) == year }
        let completedSessions = yearSessions.filter { $0.status == .completed }

        let yearReferenceEnd: Date = {
            if let endOfYear = greg.date(from: DateComponents(year: year, month: 12, day: 31, hour: 23, minute: 59, second: 59)) {
                return min(endOfYear, referenceDate)
            }
            return referenceDate
        }()

        let isZeroData = completedSessions.isEmpty
        let totalFocusMinutes = completedSessions
            .filter { $0.mode == .focus }
            .reduce(0) { $0 + min(max(0, $1.actualDurationSeconds), 86_400) } / 60
        let totalSleepMinutes = completedSessions
            .filter { $0.mode == .sleep }
            .reduce(0) { $0 + min(max(0, $1.actualDurationSeconds), 86_400) } / 60
        let wellnessCount = completedSessions.filter {
            $0.mode == .breathing || $0.mode == .rhythm || $0.mode == .soundBath
        }.count

        let activeDaysCount = Set(completedSessions.map { greg.startOfDay(for: $0.startedAt) }).count
        let overview = ProfileAnalyticsService.computeOverview(sessions: yearSessions, now: yearReferenceEnd, calendar: greg)

        // 12 个月分布汇总（每月独立计算柱高与末尾评分）
        var monthlySummaries: [MonthlyFocusSummary] = []
        monthlySummaries.reserveCapacity(12)
        for month in 1...12 {
            let monthLabel = shortMonthLabel(month: month, isEnglish: isEnglish)
            let monthSlice = completedSessions.filter { greg.component(.month, from: $0.startedAt) == month }
            let mFocusSec = monthSlice
                .filter { $0.mode == .focus }
                .reduce(0) { $0 + min(max(0, $1.actualDurationSeconds), 86_400) }
            let mSleepSec = monthSlice
                .filter { $0.mode == .sleep }
                .reduce(0) { $0 + min(max(0, $1.actualDurationSeconds), 86_400) }

            let monthEndScore: Int
            if monthSlice.isEmpty {
                monthEndScore = 0
            } else {
                let probe = greg.date(from: DateComponents(year: year, month: month, day: 28, hour: 23, minute: 59)) ?? yearReferenceEnd
                let historyInYearUpToMonth = yearSessions.filter { greg.component(.month, from: $0.startedAt) <= month }
                monthEndScore = FocusScoreEngine.evaluate(
                    sessions: historyInYearUpToMonth,
                    totalCatalogSoundscapes: max(28, soundscapes.count),
                    windowDays: 30,
                    referenceDate: probe,
                    calendar: greg
                ).overallScore
            }

            monthlySummaries.append(MonthlyFocusSummary(
                month: month,
                shortLabel: monthLabel,
                focusMinutes: mFocusSec / 60,
                sleepMinutes: mSleepSec / 60,
                completedSessionsCount: monthSlice.count,
                averageScore: monthEndScore
            ))
        }

        let peakMonth = monthlySummaries.max(by: {
            if $0.focusMinutes != $1.focusMinutes {
                return $0.focusMinutes < $1.focusMinutes
            }
            return $0.completedSessionsCount < $1.completedSessionsCount
        }) ?? monthlySummaries[0]

        let annualScore = FocusScoreEngine.evaluate(
            sessions: yearSessions,
            totalCatalogSoundscapes: max(28, soundscapes.count),
            windowDays: 90,
            referenceDate: yearReferenceEnd,
            calendar: greg
        )

        let growth = GrowthExperienceEngine.evaluate(
            sessions: yearSessions,
            customSoundscapesCount: customSoundscapesCount,
            unlockedAchievementsCount: unlockedAchievementsCount,
            achievedWeeksCount: achievedWeeksCount,
            referenceDate: yearReferenceEnd,
            calendar: greg
        )

        let sonicPortrait = buildSonicPortrait(
            completed: completedSessions,
            soundscapes: soundscapes,
            isEnglish: isEnglish,
            calendar: greg
        )
        let peakTimeBand = computePeakTimeBand(from: completedSessions, calendar: greg, isEnglish: isEnglish)
        let keyword = resolvePersonalKeyword(
            isZeroData: isZeroData,
            completed: completedSessions,
            totalFocusMinutes: totalFocusMinutes,
            customSoundscapesCount: customSoundscapesCount,
            sonicPortrait: sonicPortrait,
            calendar: greg
        )

        let milestones = buildMilestones(
            year: year,
            isZeroData: isZeroData,
            totalFocusMinutes: totalFocusMinutes,
            activeDaysCount: activeDaysCount,
            longestStreak: overview.longestStreakDays,
            growth: growth,
            unlockedAchievementsCount: unlockedAchievementsCount,
            seasonalAchievementsUnlocked: seasonalAchievementsUnlocked,
            isEnglish: isEnglish
        )

        let chapters = buildChapters(
            year: year,
            isZeroData: isZeroData,
            totalFocusMinutes: totalFocusMinutes,
            totalSleepMinutes: totalSleepMinutes,
            activeDaysCount: activeDaysCount,
            peakMonth: peakMonth,
            sonicPortrait: sonicPortrait,
            annualScore: annualScore,
            growth: growth,
            keyword: keyword,
            isEnglish: isEnglish
        )

        return YearInReviewReport(
            year: year,
            generatedAt: referenceDate,
            isZeroDataFallback: isZeroData,
            totalFocusMinutes: totalFocusMinutes,
            totalSleepMinutes: totalSleepMinutes,
            totalCompletedSessions: completedSessions.count,
            totalBreathingAndWellnessSessions: wellnessCount,
            activeDaysCount: activeDaysCount,
            longestStreakDays: overview.longestStreakDays,
            annualFocusScore: annualScore,
            growthSnapshot: growth,
            unlockedAchievementsCount: unlockedAchievementsCount,
            seasonalAchievementsUnlocked: seasonalAchievementsUnlocked,
            peakMonth: peakMonth,
            peakTimeBandLabel: peakTimeBand,
            monthlySummaries: monthlySummaries,
            sonicPortrait: sonicPortrait,
            personalKeyword: keyword,
            milestones: milestones,
            chapters: chapters
        )
    }

    // MARK: - 私有规则子引擎

    private static func buildSonicPortrait(
        completed: [FocusSession],
        soundscapes: [Soundscape],
        isEnglish: Bool,
        calendar: Calendar
    ) -> AnnualSoundscapePortrait {
        let lang: HushAppLanguage = isEnglish ? .en : .zhHans
        guard !completed.isEmpty else {
            return AnnualSoundscapePortrait(
                topSoundscapeName: isEnglish ? "Midnight Cedar Rain" : "深林雨夜",
                topSoundscapeSessions: 0,
                dominantSoundKind: .rain,
                dominantSoundName: HushBilingualContentCatalog.soundDisplayName(for: .rain, language: lang),
                topSoundscapeLayerSummary: isEnglish ? "Rain · Wind · Brown Noise" : "夜雨 · 山风 · 深棕噪",
                favoriteSeason: .autumn
            )
        }

        var countsByName: [String: Int] = [:]
        var kindCounts: [SoundKind: Int] = [:]
        var seasonCounts: [HushSeason: Int] = [:]
        let byID = Dictionary(uniqueKeysWithValues: soundscapes.map { ($0.id, $0) })

        for s in completed {
            countsByName[s.soundscapeName, default: 0] += 1
            let season = SeasonDetector.currentSeason(for: s.startedAt, calendar: calendar)
            seasonCounts[season, default: 0] += 1
            if let sid = s.soundscapeID, let matched = byID[sid] {
                for layer in matched.layers where !layer.isMuted {
                    kindCounts[layer.kind, default: 0] += 1
                }
            }
        }

        let topPair = countsByName.max { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value < rhs.value }
            return lhs.key > rhs.key
        } ?? (isEnglish ? "Midnight Cedar Rain" : "深林雨夜", 0)

        let dominantKind = kindCounts.max { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value < rhs.value }
            return lhs.key.rawValue > rhs.key.rawValue
        }?.key ?? .rain

        let favoriteSeason = seasonCounts.max { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value < rhs.value }
            return lhs.key.rawValue > rhs.key.rawValue
        }?.key ?? .autumn

        let topLayersText: String = {
            if let matched = soundscapes.first(where: { $0.name == topPair.key }) {
                let names = matched.layers.filter { !$0.isMuted }.prefix(3).map {
                    HushBilingualContentCatalog.soundDisplayName(for: $0.kind, language: lang)
                }
                if !names.isEmpty {
                    return names.joined(separator: " · ")
                }
            }
            return HushBilingualContentCatalog.soundDisplayName(for: dominantKind, language: lang)
        }()

        return AnnualSoundscapePortrait(
            topSoundscapeName: topPair.key,
            topSoundscapeSessions: topPair.value,
            dominantSoundKind: dominantKind,
            dominantSoundName: HushBilingualContentCatalog.soundDisplayName(for: dominantKind, language: lang),
            topSoundscapeLayerSummary: topLayersText,
            favoriteSeason: favoriteSeason
        )
    }

    private static func resolvePersonalKeyword(
        isZeroData: Bool,
        completed: [FocusSession],
        totalFocusMinutes: Int,
        customSoundscapesCount: Int,
        sonicPortrait: AnnualSoundscapePortrait,
        calendar: Calendar
    ) -> AnnualPersonalKeyword {
        guard !isZeroData else {
            return AnnualPersonalKeyword(
                archetype: .quietAwakening,
                keywordZH: "静气初醒",
                keywordEN: "Quiet Awakening",
                manifestoZH: "声音的留白页正刚刚铺开，新一年从第一段 25 分钟安静呼吸启程。",
                manifestoEN: "A clean page awaits your first quiet twenty-five-minute sanctuary block."
            )
        }

        let lateNightRatio = Double(completed.filter {
            let h = calendar.component(.hour, from: $0.startedAt)
            return h >= 22 || h < 5
        }.count) / Double(max(1, completed.count))

        let earlyMorningRatio = Double(completed.filter {
            let h = calendar.component(.hour, from: $0.startedAt)
            return h >= 5 && h < 10
        }.count) / Double(max(1, completed.count))

        if lateNightRatio >= 0.45 {
            return AnnualPersonalKeyword(
                archetype: .midnightLighthouse,
                keywordZH: "深夜守灯人",
                keywordEN: "Midnight Lighthouse",
                manifestoZH: "你在城市入睡之后点亮属于自己的岛屿灯火，用雨水与炉火守住沉思净土。",
                manifestoEN: "While the city sleeps, you keep a steady lantern glowing amid rain and cedar embers."
            )
        }
        if customSoundscapesCount >= 3 || Set(completed.map(\.soundscapeName)).count >= 6 {
            return AnnualPersonalKeyword(
                archetype: .sonicSculptor,
                keywordZH: "造境调音师",
                keywordEN: "Sonic Architect",
                manifestoZH: "你不甘于被动收听预设，而是亲手调配「\(sonicPortrait.dominantSoundName)」等声层，雕琢独属自己的专注空间。",
                manifestoEN: "Rather than settling for defaults, you sculpt acoustic depth around \(sonicPortrait.dominantSoundName)."
            )
        }
        if totalFocusMinutes >= 1_200 {
            return AnnualPersonalKeyword(
                archetype: .deepCurrent,
                keywordZH: "深潜心流士",
                keywordEN: "Deep Current",
                manifestoZH: "全年累积超过 \(totalFocusMinutes) 分钟静定深潜，喧嚣很难动摇你建立起的内在海流。",
                manifestoEN: "Over \(totalFocusMinutes) logged minutes carried you steadily beneath noisy distractions."
            )
        }
        if earlyMorningRatio >= 0.40 {
            return AnnualPersonalKeyword(
                archetype: .dawnStroller,
                keywordZH: "晨露清行者",
                keywordEN: "Dawn Stroller",
                manifestoZH: "你擅长在日光初透的清晨率先进入节奏，用整段清明定调接下来整天的从容。",
                manifestoEN: "You claim crisp morning hours early, setting an unhurried cadence for every day."
            )
        }

        return AnnualPersonalKeyword(
            archetype: .balancedCurator,
            keywordZH: "稳健牧云者",
            keywordEN: "Balanced Curator",
            manifestoZH: "专注与休整在你的一年里交替呼吸，不急不躁，稳步走出属于你的声屿节拍。",
            manifestoEN: "Work and gentle rest breathe smoothly together across your calm annual cadence."
        )
    }

    private static func buildMilestones(
        year: Int,
        isZeroData: Bool,
        totalFocusMinutes: Int,
        activeDaysCount: Int,
        longestStreak: Int,
        growth: GrowthProgressSnapshot,
        unlockedAchievementsCount: Int,
        seasonalAchievementsUnlocked: Int,
        isEnglish: Bool
    ) -> [AnnualMilestoneEvent] {
        if isZeroData {
            return [
                AnnualMilestoneEvent(
                    id: "zero_start",
                    title: isEnglish ? "\(year) Sanctuary Horizon Open" : "\(year) 年声屿初页已备妥",
                    detail: isEnglish
                        ? "Complete your first focus, sleep, or seasonal audio session to ink this timeline."
                        : "完成你的第一轮专注计时、夜雨伴眠或四季聆听，即可在此点亮年度足迹。",
                    symbolName: "sparkles"
                )
            ]
        }

        return [
            AnnualMilestoneEvent(
                id: "m_hours",
                title: isEnglish ? "\(totalFocusMinutes) Minutes of Deep Focus" : "全年累计专注 \(totalFocusMinutes) 分钟",
                detail: isEnglish
                    ? "Across \(activeDaysCount) dedicated active days in \(year)."
                    : "跨越 \(year) 年共 \(activeDaysCount) 个真实沉淀专注日。",
                symbolName: "timer"
            ),
            AnnualMilestoneEvent(
                id: "m_streak",
                title: isEnglish ? "Peak Streak: \(longestStreak) Days" : "年度最长连胜 \(longestStreak) 天",
                detail: isEnglish
                    ? "Sustained rhythmic immersion without breaking focus cadence."
                    : "连续多日守住每日专注仪式，稳步塑造时间掌控力。",
                symbolName: "flame.fill"
            ),
            AnnualMilestoneEvent(
                id: "m_rank",
                title: isEnglish
                    ? "Rank Lv.\(growth.currentTier.level) · \(growth.currentTier.title(isEnglish: true))"
                    : "进阶至 Lv.\(growth.currentTier.level)「\(growth.currentTier.title(isEnglish: false))」",
                detail: isEnglish
                    ? "\(growth.totalXP) XP · \(unlockedAchievementsCount) achievements & \(seasonalAchievementsUnlocked)/4 seasonal badges."
                    : "累计 \(growth.totalXP) XP · 点亮 \(unlockedAchievementsCount) 枚成就与 \(seasonalAchievementsUnlocked)/4 枚应季印记。",
                symbolName: growth.currentTier.emblemSymbolName
            )
        ]
    }

    private static func buildChapters(
        year: Int,
        isZeroData: Bool,
        totalFocusMinutes: Int,
        totalSleepMinutes: Int,
        activeDaysCount: Int,
        peakMonth: MonthlyFocusSummary,
        sonicPortrait: AnnualSoundscapePortrait,
        annualScore: FocusScoreBreakdown,
        growth: GrowthProgressSnapshot,
        keyword: AnnualPersonalKeyword,
        isEnglish: Bool
    ) -> [YearInReviewChapter] {
        let ch1 = YearInReviewChapter(
            index: 0,
            eyebrow: isEnglish ? "CHAPTER I · TIME ARCHIVE" : "第一章 · 岁月静量",
            title: isEnglish ? "\(year), Measured in Quiet Hours" : "\(year) 年，用静气丈量的时光",
            narrative: isZeroData
                ? (isEnglish
                    ? "No completed sessions were logged in \(year) yet. Start whenever you're ready—each calm quarter-hour counts."
                    : "\(year) 年尚未留存已归档专注记录。不必追赶进度，下一段 25 分钟夜雨声即可开启全新刻度。")
                : (isEnglish
                    ? "You anchored \(totalFocusMinutes) focus minutes and \(totalSleepMinutes) restful sleep minutes across \(activeDaysCount) distinct days."
                    : "这一年你用 \(activeDaysCount) 个真实的日子沉淀下 \(totalFocusMinutes) 分钟专注与 \(totalSleepMinutes) 分钟安眠守护。"),
            highlightMetric: "\(totalFocusMinutes)m"
        )

        let ch2 = YearInReviewChapter(
            index: 1,
            eyebrow: isEnglish ? "CHAPTER II · PEAK RHYTHM" : "第二章 · 峰谷节律",
            title: isEnglish ? "Your Strongest Cadence Was \(peakMonth.shortLabel)" : "\(peakMonth.shortLabel) 见证了你的专注高峰",
            narrative: isEnglish
                ? "\(peakMonth.shortLabel) led the year with \(peakMonth.focusMinutes) minutes across \(peakMonth.completedSessionsCount) completed cycles."
                : "全年十二个月流转中，\(peakMonth.shortLabel) 状态尤为饱满，单月汇入 \(peakMonth.focusMinutes) 分钟有效深潜（完成 \(peakMonth.completedSessionsCount) 轮）。",
            highlightMetric: peakMonth.shortLabel
        )

        let ch3 = YearInReviewChapter(
            index: 2,
            eyebrow: isEnglish ? "CHAPTER III · SONIC PORTRAIT" : "第三章 · 声场画像",
            title: isEnglish ? "Always Returning to \(sonicPortrait.topSoundscapeName)" : "最令你安心的声音：「\(sonicPortrait.topSoundscapeName)」",
            narrative: isEnglish
                ? "You turned most often to \(sonicPortrait.dominantSoundName) textures inside \(sonicPortrait.topSoundscapeLayerSummary), thriving especially in \(sonicPortrait.favoriteSeason.displayName(isEnglish: true))."
                : "当耳机戴上之时，「\(sonicPortrait.dominantSoundName)」总能迅速替你隔开喧闹（配方构成：\(sonicPortrait.topSoundscapeLayerSummary)）。",
            highlightMetric: sonicPortrait.dominantSoundName
        )

        let ch4 = YearInReviewChapter(
            index: 3,
            eyebrow: isEnglish ? "CHAPTER IV · RANK & PRECISION" : "第四章 · 成长勋章",
            title: isEnglish
                ? "Standing at Lv.\(growth.currentTier.level) · \(growth.currentTier.title(isEnglish: true))"
                : "步入 Lv.\(growth.currentTier.level)「\(growth.currentTier.title(isEnglish: false))」",
            narrative: isEnglish
                ? "An annual Focus Score of \(annualScore.overallScore)/100 reflects \(annualScore.completionRatePercent)% completion reliability across \(growth.totalXP) accumulated XP."
                : "你的年度综合专注评分定格在 \(annualScore.overallScore) 分（完成率 \(annualScore.completionRatePercent)%），共铸就 \(growth.totalXP) 点声屿经验。",
            highlightMetric: "\(annualScore.overallScore)/100"
        )

        let ch5 = YearInReviewChapter(
            index: 4,
            eyebrow: isEnglish ? "CHAPTER V · ANNUAL KEYWORD" : "第五章 · 年度定词",
            title: keyword.title(isEnglish: isEnglish),
            narrative: keyword.manifesto(isEnglish: isEnglish),
            highlightMetric: keyword.title(isEnglish: isEnglish)
        )

        return [ch1, ch2, ch3, ch4, ch5]
    }

    private static func computePeakTimeBand(from sessions: [FocusSession], calendar: Calendar, isEnglish: Bool) -> String {
        guard !sessions.isEmpty else {
            return isEnglish ? "Evening Quiet" : "夜晚时段"
        }
        var buckets = [0, 0, 0, 0] // 晨/午/傍晚/深夜
        for s in sessions {
            let h = calendar.component(.hour, from: s.startedAt)
            switch h {
            case 5..<12: buckets[0] += 1
            case 12..<18: buckets[1] += 1
            case 18..<22: buckets[2] += 1
            default: buckets[3] += 1
            }
        }
        let maxIdx = buckets.enumerated().max(by: { $0.element < $1.element })?.offset ?? 3
        switch maxIdx {
        case 0: return isEnglish ? "Morning (05:00–12:00)" : "清晨时段 (05:00–12:00)"
        case 1: return isEnglish ? "Afternoon (12:00–18:00)" : "午后时段 (12:00–18:00)"
        case 2: return isEnglish ? "Evening (18:00–22:00)" : "暮色傍晚 (18:00–22:00)"
        default: return isEnglish ? "Late Night (22:00–05:00)" : "深夜时段 (22:00–05:00)"
        }
    }

    private static func shortMonthLabel(month: Int, isEnglish: Bool) -> String {
        let enLabels = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let safeIdx = min(max(0, month - 1), 11)
        return isEnglish ? enLabels[safeIdx] : "\(month)月"
    }

    private static func gregorianCalendar(from base: Calendar) -> Calendar {
        if base.identifier == .gregorian { return base }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = base.timeZone
        return cal
    }
}
