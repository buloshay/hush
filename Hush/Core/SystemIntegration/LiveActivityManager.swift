import Foundation
#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
import ActivityKit
#endif

/// 【职责说明】：实时活动运行模式枚举，区分专注计时与助眠陪伴两类灵动岛外观。
/// 【设计模式】：模式枚举（Mode Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum LiveActivityMode: String, Sendable, Equatable {
    /// 番茄专注模式
    case focus
    /// 助眠伴眠定时模式
    case sleep
}

/// 【职责说明】：抽象 ActivityKit 实时活动与灵动岛生命周期管理契约，方便单元测试替换 Spy 替身。
/// 【设计模式】：适配器/门面抽象（Adapter / Facade）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与里氏替换原则(LSP)，系统不支持实时活动时必须安全静默降级。
public protocol LiveActivityManaging: Sendable {
    /// 【业务意图】：发起一条新的锁屏与灵动岛实时活动；若已有同类旧活动则先优雅结束再创建。
    /// 【边界条件】：`remainingSeconds` 与 `totalSeconds` 最小为 1；系统关闭 Live Activity 权限时安全忽略。
    /// 【副作用】：向系统 ActivityKit 注册实时活动实例。
    func startActivity(
        mode: LiveActivityMode,
        phaseLabel: String,
        soundscapeName: String,
        remainingSeconds: Int,
        totalSeconds: Int
    ) async

    /// 【业务意图】：更新当前活跃实时活动的阶段文案、暂停状态、剩余秒数或完成标记。
    /// 【边界条件】：无活跃实例时安全空操作。
    /// 【副作用】：推送最新 `ContentState` 到系统锁屏与灵动岛。
    func updateActivity(
        phaseLabel: String,
        soundscapeName: String,
        isPaused: Bool,
        isCompleted: Bool,
        remainingSeconds: Int,
        totalSeconds: Int
    ) async

    /// 【业务意图】：在专注完成、定时结束或手动取消时优雅结束并收尾实时活动。
    /// 【边界条件】：`dismissalDelaySeconds <= 0` 时立即从锁屏移除；完成后可停留数秒展示完成徽章。
    /// 【副作用】：终止系统实时活动并清理内部句柄。
    func endActivity(
        finalPhaseLabel: String,
        soundscapeName: String,
        isCompleted: Bool,
        dismissalDelaySeconds: Double
    ) async
}

/// 【职责说明】：基于 Apple `ActivityKit` 的系统级实时活动与灵动岛控制器实现。
/// 【设计模式】：Actor 状态管理器（Actor Lifecycle Manager）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 严格并发隔离原则。
public actor SystemLiveActivityManager: LiveActivityManaging {
    #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
    /// 【职责说明】：包装系统 `Activity` 句柄，满足 Swift 6 Actor 隔离安全传递。
    /// 【设计模式】：不透明句柄包装盒（Handle Box）。
    /// 【设计原则】：遵循 Swift 6 并发安全边界要求。
    private struct ActivityBox: @unchecked Sendable {
        let activity: Activity<HushSessionActivityAttributes>
    }

    private var currentBox: ActivityBox?
    #endif
    private var lastTotalSeconds: Int = 1

    /// 【业务意图】：初始化系统实时活动管理器。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：清理旧活动并创建新的锁屏/灵动岛实时活动卡片。
    /// 【边界条件】：仅在设备允许 `areActivitiesEnabled` 时发起请求；捕获所有权限或模拟环境错误。
    /// 【副作用】：展示灵动岛胶囊与锁屏横幅。
    public func startActivity(
        mode: LiveActivityMode,
        phaseLabel: String,
        soundscapeName: String,
        remainingSeconds: Int,
        totalSeconds: Int
    ) async {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        let safeTotal = max(1, totalSeconds)
        let safeRemaining = max(1, remainingSeconds)
        lastTotalSeconds = safeTotal

        await endAllExistingSilently()

        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let now = Date()
        let attributes = HushSessionActivityAttributes(modeKind: mode.rawValue, startedAt: now)
        let state = HushSessionActivityAttributes.ContentState(
            phaseLabel: phaseLabel,
            soundscapeName: soundscapeName,
            isPaused: false,
            isCompleted: false,
            targetEndDate: now.addingTimeInterval(TimeInterval(safeRemaining)),
            remainingSeconds: safeRemaining,
            totalSeconds: safeTotal
        )
        let content = ActivityContent(state: state, staleDate: now.addingTimeInterval(TimeInterval(safeRemaining + 120)))

        do {
            let activity = try Activity.request(attributes: attributes, content: content, pushType: nil)
            currentBox = ActivityBox(activity: activity)
        } catch {
            currentBox = nil
        }
        #endif
    }

    /// 【业务意图】：刷新实时活动中的倒计时锚点、暂停态或阶段标题。
    /// 【边界条件】：暂停时将 `targetEndDate` 固定在当前时刻避免系统继续自动减秒。
    /// 【副作用】：刷新系统实时活动内容。
    public func updateActivity(
        phaseLabel: String,
        soundscapeName: String,
        isPaused: Bool,
        isCompleted: Bool,
        remainingSeconds: Int,
        totalSeconds: Int
    ) async {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        guard let box = currentBox else { return }
        let safeTotal = max(1, totalSeconds)
        let safeRemaining = max(0, remainingSeconds)
        lastTotalSeconds = safeTotal

        let now = Date()
        let targetEnd = isPaused || isCompleted
            ? now
            : now.addingTimeInterval(TimeInterval(safeRemaining))

        let state = HushSessionActivityAttributes.ContentState(
            phaseLabel: phaseLabel,
            soundscapeName: soundscapeName,
            isPaused: isPaused,
            isCompleted: isCompleted,
            targetEndDate: targetEnd,
            remainingSeconds: safeRemaining,
            totalSeconds: safeTotal
        )
        let content = ActivityContent(state: state, staleDate: nil)
        await box.activity.update(content)
        #endif
    }

    /// 【业务意图】：优雅结束实时活动，支持完成后短暂停留提示或立即消除。
    /// 【边界条件】：无活跃活动时幂等返回。
    /// 【副作用】：结束 `ActivityKit` 会话并置空本地引用。
    public func endActivity(
        finalPhaseLabel: String,
        soundscapeName: String,
        isCompleted: Bool,
        dismissalDelaySeconds: Double
    ) async {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        guard let box = currentBox else { return }
        currentBox = nil

        let now = Date()
        let finalState = HushSessionActivityAttributes.ContentState(
            phaseLabel: finalPhaseLabel,
            soundscapeName: soundscapeName,
            isPaused: false,
            isCompleted: isCompleted,
            targetEndDate: now,
            remainingSeconds: 0,
            totalSeconds: lastTotalSeconds
        )
        let content = ActivityContent(state: finalState, staleDate: nil)
        let policy: ActivityUIDismissalPolicy = dismissalDelaySeconds > 0
            ? .after(now.addingTimeInterval(dismissalDelaySeconds))
            : .immediate

        await box.activity.end(content, dismissalPolicy: policy)
        #endif
    }

    #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
    /// 【业务意图】：清理本应用残留的旧实时活动，防止多条冗余横幅堆叠。
    /// 【边界条件】：安全静默遍历。
    /// 【副作用】：结束既有系统实时活动。
    private func endAllExistingSilently() async {
        currentBox = nil
        for existing in Activity<HushSessionActivityAttributes>.activities {
            await existing.end(nil, dismissalPolicy: .immediate)
        }
    }
    #endif
}
