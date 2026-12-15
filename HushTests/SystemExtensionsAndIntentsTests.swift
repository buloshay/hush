import XCTest
import os
@testable import Hush

/// 【职责说明】：验证系统级扩展全链路逻辑：App Groups 快照读写与挂起命令队列、Deep Link 编解码、桌面小组件快照聚合、App Intents 参数校验以及 Live Activity 在专注与睡眠定时生命周期中的触发钩子。
/// 【设计模式】：隔离测试夹具（独立 UserDefaults Suite + 确定性虚拟时钟 + Spy 引擎 + Spy 实时活动管理器）。
/// 【设计原则】：遵循单一职责原则(SRP)与高速确定性可重复测试原则。
final class SystemExtensionsAndIntentsTests: XCTestCase {
    /// 【业务意图】：验证 App Groups 共享存储对小组件快照的序列化持久化，以及扩展挂起命令队列的先入先出原子消费。
    /// 【边界条件】：使用独立测试 Suite 并关闭 `reloadTimelines`，避免干扰系统进程；验证二次读取队列为空。
    /// 【副作用】：读写独立命名空间的测试用 `UserDefaults`。
    func testAppGroupSharedStoreRoundTripAndPendingCommandConsumption() {
        let suiteName = "com.hush.tests.shared.\(UUID().uuidString)"
        let store = AppGroupSharedStore(suiteName: suiteName)
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        XCTAssertNil(store.loadSnapshot(), "全新隔离容器中初始快照应为空")

        let id1 = UUID()
        let snapshot = SharedWidgetSnapshot(
            updatedAt: Date(timeIntervalSince1970: 1_740_000_000),
            activeSoundscapeID: id1,
            activeSoundscapeName: "壁炉书房",
            isAudioPlaying: true,
            featuredSoundscapes: [
                SharedSoundscapeSummary(
                    id: id1,
                    name: "壁炉书房",
                    subtitle: "暖炉木柴与疏雨",
                    isFavorite: true,
                    layerSymbols: ["flame", "cloud.rain"],
                    layerCount: 2
                )
            ],
            focusStats: SharedFocusStatsSummary(
                todayFocusMinutes: 45,
                currentStreakDays: 4,
                longestStreakDays: 9,
                totalCompletedFocusCount: 18,
                topSoundscapeName: "壁炉书房"
            )
        )

        store.saveSnapshot(snapshot, reloadTimelines: false)
        let loaded = store.loadSnapshot()
        XCTAssertEqual(loaded?.activeSoundscapeID, id1)
        XCTAssertEqual(loaded?.activeSoundscapeName, "壁炉书房")
        XCTAssertEqual(loaded?.isAudioPlaying, true)
        XCTAssertEqual(loaded?.featuredSoundscapes.first?.layerCount, 2)
        XCTAssertEqual(loaded?.focusStats.todayFocusMinutes, 45)
        XCTAssertEqual(loaded?.focusStats.currentStreakDays, 4)

        // 验证挂起命令入队与原子消费
        store.enqueueCommand(.startFocus(minutes: 25, soundscapeName: "深林雨夜"))
        store.enqueueCommand(.togglePauseResume)
        store.enqueueCommand(.startSleep(minutes: 30))

        let consumed = store.dequeueAllCommands()
        XCTAssertEqual(consumed, [
            .startFocus(minutes: 25, soundscapeName: "深林雨夜"),
            .togglePauseResume,
            .startSleep(minutes: 30)
        ])
        XCTAssertTrue(store.dequeueAllCommands().isEmpty, "原子消费一次后挂起命令队列必须清空")
    }

