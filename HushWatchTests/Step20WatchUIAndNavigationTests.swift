import XCTest
import Foundation
@testable import HushWatch

/// 【职责说明】：watchOS 伴侣与独立应用 UI 视图模型与深链全路径测试套件：覆盖 5 大导航路由、`WatchAppContainer` / `WatchRootView` 装配、声景速播及数码表冠音量调节、呼吸引导教练方法与轮数控制、专注遥控及睡眠计时状态转场、以及今日概览双语与统计同步。
/// 【设计模式】：隔离测试双端替身 + 视图模型状态转场测试。
/// 【设计原则】：遵循单一职责原则(SRP)与 watchOS 无硬件依赖可测性原则。
@MainActor
final class Step20WatchUIAndNavigationTests: XCTestCase {
    private func makeIsolatedEnvironment() -> (
        suite: String,
        defaults: UserDefaults,
        container: WatchAppContainer,
        transport: Step20WatchTransportSpy
    ) {
        let suite = "com.hush.watch.step20.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let themeReg = WatchThemeRegistry()
        let themeMgr = WatchThemeManager(registry: themeReg)
        let langMgr = WatchLanguageManager(userDefaults: defaults)
        let haptics = Step20WatchHapticsSpy()
        let audio = WatchProceduralAudioEngine(enableHardwareOutput: false)
        let compStore = WatchComplicationSharedStore(userDefaults: defaults)
        let sessStore = WatchLocalSessionStore(userDefaults: defaults, complicationStore: compStore)
        let transport = Step20WatchTransportSpy()
        let queue = WatchPendingCommandQueue(userDefaults: defaults)
        let conn = WatchConnectivityCoordinator(
            transport: transport,
            pendingQueue: queue,
            sessionStore: sessStore,
            themeManager: themeMgr,
            languageManager: langMgr
        )
        let hkClient = AppleWatchHealthKitAdapter(userDefaults: defaults)
        let hkCoord = WatchHealthWriteCoordinator(client: hkClient, userDefaults: defaults)
        _ = hkCoord

        let container = WatchAppContainer(userDefaults: defaults, enableHardwareAudio: false)
        _ = (haptics, audio, conn)
        return (suite, defaults, container, transport)
    }

    // MARK: - 1. Watch 导航路线 & WatchRootView 全 5 页装配

    func testWatchAllFiveDeepLinkRoutesRoundTripAndMalformedRejection() {
        for route in WatchDeepLinkRoute.allCases {
            XCTAssertEqual(WatchDeepLinkRoute.parse(route.url), route)
        }
        XCTAssertNil(WatchDeepLinkRoute.parse(URL(string: "https://example.com/focus")!))
        XCTAssertNil(WatchDeepLinkRoute.parse(URL(string: "hushwatch://invalid")!))
    }

    func testWatchContainerAndRootViewInstantiateCleanlyWithoutHardwareAudio() {
        let env = makeIsolatedEnvironment()
        defer { UserDefaults.standard.removePersistentDomain(forName: env.suite) }

        let rootView = WatchRootView(container: env.container)
        XCTAssertNotNil(rootView)
        XCTAssertEqual(env.container.themeManager.currentTheme.id, "nocturnal_atelier")
        env.container.themeManager.applyTheme(id: "tundral_moss")
        XCTAssertEqual(env.container.themeManager.currentTheme.id, "tundral_moss")
    }

    // MARK: - 2. 声景速播与表冠音量调节边界

    func testWatchSoundscapeQuickPlayPresetSwitchAndCrownVolumeClamping() async {
        let suite = "com.hush.watch.ss.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }

        let container = WatchAppContainer(userDefaults: defaults, enableHardwareAudio: false)
        let vm = container.makeSoundscapeViewModel()

        vm.switchTarget(.watchLocal)
        XCTAssertEqual(vm.playbackTarget, .watchLocal)

        if let second = vm.curatedSoundscapes.first ?? vm.favoriteSoundscapes.last {
            await vm.selectAndPlay(second)
            XCTAssertEqual(vm.selectedSoundscape.id, second.id)
            XCTAssertTrue(container.audioEngine.isPlaying)
        }

        await vm.adjustMasterVolume(1.4)
        XCTAssertLessThanOrEqual(container.audioEngine.masterVolume, 1.0)
        await vm.adjustMasterVolume(-0.5)
        XCTAssertGreaterThanOrEqual(container.audioEngine.masterVolume, 0.0)

        await vm.toggleMasterPlayback()
        XCTAssertFalse(container.audioEngine.isPlaying)
    }

