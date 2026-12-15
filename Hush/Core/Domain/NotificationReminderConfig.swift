import Foundation

/// 【职责说明】：描述一天中的时分时刻（24 小时制），供本地提醒调度精确计算下一次触发日历成分。
/// 【设计模式】：不可变值对象（Time-of-Day Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)与数值边界不变式原则。
public struct ReminderTimeOfDay: Codable, Equatable, Hashable, Sendable {
    /// 小时（0 ~ 23）
    public var hour: Int
    /// 分钟（0 ~ 59）
    public var minute: Int

    /// 【业务意图】：构建经合法时分钳位的每日提醒时间。
    /// 【边界条件】：小时钳位到 `0...23`，分钟钳位到 `0...59`。
    /// 【副作用】：纯值构造，无副作用。
    public init(hour: Int, minute: Int) {
        self.hour = min(max(0, hour), 23)
        self.minute = min(max(0, minute), 59)
    }

    /// 【业务意图】：格式化为等宽两位 `HH:mm` 文本，供界面卡片与无障碍播报使用。
    /// 【边界条件】：补齐前导零。
    /// 【副作用】：纯计算。
    public var formattedHHMM: String {
        String(format: "%02d:%02d", hour, minute)
    }
}

/// 【职责说明】：专注节律提醒配置（支持自定义触发时刻、周几频率及个性文案）。
/// 【设计模式】：领域配置值对象（Configuration Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)与向后兼容演化原则。
public struct FocusReminderSettings: Codable, Equatable, Hashable, Sendable {
    /// 是否开启周期性专注提醒
    public var isEnabled: Bool
    /// 提醒时分
    public var time: ReminderTimeOfDay
    /// 生效星期（`Calendar.weekday` 语义：1=周日, 2=周一 ... 7=周六），默认工作日 `[2, 3, 4, 5, 6]`
    public var weekdays: [Int]
    /// 用户自定义提醒文案
    public var customMessage: String

    /// 默认工作日晨间专注提醒模板
    public static let `default` = FocusReminderSettings(
        isEnabled: false,
        time: ReminderTimeOfDay(hour: 9, minute: 30),
        weekdays: [2, 3, 4, 5, 6],
        customMessage: "此刻的噪音不妨先关掉，来一轮属于自己的专注深潜。"
    )

    /// 【业务意图】：构造并归一化专注提醒配置。
    /// 【边界条件】：过滤并升序去重 `1...7` 以外的非法星期；空白文案自动回落温和默认引导语。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        isEnabled: Bool = false,
        time: ReminderTimeOfDay = ReminderTimeOfDay(hour: 9, minute: 30),
        weekdays: [Int] = [2, 3, 4, 5, 6],
        customMessage: String = "此刻的噪音不妨先关掉，来一轮属于自己的专注深潜。"
    ) {
        self.isEnabled = isEnabled
        self.time = time
        let valid = Array(Set(weekdays.filter { (1...7).contains($0) })).sorted()
        self.weekdays = valid
        let trimmed = customMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        self.customMessage = trimmed.isEmpty
            ? "此刻的噪音不妨先关掉，来一轮属于自己的专注深潜。"
            : trimmed
    }
}

/// 【职责说明】：连胜保护提醒配置——仅当已有连胜天数且当日尚无已完成专注时在晚间柔和提醒，避免连胜中断。
/// 【设计模式】：领域配置值对象（Configuration Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct StreakProtectionSettings: Codable, Equatable, Hashable, Sendable {
    /// 是否开启连胜防断提醒
    public var isEnabled: Bool
    /// 当日兜底检查及触发时刻
    public var time: ReminderTimeOfDay
    /// 触发连胜保护所需的最小连胜天数门槛（至少 1 天）
    public var minimumStreakDays: Int

    /// 默认连胜保护模板（每晚 20:30，门槛 >= 1 天）
    public static let `default` = StreakProtectionSettings(
        isEnabled: true,
        time: ReminderTimeOfDay(hour: 20, minute: 30),
        minimumStreakDays: 1
    )

    /// 【业务意图】：构造连胜保护设置。
    /// 【边界条件】：门槛天数限制在 `1...365`。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        isEnabled: Bool = true,
        time: ReminderTimeOfDay = ReminderTimeOfDay(hour: 20, minute: 30),
        minimumStreakDays: Int = 1
    ) {
        self.isEnabled = isEnabled
        self.time = time
        self.minimumStreakDays = min(max(1, minimumStreakDays), 365)
    }
}

