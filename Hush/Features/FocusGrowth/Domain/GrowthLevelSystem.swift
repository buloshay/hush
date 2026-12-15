import Foundation

/// 【职责说明】：声屿 10 阶个人成长称号与等级目录（Lv.1「初闻声屿」至 Lv.10「声屿主理人」），全部为纯原创诗意命名与几何徽章视觉规格。
/// 【设计模式】：静态等级策略枚举（Ordered Rank Tier Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public enum GrowthRankTier: Int, CaseIterable, Codable, Identifiable, Sendable {
    case lv1FirstRipple = 1
    case lv2RainListener = 2
    case lv3LanternKeeper = 3
    case lv4TimberTuner = 4
    case lv5MistWalker = 5
    case lv6OvertoneWeaver = 6
    case lv7EchoArchitect = 7
    case lv8DeepCurrent = 8
    case lv9SanctuaryCurator = 9
    case lv10SanctuaryMaster = 10

    public var id: Int { rawValue }
    public var level: Int { rawValue }

    /// 升至当前等级所需的累计最低经验值（严格递增非线性成长曲线）
    public var requiredXP: Int {
        switch self {
        case .lv1FirstRipple: return 0
        case .lv2RainListener: return 120
        case .lv3LanternKeeper: return 300
        case .lv4TimberTuner: return 580
        case .lv5MistWalker: return 980
        case .lv6OvertoneWeaver: return 1_520
        case .lv7EchoArchitect: return 2_240
        case .lv8DeepCurrent: return 3_200
        case .lv9SanctuaryCurator: return 4_450
        case .lv10SanctuaryMaster: return 6_000
        }
    }

    /// 下一级所需经验门槛；满级时返回 `nil`
    public var nextTierRequiredXP: Int? {
        guard let next = GrowthRankTier(rawValue: rawValue + 1) else { return nil }
        return next.requiredXP
    }

    /// 中英双语等级称号（严格从 Lv.1「初闻声屿」到 Lv.10「声屿主理人」）
    public func title(isEnglish: Bool) -> String {
        switch self {
        case .lv1FirstRipple: return isEnglish ? "First Ripple" : "初闻声屿"
        case .lv2RainListener: return isEnglish ? "Rain Listener" : "听雨行者"
        case .lv3LanternKeeper: return isEnglish ? "Lantern Keeper" : "秉烛守夜人"
        case .lv4TimberTuner: return isEnglish ? "Timber Tuner" : "松林调音师"
        case .lv5MistWalker: return isEnglish ? "Mist Walker" : "晨雾漫游者"
        case .lv6OvertoneWeaver: return isEnglish ? "Overtone Weaver" : "泛音织梦手"
        case .lv7EchoArchitect: return isEnglish ? "Echo Architect" : "回响筑境师"
        case .lv8DeepCurrent: return isEnglish ? "Deep Current" : "深潜心流士"
        case .lv9SanctuaryCurator: return isEnglish ? "Sanctuary Curator" : "静域策展人"
        case .lv10SanctuaryMaster: return isEnglish ? "Sanctuary Master" : "声屿主理人"
        }
    }

    /// 双语成长座右铭描述
    public func subtitle(isEnglish: Bool) -> String {
        switch self {
        case .lv1FirstRipple:
            return isEnglish ? "First soundscape awakens a quiet corner." : "第一缕风声与雨意落下，岛屿岸线开始浮现。"
        case .lv2RainListener:
            return isEnglish ? "Gentle focus cycles weave daily shelter." : "听雨入心，把碎片化的注意力收拢成专注段落。"
        case .lv3LanternKeeper:
            return isEnglish ? "Holding calm boundaries after sunset." : "懂得在夜色或忙碌里为自己点一盏不被打扰的灯。"
        case .lv4TimberTuner:
            return isEnglish ? "Blending layers with intentional balance." : "能凭耳感微调各路声层比重，构筑舒适的声场纵深。"
        case .lv5MistWalker:
            return isEnglish ? "Consistent rhythms across calm mornings." : "连绵不断的多日打卡，让你在晨雾里也能稳步前行。"
        case .lv6OvertoneWeaver:
            return isEnglish ? "Resonance deepens through breath and bowls." : "在专注、呼吸引导与泛音钵体间切换自如。"
        case .lv7EchoArchitect:
            return isEnglish ? "Sculpting signature sanctuaries and shares." : "已拥有个人代表声景配方，并能同伙伴分享声屿口令。"
        case .lv8DeepCurrent:
            return isEnglish ? "Immersion flows beneath distractions effortlessly." : "外部喧嚣渐远，深潜进入心流已成为一种肌肉记忆。"
        case .lv9SanctuaryCurator:
            return isEnglish ? "Stewarding weeks of clarity and balance." : "以周为单位稳定护航高效输出与良性恢复节奏。"
        case .lv10SanctuaryMaster:
            return isEnglish ? "Master of time, stillness, and acoustic craft." : "时间、静气与声学工坊皆由你掌控——真正的声屿主理人。"
        }
    }

    /// 徽章中心几何图腾符号
    public var emblemSymbolName: String {
        switch self {
        case .lv1FirstRipple: return "drop.fill"
        case .lv2RainListener: return "cloud.rain.fill"
        case .lv3LanternKeeper: return "flame.fill"
        case .lv4TimberTuner: return "slider.horizontal.3"
        case .lv5MistWalker: return "wind"
        case .lv6OvertoneWeaver: return "tuningfork"
        case .lv7EchoArchitect: return "waveform.path.ecg"
        case .lv8DeepCurrent: return "water.waves"
        case .lv9SanctuaryCurator: return "sparkles"
        case .lv10SanctuaryMaster: return "crown.fill"
        }
    }

    /// 徽章阶梯几何边数（用于 Canvas 程序化多边形绘制）
    public var polygonSides: Int {
        min(12, max(3, rawValue + 2))
    }

    /// 根据累计经验值查表解析所处最高等级
    public static func tier(forXP xp: Int) -> GrowthRankTier {
        let clampedXP = max(0, xp)
        return allCases.last(where: { clampedXP >= $0.requiredXP }) ?? .lv1FirstRipple
    }
}

