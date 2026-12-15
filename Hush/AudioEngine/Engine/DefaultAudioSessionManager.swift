import AVFoundation
import Foundation
import os

/// 【职责说明】：基于 iOS `AVAudioSession` 的生产级音频会话管理器，负责后台播放配置、来电打断、耳机拔出与媒体服务重置监听。
/// 【设计模式】：适配器模式（Adapter Pattern）+ 观察者桥接。
/// 【设计原则】：遵循单一职责原则(SRP)、里氏替换原则(LSP)与 Swift 6 并发安全原则。
public final class DefaultAudioSessionManager: AudioSessionManaging, @unchecked Sendable {
    /// 【职责说明】：包装 `NotificationCenter` 返回的非 Sendable 观察者令牌，仅用于安全持有及注销。
    /// 【设计模式】：不透明令牌包装器（Opaque Token Box）。
    /// 【设计原则】：遵循 Swift 6 并发隔离规范。
    private struct ObserverTokenBox: @unchecked Sendable {
        let token: NSObjectProtocol
    }

    private struct SessionObserverState: Sendable {
        var continuations: [UUID: AsyncStream<AudioSessionEvent>.Continuation] = [:]
        var observers: [ObserverTokenBox] = []
    }

    private let lock = OSAllocatedUnfairLock(initialState: SessionObserverState())

    /// 【业务意图】：初始化默认系统音频会话管理器并惰性挂载通知监听。
    /// 【边界条件】：仅在创建事件订阅或调用配置方法时触碰系统会话。
    /// 【副作用】：无副作用。
    public init() {}

    deinit {
        let tokens = lock.withLock { state -> [ObserverTokenBox] in
            let current = state.observers
            state.observers.removeAll()
            return current
        }
        for box in tokens {
            NotificationCenter.default.removeObserver(box.token)
        }
    }

    /// 【业务意图】：配置适合专注声景锁屏与后台持续运行的 `.playback` 会话类别（支持 `.mixWithOthers` 兼容多音频并存）。
    /// 【边界条件】：系统拒绝修改或激活失败时统一转换为 `HushError.audioEngineUnavailable`。
    /// 【副作用】：激活进程级 `AVAudioSession.sharedInstance()`。
    public func configureForAmbientPlayback() throws {
        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(
                .playback,
                mode: .default,
                options: [.mixWithOthers]
            )
            try session.setActive(true)
        } catch {
            throw HushError.audioEngineUnavailable(error.localizedDescription)
        }
        #endif
    }

    /// 【业务意图】：在音频引擎彻底停止后释放音频会话并礼貌通知其它后台音乐软件恢复。
    /// 【边界条件】：捕获未激活释放报错并映射为统一领域错误，由上层按需容忍。
    /// 【副作用】：停用系统活跃会话标记。
    public func deactivateIfNeeded() throws {
        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setActive(false, options: [.notifyOthersOnDeactivation])
        } catch {
            throw HushError.audioEngineUnavailable(error.localizedDescription)
        }
        #endif
    }

    /// 【业务意图】：订阅来自 `AVAudioSession` 的打断、外设拔出路由变动及媒体服务重启事件流。
    /// 【边界条件】：在通知回调内同步解包基础整数与枚举值后再投递 `Sendable` 事件，彻底满足 Swift 6 并发安全要求。
    /// 【副作用】：首次订阅时向 `NotificationCenter.default` 注册音频会话系统通知。
    public func sessionEventStream() -> AsyncStream<AudioSessionEvent> {
        ensureObserversRegistered()
        let token = UUID()
        return AsyncStream { continuation in
            lock.withLock { state in
                state.continuations[token] = continuation
            }
            continuation.onTermination = { [weak self] _ in
                self?.removeContinuation(for: token)
            }
        }
    }

    /// 【业务意图】：确保系统通知观察者仅被注册一次。
    /// 【边界条件】：幂等保证；仅在 iOS 平台注册 `AVAudioSession` 通知。
    /// 【副作用】：向 `NotificationCenter.default` 添加通知监听。
    private func ensureObserversRegistered() {
        #if os(iOS)
        let alreadyRegistered = lock.withLock { !$0.observers.isEmpty }
        guard !alreadyRegistered else { return }

        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()

        let interruptionObserver = center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: session,
            queue: nil
        ) { [weak self] notification in
            guard let userInfo = notification.userInfo,
                  let typeRaw = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else {
                return
            }

            switch type {
            case .began:
                self?.broadcast(.interruptionBegan)
            case .ended:
                let optionsRaw = userInfo[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
                self?.broadcast(.interruptionEnded(shouldResume: options.contains(.shouldResume)))
            @unknown default:
                break
            }
        }

        let routeObserver = center.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: session,
            queue: nil
        ) { [weak self] notification in
            guard let userInfo = notification.userInfo,
                  let reasonRaw = userInfo[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: reasonRaw) else {
                return
            }
            if reason == .oldDeviceUnavailable {
                self?.broadcast(.routeChangedHardwareUnavailable)
            }
        }

        let resetObserver = center.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification,
            object: session,
            queue: nil
        ) { [weak self] _ in
            self?.broadcast(.mediaServicesReset)
        }

        let interruptionBox = ObserverTokenBox(token: interruptionObserver)
        let routeBox = ObserverTokenBox(token: routeObserver)
        let resetBox = ObserverTokenBox(token: resetObserver)

        let inserted = lock.withLock { state -> Bool in
            if state.observers.isEmpty {
                state.observers = [interruptionBox, routeBox, resetBox]
                return true
            }
            return false
        }
        if !inserted {
            center.removeObserver(interruptionBox.token)
            center.removeObserver(routeBox.token)
            center.removeObserver(resetBox.token)
        }
        #endif
    }

    /// 【业务意图】：向全部活跃事件订阅者发送只读系统事件。
    /// 【边界条件】：无订阅者时安全忽略。
    /// 【副作用】：推动 `AsyncStream` 延续。
    private func broadcast(_ event: AudioSessionEvent) {
        let targets = lock.withLock { Array($0.continuations.values) }
        for continuation in targets {
            continuation.yield(event)
        }
    }

    /// 【业务意图】：清理已注销的流句柄。
    /// 【边界条件】：幂等安全。
    /// 【副作用】：更新内部订阅字典。
    private func removeContinuation(for token: UUID) {
        lock.withLock { state in
            _ = state.continuations.removeValue(forKey: token)
        }
    }
}
