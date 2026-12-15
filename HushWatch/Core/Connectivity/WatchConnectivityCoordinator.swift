import Foundation
import Observation

/// 【职责说明】：watchOS 端 `WatchConnectivity` 协调中心，负责接收 iPhone 会话状态镜像、遥控手机引擎播放/专注/睡眠，并在手表离线断连时可靠队列化指令及重连后自动冲刷补账。
/// 【设计模式】：中介者协调器（Mediator Coordinator）+ 持久化发件箱模式（Persistent Outbox）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与离线降级零阻塞原则。
@MainActor
@Observable
public final class WatchConnectivityCoordinator {
    private let transport: WatchConnectivityTransportProtocol
    private let pendingQueue: WatchPendingCommandQueue
    private let sessionStore: WatchLocalSessionStore
    private let themeManager: WatchThemeManager
    private let languageManager: WatchLanguageManager

    /// 当前与 iPhone 的实时连接态势
    public private(set) var connectionPhase: WatchConnectionPhase = .notActivated
    /// 最近一次同步自 iPhone 的活跃会话镜像（为空则表明手机侧未在运行计时）
    public private(set) var mirroredPhoneSession: WatchActiveSessionState?
    /// 手机端当前是否在出声播放
    public private(set) var isPhonePlaying: Bool = false
    /// 手机端当前主音量（0.0 ~ 1.0）
    public private(set) var phoneMasterVolume: Double = 0.85
    /// 手机端当前选中的声景名
    public private(set) var phoneSoundscapeName: String = "深林雨夜"
    /// 手机端当前选中的声景 ID
    public private(set) var phoneSoundscapeID: UUID?
    /// 当前尚处于断连队列中待补发的条数
    public private(set) var queuedCommandCount: Int = 0

    private var listenerTask: Task<Void, Never>?
    private var hasActivated: Bool = false

    /// 【业务意图】：构建手表端通信协调中心，立即回显缓存状态并在需要时初始化排队数。
    /// 【边界条件】：默认自动接入系统 `SystemWatchConnectivityTransport`，测试可注入确定性模拟传输层。
    /// 【副作用】：绑定状态与队列数量初始值。
    public init(
        transport: WatchConnectivityTransportProtocol = SystemWatchConnectivityTransport(),
        pendingQueue: WatchPendingCommandQueue = WatchPendingCommandQueue(),
        sessionStore: WatchLocalSessionStore,
        themeManager: WatchThemeManager,
        languageManager: WatchLanguageManager
    ) {
        self.transport = transport
        self.pendingQueue = pendingQueue
        self.sessionStore = sessionStore
        self.themeManager = themeManager
        self.languageManager = languageManager
        self.queuedCommandCount = pendingQueue.peekAll().count

        if let cached = sessionStore.lastPhoneEnvelope {
            applyEnvelopeState(cached, reloadWidgets: false)
        }
    }

    /// 【业务意图】：激活 WatchConnectivity 会话、消费预热上下文并持续监听手机端实时状态信封与重连事件。
    /// 【边界条件】：幂等保证仅启动一条监听协程；在未激活前平滑降级本地运行。
    /// 【副作用】：激活底层通信、拉取最新状态并冲刷排队队列。
    public func activate() async {
        guard !hasActivated else { return }
        hasActivated = true

        guard transport.isSupported else {
            connectionPhase = .unsupported
            return
        }

        let stream = transport.incomingEvents()
        transport.activate()
        refreshConnectionPhase()

        if let initialEnvelope = transport.latestReceivedEnvelope() {
            applyEnvelopeState(initialEnvelope, reloadWidgets: true)
        }

        listenerTask = Task { [weak self] in
            guard let self else { return }
            for await event in stream {
                guard !Task.isCancelled else { break }
                await self.handleTransportEvent(event)
            }
        }

        await sendCommand(.requestFullStateSync, queueIfOffline: false)
        await flushPendingQueueIfReachable()
    }

    /// 【业务意图】：向 iPhone 发起遥控指令或补账报告；实时可达时优先低延迟直传，断连时自动降级进入持久化可靠队列并投递 `transferUserInfo`。
    /// 【边界条件】：支持通过 `queueIfOffline = false` 忽略纯探活类只读拉取请求以节省队列空间。
    /// 【副作用】：发送底层消息、按需写队列并维护乐观状态投影。
    public func sendCommand(_ command: WatchRemoteCommand, queueIfOffline: Bool = true) async {
        // 乐观即时响应提升腕上拨动流畅感
        applyOptimisticPrediction(for: command)

        let envelope = WatchRemoteCommandEnvelope(command: command, origin: .watch)
        let wire = envelope.encodeToWireDictionary()
        guard !wire.isEmpty else { return }

        if transport.isReachable {
            let delivered = await transport.sendWireMessage(wire)
            if delivered {
                return
            }
        }

        if queueIfOffline {
            pendingQueue.enqueue(envelope)
            queuedCommandCount = pendingQueue.peekAll().count
            if transport.isActivated {
                transport.transferWireUserInfo(wire)
            }
        }
    }

