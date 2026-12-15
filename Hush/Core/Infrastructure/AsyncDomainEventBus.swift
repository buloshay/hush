import Foundation

/// 【职责说明】：基于 Swift Actor 与 `AsyncStream` 实现的内存异步领域事件总线。
/// 【设计模式】：观察者/发布订阅模式（Observer / Pub-Sub）+ 中介者模式（Mediator）。
/// 【设计原则】：遵循迪米特法则(LoD)与并发安全原则，支持多订阅者无锁安全解耦通信。
public actor AsyncDomainEventBus: DomainEventBusProtocol {
    private var continuations: [UUID: AsyncStream<HushDomainEvent>.Continuation] = [:]

    /// 【业务意图】：初始化空的异步领域事件总线。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：向当前注册的所有活跃订阅者广播一条领域事件。
    /// 【边界条件】：无订阅者时安全跳过；不会阻塞或挂起调用方。
    /// 【副作用】：向各订阅流投递事件副本。
    public func publish(_ event: HushDomainEvent) async {
        for continuation in continuations.values {
            continuation.yield(event)
        }
    }

    /// 【业务意图】：创建并注册一条新的 `HushDomainEvent` 异步监听流。
    /// 【边界条件】：订阅任务结束或流终止时自动注销对应 continuation，防止内存泄漏。
    /// 【副作用】：在内部订阅表新增一个监听条目。
    public func events() async -> AsyncStream<HushDomainEvent> {
        let token = UUID()
        return AsyncStream { continuation in
            continuations[token] = continuation
            continuation.onTermination = { [weak self] _ in
                Task {
                    await self?.removeContinuation(for: token)
                }
            }
        }
    }

    /// 【业务意图】：从内部订阅表中清理已终止的流句柄。
    /// 【边界条件】：重复清理同一 `token` 时幂等安全。
    /// 【副作用】：释放对应 `Continuation` 引用。
    private func removeContinuation(for token: UUID) {
        continuations.removeValue(forKey: token)
    }
}