    /// 【业务意图】：验证全部 Deep Link 路由（声景直达含自动播放标志、专注页、助眠页、统计页）生成与解析闭环。
    /// 【边界条件】：验证非 `hush://` scheme 与残缺 UUID 链接安全返回 `nil`。
    /// 【副作用】：纯值转换，无外部副作用。
    func testDeepLinkBuildAndParseRoundTrip() {
        let targetID = UUID()

        let soundscapePlayLink = HushDeepLink.soundscape(id: targetID, autoPlay: true)
        XCTAssertEqual(HushDeepLink.parse(soundscapePlayLink.url), soundscapePlayLink)

        let soundscapeStudioLink = HushDeepLink.soundscape(id: targetID, autoPlay: false)
        XCTAssertEqual(HushDeepLink.parse(soundscapeStudioLink.url), soundscapeStudioLink)

        XCTAssertEqual(HushDeepLink.parse(HushDeepLink.focus.url), .focus)
        XCTAssertEqual(HushDeepLink.parse(HushDeepLink.sleep.url), .sleep)
        XCTAssertEqual(HushDeepLink.parse(HushDeepLink.profile.url), .profile)

        if let foreignURL = URL(string: "https://example.com/soundscape") {
            XCTAssertNil(HushDeepLink.parse(foreignURL))
        }
        if let invalidUUIDURL = URL(string: "hush://soundscape?id=not-a-uuid") {
            XCTAssertNil(HushDeepLink.parse(invalidUUIDURL))
        }
        if let unknownHostURL = URL(string: "hush://unknown") {
            XCTAssertNil(HushDeepLink.parse(unknownHostURL))
        }
    }

    /// 【业务意图】：验证桌面小组件快照构建器能准确聚合今日专注分钟数、连续天数、最常使用声景以及收藏优先的快捷声景排序。
    /// 【边界条件】：仅统计 `.focus` 且 `.completed` 的当日分钟数；睡眠与放弃记录不计入今日专注分钟与 Streak。
    /// 【副作用】：纯函数聚合，无外部副作用。
    func testWidgetSnapshotGenerationAccuracy() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current

        let now = Date(timeIntervalSince1970: 1_740_139_200) // 确定日期时刻
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        let twoDaysAgo = calendar.date(byAdding: .day, value: -2, to: now) ?? now

        let rainID = UUID()
        let hearthID = UUID()
        let coastID = UUID()

        let soundscapes: [Soundscape] = [
            Soundscape(
                id: coastID,
                name: "海岸日出",
                subtitle: "浪涛与晨风",
                layers: [SoundLayer(kind: .oceanWaves, volume: 0.7, sortOrder: 0)],
                isFavorite: false,
                isBuiltIn: true
            ),
            Soundscape(
                id: rainID,
                name: "深林雨夜",
                subtitle: "林间夜雨",
                layers: [
                    SoundLayer(kind: .rain, volume: 0.75, sortOrder: 0),
                    SoundLayer(kind: .wind, volume: 0.35, sortOrder: 1),
                    SoundLayer(kind: .thunder, volume: 0.2, isMuted: true, sortOrder: 2)
                ],
                isFavorite: true,
                isBuiltIn: true
            ),
            Soundscape(
                id: hearthID,
                name: "壁炉书房",
                subtitle: "柴火噼啪",
                layers: [SoundLayer(kind: .campfire, volume: 0.68, sortOrder: 0)],
                isFavorite: false,
                isBuiltIn: true
            )
        ]

        let sessions: [FocusSession] = [
            FocusSession(
                mode: .focus,
                soundscapeID: hearthID,
                soundscapeName: "壁炉书房",
                plannedDurationSeconds: 1500,
                actualDurationSeconds: 1500,
                startedAt: now,
                endedAt: now,
                status: .completed
            ),
            FocusSession(
                mode: .focus,
                soundscapeID: rainID,
                soundscapeName: "深林雨夜",
                plannedDurationSeconds: 1800,
                actualDurationSeconds: 1800,
                startedAt: now,
                endedAt: now,
                status: .completed
            ),
            // 放弃记录仍计入当日实际专注分钟数，睡眠记录不计入；二者均不计入完成次数与 Streak
            FocusSession(
                mode: .focus,
                soundscapeID: coastID,
                soundscapeName: "海岸日出",
                plannedDurationSeconds: 1500,
                actualDurationSeconds: 600,
                startedAt: now,
                endedAt: now,
                status: .cancelled
            ),
            FocusSession(
                mode: .sleep,
                soundscapeID: rainID,
                soundscapeName: "深林雨夜",
                plannedDurationSeconds: 1800,
                actualDurationSeconds: 1800,
                startedAt: now,
                endedAt: now,
                status: .completed
            ),
            FocusSession(
                mode: .focus,
                soundscapeID: rainID,
                soundscapeName: "深林雨夜",
                plannedDurationSeconds: 1500,
                actualDurationSeconds: 1500,
                startedAt: yesterday,
                endedAt: yesterday,
                status: .completed
            ),
            FocusSession(
                mode: .focus,
                soundscapeID: rainID,
                soundscapeName: "深林雨夜",
                plannedDurationSeconds: 1500,
                actualDurationSeconds: 1500,
                startedAt: twoDaysAgo,
                endedAt: twoDaysAgo,
                status: .completed
            )
        ]

