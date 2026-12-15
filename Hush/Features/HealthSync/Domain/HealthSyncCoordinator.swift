import Foundation
import Observation
#if canImport(UIKit)
import UIKit
#endif

/// 【职责说明】：统筹 Apple 健康授权引导、正念/卧床会话自动异步写库、当月读数回显与拒权优雅降级的全局协调器。
/// 【设计模式】：观察者模式（Observer on `focusSessionCompleted`）+ 外观调度器（Coordinator）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与高可用降级原则。
@MainActor
@Observable
public final class HealthSyncCoordinator {
    private let client: HealthKitClientProtocol
    private let sessionRepository: FocusSessionRepository
    private let preferencesRepository: PreferencesRepository
    private let eventSubscribing: DomainEventSubscribing?
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let calendar: Calendar

    /// 当前设备 HealthKit 授权状态
    public private(set) var authorizationState: HealthAuthorizationState = .notDetermined
    /// 用户主动开启的同步开关
    public private(set) var isSyncEnabled: Bool
    /// 当月 Apple 健康正念与入眠回显汇总
    public private(set) var monthlySummary: HealthMonthlySummary = .empty
    /// 累计已成功同步的样本计数（便于 UI 状态显示与单元测试断言）
    public private(set) var syncedSessionCount: Int = 0
    /// 是否正在执行权限弹窗或查询刷新
    public private(set) var isWorking: Bool = false

    private var eventTask: Task<Void, Never>?
    private var hasBootstrapped: Bool = false

    /// 【业务意图】：注入健康端适配器、本地会话仓储、偏好仓储与事件总线完成协调器装配。
    /// 【边界条件】：未授予权限或硬件不支持时均保持静默不打扰本地专注流程。
    /// 【副作用】：初始化读取 `AppPreferences.healthSyncEnabled`。
    public init(
        client: HealthKitClientProtocol,
        sessionRepository: FocusSessionRepository,
        preferencesRepository: PreferencesRepository,
        eventSubscribing: DomainEventSubscribing? = nil,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        calendar: Calendar = .current
    ) {
        self.client = client
        self.sessionRepository = sessionRepository
        self.preferencesRepository = preferencesRepository
        self.eventSubscribing = eventSubscribing
        self.sensoryFeedback = sensoryFeedback
        self.calendar = calendar
        self.isSyncEnabled = preferencesRepository.load().healthSyncEnabled
    }

    /// 【业务意图】：冷启动检查授权状态、在已授权状态下自动拉取本月汇总，并订阅跨模块会话完成事件实现静默写入。
    /// 【边界条件】：幂等保证仅启动一次订阅协程；设备不支持时置为 `.unavailable` 且安全停用自动写入。
    /// 【副作用】：更新状态并在需要时读取月度汇总及监听事件总线。
    public func bootstrap() async {
        guard !hasBootstrapped else { return }
        hasBootstrapped = true

        guard client.isHealthDataAvailable() else {
            authorizationState = .unavailable
            return
        }

        authorizationState = await client.currentAuthorizationState()
        if authorizationState == .authorized && isSyncEnabled {
            await refreshMonthlySummary()
        }

        guard let eventSubscribing else { return }
        eventTask = Task { [weak self] in
            guard let self else { return }
            let stream = await eventSubscribing.events()
            for await event in stream {
                guard !Task.isCancelled else { break }
                if case .focusSessionCompleted(let sessionID) = event {
                    await self.handleSessionCompleted(id: sessionID)
                }
            }
        }
    }

