import Foundation
import os
#if canImport(WatchConnectivity) && !targetEnvironment(macCatalyst)
import WatchConnectivity
#endif

/// 【职责说明】：描述从底层双端通信传输层接收到的标准化异步事件。
/// 【设计模式】：事件流载荷枚举（Transport Event ADT）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 `Sendable` 并发安全原则。
public enum WatchTransportEvent: Sendable, Equatable {
    /// 会话激活或可达性发生变化
    case connectionStateChanged(isSupported: Bool, isActivated: Bool, isReachable: Bool)
    /// 收到对端推送的完整状态快照信封（即时消息 / ApplicationContext / UserInfo）
    case receivedEnvelope(WatchSyncStateEnvelope)
    /// 收到对端发来的遥控指令或补账命令
    case receivedCommand(WatchRemoteCommandEnvelope)
}

/// 【职责说明】：抽象 iPhone 与 Apple Watch 间的底层通信传输能力，彻底屏蔽 `WCSession` 真机依赖，支持在模拟器与单元测试中注入确定性替身。
/// 【设计模式】：适配器协议（Transport Port / Dependency Inversion）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与接口隔离原则(ISP)。
public protocol WatchConnectivityTransportProtocol: Sendable {
    /// 当前运行环境是否支持双端通信会话
    var isSupported: Bool { get }
    /// 对端设备当前是否处于实时可达状态（`sendMessage` 可即时投递）
    var isReachable: Bool { get }
    /// 会话是否已完成激活
    var isActivated: Bool { get }

    /// 【业务意图】：激活底层 `WCSession` 并开始监听状态变更与报文抵达。
    /// 【边界条件】：多次调用保持幂等；不支持时安全空转。
    /// 【副作用】：绑定系统 `WCSession.default.delegate` 并触发激活。
    func activate()

    /// 【业务意图】：尝试通过实时消息通道发送字典报文并等待对方确认接收。
    /// 【边界条件】：对端不可达或未激活时直接返回 `false`，由上层入队兜底。
    /// 【副作用】：产生跨设备蓝牙/Wi-Fi 即时报文投递。
    func sendWireMessage(_ message: [String: Any]) async -> Bool

    /// 【业务意图】：通过保证投递队列（`transferUserInfo`）异步投递离线命令或补账会话。
    /// 【边界条件】：未激活或不支持时安全忽略。
    /// 【副作用】：向系统传输队列入队一条可靠传输记录。
    func transferWireUserInfo(_ userInfo: [String: Any])

    /// 【业务意图】：覆盖写入最新状态上下文（`updateApplicationContext`），供对端唤醒或亮屏时立即读取最新态势。
    /// 【边界条件】：未激活时忽略，忽略系统覆写异常或仅安全吞掉错误。
    /// 【副作用】：刷新对端共享系统上下文缓冲区。
    func updateWireApplicationContext(_ context: [String: Any])

    /// 【业务意图】：创建并订阅底层传输层到达的异步事件流。
    /// 【边界条件】：支持持续监听直至调用任务取消。
    /// 【副作用】：注册异步事件流消费句柄。
    func incomingEvents() -> AsyncStream<WatchTransportEvent>

    /// 【业务意图】：若系统上下文缓存中已存在对端遗留的状态快照，主动读取返回用于冷启动首屏预热。
    /// 【边界条件】：无上下文或解码失败时返回 `nil`。
    /// 【副作用】：纯只读。
    func latestReceivedEnvelope() -> WatchSyncStateEnvelope?
}

/// 【职责说明】：基于 Apple 原生 `WatchConnectivity.WCSession` 的双平台统一传输适配器，兼容 iOS 与 watchOS 各自独有的生命周期回调，并严格满足 Swift 6 并发安全编译要求。
/// 【设计模式】：适配器模式（Adapter Pattern）。
/// 【设计原则】：遵循单一职责原则(SRP)与 `OSAllocatedUnfairLock` 无数据竞争状态管理原则。
public final class SystemWatchConnectivityTransport: NSObject, WatchConnectivityTransportProtocol, @unchecked Sendable {
    private struct MutableState {
        var continuations: [UUID: AsyncStream<WatchTransportEvent>.Continuation] = [:]
        var isActivated: Bool = false
        var hasRequestedActivation: Bool = false
    }

