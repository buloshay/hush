import Foundation

/// 【职责说明】：主进程与 `LiveActivityIntent` / `AppIntent` 之间的异步命令调度桥接器，支持实时内存直达与冷启动挂起队列降级。
/// 【设计模式】：中介者模式（Mediator）+ 命令调度器（Command Dispatcher）。
/// 【设计原则】：遵循迪米特法则(LoD)与 Swift 6 Actor 并发隔离原则。
public actor HushExtensionCommandBridge {
    /// 全局共享调度桥接器实例
    public static let shared = HushExtensionCommandBridge()

    private var handler: (@Sendable (SharedExtensionCommand) async -> Void)?

    /// 【业务意图】：初始化命令桥接器。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：在主 App 根容器启动后注册命令处理器，用于实时响应灵动岛按钮与 Siri 指令。
    /// 【边界条件】：后注册的处理器会替换旧引用。
    /// 【副作用】：更新内部处理器闭包。
    public func registerHandler(_ handler: @escaping @Sendable (SharedExtensionCommand) async -> Void) {
        self.handler = handler
    }

    /// 【业务意图】：执行来自系统扩展或 Siri 的交互命令；若主容器尚未初始化，则将命令写入 App Group 队列待拉起后补执。
    /// 【边界条件】：保证无论应用处于前台、后台或冷启动拉起过程都不会丢失指令。
    /// 【副作用】：直接调用主处理器或写入共享命令队列。
    public func dispatch(
        _ command: SharedExtensionCommand,
        fallbackStore: SharedDataStoring = AppGroupSharedStore.shared
    ) async {
        if let handler {
            await handler(command)
        } else {
            fallbackStore.enqueueCommand(command)
        }
    }
}
