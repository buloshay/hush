import Foundation
#if canImport(AppIntents) && !targetEnvironment(macCatalyst)
import AppIntents

/// 【职责说明】：灵动岛与锁屏实时活动上的「暂停 / 继续」交互意图，直接桥接回主应用的计时器与音频引擎。
/// 【设计模式】：命令模式（Command Pattern via LiveActivityIntent）。
/// 【设计原则】：遵循单一职责原则(SRP)与最小依赖原则，使扩展 Target 无需耦合主应用业务逻辑。
public struct ToggleHushSessionPauseIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "暂停或继续专注"
    public static let description = IntentDescription("暂停或继续正在运行的 Hush · 声屿专注计时与声景播放。")

    /// 【业务意图】：初始化无参 Intent 实例（AppIntents 框架必需）。
    /// 【边界条件】：无外部参数。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：向主进程命令桥接器投递暂停/继续指令。
    /// 【边界条件】：若主容器尚在启动，安全降级写入 App Group 挂起队列。
    /// 【副作用】：驱动专注状态机与音频引擎暂停或恢复。
    public func perform() async throws -> some IntentResult {
        await HushExtensionCommandBridge.shared.dispatch(.togglePauseResume)
        return .result()
    }
}

/// 【职责说明】：灵动岛与锁屏实时活动上的「停止」交互意图，用于优雅结束当前专注或伴眠定时并收声停机。
/// 【设计模式】：命令模式（Command Pattern via LiveActivityIntent）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct StopHushSessionIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "停止当前计时"
    public static let description = IntentDescription("停止当前正在进行的专注或睡眠定时并关闭声景播放。")

    /// 【业务意图】：初始化无参 Intent 实例。
    /// 【边界条件】：无外部参数。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：向主进程命令桥接器投递停止当前会话指令。
    /// 【边界条件】：支持专注模式（记录终止会话）与伴眠模式（取消定时并停机）。
    /// 【副作用】：停止音频引擎并收尾实时活动。
    public func perform() async throws -> some IntentResult {
        await HushExtensionCommandBridge.shared.dispatch(.stopActiveSession)
        return .result()
    }
}
#endif