        let snapshot = WidgetSnapshotBuilder.buildSnapshot(
            soundscapes: soundscapes,
            sessions: sessions,
            activeSoundscapeID: hearthID,
            isAudioPlaying: true,
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(snapshot.activeSoundscapeID, hearthID)
        XCTAssertEqual(snapshot.activeSoundscapeName, "壁炉书房")
        XCTAssertTrue(snapshot.isAudioPlaying)
        XCTAssertEqual(snapshot.focusStats.todayFocusMinutes, 65, "今日全部 .focus 会话实际专注分钟数合计（25 + 30 + 10 = 65，与 ProfileAnalyticsService 一致）")
        XCTAssertEqual(snapshot.focusStats.currentStreakDays, 3, "连续 3 天完成专注")
        XCTAssertEqual(snapshot.focusStats.totalCompletedFocusCount, 4)
        XCTAssertEqual(snapshot.focusStats.topSoundscapeName, "深林雨夜")
        XCTAssertEqual(snapshot.featuredSoundscapes.first?.id, rainID, "收藏声景应优先排在首位")
        XCTAssertEqual(snapshot.featuredSoundscapes.first?.layerCount, 2, "静音声层不应计入活跃声层数")
    }

    /// 【业务意图】：验证 Siri 与快捷指令参数校验器对合法时长、越界时长及声景名称清洗的边界处理。
    /// 【边界条件】：验证 `0`、`1`、`180`、`181`、负数、`nil` 以及空白声景字符串。
    /// 【副作用】：纯校验，无外部副作用。
    func testAppIntentParameterValidationBoundaries() throws {
        XCTAssertNil(try HushIntentValidator.validateDurationMinutes(nil))
        XCTAssertEqual(try HushIntentValidator.validateDurationMinutes(1), 1)
        XCTAssertEqual(try HushIntentValidator.validateDurationMinutes(25), 25)
        XCTAssertEqual(try HushIntentValidator.validateDurationMinutes(180), 180)

        XCTAssertThrowsError(try HushIntentValidator.validateDurationMinutes(0)) { error in
            XCTAssertTrue(error is HushError)
        }
        XCTAssertThrowsError(try HushIntentValidator.validateDurationMinutes(-5))
        XCTAssertThrowsError(try HushIntentValidator.validateDurationMinutes(181))

        XCTAssertNil(HushIntentValidator.sanitizeSoundscapeName(nil))
        XCTAssertNil(HushIntentValidator.sanitizeSoundscapeName("   \n  "))
        XCTAssertEqual(HushIntentValidator.sanitizeSoundscapeName("  深林雨夜 "), "深林雨夜")
    }