    /// 【业务意图】：引导用户授予 Apple 健康读写权限，并在授权成功时开启同步开关且立即回显当月正念数据。
    /// 【边界条件】：用户拒绝或设备不支持时平稳迁移为 `.denied`/`.unavailable`，同步回落 `false`，绝不报错中断使用。
    /// 【副作用】：调用系统 HealthKit 授权对话框、更新偏好落盘及拉取月度汇总。
    @discardableResult
    public func requestAuthorizationAndEnable() async -> HealthAuthorizationState {
        guard client.isHealthDataAvailable() else {
            authorizationState = .unavailable
            persistSyncEnabled(false)
            return .unavailable
        }

        isWorking = true
        defer { isWorking = false }

        let nextState = await client.requestAuthorization()
        authorizationState = nextState

        if nextState == .authorized {
            persistSyncEnabled(true)
            sensoryFeedback?.trigger(.sessionBoundary)
            await refreshMonthlySummary()
        } else {
            persistSyncEnabled(false)
        }
        return nextState
    }

    /// 【业务意图】：手工开关同步设置；若开启时尚未授权则触发授权流程。
    /// 【边界条件】：关闭同步仅停用写入而不清空已有本地历史或健康数据。
    /// 【副作用】：更新偏好持久化并在需要时拉取权限。
    public func setSyncEnabled(_ enabled: Bool) async {
        if enabled {
            if authorizationState == .authorized {
                persistSyncEnabled(true)
                sensoryFeedback?.trigger(.layerToggle)
                await refreshMonthlySummary()
            } else {
                _ = await requestAuthorizationAndEnable()
            }
        } else {
            persistSyncEnabled(false)
            sensoryFeedback?.trigger(.layerToggle)
        }
    }

    /// 【业务意图】：主动向 Apple 健康写入单条符合有效时长规则的会话数据。
    /// 【边界条件】：未开启同步、未获授权、或会话不足 60 秒时安全静默跳过并返回 `false`。
    /// 【副作用】：向 `HealthKitClientProtocol` 写入样本并刷新本月汇总及计数器。
    @discardableResult
    public func syncSession(_ session: FocusSession, referenceDate: Date = Date()) async -> Bool {
        guard isSyncEnabled,
              authorizationState == .authorized,
              client.isHealthDataAvailable(),
              let descriptor = HealthSessionMapper.map(session: session) else {
            return false
        }

        do {
            try await client.saveSample(descriptor)
            syncedSessionCount += 1
            await refreshMonthlySummary(referenceDate: referenceDate)
            return true
        } catch {
            // 写入失败时静默降级，不阻断主计时归档流程
            return false
        }
    }

    /// 【业务意图】：刷新当月 Apple 健康正念分钟与卧床时间汇总。
    /// 【边界条件】：未授权时安全回落 `.empty` 而不抛异常。
    /// 【副作用】：更新 `monthlySummary`。
    public func refreshMonthlySummary(referenceDate: Date = Date()) async {
        guard client.isHealthDataAvailable(), authorizationState == .authorized else {
            return
        }
        if let loaded = try? await client.fetchMonthlySummary(referenceDate: referenceDate, calendar: calendar) {
            monthlySummary = loaded
        }
    }

    /// 【业务意图】：直达系统「健康」App 查看 Hush 写入的完整正念分钟与睡眠记录。
    /// 【边界条件】：通过 `UIApplication.shared.open(x-apple-health://)` 调度，模拟器不支持时不崩。
    /// 【副作用】：切换前台至系统健康应用。
    public func openAppleHealthApp() {
        #if canImport(UIKit)
        guard let url = URL(string: "x-apple-health://") else { return }
        UIApplication.shared.open(url)
        #endif
    }

    // MARK: - 内部处理

    private func handleSessionCompleted(id: UUID) async {
        guard isSyncEnabled, authorizationState == .authorized else { return }
        guard let sessions = try? await sessionRepository.fetchAll(),
              let matched = sessions.first(where: { $0.id == id }) else {
            return
        }
        _ = await syncSession(matched)
    }

    private func persistSyncEnabled(_ enabled: Bool) {
        isSyncEnabled = enabled
        var prefs = preferencesRepository.load()
        prefs.healthSyncEnabled = enabled
        preferencesRepository.save(prefs)
    }
}
