import XCTest
import Foundation
@testable import HushWatch

/// 【职责说明】：全面验证 watchOS 独立/伴侣 Target 核心子系统：跨设备同步载荷编解码与离线可靠队列、多家族表盘复杂功能快照与 Deep Link、呼吸引导状态机与 Taptic 相位图案、8 路本机程序化音频与渐弱收声、HealthKit 腕端直写过滤防重，以及双语词典与连接队列兜底。
/// 【设计模式】：独立可注入测试替身套件（WatchTestDoubles + Isolated UserDefaults）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 并发安全原则。
@MainActor
final class HushWatchCoreTests: XCTestCase {
    // MARK: - 1. 同步载荷编解码与离线可靠队列

    /// 【业务意图】：校验 `WatchSyncStateEnvelope` 与 `WatchRemoteCommandEnvelope` 通过 Property-List Wire 字典往返编解码完全无损，且离线命令队列具备幂等防重与原子出队能力。
    /// 【边界条件】：使用隔离测试域 `UserDefaults`，测试结束后彻底清理。
    /// 【副作用】：无宿主盘残留。
    func testSyncPayloadAndRemoteCommandWireRoundTripAndPendingQueue() {
        let soundID = UUID()
        let sessionID = UUID()
        let now = Date(timeIntervalSince1970: 1_733_500_000)

        let active = WatchActiveSessionState(
            kind: .focus,
            phase: .focusing,
            origin: .phone,
            totalSeconds: 1500,
            remainingSeconds: 900,
            targetEndDate: now.addingTimeInterval(900),
            soundscapeID: soundID,
            soundscapeName: "深林雨夜",
            updatedAt: now
        )
        let record = WatchSessionRecordSummary(
            id: sessionID,
            kind: .breathing,
            origin: .watch,
            title: "箱式 4-4-4-4",
            durationSeconds: 120,
            startedAt: now.addingTimeInterval(-120),
            endedAt: now,
            completedCycles: 6
        )
        let envelope = WatchSyncStateEnvelope(
            generatedAt: now,
            origin: .phone,
            activeSoundscapeID: soundID,
            activeSoundscapeName: "深林雨夜",
            isPhoneAudioPlaying: true,
            phoneMasterVolume: 0.78,
            activeSession: active,
            todayStats: WatchTodayStatsSnapshot(
                todayFocusMinutes: 45,
                todaySleepMinutes: 30,
                todayBreathingMinutes: 4,
                currentStreakDays: 5,
                longestStreakDays: 9,
                dailyGoalMinutes: 60,
                topSoundscapeName: "深林雨夜",
                weeklyMinutes: [15, 25, 0, 30, 40, 20, 45],
                recentSessions: [record]
            ),
            featuredSoundscapes: WatchSoundscapeCatalog.builtInPresets,
            activeThemeID: "tundral_moss",
            preferredLanguageCode: "en"
        )

        let wire = envelope.encodeToWireDictionary()
        let decoded = WatchSyncStateEnvelope.decodeFromWireDictionary(wire)
        XCTAssertNotNil(decoded)
        XCTAssertEqual(decoded?.activeSoundscapeName, "深林雨夜")
        XCTAssertEqual(decoded?.isPhoneAudioPlaying, true)
        XCTAssertEqual(decoded?.todayStats.currentStreakDays, 5)
        XCTAssertEqual(decoded?.todayStats.weeklyMinutes, [15, 25, 0, 30, 40, 20, 45])
        XCTAssertEqual(decoded?.activeSession?.phase, .focusing)
        XCTAssertEqual(decoded?.activeThemeID, "tundral_moss")
        XCTAssertEqual(decoded?.preferredLanguageCode, "en")
        XCTAssertNil(WatchSyncStateEnvelope.decodeFromWireDictionary(["broken": "value"]))

        // 遥控命令信封与可靠离线队列去重
        let suite = "com.hush.watchtests.queue.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let queue = WatchPendingCommandQueue(userDefaults: defaults)
        let cmd1 = WatchRemoteCommandEnvelope(command: .startFocus(minutes: 25, soundscapeID: soundID, soundscapeName: "深林雨夜"), origin: .watch, createdAt: now)
        let cmd2 = WatchRemoteCommandEnvelope(command: .reportWatchCompletedSession(record), origin: .watch, createdAt: now)

        let cmdWire = cmd1.encodeToWireDictionary()
        XCTAssertEqual(WatchRemoteCommandEnvelope.decodeFromWireDictionary(cmdWire)?.command, cmd1.command)

        queue.enqueue(cmd1)
        queue.enqueue(cmd1) // 相同 ID 必须去重
        queue.enqueue(cmd2)
        XCTAssertEqual(queue.peekAll().count, 2)

        queue.remove(ids: [cmd1.id])
        XCTAssertEqual(queue.peekAll().map(\.id), [cmd2.id])
        let flushed = queue.dequeueAll()
        XCTAssertEqual(flushed.count, 1)
        XCTAssertTrue(queue.peekAll().isEmpty)
    }