    func testWatchSoundscapeRemoteTargetDispatchesQueuedCommandWhenOffline() async {
        let suite = "com.hush.watch.remote.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }

        let transport = Step20WatchTransportSpy(isSupported: true, isReachable: false, isActivated: true)
        let queue = WatchPendingCommandQueue(userDefaults: defaults)
        let themeMgr = WatchThemeManager(registry: WatchThemeRegistry())
        let langMgr = WatchLanguageManager(userDefaults: defaults)
        let store = WatchLocalSessionStore(userDefaults: defaults, complicationStore: WatchComplicationSharedStore(userDefaults: defaults))
        let conn = WatchConnectivityCoordinator(transport: transport, pendingQueue: queue, sessionStore: store, themeManager: themeMgr, languageManager: langMgr)
        let audio = WatchProceduralAudioEngine(enableHardwareOutput: false)
        let haptics = Step20WatchHapticsSpy()

        let vm = WatchSoundscapeViewModel(
            audioEngine: audio,
            sessionStore: store,
            connectivity: conn,
            haptics: haptics,
            languageManager: langMgr
        )
        vm.switchTarget(.phoneRemote)
        await vm.toggleMasterPlayback()

        XCTAssertEqual(queue.peekAll().count, 1, "iPhone 离线时遥控指令应安全进入持久化离线队列")
    }

    // MARK: - 3. 呼吸教练状态与方法切换

    func testWatchBreathingCoachMethodSwitchCycleClampAndStartStop() async {
        let suite = "com.hush.watch.breath.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }

        let container = WatchAppContainer(userDefaults: defaults, enableHardwareAudio: false)
        let vm = container.makeBreathingViewModel()

        vm.selectTechnique(.relax478)
        XCTAssertEqual(vm.selectedTechnique, .relax478)
        vm.setTargetCycles(0)
        XCTAssertGreaterThanOrEqual(vm.targetCycles, 2)
        vm.setTargetCycles(50)
        XCTAssertLessThanOrEqual(vm.targetCycles, 16)

        vm.startSession()
        XCTAssertTrue(vm.isRunning)
        await vm.stopSession()
        XCTAssertFalse(vm.isRunning)
    }

    func testWatchBreathingStateMachineAdvancesThroughAllTechniques() {
        for tech in WatchBreathingTechnique.allCases {
            XCTAssertFalse(tech.cycleSteps.isEmpty)
            let midEval = WatchBreathingStateMachine.evaluate(
                technique: tech,
                totalCycles: 1,
                elapsedSeconds: tech.cycleSteps[0].seconds * 0.5
            )
            XCTAssertEqual(midEval.phase, .inhale)
            XCTAssertFalse(midEval.isCompleted)

            let doneEval = WatchBreathingStateMachine.evaluate(
                technique: tech,
                totalCycles: 1,
                elapsedSeconds: tech.cycleDurationSeconds
            )
            XCTAssertTrue(doneEval.isCompleted)
            XCTAssertEqual(doneEval.currentCycle, 1)
        }
    }

    // MARK: - 4. 专注计时遥控、本机倒计时与睡眠伴眠定时器

    func testWatchFocusTimerMinutesClampStartPauseResumeAndStop() async {
        let suite = "com.hush.watch.focus.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }

        let container = WatchAppContainer(userDefaults: defaults, enableHardwareAudio: false)
        let vm = container.makeFocusTimerViewModel()

        vm.setMinutes(45)
        XCTAssertEqual(vm.selectedMinutes, 45)
        await vm.startFocus()
        XCTAssertEqual(vm.localPhase, .focusing)

        await vm.pause()
        XCTAssertEqual(vm.localPhase, .paused)

        await vm.resume()
        XCTAssertEqual(vm.localPhase, .focusing)

        await vm.stop()
        XCTAssertEqual(vm.localPhase, .idle)
    }

