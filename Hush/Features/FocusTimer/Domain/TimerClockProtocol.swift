import Foundation

/// 【职责说明】：抽象计时器时间源与步进休眠原语，隔离真实系统时钟以便单元测试实现毫秒级确定性验证。
/// 【设计模式】：策略/适配器抽象（Time Source Abstraction）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与里氏替换原则(LSP)。
public protocol TimerClockProtocol: Sendable {
    /// 【业务意图】：获取当前时间点，用于精准计算真实经过秒数及记录会话起止时间。
    /// 【边界条件】：始终返回合法 `Date`。
    /// 【副作用】：纯读取时间，无副作用。
    func now() -> Date

    /// 【业务意图】：异步等待指定的秒数间隔（支持任务取消抛出 `CancellationError`）。
    /// 【边界条件】：任务被取消时必须尽快响应并退出休眠。
    /// 【副作用】：挂起当前异步任务。
    func sleep(seconds: Double) async throws
}

/// 【职责说明】：生产环境系统时钟实现，基于 Swift Concurrency `Task.sleep` 与 `Date()`。
/// 【设计模式】：具体时间策略（Concrete Clock Strategy）。
/// 【设计原则】：遵循单一职责原则(SRP)与里氏替换原则(LSP)。
public struct SystemTimerClock: TimerClockProtocol {
    /// 【业务意图】：初始化生产系统时钟。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：返回当前壁钟时间。
    /// 【边界条件】：无限制。
    /// 【副作用】：无副作用。
    public func now() -> Date {
        Date()
    }

    /// 【业务意图】：使用连续时钟精准休眠指定秒数，支持即时取消。
    /// 【边界条件】：`seconds <= 0` 时直接返回不挂起。
    /// 【副作用】：挂起当前协程。
    public func sleep(seconds: Double) async throws {
        guard seconds > 0 else { return }
        let nanoseconds = UInt64(seconds * 1_000_000_000.0)
        try await Task.sleep(nanoseconds: nanoseconds)
    }
}