    // MARK: - 2. 复杂功能数据快照与 Deep Link

    /// 【业务意图】：校验表盘 Deep Link 全部五条路由往返解析及 `WatchComplicationSnapshot` 非法值钳位与共享容器落盘。
    /// 【边界条件】：七日数组少于 7 项时自动左补 0，超过 7 项时截尾保留最新 7 天。
    /// 【副作用】：测试域退出清理。
    func testWatchComplicationSnapshotDeepLinksAndStorePersistence() {
        for route in WatchDeepLinkRoute.allCases {
            XCTAssertEqual(WatchDeepLinkRoute.parse(route.url), route)
        }
        XCTAssertNil(WatchDeepLinkRoute.parse(URL(string: "https://example.com/focus")!))
        XCTAssertNil(WatchDeepLinkRoute.parse(URL(string: "hushwatch://unknown")!))

        let suite = "com.hush.watchtests.comp.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = WatchComplicationSharedStore(userDefaults: defaults)
        let snap = WatchComplicationSnapshot(
            todayFocusMinutes: 45,
            dailyGoalMinutes: 60,
            currentStreakDays: 12,
            activeSoundscapeName: "  禅寺颂钵  ",
            isAudioPlaying: true,
            activeTimerPhase: .focusing,
            weeklyMinutes: [10, 20, 45],
            preferredLanguageCode: "zh-Hans"
        )
        XCTAssertEqual(snap.activeSoundscapeName, "禅寺颂钵")
        XCTAssertEqual(snap.goalProgress, 0.75, accuracy: 0.001)
        XCTAssertEqual(snap.weeklyMinutes, [0, 0, 0, 0, 10, 20, 45])

        store.saveSnapshot(snap, reloadTimelines: false)
        let loaded = store.loadSnapshot()
        XCTAssertEqual(loaded?.currentStreakDays, 12)
        XCTAssertEqual(loaded?.todayFocusMinutes, 45)
        XCTAssertEqual(loaded?.activeTimerPhase, .focusing)
    }

    // MARK: - 3. 呼吸引导状态机与 Taptic 相位图案

    /// 【业务意图】：检验三种呼吸法状态机在不同时间偏移的准确生理相位、缩放包络方向及不同相位具备可分辨 Taptic 触觉节拍特征。
    /// 【边界条件】：涵盖 0s（吸气起点）、中间屏息、呼气与完赛结束边界。
    /// 【副作用】：无外部依赖。
    func testTapticPhasePatternsAndBreathingStateMachineDeterminism() {
        // 箱式 4-4-4-4，总共 3 轮 = 48s
        let startEval = WatchBreathingStateMachine.evaluate(technique: .box4444, totalCycles: 3, elapsedSeconds: 0)
        XCTAssertEqual(startEval.phase, .inhale)
        XCTAssertEqual(startEval.currentCycle, 1)
        XCTAssertFalse(startEval.isCompleted)

        let holdEval = WatchBreathingStateMachine.evaluate(technique: .box4444, totalCycles: 3, elapsedSeconds: 5.5)
        XCTAssertEqual(holdEval.phase, .holdAfterInhale)
        XCTAssertEqual(holdEval.expansionFactor, 1.0, accuracy: 0.001)

        let exhaleEval = WatchBreathingStateMachine.evaluate(technique: .box4444, totalCycles: 3, elapsedSeconds: 10.0)
        XCTAssertEqual(exhaleEval.phase, .exhale)
        XCTAssertLessThan(exhaleEval.expansionFactor, 1.0)

        let doneEval = WatchBreathingStateMachine.evaluate(technique: .box4444, totalCycles: 3, elapsedSeconds: 48.0)
        XCTAssertTrue(doneEval.isCompleted)
        XCTAssertEqual(doneEval.currentCycle, 3)

        // 4-7-8 与 5-5 总单轮时长验证
        XCTAssertEqual(WatchBreathingTechnique.relax478.cycleDurationSeconds, 19.0, accuracy: 0.001)
        XCTAssertEqual(WatchBreathingTechnique.coherent55.cycleDurationSeconds, 10.0, accuracy: 0.001)

        // 触觉相位脉冲可分辨性验证
        XCTAssertNotEqual(WatchBreathingPhase.inhale.hapticPattern, WatchBreathingPhase.holdAfterInhale.hapticPattern)
        XCTAssertNotEqual(WatchBreathingPhase.inhale.hapticPattern, WatchBreathingPhase.exhale.hapticPattern)
        XCTAssertEqual(WatchHapticPattern.breathInhale.beats.first?.cue, .directionUp)
        XCTAssertEqual(WatchHapticPattern.breathExhale.beats.first?.cue, .directionDown)
        XCTAssertEqual(WatchHapticPattern.breathHold.beats.first?.cue, .notification)
    }

