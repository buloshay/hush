import Foundation

/// 【职责说明】：描述系统通知授权状态（独立于 UIKit / UserNotifications 暴露给领域及视图层）。
/// 【设计模式】：权限状态枚举（Authorization Status Enum）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与单一职责原则(SRP)。
public enum NotificationPermissionStatus: String, Equatable, Sendable {
    /// 尚未请求过系统通知弹窗
    case notDetermined
    /// 用户已在系统设置关闭通知权限
    case denied
    /// 已获准通知（含完整授权与临时静默授权）
    case authorized
}

/// 【职责说明】：声明 Hush 本地通知业务分类，用于注册系统交互行为及分类展示管理。
/// 【设计模式】：分类枚举（Notification Category Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum NotificationCategoryID: String, CaseIterable, Codable, Sendable {
    case focusReminder = "HUSH_CAT_FOCUS"
    case streakProtection = "HUSH_CAT_STREAK"
    case bedtimeCue = "HUSH_CAT_BEDTIME"
    case programCheckIn = "HUSH_CAT_PROGRAM"

    /// 供深链接回调的默认目标标识
    public var deepLinkTarget: String {
        switch self {
        case .focusReminder, .programCheckIn:
            return "hush://focus"
        case .streakProtection:
            return "hush://focus"
        case .bedtimeCue:
            return "hush://sleep"
        }
    }
}

/// 【职责说明】：声明本地通知的 iOS 系统打断级别，确保睡前温柔提醒绝不打断睡眠，连胜防断准确浮现。
/// 【设计模式】：打断策略枚举（Interruption Tier Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与最小打扰体验准则。
public enum NotificationInterruptionTier: String, Codable, Equatable, Sendable {
    /// 静默入驻通知中心与锁屏，不点亮熄屏且不响铃（用于睡前降噪提示）
    case passive
    /// 标准通知提醒（专注与疗愈计划打卡）
    case active
    /// 时效敏感提醒（仅当日未专注且连胜即将中断的兜底提醒使用）
    case timeSensitive
}

/// 【职责说明】：描述一条经过纯函数规划生成的具体本地通知调度指令。
/// 【设计模式】：不可变调度规格 DTO（Scheduled Notification Specification）。
/// 【设计原则】：遵循单一职责原则(SRP)与可测试性原则。
public struct ScheduledNotificationPlan: Identifiable, Equatable, Sendable {
    /// 以 `hush.reminder.` 开头的可追踪唯一标识符
    public let id: String
    /// 所属业务分类
    public let category: NotificationCategoryID
    /// 通知主标题
    public let title: String
    /// 通知正文
    public let body: String
    /// 触发日历成分（支持按 weekday 周期、每日固定时刻或精确单日防断触发）
    public let triggerComponents: DateComponents
    /// 是否按日历组件周期重复
    public let repeats: Bool
    /// iOS 打断优先级
    public let interruptionTier: NotificationInterruptionTier

    /// Hush 管理的统一通知 ID 前缀（取消/清理时严禁误删非本模块通知）
    public static let identifierPrefix = "hush.reminder."

    public init(
        id: String,
        category: NotificationCategoryID,
        title: String,
        body: String,
        triggerComponents: DateComponents,
        repeats: Bool,
        interruptionTier: NotificationInterruptionTier
    ) {
        self.id = id
        self.category = category
        self.title = title
        self.body = body
        self.triggerComponents = triggerComponents
        self.repeats = repeats
        self.interruptionTier = interruptionTier
    }
}

/// 【职责说明】：定义系统通知中心调度适配器契约，隔离领域协调器与 `UNUserNotificationCenter` 具体框架实现。
/// 【设计模式】：适配器协议抽象（Notification Scheduler Port）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与接口隔离原则(ISP)。
public protocol NotificationCenterScheduling: Sendable {
    /// 【业务意图】：向系统注册全部 Hush 通知类别与快捷操作。
    /// 【边界条件】：幂等重复调用安全。
    /// 【副作用】：向 `UNUserNotificationCenter` 注册分类定义。
    func registerCategories() async

    /// 【业务意图】：查询当前系统通知授权状态。
    /// 【边界条件】：纯异步查询，不弹出授权对话框。
    /// 【副作用】：无。
    func authorizationStatus() async -> NotificationPermissionStatus

    /// 【业务意图】：主动向系统请求通知权限弹窗（仅由用户显式按钮触发）。
    /// 【边界条件】：在测试环境可由桩对象直接返回预设授权布尔值。
    /// 【副作用】：系统弹出权限请求面板。
    func requestAuthorization() async -> Bool

    /// 【业务意图】：清理所有由 Hush 智能提醒模块创建的旧排程，并提交最新全量计划。
    /// 【边界条件】：仅移除带 `ScheduledNotificationPlan.identifierPrefix` 前缀的挂起通知，不触碰外部状态。
    /// 【副作用】：刷新系统挂起通知队列。
    func replaceScheduledReminders(with plans: [ScheduledNotificationPlan]) async throws

    /// 【业务意图】：清空全部 Hush 智能提醒挂起通知。
    /// 【边界条件】：安全幂等。
    /// 【副作用】：移除对应待发通知。
    func removeAllReminders() async

    /// 【业务意图】：查询当前已挂起的 Hush 提醒标识数量，供 UI 实况展示。
    /// 【边界条件】：仅统计 `hush.reminder.*` 前缀通知。
    /// 【副作用】：只读查询。
    func pendingReminderCount() async -> Int
}
