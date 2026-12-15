import XCTest
import Foundation
@testable import Hush

/// 【职责说明】：验证第 14 步 iPhone 侧 `PhoneWatchConnectivityCoordinator` 的双端联动协议实现：声景收藏与统计信封组装推送、来自手表遥控动作分流、以及手表离线完成会话的防重落库同步。
/// 【设计模式】：内存仓储 + 确定性传输测试桩。
/// 【设计原则】：遵循单一职责原则(SRP)与独立可测性原则，不破坏既有 64 项 iPhone/iPad 单测。
@MainActor
final class Step14WatchConnectivityCoordinatorTests: XCTestCase {
    // MARK: - 1. iPhone 状态信封构建与收藏置顶推送

    /// 【业务意图】：校验 `PhoneWatchConnectivityCoordinator` 能正确聚合 `SoundscapeRepository` 收藏与自定义声景、`FocusSessionRepository` 今日数据与七日柱图，并在激活后实时送达模拟 Watch 传输层。
    /// 【边界条件】：使用纯内存 SwiftData 容器与隔离偏好域。
    /// 【副作用】：测试结束自动丢弃内存容器。
    func testPhoneWatchConnectivityBuildsEnvelopeWithFavoritesAndStats() async throws {
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let soundRepo = SwiftDataSoundscapeRepository(modelContainer: container)
        let sessionRepo = SwiftDataFocusSessionRepository(modelContainer: container)
        let suite = "com.hush.tests.watchcoord.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suite)

        var nonFav = BuiltInSoundscapeCatalog.presets[0]
        nonFav.isFavorite = false
        var favPreset = BuiltInSoundscapeCatalog.presets[1]
        favPreset.isFavorite = true
        try await soundRepo.save(nonFav)
        try await soundRepo.save(favPreset)

        let now = Date()
        let focusSession = FocusSession(
            mode: .focus,
            soundscapeID: favPreset.id,
            soundscapeName: favPreset.name,
            plannedDurationSeconds: 1500,
            actualDurationSeconds: 1500,
            startedAt: now.addingTimeInterval(-1500),
            endedAt: now,
            status: .completed
        )
        try await sessionRepo.save(focusSession)

        var prefs = AppPreferences.default
        prefs.themeID = HushThemeID.tundralMoss.rawValue
        prefs.preferredLanguageCode = "en"
        prefsRepo.save(prefs)

        let transport = MockPhoneWatchTransport(reachable: true)
        let audioStub = StubAudioEngineObserver(isPlaying: true, masterVolume: 0.66)
        let coordinator = PhoneWatchConnectivityCoordinator(
            transport: transport,
            soundscapeRepository: soundRepo,
            sessionRepository: sessionRepo,
            preferencesRepository: prefsRepo,
            audioEngine: audioStub
        )

        let expectedSession = WatchActiveSessionState(
            kind: .focus,
            phase: .focusing,
            origin: .phone,
            totalSeconds: 1500,
            remainingSeconds: 1200,
            targetEndDate: now.addingTimeInterval(1200),
            soundscapeID: favPreset.id,
            soundscapeName: favPreset.name
        )
        coordinator.configureCallbacks(
            activeSessionProvider: { expectedSession },
            commandHandler: { _ in }
        )

        await coordinator.activateAndStartObserving()

        XCTAssertEqual(coordinator.connectionPhase, WatchConnectionPhase.connected)
        XCTAssertGreaterThanOrEqual(transport.sentContexts.count, 1)
        XCTAssertGreaterThanOrEqual(transport.sentMessages.count, 1)

        let latest = try XCTUnwrap(transport.sentContexts.last.flatMap { WatchSyncStateEnvelope.decodeFromWireDictionary($0) })
        XCTAssertTrue(latest.isPhoneAudioPlaying)
        XCTAssertEqual(latest.phoneMasterVolume, 0.66, accuracy: 0.001)
        XCTAssertEqual(latest.featuredSoundscapes.first?.id, favPreset.id, "收藏声景应置顶推向 Apple Watch")
        XCTAssertEqual(latest.todayStats.todayFocusMinutes, 25)
        XCTAssertEqual(latest.todayStats.currentStreakDays, 1)
        XCTAssertEqual(latest.activeSession?.phase, .focusing)
        XCTAssertEqual(latest.activeThemeID, HushThemeID.tundralMoss.rawValue)
        XCTAssertEqual(latest.preferredLanguageCode, "en")
    }

