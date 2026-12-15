import Foundation

/// 【职责说明】：智能本地通知调度协调器，拉取最新偏好、历史专注会话与疗愈计划进度并驱动系统通知队列自动对齐。
/// 【设计模式】：协调器服务（Notification Sync Coordinator）。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)，全量委托纯函数 `SmartNotificationPlanner` 与抽象 `NotificationCenterScheduling`。
@MainActor
public final class SmartNotificationCoordinator {
    private let scheduler: NotificationCenterScheduling
    private let preferencesRepository: PreferencesRepository
    private let sessionRepository: FocusSessionRepository
    private let programProgressRepository: HealingProgramProgressRepository

    /// 【业务意图】：装配本地通知协调器依赖。
    /// 【边界条件】：支持单元测试注入 `NotificationCenterScheduling` 测试替身。
    /// 【副作用】：无初始化系统 I/O。
    public init(
        scheduler: NotificationCenterScheduling,
        preferencesRepository: PreferencesRepository,
        sessionRepository: FocusSessionRepository,
        programProgressRepository: HealingProgramProgressRepository
    ) {
        self.scheduler = scheduler
        self.preferencesRepository = preferencesRepository
        self.sessionRepository = sessionRepository
        self.programProgressRepository = programProgressRepository
    }

    /// 【业务意图】：注册通知分类并立即依据最新用户行为态势全量刷新系统本地通知排程。
    /// 【边界条件】：若系统尚未授权或总开关已关闭，则确保清空全部待发通知而返回空指令集。
    /// 【副作用】：修改系统通知队列。
    @discardableResult
    public func refreshSchedules(now: Date = Date()) async -> [ScheduledNotificationPlan] {
        await scheduler.registerCategories()

        let prefs = preferencesRepository.load()
        let config = prefs.resolvedNotificationConfig
        guard config.isMasterEnabled else {
            await scheduler.removeAllReminders()
            return []
        }

        let authStatus = await scheduler.authorizationStatus()
        guard authStatus == .authorized else {
            await scheduler.removeAllReminders()
            return []
        }

        let sessions = (try? await sessionRepository.fetchAll()) ?? []
        let records = (try? await programProgressRepository.fetchAll()) ?? []

        let plans = SmartNotificationPlanner.buildPlans(
            config: config,
            sessions: sessions,
            programRecords: records,
            programs: BuiltInHealingProgramCatalog.programs,
            now: now
        )

        do {
            try await scheduler.replaceScheduledReminders(with: plans)
        } catch {
            // 通知排程失败不应中断主应用流程
        }
        return plans
    }

    /// 【业务意图】：透传查询当前系统通知权限状态。
    /// 【边界条件】：无系统弹窗触发。
    /// 【副作用】：无。
    public func currentPermissionStatus() async -> NotificationPermissionStatus {
        await scheduler.authorizationStatus()
    }

    /// 【业务意图】：在用户点击权限引导按钮后向系统请求授权，获批时自动启用总开关并立即同步排程。
    /// 【边界条件】：被拒绝时不强行覆写配置，并保持安静清除状态。
    /// 【副作用】：触发系统权限弹窗并可能更新 `PreferencesRepository`。
    public func requestAuthorizationAndSync() async -> Bool {
        let granted = await scheduler.requestAuthorization()
        if granted {
            var prefs = preferencesRepository.load()
            var config = prefs.resolvedNotificationConfig
            config.isMasterEnabled = true
            prefs.notificationConfig = config
            preferencesRepository.save(prefs)
            await refreshSchedules()
        }
        return granted
    }

    /// 【业务意图】：查询当前由 Hush 挂起中的提醒条数。
    /// 【边界条件】：无外部修改。
    /// 【副作用】：只读查询。
    public func pendingCount() async -> Int {
        await scheduler.pendingReminderCount()
    }
}