    /// 【业务意图】：验证专注计时与独立睡眠定时器在启动、暂停、恢复及自然完成全流程中准确触发 Live Activity 生命周期钩子。
    /// 【边界条件】：使用 `StepClockStub` 极速推进时间并校验 `.focus` 与 `.sleep` 两种模式的 `start` / `update` / `end` 事件轨迹。
    /// 【副作用】：仅操作内存容器与 Spy 替身。
    @MainActor
    func testLiveActivityLifecycleHooksForFocusAndSleepTimers() async throws {
        let suiteName = "com.hush.tests.liveactivity.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suiteName)
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let sessionRepo = SwiftDataFocusSessionRepository(modelContainer: container)
        let library = DefaultSoundscapeLibraryService(repository: SwiftDataSoundscapeRepository(modelContainer: container))
        let spyEngine = ExtensionTestAudioEngineSpy()
        let spyLiveActivity = SpyLiveActivityManager()
        let eventBus = AsyncDomainEventBus()
        let clock = ExtensionTestStepClock(stepMilliseconds: 12)

        let sleepController = SleepTimerController(
            audioEngine: spyEngine,
            sessionRepository: sessionRepo,
            preferencesRepository: prefsRepo,
            eventPublisher: eventBus,
            clock: clock,
            liveActivityManager: spyLiveActivity
        )

        let focusVM = FocusTimerViewModel(
            sessionRepository: sessionRepo,
            soundscapeLibrary: library,
            preferencesRepository: prefsRepo,
            audioEngine: spyEngine,
            sleepTimer: sleepController,
            eventBus: eventBus,
            clock: clock,
            liveActivityManager: spyLiveActivity
        )
        await focusVM.loadInitialState()

        // 1. 专注计时：启动 -> 外部暂停 -> 外部恢复 -> 自然完成
        await focusVM.startFocus(durationSeconds: 3)
        XCTAssertEqual(focusVM.phase, .focusing)

        let startCount1 = await spyLiveActivity.startRecords.count
        XCTAssertEqual(startCount1, 1)
        let firstStart = await spyLiveActivity.startRecords.first
        XCTAssertEqual(firstStart?.mode, .focus)

        await focusVM.togglePauseOrResumeFromExternal()
        XCTAssertEqual(focusVM.phase, .paused)

        let pausedUpdates = await spyLiveActivity.updateRecords.filter(\.isPaused)
        XCTAssertFalse(pausedUpdates.isEmpty, "暂停专注后应向灵动岛推送暂停态")

        await focusVM.togglePauseOrResumeFromExternal()
        XCTAssertEqual(focusVM.phase, .focusing)

        for _ in 0..<80 {
            let endCount = await spyLiveActivity.endRecords.count
            if focusVM.phase == .completed && endCount >= 1 { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        XCTAssertEqual(focusVM.phase, .completed)

        let endAfterFocus = await spyLiveActivity.endRecords
        XCTAssertEqual(endAfterFocus.count, 1)
        XCTAssertEqual(endAfterFocus.first?.isCompleted, true)

        // 2. 睡眠定时器：启动 -> 自然走完淡出并收尾
        await sleepController.start(
            totalSeconds: 2,
            fadeOutSeconds: 1,
            soundscapeID: nil,
            soundscapeName: "深夜海岸"
        )
        let startCount2 = await spyLiveActivity.startRecords.count
        XCTAssertEqual(startCount2, 2)
        let secondStart = await spyLiveActivity.startRecords.last
        XCTAssertEqual(secondStart?.mode, .sleep)
        XCTAssertEqual(secondStart?.soundscapeName, "深夜海岸")

        for _ in 0..<80 {
            let endCount = await spyLiveActivity.endRecords.count
            if !sleepController.isRunning && endCount >= 2 { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        XCTAssertFalse(sleepController.isRunning)

        let endAfterSleep = await spyLiveActivity.endRecords
        XCTAssertEqual(endAfterSleep.count, 2)
        XCTAssertEqual(endAfterSleep.last?.isCompleted, true)
    }
}

/// 【职责说明】：记录测试期间 Live Activity 启动、刷新与结束调用的 Spy 替身。
/// 【设计模式】：测试替身（Spy）。
/// 【设计原则】：遵循里氏替换原则(LSP)，实现 `LiveActivityManaging`。
private actor SpyLiveActivityManager: LiveActivityManaging {
    struct StartRecord: Equatable, Sendable {
        let mode: LiveActivityMode
        let phaseLabel: String
        let soundscapeName: String
        let remainingSeconds: Int
        let totalSeconds: Int
    }

    struct UpdateRecord: Equatable, Sendable {
        let phaseLabel: String
        let soundscapeName: String
        let isPaused: Bool
        let isCompleted: Bool
        let remainingSeconds: Int
        let totalSeconds: Int
    }

    struct EndRecord: Equatable, Sendable {
        let finalPhaseLabel: String
        let soundscapeName: String
        let isCompleted: Bool
    }

    private(set) var startRecords: [StartRecord] = []
    private(set) var updateRecords: [UpdateRecord] = []
    private(set) var endRecords: [EndRecord] = []

    func startActivity(
        mode: LiveActivityMode,
        phaseLabel: String,
        soundscapeName: String,
        remainingSeconds: Int,
        totalSeconds: Int
    ) async {
        startRecords.append(
            StartRecord(
                mode: mode,
                phaseLabel: phaseLabel,
                soundscapeName: soundscapeName,
                remainingSeconds: remainingSeconds,
                totalSeconds: totalSeconds
            )
        )
    }

    func updateActivity(
        phaseLabel: String,
        soundscapeName: String,
        isPaused: Bool,
        isCompleted: Bool,
        remainingSeconds: Int,
        totalSeconds: Int
    ) async {
        updateRecords.append(
            UpdateRecord(
                phaseLabel: phaseLabel,
                soundscapeName: soundscapeName,
                isPaused: isPaused,
                isCompleted: isCompleted,
                remainingSeconds: remainingSeconds,
                totalSeconds: totalSeconds
            )
        )
    }

    func endActivity(
        finalPhaseLabel: String,
        soundscapeName: String,
        isCompleted: Bool,
        dismissalDelaySeconds: Double
    ) async {
        endRecords.append(
            EndRecord(
                finalPhaseLabel: finalPhaseLabel,
                soundscapeName: soundscapeName,
                isCompleted: isCompleted
            )
        )
    }
}

/// 【职责说明】：极速确定性测试时钟，压缩秒级等待以便毫秒级完成完整状态机测试。
/// 【设计模式】：测试替身（Fake Clock）。
/// 【设计原则】：遵循里氏替换原则(LSP)。
private final class ExtensionTestStepClock: TimerClockProtocol, @unchecked Sendable {
    private let stepNanoseconds: UInt64
    private let lock = OSAllocatedUnfairLock(initialState: Date(timeIntervalSince1970: 1_740_000_000))

    init(stepMilliseconds: UInt64 = 12) {
        self.stepNanoseconds = max(1, stepMilliseconds) * 1_000_000
    }

    func now() -> Date {
        lock.withLock { $0 }
    }

    func sleep(seconds: Double) async throws {
        try await Task.sleep(nanoseconds: stepNanoseconds)
        lock.withLock { date in
            date = date.addingTimeInterval(seconds)
        }
    }
}

/// 【职责说明】：隔离测试用音频引擎 Spy 替身，避免单测触发真机音频硬件设备。
/// 【设计模式】：测试替身（Spy）。
/// 【设计原则】：遵循里氏替换原则(LSP)。
private actor ExtensionTestAudioEngineSpy: AudioEngineControlling {
    private var state: AudioEngineLifecycleState = .idle
    private var masterVolume: Double = 0.85
    private var layers: [SoundLayer] = []

    func start() async throws {
        state = .playing
    }

    func pause() async {
        state = .paused
    }

    func stop() async {
        state = .idle
    }

    func applyLayers(_ layers: [SoundLayer]) async {
        self.layers = layers
    }

    func setMasterVolume(_ volume: Double) async {
        masterVolume = min(max(volume, 0.0), 1.0)
    }

    func fadeOutAndStop(durationSeconds: Int) async {
        state = .idle
    }

    func playCompletionChime() async {}

    func currentSnapshot() async -> AudioEngineSnapshot {
        AudioEngineSnapshot(
            state: state,
            masterVolume: masterVolume,
            activeLayerCount: layers.filter { !$0.isMuted }.count,
            sampleRate: 48_000
        )
    }

    func snapshotStream() async -> AsyncStream<AudioEngineSnapshot> {
        let initial = await currentSnapshot()
        return AsyncStream { continuation in
            continuation.yield(initial)
            continuation.finish()
        }
    }
}
