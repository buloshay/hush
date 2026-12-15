import Foundation

/// 【职责说明】：封装用户关键编辑操作的命令接口，为后续声景混音撤销与重做提供统一抽象。
/// 【设计模式】：命令模式（Command Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)，将操作执行与回滚逻辑内聚为独立对象。
public protocol UndoableCommand: Sendable {
    /// 面向调试或历史堆栈展示的简明中文操作摘要
    var summary: String { get }

    /// 【业务意图】：执行当前命令对应的正向状态变更。
    /// 【边界条件】：若前置条件不再满足可抛出 `HushError`。
    /// 【副作用】：变更目标领域状态或触发引擎参数更新。
    func execute() async throws

    /// 【业务意图】：回滚 `execute()` 所产生的状态变更，恢复执行前快照。
    /// 【边界条件】：仅在已执行成功后调用；若无法回滚应抛出描述性错误。
    /// 【副作用】：还原目标领域状态。
    func undo() async throws
}
