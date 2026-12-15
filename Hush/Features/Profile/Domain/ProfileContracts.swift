import Foundation

/// 【职责说明】：个人档案与设置（Tab 3）基础摘要快照（保留向后兼容）。
/// 【设计模式】：视图状态快照（View Snapshot Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)与不可变性原则。
public struct ProfileOverviewSnapshot: Sendable, Equatable {
    /// 当前生效主题名称
    public let activeThemeID: String
    /// 触觉反馈开启状态文本
    public let hapticsStatusText: String
    /// 累计已保存声景数量
    public let totalSoundscapes: Int
    /// 累计专注与睡眠记录数量
    public let totalSessions: Int

    /// 【业务意图】：提供初始加载前的安全默认快照。
    /// 【边界条件】：默认展示内置主题配置与零统计。
    /// 【副作用】：静态只读常量，无副作用。
    public static let initial = ProfileOverviewSnapshot(
        activeThemeID: AppPreferences.default.themeID,
        hapticsStatusText: AppPreferences.default.hapticsEnabled ? "已开启" : "已关闭",
        totalSoundscapes: 0,
        totalSessions: 0
    )

    /// 【业务意图】：构造个人中心概览快照。
    /// 【边界条件】：计数参数保证非负。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        activeThemeID: String,
        hapticsStatusText: String,
        totalSoundscapes: Int,
        totalSessions: Int
    ) {
        self.activeThemeID = activeThemeID
        self.hapticsStatusText = hapticsStatusText
        self.totalSoundscapes = max(0, totalSoundscapes)
        self.totalSessions = max(0, totalSessions)
    }
}

/// 【职责说明】：专注趋势图的时间维度选项（近 7 天 / 近 30 天）。
/// 【设计模式】：时间窗口枚举（Time Window Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum TrendTimeRange: String, CaseIterable, Identifiable, Sendable {
    /// 近 7 天柱状图视图
    case sevenDays
    /// 近 30 天面积折线视图
    case thirtyDays

    /// 唯一标识
    public var id: String { rawValue }

    /// 【业务意图】：提供分段控件展示名称。
    /// 【边界条件】：覆盖全部枚举项。
    /// 【副作用】：无副作用。
    public var title: String {
        switch self {
        case .sevenDays:
            return "近 7 天"
        case .thirtyDays:
            return "近 30 天"
        }
    }

    /// 【业务意图】：返回对应窗口包含的自然日天数。
    /// 【边界条件】：固定返回 7 或 30。
    /// 【副作用】：无副作用。
    public var dayCount: Int {
        switch self {
        case .sevenDays:
            return 7
        case .thirtyDays:
            return 30
        }
    }
}

/// 【职责说明】：个人统计中心四维汇总概览模型（累计专注、累计伴眠、完成/放弃次数、连续专注 Streak）。
/// 【设计模式】：不可变聚合统计值对象（Analytics Summary Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)与值语义并发安全原则(`Sendable`)。
public struct ProfileStatisticsOverview: Sendable, Equatable {
    /// 累计专注总秒数
    public let totalFocusSeconds: Int
    /// 累计伴眠总秒数
    public let totalSleepSeconds: Int
    /// 专注顺利完成次数
    public let completedFocusCount: Int
    /// 专注中途放弃或中断次数
    public let cancelledFocusCount: Int
    /// 伴眠完成次数
    public let completedSleepCount: Int
    /// 当前连续专注天数（streak）
    public let currentStreakDays: Int
    /// 历史最长连续专注天数
    public let longestStreakDays: Int
    /// 累计呼吸引导训练秒数
    public let totalBreathingSeconds: Int
    /// 呼吸训练完成次数
    public let completedBreathingCount: Int
    /// 累计完成呼吸轮数
    public let totalBreathingCycles: Int
    /// 累计节奏训练秒数
    public let totalRhythmSeconds: Int
    /// 节奏训练完成次数
    public let completedRhythmCount: Int
    /// 节奏训练平均精准度（0~100）
    public let averageRhythmAccuracy: Int
    /// 累计声浴调音疗愈秒数
    public let totalSoundBathSeconds: Int
    /// 声浴疗愈完成次数
    public let completedSoundBathCount: Int

