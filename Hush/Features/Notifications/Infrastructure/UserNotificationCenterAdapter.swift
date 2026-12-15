import Foundation
import UserNotifications

/// 【职责说明】：Apple 原生 `UNUserNotificationCenter` 适配器实现，落地权限查询/请求、分类注册及带精确打断级别的日历触发排程管理。
/// 【设计模式】：适配器模式（System Adapter）。
/// 【设计原则】：遵循单一职责原则(SRP)、里氏替换原则(LSP)与依赖倒置原则(DIP)。
public final class UserNotificationCenterAdapter: NotificationCenterScheduling, @unchecked Sendable {
    public init() {}

    /// 【业务意图】：注册 Hush 四大通知分类，支持系统对各分类独立管理声音与横幅策略。
    /// 【边界条件】：在测试宿主无 bundle 或模拟器限制下依然安全执行。
    /// 【副作用】：调用 `UNUserNotificationCenter.current().setNotificationCategories`。
    public func registerCategories() async {
        let categories: Set<UNNotificationCategory> = Set(
            NotificationCategoryID.allCases.map { category in
                UNNotificationCategory(
                    identifier: category.rawValue,
                    actions: [],
                    intentIdentifiers: [],
                    options: []
                )
            }
        )
        UNUserNotificationCenter.current().setNotificationCategories(categories)
    }

    /// 【业务意图】：读取当前系统级通知授权状态并收敛为跨平台域枚举。
    /// 【边界条件】：`.provisional`、`.ephemeral` 与 `.authorized` 统一视作允许投放本地提醒。
    /// 【副作用】：异步系统查询。
    public func authorizationStatus() async -> NotificationPermissionStatus {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            return .notDetermined
        case .denied:
            return .denied
        case .authorized, .provisional, .ephemeral:
            return .authorized
        @unknown default:
            return .denied
        }
    }

    /// 【业务意图】：向用户申请本地通知横幅及声音权限。
    /// 【边界条件】：出现异常时安全返回 `false`。
    /// 【副作用】：首次调用将呈现 iOS 系统权限弹窗。
    public func requestAuthorization() async -> Bool {
        do {
            let granted = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound])
            await registerCategories()
            return granted
        } catch {
            return false
        }
    }

    /// 【业务意图】：先撤销旧的 `hush.reminder.*` 通知请求，再逐条提交最新计算生成的触发计划。
    /// 【边界条件】：每条内容准确设置 `interruptionLevel` 与 `userInfo` 深链接目标。
    /// 【副作用】：变更系统通知待发队列。
    public func replaceScheduledReminders(with plans: [ScheduledNotificationPlan]) async throws {
        await removeAllReminders()
        guard !plans.isEmpty else { return }

        let center = UNUserNotificationCenter.current()
        for plan in plans {
            let content = UNMutableNotificationContent()
            content.title = plan.title
            content.body = plan.body
            content.categoryIdentifier = plan.category.rawValue
            content.userInfo = ["deepLink": plan.category.deepLinkTarget]

            switch plan.interruptionTier {
            case .passive:
                content.interruptionLevel = .passive
            case .active:
                content.sound = .default
                content.interruptionLevel = .active
            case .timeSensitive:
                content.sound = .default
                content.interruptionLevel = .timeSensitive
            }

            let trigger = UNCalendarNotificationTrigger(
                dateMatching: plan.triggerComponents,
                repeats: plan.repeats
            )
            let request = UNNotificationRequest(
                identifier: plan.id,
                content: content,
                trigger: trigger
            )
            try await center.add(request)
        }
    }

    /// 【业务意图】：仅移除前缀为 `hush.reminder.` 的待触发本地通知，保留用户系统其它扩展状态干净。
    /// 【边界条件】：安全幂等。
    /// 【副作用】：修改系统通知待发队列。
    public func removeAllReminders() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let hushIDs = pending
            .map(\.identifier)
            .filter { $0.hasPrefix(ScheduledNotificationPlan.identifierPrefix) }
        guard !hushIDs.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: hushIDs)
    }

    /// 【业务意图】：统计当前在系统内待触发的 Hush 智能提醒条数。
    /// 【边界条件】：仅统计 `hush.reminder.` 前缀条目。
    /// 【副作用】：只读查询。
    public func pendingReminderCount() async -> Int {
        let pending = await UNUserNotificationCenter.current().pendingNotificationRequests()
        return pending.filter { $0.identifier.hasPrefix(ScheduledNotificationPlan.identifierPrefix) }.count
    }
}
