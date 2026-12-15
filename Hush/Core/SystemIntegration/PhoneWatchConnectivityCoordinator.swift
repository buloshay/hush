import Foundation
import Observation

/// 【职责说明】：iPhone / iPad 主应用侧的 Apple Watch 双端联动协调器，负责推送实时声景目录/会话镜像、消费来自手表的遥控动作及离线会话补账入库。
/// 【设计模式】：中介者协调器（Mediator Coordinator）+ 观察者订阅（Observer）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与幂等防重原则，完全解耦 `WCSession` 系统依赖。
@MainActor
@Observable
public final class PhoneWatchConnectivityCoordinator {
    private let transport: WatchConnectivityTransportProtocol
    private let soundscapeRepository: SoundscapeRepository
    private let sessionRepository: FocusSessionRepository
    private let preferencesRepository: PreferencesRepository
    private let audioEngine: AudioEngineObserving
    private let eventBus: DomainEventBusProtocol?
    private let entitlementProvider: EntitlementProviding?

    /// 当前手表侧连接态势
    public private(set) var connectionPhase: WatchConnectionPhase = .notActivated
    /// 最近接收到的手表离线/实时会话状态镜像（用于展示与诊断）
    public private(set) var lastWatchSessionEnvelope: WatchSyncStateEnvelope?
    /// 已同步至主库的手表独立完成会话数（单次运行遥测）
    public private(set) var importedWatchSessionsCount: Int = 0

    private var activeSessionProvider: (@MainActor () -> WatchActiveSessionState?)?
    private var commandHandler: (@MainActor (WatchRemoteCommand) async -> Void)?
    private var processedCommandIDs: Set<UUID> = []
    private var transportTask: Task<Void, Never>?
    private var eventBusTask: Task<Void, Never>?
    private var audioStreamTask: Task<Void, Never>?
    private var hasActivated: Bool = false

    /// 【业务意图】：构建手机端 WatchConnectivity 协调器。
    /// 【边界条件】：默认采用 `SystemWatchConnectivityTransport`，单元测试可注入模拟传输桩与内存仓储。
    /// 【副作用】：初始化内部状态。
    public init(
        transport: WatchConnectivityTransportProtocol = SystemWatchConnectivityTransport(),
        soundscapeRepository: SoundscapeRepository,
        sessionRepository: FocusSessionRepository,
        preferencesRepository: PreferencesRepository,
        audioEngine: AudioEngineObserving,
        eventBus: DomainEventBusProtocol? = nil,
        entitlementProvider: EntitlementProviding? = nil
    ) {
        self.transport = transport
        self.soundscapeRepository = soundscapeRepository
        self.sessionRepository = sessionRepository
        self.preferencesRepository = preferencesRepository
        self.audioEngine = audioEngine
        self.eventBus = eventBus
        self.entitlementProvider = entitlementProvider
    }

    /// 【业务意图】：绑定来自主界面的实时活跃会话快照构造器及遥控动作执行回调。
    /// 【边界条件】：允许主界面视图初始化完成后动态挂载或替换。
    /// 【副作用】：注册闭包回调引用。
    public func configureCallbacks(
        activeSessionProvider: @escaping @MainActor () -> WatchActiveSessionState?,
        commandHandler: @escaping @MainActor (WatchRemoteCommand) async -> Void
    ) {
        self.activeSessionProvider = activeSessionProvider
        self.commandHandler = commandHandler
    }

    /// 【业务意图】：激活系统 `WCSession` 并开启对跨设备命令流、领域事件流及音频引擎状态流的监听。
    /// 【边界条件】：幂等防重入；当系统不支持 WatchConnectivity（如 iPad 或部分硬件）时安全停靠 `.unsupported`。
    /// 【副作用】：激活通信会话、订阅三条异步事件流并推送首次状态快照。
    public func activateAndStartObserving() async {
        guard !hasActivated else { return }
        hasActivated = true

        guard transport.isSupported else {
            connectionPhase = .unsupported
            return
        }

        let stream = transport.incomingEvents()
        transport.activate()
        refreshConnectionPhase()

        transportTask = Task { [weak self] in
            guard let self else { return }
            for await event in stream {
                guard !Task.isCancelled else { break }
                await self.handleTransportEvent(event)
            }
        }

        if let eventBus {
            eventBusTask = Task { [weak self] in
                guard let self else { return }
                let events = await eventBus.events()
                for await _ in events {
                    guard !Task.isCancelled else { break }
                    await self.pushCurrentState()
                }
            }
        }

        audioStreamTask = Task { [weak self] in
            guard let self else { return }
            let snapStream = await audioEngine.snapshotStream()
            for await _ in snapStream {
                guard !Task.isCancelled else { break }
                await self.pushCurrentState()
            }
        }

        await pushCurrentState()
    }

