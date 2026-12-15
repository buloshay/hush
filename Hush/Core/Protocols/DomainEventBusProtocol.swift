import Foundation

/// 【职责说明】：定义跨模块异步广播的领域事件，避免功能模块间直接持有彼此实例。
/// 【设计模式】：观察者/发布订阅模式（Observer / Pub-Sub）的事件载荷。
/// 【设计原则】：遵循迪米特法则(LoD)与开闭原则(OCP)，通过事件枚举解耦模块通讯。
public enum HushDomainEvent: Sendable, Equatable {
    /// 当前选中的声景发生变更
    case soundscapeSelected(UUID)
    /// 音频引擎生命周期状态迁移
    case audioEngineStateChanged(String)
    /// 专注或睡眠或呼吸会话结束
    case focusSessionCompleted(UUID)
    /// 应用偏好设置已更新
    case preferencesUpdated
    /// 多日疗愈计划某日完成打卡
    case programDayCompleted(programID: String, dayIndex: Int)
    /// 声音设计工作室保存了自定义声音配方
    case customSoundSaved(UUID)
}

/// 【职责说明】：仅暴露领域事件发布能力，供触发状态变更的生产者模块使用。
/// 【设计模式】：观察者模式（Observer）发布端接口。
/// 【设计原则】：遵循接口隔离原则(ISP)，发布者无需依赖订阅流管理接口。
public protocol DomainEventPublishing: Sendable {
    /// 【业务意图】：向当前所有活跃订阅者广播一条领域事件。
    /// 【边界条件】：无订阅者时安全空转，不得阻塞调用方。
    /// 【副作用】：向已注册的异步流投递事件值。
    func publish(_ event: HushDomainEvent) async
}

/// 【职责说明】：仅暴露领域事件订阅流能力，供需要监听跨模块变化的消费者使用。
/// 【设计模式】：观察者模式（Observer）订阅端接口。
/// 【设计原则】：遵循接口隔离原则(ISP)，消费者仅获取只读异步流。
public protocol DomainEventSubscribing: Sendable {
    /// 【业务意图】：创建一个新的领域事件异步监听流，订阅方取消任务时自动注销。
    /// 【边界条件】：支持多订阅者并发消费，彼此互不干扰。
    /// 【副作用】：在事件总线内注册一条持续监听句柄。
    func events() async -> AsyncStream<HushDomainEvent>
}

/// 【职责说明】：组合事件发布与订阅能力的完整事件总线协议，供依赖注入容器组装。
/// 【设计模式】：中介者/事件总线（Mediator / Event Bus）。
/// 【设计原则】：遵循依赖倒置原则(DIP)，具体实现由 `AsyncDomainEventBus` 提供。
public protocol DomainEventBusProtocol: DomainEventPublishing, DomainEventSubscribing {}