/// 【职责说明】：就寝前柔光声景降噪提示配置（采用 `.passive` 被动打断级别，不喧宾夺主）。
/// 【设计模式】：领域配置值对象（Configuration Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct BedtimeCueSettings: Codable, Equatable, Hashable, Sendable {
    /// 是否开启每日睡前温柔过渡提醒
    public var isEnabled: Bool
    /// 就寝预备提醒时刻
    public var time: ReminderTimeOfDay
    /// 提醒文案中推荐搭配的声景名称
    public var suggestedSoundscapeName: String

    /// 默认就寝柔光提示（22:45）
    public static let `default` = BedtimeCueSettings(
        isEnabled: false,
        time: ReminderTimeOfDay(hour: 22, minute: 45),
        suggestedSoundscapeName: "深林雨夜"
    )

    /// 【业务意图】：构造就寝柔和提醒配置。
    /// 【边界条件】：空声景名回退 `"深林雨夜"`。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        isEnabled: Bool = false,
        time: ReminderTimeOfDay = ReminderTimeOfDay(hour: 22, minute: 45),
        suggestedSoundscapeName: String = "深林雨夜"
    ) {
        self.isEnabled = isEnabled
        self.time = time
        let trimmed = suggestedSoundscapeName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.suggestedSoundscapeName = trimmed.isEmpty ? "深林雨夜" : trimmed
    }
}

/// 【职责说明】：声景疗愈计划每日打卡提醒配置，仅在存在进行中且尚未全通关的疗愈计划时调度。
/// 【设计模式】：领域配置值对象（Configuration Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct ProgramCheckInReminderSettings: Codable, Equatable, Hashable, Sendable {
    /// 是否开启每日疗愈计划打卡提醒
    public var isEnabled: Bool
    /// 每日提醒时刻
    public var time: ReminderTimeOfDay

    /// 默认疗愈计划打卡提醒（19:30）
    public static let `default` = ProgramCheckInReminderSettings(
        isEnabled: true,
        time: ReminderTimeOfDay(hour: 19, minute: 30)
    )

    /// 【业务意图】：构造疗愈计划每日提醒配置。
    /// 【边界条件】：时分自动校验。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        isEnabled: Bool = true,
        time: ReminderTimeOfDay = ReminderTimeOfDay(hour: 19, minute: 30)
    ) {
        self.isEnabled = isEnabled
        self.time = time
    }
}

/// 【职责说明】：全量智能本地通知聚合配置，包含总开关与四大场景独立策略配置，全部可按需关闭。
/// 【设计模式】：聚合配置值对象（Notification Aggregate Preferences）。
/// 【设计原则】：遵循单一职责原则(SRP)与隐私最小打扰原则（总开关默认关闭，待用户显式开启授权）。
public struct NotificationReminderConfig: Codable, Equatable, Hashable, Sendable {
    /// 本地通知总开关（关闭时自动清空全部已排程通知）
    public var isMasterEnabled: Bool
    /// 周期性专注提醒配置
    public var focusReminder: FocusReminderSettings
    /// 连胜保护提醒配置
    public var streakProtection: StreakProtectionSettings
    /// 就寝柔光提醒配置
    public var bedtimeCue: BedtimeCueSettings
    /// 疗愈计划每日打卡提醒配置
    public var programReminder: ProgramCheckInReminderSettings

    /// 默认智能提醒配置（总开关关闭，各分支预设安全参数待用）
    public static let `default` = NotificationReminderConfig(
        isMasterEnabled: false,
        focusReminder: .default,
        streakProtection: .default,
        bedtimeCue: .default,
        programReminder: .default
    )

    /// 【业务意图】：构造完整的智能通知策略集合。
    /// 【边界条件】：所有子项均有合法默认值，支持旧版配置逐项兼容解码。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        isMasterEnabled: Bool = false,
        focusReminder: FocusReminderSettings = .default,
        streakProtection: StreakProtectionSettings = .default,
        bedtimeCue: BedtimeCueSettings = .default,
        programReminder: ProgramCheckInReminderSettings = .default
    ) {
        self.isMasterEnabled = isMasterEnabled
        self.focusReminder = focusReminder
        self.streakProtection = streakProtection
        self.bedtimeCue = bedtimeCue
        self.programReminder = programReminder
    }
}