    func testWatchSleepTimerMinutesFadeCycleStartAndCancel() async {
        let suite = "com.hush.watch.sleep.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }

        let container = WatchAppContainer(userDefaults: defaults, enableHardwareAudio: false)
        let vm = container.makeSleepTimerViewModel()

        let initialFade = vm.fadeMinutes
        vm.cycleFadeMinutes()
        XCTAssertNotEqual(vm.fadeMinutes, initialFade)

        vm.setMinutes(30)
        await vm.startSleep()
        XCTAssertEqual(vm.phase, .sleeping)

        await vm.cancelSleep()
        XCTAssertEqual(vm.phase, .idle)
    }

    // MARK: - 5. 今日概览双语切换与健康摘要协调

    func testWatchTodayOverviewSwitchesLanguageRefreshesStatsAndLogsSession() async {
        let suite = "com.hush.watch.today.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let themeMgr = WatchThemeManager(registry: WatchThemeRegistry())
        let langMgr = WatchLanguageManager(userDefaults: defaults)
        let store = WatchLocalSessionStore(userDefaults: defaults, complicationStore: WatchComplicationSharedStore(userDefaults: defaults))
        let transport = Step20WatchTransportSpy()
        let queue = WatchPendingCommandQueue(userDefaults: defaults)
        let conn = WatchConnectivityCoordinator(transport: transport, pendingQueue: queue, sessionStore: store, themeManager: themeMgr, languageManager: langMgr)
        let hkStub = Step20WatchHealthKitStub()
        let hkCoord = WatchHealthWriteCoordinator(client: hkStub, userDefaults: defaults)
        let haptics = Step20WatchHapticsSpy()

        let todayVM = WatchTodayOverviewViewModel(
            sessionStore: store,
            connectivity: conn,
            healthCoordinator: hkCoord,
            languageManager: langMgr,
            haptics: haptics
        )

        todayVM.selectLanguage(.en)
        XCTAssertEqual(langMgr.selectedLanguage, .en)
        todayVM.selectLanguage(.zhHans)
        XCTAssertEqual(langMgr.selectedLanguage, .zhHans)

        await todayVM.refreshHealthAndSync()
        await todayVM.authorizeHealth()
        XCTAssertTrue(todayVM.isHealthSyncEnabled)
        XCTAssertGreaterThanOrEqual(store.todayStats.dailyGoalMinutes, 15)
    }

    func testWatchAudioEngineMixesMultipleLayersAndResetsGracefully() async {
        let engine = WatchProceduralAudioEngine(enableHardwareOutput: false)
        let preset = WatchSoundscapeCatalog.builtInPresets[0]
        await engine.loadSoundscape(preset, autoPlay: true)
        XCTAssertEqual(engine.currentLayers.count, preset.layers.count)
        XCTAssertTrue(engine.isPlaying)
        engine.setMasterVolume(0.45)
        XCTAssertEqual(engine.masterVolume, 0.45, accuracy: 0.001)
        await engine.stopPlayback()
        XCTAssertFalse(engine.isPlaying)
        await engine.startPlayback()
        XCTAssertTrue(engine.isPlaying)
        await engine.stopPlayback()
        XCTAssertFalse(engine.isPlaying)
    }

    func testWatchRemoteCommandEnvelopeEncodesAndDecodesAllActions() {
        let soundID = UUID()
        let now = Date(timeIntervalSince1970: 1_760_000_000)
        let summary = WatchSessionRecordSummary(
            id: UUID(),
            kind: .focus,
            origin: .watch,
            title: "Wrist Focus",
            durationSeconds: 1500,
            startedAt: now.addingTimeInterval(-1500),
            endedAt: now,
            completedCycles: 0
        )
        let commands: [WatchRemoteCommand] = [
            .togglePhonePlayback,
            .playSoundscape(id: soundID, name: "雨夜木屋"),
            .stopPhonePlayback,
            .setPhoneMasterVolume(0.65),
            .startFocus(minutes: 25, soundscapeID: soundID, soundscapeName: "雨夜木屋"),
            .pauseFocus,
            .resumeFocus,
            .stopFocus,
            .startSleep(minutes: 30, soundscapeID: soundID, soundscapeName: "雨夜木屋"),
            .stopSleep,
            .requestFullStateSync,
            .reportWatchCompletedSession(summary)
        ]
        for command in commands {
            let envelope = WatchRemoteCommandEnvelope(command: command, origin: .watch, createdAt: now)
            let decoded = WatchRemoteCommandEnvelope.decodeFromWireDictionary(envelope.encodeToWireDictionary())
            XCTAssertEqual(decoded?.command, command)
        }
    }