/// 【职责说明】：记录各来源贡献的经验值构成明细，保证 XP 成长透明、可预期且可审计。
/// 【设计模式】：不可变值对象（XP Breakdown DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct GrowthExperienceBreakdown: Equatable, Sendable {
    public let focusSessionsXP: Int
    public let wellnessAndSleepXP: Int
    public let streakBonusXP: Int
    public let creatorSoundscapesXP: Int
    public let achievementsXP: Int
    public let weeklyGoalsXP: Int

    public var totalXP: Int {
        focusSessionsXP + wellnessAndSleepXP + streakBonusXP + creatorSoundscapesXP + achievementsXP + weeklyGoalsXP
    }
}

/// 【职责说明】：用户当前等级、经验进度、升级距离与分项经验总览快照。
/// 【设计模式】：不可变领域快照（Immutable Growth Snapshot）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct GrowthProgressSnapshot: Equatable, Sendable {
    public let currentTier: GrowthRankTier
    public let nextTier: GrowthRankTier?
    public let totalXP: Int
    public let xpIntoCurrentTier: Int
    public let xpRequiredForNextTier: Int
    /// 当前级内的升级进度（`0.0...1.0`，满级恒为 `1.0`）
    public let levelProgressFraction: Double
    public let xpToNextLevel: Int
    public let breakdown: GrowthExperienceBreakdown
}

/// 【职责说明】：描述一次等级晋升事件，用于触发全屏升级庆祝动画与 Taptic/Haptics 反馈。
/// 【设计模式】：事件值对象（Domain Celebration Event）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct GrowthLevelUpEvent: Equatable, Sendable {
    public let previousTier: GrowthRankTier
    public let newTier: GrowthRankTier
    public let totalXP: Int
}

/// 【职责说明】：确定性「成长等级与经验值」计算引擎：设定防刷单封顶的单次经验法则，映射 Lv.1~Lv.10 称号，并在升级跨越门槛瞬间发射一次性升级事件。
/// 【设计模式】：无状态经验演算引擎（Stateless XP Evaluation Engine）。
/// 【设计原则】：遵循单一职责原则(SRP)与值域防溢出钳位原则。
public enum GrowthExperienceEngine: Sendable {
    /// 单次专注会话允许获取的最大 XP 上限（防止测试伪造极大时长刷穿全部等级）
    public static let maxXPPerFocusSession = 120
    /// 单次伴眠/呼吸/节奏/声浴会话允许获取的最大 XP 上限
    public static let maxXPPerWellnessSession = 45