    /// 【业务意图】：汇集当前主应用声景收藏、统计数据与活跃计时状态并推送给已配对 Apple Watch。
    /// 【边界条件】：会话尚未激活时安全跳过不报错；可达时实时发送，同时始终刷新 `ApplicationContext` 供腕上唤醒即读。
    /// 【副作用】：通过 `WatchConnectivityTransportProtocol` 发送编码后字典报文。
    @discardableResult
    public func pushCurrentState(now: Date = Date(), calendar: Calendar = .current) async -> WatchSyncStateEnvelope? {
        guard transport.isSupported else { return nil }
        let envelope = await buildCurrentEnvelope(now: now, calendar: calendar)
        guard transport.isActivated else { return envelope }

        let wire = envelope.encodeToWireDictionary()
        guard !wire.isEmpty else { return envelope }

        transport.updateWireApplicationContext(wire)
        if transport.isReachable {
            _ = await transport.sendWireMessage(wire)
        }
        return envelope
    }

    /// 【业务意图】：从领域仓库实时聚合完整 `WatchSyncStateEnvelope`（供发送及单元测试校验）。
    /// 【边界条件】：仓库读取失败时回落空统计和内置精选目录。
    /// 【副作用】：触发只读数据库查询。
    public func buildCurrentEnvelope(now: Date = Date(), calendar: Calendar = .current) async -> WatchSyncStateEnvelope {
        let prefs = preferencesRepository.load()
        let audioSnap = await audioEngine.currentSnapshot()
        let allSoundscapes = (try? await soundscapeRepository.fetchAll()) ?? BuiltInSoundscapeCatalog.presets
        let sessions = (try? await sessionRepository.fetchAll()) ?? []

        let overview = ProfileAnalyticsService.computeOverview(sessions: sessions, now: now, calendar: calendar)
        let dailyTrend = ProfileAnalyticsService.computeFocusTrend(sessions: sessions, range: .sevenDays, now: now, calendar: calendar)
        let insights = ProfileAnalyticsService.computeInsights(sessions: sessions, soundscapes: allSoundscapes)

        let todayFocusSec = sessions
            .filter { $0.mode == .focus && calendar.isDate($0.startedAt, inSameDayAs: now) }
            .reduce(0) { $0 + $1.actualDurationSeconds }
        let todaySleepSec = sessions
            .filter { $0.mode == .sleep && calendar.isDate($0.startedAt, inSameDayAs: now) }
            .reduce(0) { $0 + $1.actualDurationSeconds }
        let todayBreathSec = sessions
            .filter { $0.mode == .breathing && calendar.isDate($0.startedAt, inSameDayAs: now) }
            .reduce(0) { $0 + $1.actualDurationSeconds }

        let recentSummaries: [WatchSessionRecordSummary] = sessions.prefix(16).compactMap { session in
            let kind: WatchSessionKind? = switch session.mode {
            case .focus: .focus
            case .sleep: .sleep
            case .breathing: .breathing
            case .rhythm, .soundBath: nil
            }
            guard let kind else { return nil }
            return WatchSessionRecordSummary(
                id: session.id,
                kind: kind,
                origin: .phone,
                title: session.soundscapeName,
                durationSeconds: session.actualDurationSeconds,
                startedAt: session.startedAt,
                endedAt: session.endedAt ?? session.startedAt.addingTimeInterval(TimeInterval(session.actualDurationSeconds)),
                completedCycles: session.breathingCycles ?? 0
            )
        }

        let topName = insights.topSoundscapes.first?.soundscapeName ?? "深林雨夜"
        let statsSnapshot = WatchTodayStatsSnapshot(
            todayFocusMinutes: todayFocusSec / 60,
            todaySleepMinutes: todaySleepSec / 60,
            todayBreathingMinutes: todayBreathSec / 60,
            currentStreakDays: overview.currentStreakDays,
            longestStreakDays: overview.longestStreakDays,
            dailyGoalMinutes: 60,
            topSoundscapeName: topName,
            weeklyMinutes: dailyTrend.map { Int($0.focusMinutes.rounded()) },
            recentSessions: recentSummaries
        )

        let sortedSoundscapes = allSoundscapes.sorted { lhs, rhs in
            if lhs.isFavorite != rhs.isFavorite { return lhs.isFavorite && !rhs.isFavorite }
            if lhs.isBuiltIn != rhs.isBuiltIn { return !lhs.isBuiltIn && rhs.isBuiltIn }
            return lhs.updatedAt > rhs.updatedAt
        }

        let creatorUnlocked = entitlementProvider?.isCreatorUnlocked ?? true
        let filteredSoundscapes = sortedSoundscapes.filter { creatorUnlocked || !BuiltInSoundscapeCatalog.isCreatorExclusive($0.id) }

        let featuredDTOs: [WatchSoundscapePresetDTO] = filteredSoundscapes.prefix(10).map { soundscape in
            let enName = HushBilingualContentCatalog.soundscapeTitle(for: soundscape, language: .en)
            let enSub = HushBilingualContentCatalog.soundscapeSubtitle(for: soundscape, language: .en)
            let activeLayers = soundscape.layers.filter { !$0.isMuted && $0.volume > 0.001 }
            let watchLayers = soundscape.layers.prefix(6).map { layer in
                WatchSoundscapeLayerPreset(
                    id: layer.id,
                    soundKindKey: layer.kind.rawValue,
                    volume: layer.volume,
                    isEnabled: !layer.isMuted && layer.volume > 0.001
                )
            }
            return WatchSoundscapePresetDTO(
                id: soundscape.id,
                zhName: soundscape.name,
                enName: enName,
                zhSubtitle: soundscape.subtitle,
                enSubtitle: enSub,
                isFavorite: soundscape.isFavorite,
                isCustomFromPhone: !soundscape.isBuiltIn,
                symbolName: activeLayers.first?.kind.semanticSymbolName ?? "waveform",
                layers: watchLayers
            )
        }

        let activeID = prefs.lastActiveSoundscapeID ?? filteredSoundscapes.first?.id
        let activeName = activeID.flatMap { id in filteredSoundscapes.first(where: { $0.id == id })?.name }
            ?? filteredSoundscapes.first?.name
            ?? "深林雨夜"

        return WatchSyncStateEnvelope(
            origin: .phone,
            activeSoundscapeID: activeID,
            activeSoundscapeName: activeName,
            isPhoneAudioPlaying: audioSnap.state == .playing,
            phoneMasterVolume: audioSnap.masterVolume,
            activeSession: activeSessionProvider?(),
            todayStats: statsSnapshot,
            featuredSoundscapes: featuredDTOs,
            activeThemeID: prefs.themeID,
            preferredLanguageCode: prefs.preferredLanguageCode
        )
    }

