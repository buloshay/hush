import Foundation

/// 【职责说明】：描述来自系统音频会话（`AVAudioSession`）的中断、路由变更与服务重置事件。
/// 【设计模式】：领域事件枚举（Domain Event Enum），用于桥接 `NotificationCenter` 到 Swift 并发流。
/// 【设计原则】：遵循单一职责原则(SRP)与并发安全原则(`Sendable`)。
public enum AudioSessionEvent: Sendable, Equatable {
    /// 系统来电、闹钟或其他独占应用打断了音频会话
    case interruptionBegan
    /// 打断结束，携带系统建议的恢复播放标志
    case interruptionEnded(shouldResume: Bool)
    /// 原先的输出硬件（如耳机/蓝牙音箱）断开，按 iOS 音频规范应暂停播放防止外放突兀
    case routeChangedHardwareUnavailable
    /// 系统媒体服务进程重启，需要重建音频会话与引擎节点图
    case mediaServicesReset
}

/// 【职责说明】：抽象系统级音频会话（`AVAudioSession`）的配置、释放与生命周期事件流，隔离具体 iOS 平台 API。
/// 【设计模式】：适配器/门面抽象（Adapter / Facade）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与里氏替换原则(LSP)，方便单元测试注入可控桩对象。
public protocol AudioSessionManaging: Sendable {
    /// 【业务意图】：配置适合后台持续播放的环境声景音频会话类别与激活状态。
    /// 【边界条件】：平台不支持或系统占线时应映射为 `HushError.audioEngineUnavailable`。
    /// 【副作用】：可能修改当前进程在系统中的音频路由与会话激活状态。
    func configureForAmbientPlayback() throws

    /// 【业务意图】：在引擎完全停止或长期空闲时礼貌释放音频会话，让出系统音频焦点。
    /// 【边界条件】：重复释放或未激活状态下调用应安全处理。
    /// 【副作用】：通知系统音频服务解除活跃会话占用。
    func deactivateIfNeeded() throws

    /// 【业务意图】：订阅系统音频会话中断、路由断开与媒体服务重置异步事件流。
    /// 【边界条件】：流终止时自动注销观察者；支持无事件环境的空流默认降级。
    /// 【副作用】：注册平台级通知订阅或返回异步事件流。
    func sessionEventStream() -> AsyncStream<AudioSessionEvent>
}

public extension AudioSessionManaging {
    /// 【业务意图】：为早期或极简测试替身提供默认空事件流，维持协议向后兼容性。
    /// 【边界条件】：直接结束流，不产生任何系统通知订阅。
    /// 【副作用】：无副作用。
    func sessionEventStream() -> AsyncStream<AudioSessionEvent> {
        AsyncStream { continuation in
            continuation.finish()
        }
    }
}