    /// 【业务意图】：手表独立或联合向手机推送当前腕上活跃计时状态，让双端协同进度互相可见。
    /// 【边界条件】：对端未激活时安全跳过等待正式队列回流。
    /// 【副作用】：调用 `updateApplicationContext` 覆写最新状态。
    public func pushWatchEnvelope(
        activeSoundscapeID: UUID?,
        activeSoundscapeName: String,
        activeSession: WatchActiveSessionState?
    ) {
        guard transport.isActivated else { return }
        let envelope = WatchSyncStateEnvelope(
            origin: .watch,
            activeSoundscapeID: activeSoundscapeID,
            activeSoundscapeName: activeSoundscapeName,
            isPhoneAudioPlaying: isPhonePlaying,
            phoneMasterVolume: phoneMasterVolume,
            activeSession: activeSession,
            todayStats: sessionStore.todayStats,
            featuredSoundscapes: [],
            activeThemeID: themeManager.currentTheme.id,
            preferredLanguageCode: languageManager.selectedLanguage.rawValue
        )
        let wire = envelope.encodeToWireDictionary()
        guard !wire.isEmpty else { return }
        transport.updateWireApplicationContext(wire)
    }

    /// 【业务意图】：当监测到手机重连恢复可达时，按顺序可靠补发队列中的全部离线积累命令与会话补账。
    /// 【边界条件】：某条若投递失败保留后续重试，保证零丢失。
    /// 【副作用】：逐条发送并裁剪队列。
    public func flushPendingQueueIfReachable() async {
        guard transport.isReachable else { return }
        let items = pendingQueue.peekAll()
        guard !items.isEmpty else {
            queuedCommandCount = 0
            return
        }

        var deliveredIDs: Set<UUID> = []
        for item in items {
            let wire = item.encodeToWireDictionary()
            if await transport.sendWireMessage(wire) {
                deliveredIDs.insert(item.id)
            } else {
                break
            }
        }
        pendingQueue.remove(ids: deliveredIDs)
        queuedCommandCount = pendingQueue.peekAll().count
    }

    private func handleTransportEvent(_ event: WatchTransportEvent) async {
        switch event {
        case .connectionStateChanged(let supported, let activated, let reachable):
            if !supported {
                connectionPhase = .unsupported
            } else if !activated {
                connectionPhase = .notActivated
            } else if reachable {
                connectionPhase = .connected
                await flushPendingQueueIfReachable()
                await sendCommand(.requestFullStateSync, queueIfOffline: false)
            } else {
                connectionPhase = .companionNotReachable
            }

        case .receivedEnvelope(let envelope):
            applyEnvelopeState(envelope, reloadWidgets: true)

        case .receivedCommand:
            break
        }
    }

    private func applyEnvelopeState(_ envelope: WatchSyncStateEnvelope, reloadWidgets: Bool) {
        isPhonePlaying = envelope.isPhoneAudioPlaying
        phoneMasterVolume = envelope.phoneMasterVolume
        phoneSoundscapeID = envelope.activeSoundscapeID
        phoneSoundscapeName = envelope.activeSoundscapeName
        mirroredPhoneSession = envelope.activeSession

        themeManager.applyTheme(id: envelope.activeThemeID)
        if let langCode = envelope.preferredLanguageCode {
            languageManager.syncFromPhoneLanguageCode(langCode)
        }
        sessionStore.applyPhoneEnvelope(envelope, reloadWidgets: reloadWidgets)
    }

    private func applyOptimisticPrediction(for command: WatchRemoteCommand) {
        switch command {
        case .togglePhonePlayback:
            isPhonePlaying.toggle()
        case .playSoundscape(let id, let name):
            phoneSoundscapeID = id
            phoneSoundscapeName = name
            isPhonePlaying = true
        case .stopPhonePlayback:
            isPhonePlaying = false
        case .setPhoneMasterVolume(let volume):
            phoneMasterVolume = min(1.0, max(0.0, volume))
        default:
            break
        }
    }

    private func refreshConnectionPhase() {
        if !transport.isSupported {
            connectionPhase = .unsupported
        } else if !transport.isActivated {
            connectionPhase = .notActivated
        } else if transport.isReachable {
            connectionPhase = .connected
        } else {
            connectionPhase = .companionNotReachable
        }
    }
}