    private let stateLock = OSAllocatedUnfairLock<MutableState>(initialState: MutableState())

    /// 【业务意图】：构造系统 WatchConnectivity 传输适配器实例。
    /// 【边界条件】：不立刻激活，待根容器冷启动调用 `activate()`。
    /// 【副作用】：无副作用。
    public override init() {
        super.init()
    }

    public var isSupported: Bool {
        #if canImport(WatchConnectivity) && !targetEnvironment(macCatalyst)
        return WCSession.isSupported()
        #else
        return false
        #endif
    }

    public var isReachable: Bool {
        #if canImport(WatchConnectivity) && !targetEnvironment(macCatalyst)
        guard WCSession.isSupported() else { return false }
        let session = WCSession.default
        return session.activationState == .activated && session.isReachable
        #else
        return false
        #endif
    }

    public var isActivated: Bool {
        #if canImport(WatchConnectivity) && !targetEnvironment(macCatalyst)
        guard WCSession.isSupported() else { return false }
        return WCSession.default.activationState == .activated
        #else
        return false
        #endif
    }

    public func activate() {
        #if canImport(WatchConnectivity) && !targetEnvironment(macCatalyst)
        guard WCSession.isSupported() else { return }
        let shouldActivate = stateLock.withLock { state -> Bool in
            if state.hasRequestedActivation { return false }
            state.hasRequestedActivation = true
            return true
        }
        guard shouldActivate else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
        #endif
    }

    public func sendWireMessage(_ message: [String: Any]) async -> Bool {
        #if canImport(WatchConnectivity) && !targetEnvironment(macCatalyst)
        guard WCSession.isSupported() else { return false }
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else {
            return false
        }
        return await withCheckedContinuation { continuation in
            nonisolated(unsafe) let payload = message
            session.sendMessage(
                payload,
                replyHandler: { _ in
                    continuation.resume(returning: true)
                },
                errorHandler: { _ in
                    continuation.resume(returning: false)
                }
            )
        }
        #else
        return false
        #endif
    }

    public func transferWireUserInfo(_ userInfo: [String: Any]) {
        #if canImport(WatchConnectivity) && !targetEnvironment(macCatalyst)
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        session.transferUserInfo(userInfo)
        #endif
    }

    public func updateWireApplicationContext(_ context: [String: Any]) {
        #if canImport(WatchConnectivity) && !targetEnvironment(macCatalyst)
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        try? session.updateApplicationContext(context)
        #endif
    }

    public func incomingEvents() -> AsyncStream<WatchTransportEvent> {
        let token = UUID()
        return AsyncStream { [weak self] continuation in
            guard let self else {
                continuation.finish()
                return
            }
            self.stateLock.withLock { state in
                state.continuations[token] = continuation
            }
            continuation.onTermination = { [weak self] _ in
                self?.stateLock.withLock { state in
                    _ = state.continuations.removeValue(forKey: token)
                }
            }
        }
    }

    public func latestReceivedEnvelope() -> WatchSyncStateEnvelope? {
        #if canImport(WatchConnectivity) && !targetEnvironment(macCatalyst)
        guard WCSession.isSupported() else { return nil }
        return WatchSyncStateEnvelope.decodeFromWireDictionary(WCSession.default.receivedApplicationContext)
        #else
        return nil
        #endif
    }

    private func broadcast(_ event: WatchTransportEvent) {
        let targets = stateLock.withLock { Array($0.continuations.values) }
        for continuation in targets {
            continuation.yield(event)
        }
    }