    /// 【业务意图】：汇总专注会话、多模态练习、连胜、自建声景、成就点数及已达成周目标，精确推算当前 XP 与所处等级。
    /// 【边界条件】：零数据返回 Lv.1 / `0 XP` / 进度 `0.0`；极端极大值下按上限安全封顶且永不整数溢出。
    /// 【副作用】：纯计算，无副作用。
    public static func evaluate(
        sessions: [FocusSession],
        customSoundscapesCount: Int,
        unlockedAchievementsCount: Int,
        achievedWeeksCount: Int,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> GrowthProgressSnapshot {
        let completedSessions = sessions.filter { $0.status == .completed }

        var focusXP = 0
        var wellnessXP = 0
        for s in completedSessions {
            let minutes = max(0, s.actualDurationSeconds / 60)
            switch s.mode {
            case .focus:
                // 每完成 1 次专注固定 +10 XP，每分钟 +1.5 XP，单次上限 120 XP
                let raw = 10 + Int((Double(minutes) * 1.5).rounded())
                focusXP += min(maxXPPerFocusSession, max(0, raw))
            case .breathing, .rhythm, .soundBath, .sleep:
                let raw = 8 + min(37, minutes)
                wellnessXP += min(maxXPPerWellnessSession, max(0, raw))
            }
        }

        let overview = ProfileAnalyticsService.computeOverview(sessions: sessions, now: referenceDate, calendar: calendar)
        let streakXP = min(1_500, max(0, overview.longestStreakDays) * 20)
        let creatorXP = min(1_200, max(0, customSoundscapesCount) * 35)
        let achievementXP = min(2_000, max(0, unlockedAchievementsCount) * 25)
        let weeklyGoalXP = min(2_400, max(0, achievedWeeksCount) * 80)

        let breakdown = GrowthExperienceBreakdown(
            focusSessionsXP: focusXP,
            wellnessAndSleepXP: wellnessXP,
            streakBonusXP: streakXP,
            creatorSoundscapesXP: creatorXP,
            achievementsXP: achievementXP,
            weeklyGoalsXP: weeklyGoalXP
        )

        let totalXP = breakdown.totalXP
        let currentTier = GrowthRankTier.tier(forXP: totalXP)
        let nextTier = GrowthRankTier(rawValue: currentTier.level + 1)

        if let nextTier {
            let floorXP = currentTier.requiredXP
            let ceilXP = nextTier.requiredXP
            let span = max(1, ceilXP - floorXP)
            let gainedInLevel = max(0, totalXP - floorXP)
            let fraction = min(1.0, max(0.0, Double(gainedInLevel) / Double(span)))
            return GrowthProgressSnapshot(
                currentTier: currentTier,
                nextTier: nextTier,
                totalXP: totalXP,
                xpIntoCurrentTier: gainedInLevel,
                xpRequiredForNextTier: span,
                levelProgressFraction: fraction,
                xpToNextLevel: max(0, ceilXP - totalXP),
                breakdown: breakdown
            )
        } else {
            return GrowthProgressSnapshot(
                currentTier: currentTier,
                nextTier: nil,
                totalXP: totalXP,
                xpIntoCurrentTier: 0,
                xpRequiredForNextTier: 1,
                levelProgressFraction: 1.0,
                xpToNextLevel: 0,
                breakdown: breakdown
            )
        }
    }

    /// 【业务意图】：对比上次已庆祝过的最高等级，判断是否达成新晋升。
    /// 【边界条件】：若 `lastCelebratedLevel == nil`（首次接入成长系统用户），仅当从 Lv.1 升至 `>= 2` 时或显式传 1 时触发；相同或降低等级绝不误触发。
    /// 【副作用】：纯只读判别。
    public static func detectLevelUp(
        lastCelebratedLevel: Int?,
        snapshot: GrowthProgressSnapshot
    ) -> GrowthLevelUpEvent? {
        let baseline = max(1, lastCelebratedLevel ?? 1)
        guard snapshot.currentTier.level > baseline else {
            return nil
        }
        let prevTier = GrowthRankTier(rawValue: min(baseline, GrowthRankTier.allCases.count)) ?? .lv1FirstRipple
        return GrowthLevelUpEvent(
            previousTier: prevTier,
            newTier: snapshot.currentTier,
            totalXP: snapshot.totalXP
        )
    }
}