    /// 【业务意图】：空数据默认零值概览。
    /// 【边界条件】：所有计数为 0。
    /// 【副作用】：静态只读常量。
    public static let empty = ProfileStatisticsOverview(
        totalFocusSeconds: 0,
        totalSleepSeconds: 0,
        completedFocusCount: 0,
        cancelledFocusCount: 0,
        completedSleepCount: 0,
        currentStreakDays: 0,
        longestStreakDays: 0,
        totalBreathingSeconds: 0,
        completedBreathingCount: 0,
        totalBreathingCycles: 0,
        totalRhythmSeconds: 0,
        completedRhythmCount: 0,
        averageRhythmAccuracy: 0,
        totalSoundBathSeconds: 0,
        completedSoundBathCount: 0
    )

    /// 【业务意图】：构造经过非负钳位的个人统计概览。
    /// 【边界条件】：所有整型均保护性钳位为非负。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        totalFocusSeconds: Int,
        totalSleepSeconds: Int,
        completedFocusCount: Int,
        cancelledFocusCount: Int,
        completedSleepCount: Int,
        currentStreakDays: Int,
        longestStreakDays: Int,
        totalBreathingSeconds: Int = 0,
        completedBreathingCount: Int = 0,
        totalBreathingCycles: Int = 0,
        totalRhythmSeconds: Int = 0,
        completedRhythmCount: Int = 0,
        averageRhythmAccuracy: Int = 0,
        totalSoundBathSeconds: Int = 0,
        completedSoundBathCount: Int = 0
    ) {
        self.totalFocusSeconds = max(0, totalFocusSeconds)
        self.totalSleepSeconds = max(0, totalSleepSeconds)
        self.completedFocusCount = max(0, completedFocusCount)
        self.cancelledFocusCount = max(0, cancelledFocusCount)
        self.completedSleepCount = max(0, completedSleepCount)
        self.currentStreakDays = max(0, currentStreakDays)
        self.longestStreakDays = max(0, longestStreakDays)
        self.totalBreathingSeconds = max(0, totalBreathingSeconds)
        self.completedBreathingCount = max(0, completedBreathingCount)
        self.totalBreathingCycles = max(0, totalBreathingCycles)
        self.totalRhythmSeconds = max(0, totalRhythmSeconds)
        self.completedRhythmCount = max(0, completedRhythmCount)
        self.averageRhythmAccuracy = min(max(0, averageRhythmAccuracy), 100)
        self.totalSoundBathSeconds = max(0, totalSoundBathSeconds)
        self.completedSoundBathCount = max(0, completedSoundBathCount)
    }

    /// 【业务意图】：计算专注完成率百分比（0 ~ 100）。
    /// 【边界条件】：总次数为 0 时返回 0。
    /// 【副作用】：纯计算。
    public var focusCompletionRatePercent: Int {
        let total = completedFocusCount + cancelledFocusCount
        guard total > 0 else { return 0 }
        return Int((Double(completedFocusCount) / Double(total) * 100.0).rounded())
    }
}

/// 【职责说明】：趋势图单日专注统计点模型。
/// 【设计模式】：图表数据点值对象（Chart Data Point）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct DailyFocusPoint: Identifiable, Sendable, Equatable {
    /// 当日起始时间戳
    public let date: Date
    /// X 轴短日期标签（如 "12/7" 或 "今"）
    public let shortLabel: String
    /// 当日累计专注分钟数
    public let focusMinutes: Double
    /// 当日专注会话次数
    public let sessionCount: Int
    /// 是否为今天
    public let isToday: Bool

    /// 唯一标识（以当日起始时间戳为稳定 ID）
    public var id: Date { date }

    /// 【业务意图】：构造单个趋势日桶点。
    /// 【边界条件】：分钟数与次数均约束非负。
    /// 【副作用】：纯值构造。
    public init(
        date: Date,
        shortLabel: String,
        focusMinutes: Double,
        sessionCount: Int,
        isToday: Bool
    ) {
        self.date = date
        self.shortLabel = shortLabel
        self.focusMinutes = max(0.0, focusMinutes)
        self.sessionCount = max(0, sessionCount)
        self.isToday = isToday
    }
}