    /// 【业务意图】：直接处理一条接收到的手表命令信封（既被底层流触发，也可由单测直接验证幂等防重与补账逻辑）。
    /// 【边界条件】：相同 `envelope.id` 仅处理一次；离线补账会话按 `summary.id` 严格防重后落盘并触发事件总线。
    /// 【副作用】：执行数据库写入或向绑定视图层回调遥控命令，随后同步最新全量状态。
    public func processCommandEnvelope(_ envelope: WatchRemoteCommandEnvelope) async {
        guard !processedCommandIDs.contains(envelope.id) else { return }
        processedCommandIDs.insert(envelope.id)
        if processedCommandIDs.count > 256 {
            processedCommandIDs.removeAll()
        }

        switch envelope.command {
        case .reportWatchCompletedSession(let summary):
            await persistWatchCompletedSession(summary)
        case .requestFullStateSync:
            break
        default:
            await commandHandler?(envelope.command)
        }

        await pushCurrentState()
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
                await pushCurrentState()
            } else {
                connectionPhase = .companionNotReachable
            }

        case .receivedEnvelope(let envelope):
            lastWatchSessionEnvelope = envelope

        case .receivedCommand(let cmdEnvelope):
            await processCommandEnvelope(cmdEnvelope)
        }
    }

    private func persistWatchCompletedSession(_ summary: WatchSessionRecordSummary) async {
        guard summary.durationSeconds > 0 else { return }
        let existing = (try? await sessionRepository.fetchAll()) ?? []
        guard !existing.contains(where: { $0.id == summary.id }) else { return }

        let mode: SessionMode = switch summary.kind {
        case .focus: .focus
        case .sleep: .sleep
        case .breathing: .breathing
        }

        let session = FocusSession(
            id: summary.id,
            mode: mode,
            soundscapeID: nil,
            soundscapeName: summary.title,
            plannedDurationSeconds: summary.durationSeconds,
            actualDurationSeconds: summary.durationSeconds,
            startedAt: summary.startedAt,
            endedAt: summary.endedAt,
            status: .completed,
            breathingCycles: summary.kind == .breathing ? max(1, summary.completedCycles) : nil
        )
        try? await sessionRepository.save(session)
        importedWatchSessionsCount += 1
        await eventBus?.publish(.focusSessionCompleted(session.id))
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