    // MARK: - 2. 手表遥控指令转发与离线会话防重补账

    /// 【业务意图】：验证接收手表侧下发的遥控命令（切换播放/开启专注）能路由至主机回调，且收到 `.reportWatchCompletedSession` 时幂等入库 SwiftData 并发射事件总线。
    /// 【边界条件】：重复投递同一条 `WatchRemoteCommandEnvelope` 与同 ID 会话不得造成双倍入库。
    /// 【副作用】：写入内存测试数据库。
    func testPhoneWatchConnectivityExecutesRemoteCommandsAndPersistsWatchSessionsIdempotently() async throws {
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let soundRepo = SwiftDataSoundscapeRepository(modelContainer: container)
        let sessionRepo = SwiftDataFocusSessionRepository(modelContainer: container)
        let suite = "com.hush.tests.watchcmd.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suite)

        let bus = AsyncDomainEventBus()
        let transport = MockPhoneWatchTransport(reachable: true)
        let coordinator = PhoneWatchConnectivityCoordinator(
            transport: transport,
            soundscapeRepository: soundRepo,
            sessionRepository: sessionRepo,
            preferencesRepository: prefsRepo,
            audioEngine: StubAudioEngineObserver(isPlaying: false, masterVolume: 0.8),
            eventBus: bus
        )

        var handledCommands: [WatchRemoteCommand] = []
        coordinator.configureCallbacks(
            activeSessionProvider: { nil as WatchActiveSessionState? },
            commandHandler: { cmd in
                handledCommands.append(cmd)
            }
        )
        await coordinator.activateAndStartObserving()

        // 1) 遥控启动 25 分钟专注
        let focusCmd = WatchRemoteCommandEnvelope(
            command: .startFocus(minutes: 25, soundscapeID: BuiltInSoundscapeCatalog.defaultPresetID, soundscapeName: "深林雨夜"),
            origin: .watch
        )
        await coordinator.processCommandEnvelope(focusCmd)
        await coordinator.processCommandEnvelope(focusCmd) // 相同信封 ID 必须被幂等忽略
        XCTAssertEqual(handledCommands.count, 1)

        // 2) 手表离线完成一次 15 分钟腕上呼吸/专注补账
        let watchRecordID = UUID()
        let summary = WatchSessionRecordSummary(
            id: watchRecordID,
            kind: .breathing,
            origin: .watch,
            title: "箱式 4-4-4-4",
            durationSeconds: 300,
            startedAt: Date().addingTimeInterval(-300),
            endedAt: Date(),
            completedCycles: 10
        )
        let reportCmd1 = WatchRemoteCommandEnvelope(command: .reportWatchCompletedSession(summary), origin: .watch)
        let reportCmd2 = WatchRemoteCommandEnvelope(command: .reportWatchCompletedSession(summary), origin: .watch)

        await coordinator.processCommandEnvelope(reportCmd1)
        await coordinator.processCommandEnvelope(reportCmd2) // 即使新命令包再送同 record ID 也不重复落库

        let stored = try await sessionRepo.fetchAll()
        XCTAssertEqual(stored.count, 1)
        XCTAssertEqual(stored.first?.id, watchRecordID)
        XCTAssertEqual(stored.first?.mode, .breathing)
        XCTAssertEqual(stored.first?.actualDurationSeconds, 300)
        XCTAssertEqual(stored.first?.breathingCycles, 10)
        XCTAssertEqual(coordinator.importedWatchSessionsCount, 1)
    }

    // MARK: - 3. 断连降级上下文同步与重连后即时对齐