/// 【职责说明】：声景使用排行条目模型。
/// 【设计模式】：统计排行条目值对象。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct SoundscapeUsageRank: Identifiable, Sendable, Equatable {
    /// 排行条目标识（名称）
    public var id: String { soundscapeName }
    /// 声景名称
    public let soundscapeName: String
    /// 关联声景 ID（可选）
    public let soundscapeID: UUID?
    /// 使用次数
    public let sessionCount: Int
    /// 累计使用时长（秒）
    public let totalSeconds: Int

    /// 【业务意图】：构建一条声景排行数据。
    /// 【边界条件】：计数保证非负。
    /// 【副作用】：纯值构造。
    public init(
        soundscapeName: String,
        soundscapeID: UUID?,
        sessionCount: Int,
        totalSeconds: Int
    ) {
        self.soundscapeName = soundscapeName
        self.soundscapeID = soundscapeID
        self.sessionCount = max(0, sessionCount)
        self.totalSeconds = max(0, totalSeconds)
    }
}

/// 【职责说明】：单个程序化声层的使用频次与占比分布模型。
/// 【设计模式】：分布统计值对象。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct SoundLayerUsageStat: Identifiable, Sendable, Equatable {
    /// 唯一标识
    public var id: String { kind.rawValue }
    /// 声源类型
    public let kind: SoundKind
    /// 出现频次
    public let usageCount: Int
    /// 占全部活跃声层出现次数的比例（0.0 ~ 1.0）
    public let shareRatio: Double

    /// 【业务意图】：构建一条声层频次分布条目。
    /// 【边界条件】：比例自动钳位到 `0.0...1.0`。
    /// 【副作用】：纯值构造。
    public init(kind: SoundKind, usageCount: Int, shareRatio: Double) {
        self.kind = kind
        self.usageCount = max(0, usageCount)
        self.shareRatio = min(max(shareRatio.isFinite ? shareRatio : 0.0, 0.0), 1.0)
    }
}

/// 【职责说明】：聚合最常使用声景排行与各声层分布洞察结果。
/// 【设计模式】：复合统计结果对象。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct SoundscapePreferenceInsights: Sendable, Equatable {
    /// 最常使用的声景排行（倒序）
    public let topSoundscapes: [SoundscapeUsageRank]
    /// 各程序化声层出现频次分布（倒序）
    public let layerStats: [SoundLayerUsageStat]

    /// 空洞察默认常量
    public static let empty = SoundscapePreferenceInsights(topSoundscapes: [], layerStats: [])

    /// 【业务意图】：构造声景偏好洞察集合。
    /// 【边界条件】：集合允许为空。
    /// 【副作用】：纯值构造。
    public init(topSoundscapes: [SoundscapeUsageRank], layerStats: [SoundLayerUsageStat]) {
        self.topSoundscapes = topSoundscapes
        self.layerStats = layerStats
    }
}

/// 【职责说明】：按自然日分组的历史会话展示模型。
/// 【设计模式】：分组列表视图模型（Section View Data）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct SessionHistoryDayGroup: Identifiable, Sendable, Equatable {
    /// 分组日期起始时间
    public let dayStart: Date
    /// 展示标题（今天 / 昨天 / yyyy年M月d日）
    public let title: String
    /// 当日内全部会话（按开始时间倒序）
    public let sessions: [FocusSession]

    /// 唯一标识
    public var id: Date { dayStart }

    /// 【业务意图】：构建单日会话分组。
    /// 【边界条件】：数组有序传入。
    /// 【副作用】：纯值构造。
    public init(dayStart: Date, title: String, sessions: [FocusSession]) {
        self.dayStart = dayStart
        self.title = title
        self.sessions = sessions
    }
}