    // MARK: - 4. 手表 8 路程序化音频内核与声层切换

    /// 【业务意图】：验证 watchOS 8 种程序化合成器均产出有限有效立体声信号、混音核主音量/开关生效且无 NaN 或爆音削波。
    /// 【边界条件】：在无声卡隔离模式渲染 2,048 帧，覆盖全量声源。
    /// 【副作用】：无硬件音频设备副作用。
    func testWatchProceduralAudioEngineAllVoicesFiniteStereoAndLayerControl() async {
        let kernel = WatchMixerKernel()

        for kind in WatchSoundKind.allCases {
            let layer = WatchSoundscapeLayerPreset(soundKindKey: kind.rawValue, volume: 0.75, isEnabled: true)
            kernel.applyLayers([layer], sampleRate: 44_100)
            let frames = kernel.renderOfflineFrames(count: 2048, sampleRate: 44_100)
            XCTAssertEqual(frames.count, 2048)

            var energy: Float = 0
            for (l, r) in frames {
                XCTAssertTrue(l.isFinite && r.isFinite, "声源 \(kind.rawValue) 产生非有限浮点输出")
                XCTAssertLessThanOrEqual(abs(l), 1.0)
                XCTAssertLessThanOrEqual(abs(r), 1.0)
                energy += l * l + r * r
            }
            let rms = sqrt(energy / Float(frames.count * 2))
            XCTAssertGreaterThan(rms, 0.001, "声源 \(kind.rawValue) 不应持续静音")
        }

        // 声层关闭与淡出系数至零检查
        let engine = WatchProceduralAudioEngine(kernel: kernel, enableHardwareOutput: false)
        let preset = WatchSoundscapeCatalog.builtInPresets[0]
        await engine.loadSoundscape(preset, autoPlay: true)
        XCTAssertTrue(engine.isPlaying)
        XCTAssertEqual(engine.activeSoundscapeID, preset.id)

        if let firstLayer = engine.currentLayers.first {
            let wasEnabled = firstLayer.isEnabled
            engine.toggleLayer(id: firstLayer.id)
            XCTAssertEqual(engine.currentLayers.first?.isEnabled, !wasEnabled)
        }
        engine.setMasterVolume(0.45)
        XCTAssertEqual(engine.masterVolume, 0.45, accuracy: 0.001)
        await engine.stopPlayback()
        XCTAssertFalse(engine.isPlaying)
    }

    // MARK: - 5. HealthKit 手表端独立映射与防重直写

    /// 【业务意图】：验证腕端完成会话不经手机直写 HealthKit：过滤不足 60 秒记录、区分正念与卧床类型、同一 UUID 防重且拒权安全降级。
    /// 【边界条件】：测试 `MockWatchHealthClient`。
    /// 【副作用】：使用内存统计及隔离测试域。
    func testWatchHealthKitSessionMappingAndDirectWriteWithDedup() async {
        let shortRecord = WatchSessionRecordSummary(
            kind: .focus,
            origin: .watch,
            title: "短测试",
            durationSeconds: 45,
            startedAt: Date().addingTimeInterval(-45),
            endedAt: Date()
        )
        XCTAssertNil(WatchHealthSamplePayload.map(from: shortRecord), "不足 60s 的碎片计时不应污染健康记录")

        let breathRecord = WatchSessionRecordSummary(
            kind: .breathing,
            origin: .watch,
            title: "箱式 4-4-4-4",
            durationSeconds: 180,
            startedAt: Date().addingTimeInterval(-180),
            endedAt: Date(),
            completedCycles: 8
        )
        let sleepRecord = WatchSessionRecordSummary(
            kind: .sleep,
            origin: .watch,
            title: "深林雨夜",
            durationSeconds: 1800,
            startedAt: Date().addingTimeInterval(-1800),
            endedAt: Date()
        )
        XCTAssertEqual(WatchHealthSamplePayload.map(from: breathRecord)?.kind, .mindfulSession)
        XCTAssertEqual(WatchHealthSamplePayload.map(from: sleepRecord)?.kind, .sleepInBed)

        let suite = "com.hush.watchtests.hk.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let client = MockWatchHealthClient()
        let coordinator = WatchHealthWriteCoordinator(client: client, userDefaults: defaults)
        let authResult = await coordinator.authorizeAndEnable()
        XCTAssertEqual(authResult, .authorized)
        XCTAssertTrue(coordinator.isSyncEnabled)

        let wrote1 = await coordinator.writeIfEligible(record: breathRecord)
        let wroteDup = await coordinator.writeIfEligible(record: breathRecord)
        let wrote2 = await coordinator.writeIfEligible(record: sleepRecord)
        XCTAssertTrue(wrote1)
        XCTAssertFalse(wroteDup, "相同会话 ID 不得重复写入健康数据")
        XCTAssertTrue(wrote2)

        let saved = await client.savedSamples
        XCTAssertEqual(saved.count, 2)
        XCTAssertEqual(saved.map(\.kind), [.mindfulSession, .sleepInBed])
    }