    private func handleIncomingDictionary(_ dictionary: [String: Any]) {
        if let envelope = WatchSyncStateEnvelope.decodeFromWireDictionary(dictionary) {
            broadcast(.receivedEnvelope(envelope))
        }
        if let command = WatchRemoteCommandEnvelope.decodeFromWireDictionary(dictionary) {
            broadcast(.receivedCommand(command))
        }
    }
}

#if canImport(WatchConnectivity) && !targetEnvironment(macCatalyst)
extension SystemWatchConnectivityTransport: WCSessionDelegate {
    /// 【业务意图】：响应 `WCSession` 激活完成回调，并将当前激活与可达态通知上层协调器。
    /// 【边界条件】：激活出错时记为未激活并静默兜底，确保 App 始终可独立离线运行。
    /// 【副作用】：广播连接态势事件。
    public func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        let activated = (error == nil && activationState == .activated)
        stateLock.withLock { $0.isActivated = activated }
        broadcast(.connectionStateChanged(
            isSupported: true,
            isActivated: activated,
            isReachable: activated && session.isReachable
        ))
        if activated, let envelope = WatchSyncStateEnvelope.decodeFromWireDictionary(session.receivedApplicationContext) {
            broadcast(.receivedEnvelope(envelope))
        }
    }

    /// 【业务意图】：实时感知手表与手机进入或退出实时蓝牙可达视野，触发队列自动补发。
    /// 【边界条件】：仅在会话处于已激活态后触发。
    /// 【副作用】：广播实时连接态势变化。
    public func sessionReachabilityDidChange(_ session: WCSession) {
        broadcast(.connectionStateChanged(
            isSupported: true,
            isActivated: session.activationState == .activated,
            isReachable: session.activationState == .activated && session.isReachable
        ))
    }

    #if os(iOS)
    /// 【业务意图】：处理 iPhone 端配对多块手表的切换准备回调（仅 iOS 存在此委托方法）。
    /// 【边界条件】：仅在 `#if os(iOS)` 下编译。
    /// 【副作用】：通知上层进入短暂非活跃等待。
    public func sessionDidBecomeInactive(_ session: WCSession) {
        stateLock.withLock { $0.isActivated = false }
        broadcast(.connectionStateChanged(isSupported: true, isActivated: false, isReachable: false))
    }

    /// 【业务意图】：iPhone 端旧表彻底停用后重新激活会话以接管新配对 Apple Watch（仅 iOS 存在）。
    /// 【边界条件】：仅在 `#if os(iOS)` 下编译。
    /// 【副作用】：重启 `WCSession.activate()`。
    public func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }
    #endif

    /// 【业务意图】：接收无需 replyHandler 的实时消息字典。
    /// 【边界条件】：自动甄别状态信封与遥控指令。
    /// 【副作用】：向监听流投递事件。
    public func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        handleIncomingDictionary(message)
    }

    /// 【业务意图】：接收带应答回调的实时消息字典并回传确认回执。
    /// 【边界条件】：无论是否解析成功均立即回传回执避免对端挂起超时。
    /// 【副作用】：向监听流投递事件并触发 `replyHandler`。
    public func session(
        _ session: WCSession,
        didReceiveMessage message: [String: Any],
        replyHandler: @escaping ([String: Any]) -> Void
    ) {
        handleIncomingDictionary(message)
        replyHandler(["ack": true])
    }

    /// 【业务意图】：接收由 `transferUserInfo` 保证投递的离线积压指令或状态。
    /// 【边界条件】：可能于应用恢复前台后延迟到达。
    /// 【副作用】：向监听流投递事件。
    public func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        handleIncomingDictionary(userInfo)
    }

    /// 【业务意图】：接收由 `updateApplicationContext` 覆写投递的最新设备快照。
    /// 【边界条件】：仅保留最新帧语义。
    /// 【副作用】：向监听流投递事件。
    public func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        handleIncomingDictionary(applicationContext)
    }
}
#endif
