import Foundation
import Observation

/// 【职责说明】：智能本地通知与提醒配置页视图模型，掌管授权引导流程、总开关、四大提醒分项策略及实时排程重算反馈。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 依赖注入（DI）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与迪米特法则(LoD)。
@MainActor
@Observable
public final class NotificationSettingsViewModel {
    private let coordinator: SmartNotificationCoordinator
    private let preferencesRepository: PreferencesRepository
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let soundscapeRepository: SoundscapeRepository

    /// 系统通知权限当前状态
    public private(set) var permissionStatus: NotificationPermissionStatus = .notDetermined
    /// 当前本地智能提醒配置
    public private(set) var config: NotificationReminderConfig
    /// 系统待触发排程条数快照
    public private(set) var pendingScheduledCount: Int = 0
    /// 供就寝提示选择搭配的声景名称列表
    public private(set) var soundscapeNames: [String] = BuiltInSoundscapeCatalog.presets.map(\.name)
    /// 短时操作轻提示
    public private(set) var toastMessage: String?

    private var toastTask: Task<Void, Never>?

    /// 【业务意图】：注入通知协调器、偏好仓储、触觉引擎与声景仓储。
    /// 【边界条件】：同步读取初始偏好配置。
    /// 【副作用】：无初始化系统弹窗。
    public init(
        coordinator: SmartNotificationCoordinator,
        preferencesRepository: PreferencesRepository,
        soundscapeRepository: SoundscapeRepository,
        sensoryFeedback: SensoryFeedbackProviding? = nil
    ) {
        self.coordinator = coordinator
        self.preferencesRepository = preferencesRepository
        self.soundscapeRepository = soundscapeRepository
        self.sensoryFeedback = sensoryFeedback
        self.config = preferencesRepository.load().resolvedNotificationConfig
    }

    /// 【业务意图】：加载实时授权状态、可搭配声景列表并同步当前队列条数。
    /// 【边界条件】：不会主动弹出权限请求。
    /// 【副作用】：更新状态属性。
    public func loadState() async {
        config = preferencesRepository.load().resolvedNotificationConfig
        permissionStatus = await coordinator.currentPermissionStatus()
        pendingScheduledCount = await coordinator.pendingCount()
        if let fetched = try? await soundscapeRepository.fetchAll(), !fetched.isEmpty {
            soundscapeNames = fetched.map(\.name)
        }
    }

    /// 【业务意图】：用户主动点击权限引导卡片按钮，请求系统通知权限并立即建档排程。
    /// 【边界条件】：若系统最终拒绝，状态迁移为 `.denied` 并引导前往系统设置。
    /// 【副作用】：触发系统权限弹窗并持久化 `isMasterEnabled`。
    public func requestSystemPermission() async {
        sensoryFeedback?.trigger(.sessionBoundary)
        let granted = await coordinator.requestAuthorizationAndSync()
        permissionStatus = await coordinator.currentPermissionStatus()
        config = preferencesRepository.load().resolvedNotificationConfig
        pendingScheduledCount = await coordinator.pendingCount()
        showToast(granted ? "已开启智能通知提醒" : "未获得通知权限，可在系统设置中随时开启")
    }

    /// 【业务意图】：切换本地通知总开关（关闭立即清空所有排程；开启时若未获授权自动发起授权引导）。
    /// 【边界条件】：总开关状态严格与权限状态保持一致。
    /// 【副作用】：写回偏好配置并重新提交通知计划。
    public func toggleMasterEnabled() async {
        sensoryFeedback?.trigger(.layerToggle)
        if !config.isMasterEnabled && permissionStatus != .authorized {
            await requestSystemPermission()
            return
        }
        config.isMasterEnabled.toggle()
        await persistAndReschedule(message: config.isMasterEnabled ? "智能通知总开关已开启" : "已暂停全部提醒")
    }

    /// 【业务意图】：更新周期性专注提醒配置。
    /// 【边界条件】：自动规范星期列表。
    /// 【副作用】：持久化并刷新系统队列。
    public func updateFocusReminder(_ updated: FocusReminderSettings) async {
        config.focusReminder = updated
        await persistAndReschedule(message: nil)
    }

    /// 【业务意图】：切换专注提醒的某一天星期开关（1=周日...7=周六）。
    /// 【边界条件】：支持全部取消或保留多日。
    /// 【副作用】：持久化并重算每周触发器。
    public func toggleFocusWeekday(_ weekday: Int) async {
        sensoryFeedback?.trigger(.dockSwitch)
        var days = config.focusReminder.weekdays
        if let idx = days.firstIndex(of: weekday) {
            days.remove(at: idx)
        } else {
            days.append(weekday)
        }
        config.focusReminder = FocusReminderSettings(
            isEnabled: config.focusReminder.isEnabled,
            time: config.focusReminder.time,
            weekdays: days,
            customMessage: config.focusReminder.customMessage
        )
        await persistAndReschedule(message: nil)
    }

    /// 【业务意图】：更新连胜保护配置。
    /// 【边界条件】：最低门槛天数为 1 天。
    /// 【副作用】：持久化并刷新系统队列。
    public func updateStreakProtection(_ updated: StreakProtectionSettings) async {
        config.streakProtection = updated
        await persistAndReschedule(message: nil)
    }

    /// 【业务意图】：更新就寝柔光提醒配置。
    /// 【边界条件】：采用 `.passive` 级别，确保不打扰入眠环境。
    /// 【副作用】：持久化并刷新系统队列。
    public func updateBedtimeCue(_ updated: BedtimeCueSettings) async {
        config.bedtimeCue = updated
        await persistAndReschedule(message: nil)
    }

    /// 【业务意图】：更新疗愈计划每日打卡提醒配置。
    /// 【边界条件】：仅在存在进行中计划时才会实际生成待发请求。
    /// 【副作用】：持久化并刷新系统队列。
    public func updateProgramReminder(_ updated: ProgramCheckInReminderSettings) async {
        config.programReminder = updated
        await persistAndReschedule(message: nil)
    }

    /// 【业务意图】：一键关闭所有分项与总开关并清空待发通知。
    /// 【边界条件】：安全幂等。
    /// 【副作用】：持久化并清空系统队列。
    public func disableAllReminders() async {
        sensoryFeedback?.trigger(.sessionBoundary)
        config.isMasterEnabled = false
        config.focusReminder.isEnabled = false
        config.streakProtection.isEnabled = false
        config.bedtimeCue.isEnabled = false
        config.programReminder.isEnabled = false
        await persistAndReschedule(message: "已静默全部本地提醒")
    }

    private func persistAndReschedule(message: String?) async {
        var prefs = preferencesRepository.load()
        prefs.notificationConfig = config
        preferencesRepository.save(prefs)
        let plans = await coordinator.refreshSchedules()
        pendingScheduledCount = plans.count
        if let message {
            showToast(message)
        }
    }

    private func showToast(_ text: String) {
        toastTask?.cancel()
        toastMessage = text
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }
}