    func testWatchThemeRegistryProvidesRegisteredThemesAndFallsBackCleanly() {
        let reg = WatchThemeRegistry()
        for tid in ["nocturnal_atelier", "tundral_moss"] {
            let theme = reg.resolve(id: tid)
            XCTAssertEqual(theme.id, tid)
        }
        XCTAssertEqual(reg.resolve(id: "unknown_id").id, "nocturnal_atelier")
    }

    func testWatchComplicationSnapshotPersistsAndDecodesFromSharedStore() {
        let suite = "com.hush.watch.comp.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = WatchComplicationSharedStore(userDefaults: defaults)
        let snap = WatchComplicationSnapshot(
            updatedAt: Date(timeIntervalSince1970: 1_760_000_000),
            todayFocusMinutes: 50,
            dailyGoalMinutes: 60,
            currentStreakDays: 4,
            activeSoundscapeName: "深林雨夜",
            isAudioPlaying: true,
            activeTimerPhase: .focusing,
            activeTimerEndDate: Date(timeIntervalSince1970: 1_760_000_900),
            weeklyMinutes: [10, 20, 30, 40, 50, 0, 50],
            preferredLanguageCode: "en"
        )
        store.saveSnapshot(snap, reloadTimelines: false)
        let loaded = store.loadSnapshot()
        XCTAssertEqual(loaded?.todayFocusMinutes, 50)
        XCTAssertEqual(loaded?.preferredLanguageCode, "en")
    }

    func testWatchHapticPatternsCoverAllBreathingPhases() {
        let phases: [WatchBreathingPhase] = [.inhale, .holdAfterInhale, .exhale, .holdAfterExhale]
        for phase in phases {
            XCTAssertFalse(phase.hapticPattern.beats.isEmpty)
            XCTAssertFalse(WatchL10n.text(phase.localizationKey, language: .zhHans).isEmpty)
            XCTAssertFalse(WatchL10n.text(phase.localizationKey, language: .en).isEmpty)
        }
    }
}

// MARK: - Watch Step 20 Isolated Test Doubles

private final class Step20WatchTransportSpy: WatchConnectivityTransportProtocol, @unchecked Sendable {
    var isSupported: Bool
    var isReachable: Bool
    var isActivated: Bool
    private(set) var sentMessages: [[String: Any]] = []
    private(set) var transferredUserInfos: [[String: Any]] = []

    init(isSupported: Bool = true, isReachable: Bool = true, isActivated: Bool = true) {
        self.isSupported = isSupported
        self.isReachable = isReachable
        self.isActivated = isActivated
    }

    func activate() { isActivated = true }
    func sendWireMessage(_ message: [String: Any]) async -> Bool {
        sentMessages.append(message)
        return isReachable && isActivated
    }
    func transferWireUserInfo(_ userInfo: [String: Any]) {
        transferredUserInfos.append(userInfo)
    }
    func updateWireApplicationContext(_ context: [String: Any]) {}
    func incomingEvents() -> AsyncStream<WatchTransportEvent> { AsyncStream { $0.finish() } }
    func latestReceivedEnvelope() -> WatchSyncStateEnvelope? { nil }
}

@MainActor
private final class Step20WatchHapticsSpy: WatchHapticProviding {
    private(set) var triggered: [WatchHapticPattern] = []
    func play(_ pattern: WatchHapticPattern) {
        triggered.append(pattern)
    }
}

private actor Step20WatchHealthKitStub: WatchHealthKitProtocol {
    private var state: WatchHealthAuthState = .notDetermined
    private(set) var savedSamples: [WatchHealthSamplePayload] = []

    nonisolated func isHealthDataAvailable() -> Bool { true }
    func currentAuthorizationState() async -> WatchHealthAuthState { state }
    func requestAuthorization() async -> WatchHealthAuthState {
        state = .authorized
        return .authorized
    }
    func saveSample(_ sample: WatchHealthSamplePayload) async throws {
        savedSamples.append(sample)
    }
}
