import Foundation
import Observation

/// 【职责说明】：全局命令调度中介者，负责接收来自菜单栏（`HushAppCommands`）、键盘快捷键及速查面板的指令并统一路由到活跃工作区处理器。
/// 【设计模式】：命令调度器 + 中介者模式（Command Dispatcher Mediator）。
/// 【设计原则】：遵循迪米特法则(LoD)与依赖倒置原则(DIP)，入口场景不需要直接持有混音台或计时器 ViewModel。
@MainActor
@Observable
public final class HushCommandDispatcher {
    private var handler: (@MainActor (HushAppCommand) async -> Void)?
    private var macActionHandler: (@MainActor (MacMenuAction) async -> Void)?

    /// 最近一次成功分发执行的命令（用于 UI 遥测指示与单测验证）
    public private(set) var lastDispatchedCommand: HushAppCommand?
    /// 最近一次成功分发执行的 Mac 专属菜单级联动作
    public private(set) var lastDispatchedMacAction: MacMenuAction?
    /// 累计已分发的命令次数
    public private(set) var dispatchCount: Int = 0
    /// 累计已分发的 Mac 菜单动作次数
    public private(set) var macActionDispatchCount: Int = 0
    /// 当文本输入框取得焦点时抑制单键冲突（保留显式 `⌘` 组合命令）
    public var isTextInputFocused: Bool = false

    public init() {}

    /// 【业务意图】：由根视图注册中央异步命令处理闭包。
    /// 【边界条件】：后注册处理器覆盖前一次绑定以支持视图重挂载或测试替换。
    /// 【副作用】：保存主线程异步处理回调。
    public func registerHandler(_ handler: @escaping @MainActor (HushAppCommand) async -> Void) {
        self.handler = handler
    }

    /// 【业务意图】：注册 macOS 菜单栏扩展级联动作处理器（如切声景、切声层、开新窗口、导入导出与帮助指南）。
    /// 【边界条件】：后注册处理器安全覆盖前次绑定。
    /// 【副作用】：保存异步回调引用。
    public func registerMacActionHandler(_ handler: @escaping @MainActor (MacMenuAction) async -> Void) {
        self.macActionHandler = handler
    }

    /// 【业务意图】：清除已注册的命令处理器（多用于单元测试夹具释放）。
    /// 【边界条件】：幂等。
    /// 【副作用】：置空处理器闭包。
    public func clearHandler() {
        self.handler = nil
        self.macActionHandler = nil
    }

    /// 【业务意图】：派发一条应用级命令至中央处理器并记录遥测流水。
    /// 【边界条件】：尚未注册处理器时安全返回 `false`；带文本输入保护时不丢弃 `⌘` 系统修饰热键。
    /// 【副作用】：更新 `lastDispatchedCommand` 与 `dispatchCount`，执行关联业务动作。
    @discardableResult
    public func dispatch(_ command: HushAppCommand) async -> Bool {
        guard let handler else {
            return false
        }
        lastDispatchedCommand = command
        dispatchCount += 1
        await handler(command)
        return true
    }

    /// 【业务意图】：派发一条 macOS 原生菜单栏专属动作至活跃根视图处理器。
    /// 【边界条件】：未注册处理器时返回 `false`。
    /// 【副作用】：更新 `lastDispatchedMacAction` 与计数并执行对应回调。
    @discardableResult
    public func dispatchMacAction(_ action: MacMenuAction) async -> Bool {
        guard let macActionHandler else {
            return false
        }
        lastDispatchedMacAction = action
        macActionDispatchCount += 1
        await macActionHandler(action)
        return true
    }
}