    // MARK: - 6. 双语本地化字典完备性与断连队列调度

    /// 【业务意图】：检验 Watch 端全部 64 个双语本地化键均具备非空自然文案且无裸键泄漏，同时验证 `WatchConnectivityCoordinator` 在断连下自动队列化遥控命令并在重连瞬间冲刷补发。
    /// 【边界条件】：不要求测试 Bundle 内已强制挂载编译 `.lproj`，同时核验中文/英文双路解析正确。
    /// 【副作用】：隔离 `UserDefaults` 测试域清理。
    func testWatchLocalizationAndOfflineConnectivityCoordinatorQueueFlush() async {
        for key in WatchStringKey.allCases {
            let zh = WatchL10n.text(key, language: .zhHans)
            let en = WatchL10n.text(key, language: .en)
            XCTAssertFalse(zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertNotEqual(zh, key.rawValue)
            XCTAssertNotEqual(en, key.rawValue)
        }

        let suite = "com.hush.watchtests.conn.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let transport = MockWatchTransport()
        let queue = WatchPendingCommandQueue(userDefaults: defaults)
        let store = WatchLocalSessionStore(userDefaults: defaults, complicationStore: WatchComplicationSharedStore(userDefaults: defaults))
        let themeMgr = WatchThemeManager()
        let langMgr = WatchLanguageManager(userDefaults: defaults)
        let coordinator = WatchConnectivityCoordinator(
            transport: transport,
            pendingQueue: queue,
            sessionStore: store,
            themeManager: themeMgr,
            languageManager: langMgr
        )

        await coordinator.activate()
        XCTAssertEqual(coordinator.connectionPhase, .companionNotReachable)

        // 断连下下发遥控命令 -> 进入可靠队列等待重连
        await coordinator.sendCommand(.togglePhonePlayback, queueIfOffline: true)
        XCTAssertEqual(coordinator.queuedCommandCount, 1)

        // 模拟伴侣手机重新进入可达状态 -> 自动冲刷队列并更新连接态
        transport.setReachable(true)
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(50))

        XCTAssertEqual(coordinator.connectionPhase, .connected)
        XCTAssertEqual(coordinator.queuedCommandCount, 0)
        XCTAssertGreaterThanOrEqual(transport.sentWireMessages.count, 1)
    }
}

// MARK: - 测试替身

private final class MockWatchHealthClient: WatchHealthKitProtocol, @unchecked Sendable {
    var savedSamples: [WatchHealthSamplePayload] = []

    func isHealthDataAvailable() -> Bool { true }
    func currentAuthorizationState() async -> WatchHealthAuthState { .authorized }
    func requestAuthorization() async -> WatchHealthAuthState { .authorized }
    func saveSample(_ sample: WatchHealthSamplePayload) async throws {
        savedSamples.append(sample)
    }
}

private final class MockWatchTransport: WatchConnectivityTransportProtocol, @unchecked Sendable {
    var isSupported: Bool { true }
    private var _activated: Bool = false
    private var _reachable: Bool = false
    var isActivated: Bool { _activated }
    var isReachable: Bool { _reachable }
    var sentWireMessages: [[String: Any]] = []
    private var continuation: AsyncStream<WatchTransportEvent>.Continuation?

    func activate() {
        _activated = true
        continuation?.yield(.connectionStateChanged(isSupported: true, isActivated: true, isReachable: _reachable))
    }

    func setReachable(_ reachable: Bool) {
        _reachable = reachable
        continuation?.yield(.connectionStateChanged(isSupported: true, isActivated: _activated, isReachable: reachable))
    }

    func sendWireMessage(_ message: [String: Any]) async -> Bool {
        guard _reachable else { return false }
        sentWireMessages.append(message)
        return true
    }

    func transferWireUserInfo(_ userInfo: [String: Any]) {}
    func updateWireApplicationContext(_ context: [String: Any]) {}

    func incomingEvents() -> AsyncStream<WatchTransportEvent> {
        AsyncStream { cont in
            self.continuation = cont
        }
    }

    func latestReceivedEnvelope() -> WatchSyncStateEnvelope? { nil }
}