    /// 【业务意图】：验证当 Apple Watch 暂不可达时，iPhone 端不会尝试失败的即时消息通道而是安全更新 `ApplicationContext` 兜底；当监测到重连恢复时自动切换 `.connected` 并触发全量实时推送。
    /// 【边界条件】：通过模拟传输层回调驱动状态切换。
    /// 【副作用】：使用纯内存容器与模拟传输桩，无宿主机影响。
    func testPhoneWatchConnectivityUnreachableFallbackAndReconnectSync() async throws {
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let soundRepo = SwiftDataSoundscapeRepository(modelContainer: container)
        let sessionRepo = SwiftDataFocusSessionRepository(modelContainer: container)
        let suite = "com.hush.tests.watchreconn.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suite)

        let transport = MockPhoneWatchTransport(reachable: false)
        let coordinator = PhoneWatchConnectivityCoordinator(
            transport: transport,
            soundscapeRepository: soundRepo,
            sessionRepository: sessionRepo,
            preferencesRepository: prefsRepo,
            audioEngine: StubAudioEngineObserver(isPlaying: false, masterVolume: 0.75)
        )

        await coordinator.activateAndStartObserving()
        XCTAssertEqual(coordinator.connectionPhase, WatchConnectionPhase.companionNotReachable)
        XCTAssertTrue(transport.sentMessages.isEmpty, "手表不可达时不应强制走 sendWireMessage")
        XCTAssertGreaterThanOrEqual(transport.sentContexts.count, 1, "断连态仍需同步更新 ApplicationContext 以备腕上唤醒即读")

        // 模拟伴侣手表重新回到可达视野
        transport.setReachable(true)
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(50))

        XCTAssertEqual(coordinator.connectionPhase, WatchConnectionPhase.connected)
        XCTAssertGreaterThanOrEqual(transport.sentMessages.count, 1, "重连恢复可达后应立即向手表发送实时状态报文")

        // 响应手表主动发起的 .requestFullStateSync
        let prevMessagesCount = transport.sentMessages.count
        let syncReq = WatchRemoteCommandEnvelope(command: .requestFullStateSync, origin: .watch)
        await coordinator.processCommandEnvelope(syncReq)
        XCTAssertGreaterThan(transport.sentMessages.count, prevMessagesCount)
    }
}

// MARK: - 确定性测试替身

private final class StubAudioEngineObserver: AudioEngineObserving, @unchecked Sendable {
    private let snap: AudioEngineSnapshot

    init(isPlaying: Bool, masterVolume: Double) {
        self.snap = AudioEngineSnapshot(
            state: isPlaying ? .playing : .idle,
            masterVolume: masterVolume,
            activeLayerCount: isPlaying ? 2 : 0
        )
    }

    func currentSnapshot() async -> AudioEngineSnapshot { snap }
    func snapshotStream() async -> AsyncStream<AudioEngineSnapshot> {
        AsyncStream { cont in cont.yield(snap) }
    }
}

private final class MockPhoneWatchTransport: WatchConnectivityTransportProtocol, @unchecked Sendable {
    var isSupported: Bool { true }
    var isActivated: Bool = false
    var isReachable: Bool
    var sentMessages: [[String: Any]] = []
    var sentContexts: [[String: Any]] = []
    private var continuation: AsyncStream<WatchTransportEvent>.Continuation?

    init(reachable: Bool) {
        self.isReachable = reachable
    }

    func activate() {
        isActivated = true
        continuation?.yield(.connectionStateChanged(isSupported: true, isActivated: true, isReachable: isReachable))
    }

    func setReachable(_ reachable: Bool) {
        isReachable = reachable
        continuation?.yield(.connectionStateChanged(isSupported: true, isActivated: isActivated, isReachable: reachable))
    }

    func sendWireMessage(_ message: [String: Any]) async -> Bool {
        guard isReachable else { return false }
        sentMessages.append(message)
        return true
    }

    func transferWireUserInfo(_ userInfo: [String: Any]) {}

    func updateWireApplicationContext(_ context: [String: Any]) {
        sentContexts.append(context)
    }

    func incomingEvents() -> AsyncStream<WatchTransportEvent> {
        AsyncStream { cont in self.continuation = cont }
    }

    func latestReceivedEnvelope() -> WatchSyncStateEnvelope? { nil }
}
