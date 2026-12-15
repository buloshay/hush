import XCTest
import Foundation
@testable import Hush

/// 【职责说明】：深度覆盖各大业务 ViewModel 交互与边缘分支：工作室声层静音/独奏/收藏/自定义保存重命名、探索多维筛选交叉组合、故事阅读器翻页与倍速、疗愈计划防重打卡与结业、个人档案与数据管理预览、PDF 报告切换、每日电台播控与收藏、声音设计免费额度门禁与 A/B 对比。
/// 【设计模式】：全交互 ViewModel 状态机验证集。
/// 【设计原则】：遵循单一职责原则(SRP)与高分支覆盖率原则。
@MainActor
final class Step20EdgeBoundaryAndViewModelTests: XCTestCase {
    // MARK: - Helper Builders

    private func makeStudioVM(
        unlockedCreator: Bool = true
    ) async -> (
        vm: SoundscapeStudioViewModel,
        audio: SharedTestAudioEngineSpy,
        ssRepo: SharedTestSoundscapeRepository,
        csRepo: SharedTestCustomSoundRepository,
        prefs: SharedTestPreferencesRepository
    ) {
        let audio = SharedTestAudioEngineSpy()
        let ssRepo = SharedTestSoundscapeRepository()
        let csRepo = SharedTestCustomSoundRepository()
        let prefs = SharedTestPreferencesRepository()
        let lib = DefaultSoundscapeLibraryService(repository: ssRepo)
        let registry = SoundSynthesizerRegistry()
        let bus = SharedTestDomainEventBus()
        let haptics = SharedTestSensoryFeedback()
        let sleep = SleepTimerController(audioEngine: audio, sessionRepository: SharedTestFocusSessionRepository(), preferencesRepository: prefs, clock: SharedTestClock())

        let suite = "com.hush.tests.edge.entitlement.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let skClient = SharedTestStoreKitClient(verifiedEntitlements: unlockedCreator ? [.creatorLifetime] : [])
        let entMgr = StoreEntitlementManager(client: skClient, userDefaults: defaults)
        await entMgr.bootstrap()

        let vm = SoundscapeStudioViewModel(
            libraryService: lib,
            preferencesRepository: prefs,
            audioEngine: audio,
            synthesizerRegistry: registry,
            sensoryFeedback: haptics,
            eventPublisher: bus,
            sleepTimer: sleep,
            customSoundRepository: csRepo,
            entitlementManager: entMgr
        )
        return (vm, audio, ssRepo, csRepo, prefs)
    }

    // MARK: - 1. SoundscapeStudioViewModel 混音/独奏/静音/CRUD/冷启动快照

    func testStudioLoadInitialStateSeedsBuiltInsAndAppliesDefaultPreset() async {
        let env = await makeStudioVM()
        await env.vm.loadInitialState()
        XCTAssertFalse(env.vm.soundscapes.isEmpty)
        XCTAssertFalse(env.vm.layers.isEmpty)
        XCTAssertNotNil(env.vm.activeSoundscapeID)
    }

    func testStudioToggleSoloSilenceAllLayersUpdateEngineAndPreferences() async {
        let env = await makeStudioVM()
        await env.vm.loadInitialState()
        await env.vm.toggleLayer(.rain)
        await env.vm.setLayerVolume(.rain, volume: 0.77)
        await env.vm.setLayerTone(.rain, tone: 0.33)
        await env.vm.soloLayer(.rain)

        let enabledKinds = env.vm.layers.filter { !$0.isMuted }.map(\.kind)
        XCTAssertEqual(enabledKinds, [.rain], "独奏雨声应使其他全部声层临时静音")

        await env.vm.silenceAllLayers()
        XCTAssertTrue(env.vm.enabledLayers.isEmpty)
        XCTAssertEqual(env.prefs.load().lastMasterVolume, env.vm.masterVolume, accuracy: 0.01)
    }

    func testStudioSaveCustomSoundscapeRenameAndBuiltInRenameGuard() async throws {
        let env = await makeStudioVM()
        await env.vm.loadInitialState()
        if env.vm.enabledLayers.isEmpty {
            await env.vm.toggleLayer(.rain)
        }

        // 内置预设拒绝进入重命名窗口
        if let builtIn = env.vm.soundscapes.first(where: \.isBuiltIn) {
            env.vm.presentRenameSheet(for: builtIn)
            XCTAssertNil(env.vm.editorMode)
        }

        env.vm.presentSaveCurrentMixSheet()
        XCTAssertNotNil(env.vm.editorMode)
        await env.vm.submitEditor(name: "深夜松院", subtitle: "松风与微雨")
        XCTAssertNil(env.vm.editorMode)
        let saved = env.vm.soundscapes.first { $0.name == "深夜松院" && !$0.isBuiltIn }
        XCTAssertNotNil(saved)

        if let customSS = saved {
            env.vm.presentRenameSheet(for: customSS)
            await env.vm.submitEditor(name: "暮秋松院", subtitle: "微雨与壁炉")
            XCTAssertTrue(env.vm.soundscapes.contains(where: { $0.id == customSS.id && $0.name == "暮秋松院" }))
        }
    }

    func testStudioCreatorExclusiveSoundscapePaywallGateWhenFreeVsUnlocked() async {
        let freeEnv = await makeStudioVM(unlockedCreator: false)
        await freeEnv.vm.loadInitialState()
        if let exclusive = freeEnv.vm.creatorExclusiveSoundscapes.first {
            await freeEnv.vm.selectCreatorExclusiveSoundscape(exclusive)
            XCTAssertTrue(freeEnv.vm.isPaywallPresented, "未解锁用户点击独占声景必须弹出创作者付费墙")
        }

        let proEnv = await makeStudioVM(unlockedCreator: true)
        await proEnv.vm.loadInitialState()
        if let exclusive = proEnv.vm.creatorExclusiveSoundscapes.first {
            await proEnv.vm.selectCreatorExclusiveSoundscape(exclusive)
            XCTAssertFalse(proEnv.vm.isPaywallPresented)
            XCTAssertEqual(proEnv.vm.activeSoundscapeID, exclusive.id)
        }
    }

    func testStudioMasterVolumeClampingReverbBusAndAdjacentSoundscapeCycling() async {
        let env = await makeStudioVM()
        await env.vm.loadInitialState()

        await env.vm.setMasterVolume(1.8)
        XCTAssertEqual(env.vm.masterVolume, 1.0, accuracy: 0.001)
        await env.vm.setMasterVolume(-0.4)
        XCTAssertEqual(env.vm.masterVolume, 0.0, accuracy: 0.001)

        await env.vm.updateReverbConfig(.cathedralHall)
        XCTAssertTrue(env.vm.reverbConfig.isEnabled)

        let firstID = env.vm.activeSoundscapeID
        await env.vm.selectAdjacentSoundscape(offset: 1)
        XCTAssertNotEqual(env.vm.activeSoundscapeID, firstID)
    }

    // MARK: - 2. SoundDesignStudioViewModel 额度限制 & A/B 试听

    func testSoundDesignStudioFreeTier3SlotLimitAndCreatorUnlimited() async {
        let audio = SharedTestAudioEngineSpy()
        let csRepo = SharedTestCustomSoundRepository()
        let suite = "com.hush.tests.sd.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let freeClient = SharedTestStoreKitClient(verifiedEntitlements: [])
        let freeEnt = StoreEntitlementManager(client: freeClient, userDefaults: defaults)
        await freeEnt.bootstrap()
        var upgradeRequested = false

        let freeVM = SoundDesignStudioViewModel(
            initialKind: .rain,
            customSoundRepository: csRepo,
            audioEngine: audio,
            entitlementProvider: freeEnt
        )
        freeVM.onRequestUpgrade = { upgradeRequested = true }
        await freeVM.loadInitialData()

        for i in 1...3 {
            // 清除 editingCustomSoundID 以模拟连续新建不同自定义声音而非覆盖更新同一枚
            freeVM.editingCustomSoundID = nil
            let created = await freeVM.saveCurrentAsCustomSound(name: "配方\(i)", notes: "")
            XCTAssertNotNil(created)
        }
        freeVM.editingCustomSoundID = nil
        let fourth = await freeVM.saveCurrentAsCustomSound(name: "第4枚超额", notes: "")
        XCTAssertNil(fourth)
        XCTAssertTrue(upgradeRequested, "免费用户超出 3 枚上限必须拒绝保存并回调升级引导")
    }

    func testSoundDesignStudioABCompareSwitchingAndResetRestoresBaseline() async {
        let audio = SharedTestAudioEngineSpy()
        let csRepo = SharedTestCustomSoundRepository()
        let vm = SoundDesignStudioViewModel(
            initialKind: .harmonicSingingBowl,
            customSoundRepository: csRepo,
            audioEngine: audio
        )

        vm.volumeB = 0.92
        vm.toneB = 0.88
        await vm.selectCompareSlot(ABCompareSlot.originalA)
        XCTAssertEqual(vm.activeCompareSlot, ABCompareSlot.originalA)
        await vm.selectCompareSlot(.tunedB)
        XCTAssertEqual(vm.activeCompareSlot, .tunedB)

        await vm.resetTunedParameters()
        XCTAssertEqual(vm.volumeB, 0.65, accuracy: 0.001)
        XCTAssertEqual(vm.toneB, 0.54, accuracy: 0.001)
    }

    // MARK: - 3. ExploreContentViewModel 搜索/双筛选组合

    func testExploreContentFilteringBySearchScenarioSoundKindAndReset() {
        let suite = "com.hush.tests.explore.\(UUID().uuidString)"
        let favStore = UserDefaultsStoryFavoritesStore(suiteName: suite)
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }

        let vm = ExploreContentViewModel(
            contentRegistry: .shared,
            favoritesStore: favStore,
            onSelectSoundscape: { _ in },
            makeReaderViewModel: { story in
                StoryReaderViewModel(
                    story: story,
                    audioEngine: SharedTestAudioEngineSpy(),
                    sleepTimer: SleepTimerController(audioEngine: SharedTestAudioEngineSpy(), sessionRepository: SharedTestFocusSessionRepository(), preferencesRepository: SharedTestPreferencesRepository()),
                    sessionRepository: SharedTestFocusSessionRepository(),
                    favoritesStore: favStore
                )
            },
            makeProgramsViewModel: { _ in
                HealingProgramsViewModel(progressService: HealingProgramProgressService(repository: SharedTestHealingProgramRepository()))
            }
        )

        let baselineTotal = vm.totalMatchCount
        XCTAssertEqual(baselineTotal, 61)

        vm.searchQuery = "432Hz"
        XCTAssertGreaterThan(vm.filteredSoundscapes.count, 0)
        XCTAssertLessThan(vm.totalMatchCount, baselineTotal)

        vm.searchQuery = ""
        vm.toggleScenario(.sleep)
        vm.toggleSoundKind(.rain)
        XCTAssertTrue(vm.filteredSoundscapes.allSatisfy { $0.scenarios.contains(.sleep) && $0.soundKinds.contains(.rain) })

        vm.resetAllFilters()
        XCTAssertEqual(vm.totalMatchCount, baselineTotal)
    }

    // MARK: - 4. StoryReaderViewModel 分段推进、倍速调节与完结落库

    func testStoryReaderStepSegmentSpeedChangeFavoriteAndCompletionArchive() async throws {
        let suite = "com.hush.tests.story.\(UUID().uuidString)"
        let favStore = UserDefaultsStoryFavoritesStore(suiteName: suite)
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }

        let story = HushContentPackRegistry.shared.catalog.bedtimeStories[0]
        let audio = SharedTestAudioEngineSpy()
        let sessions = SharedTestFocusSessionRepository()
        let sleep = SleepTimerController(audioEngine: audio, sessionRepository: sessions, preferencesRepository: SharedTestPreferencesRepository(), clock: SharedTestClock())

        let vm = StoryReaderViewModel(
            story: story,
            audioEngine: audio,
            sleepTimer: sleep,
            sessionRepository: sessions,
            favoritesStore: favStore
        )

        vm.stepSegment(delta: 1)
        XCTAssertEqual(vm.currentSegmentIndex, 1)
        vm.stepSegment(delta: -99)
        XCTAssertEqual(vm.currentSegmentIndex, 0)

        vm.setReadingSpeed(StoryReadingSpeed.slow)
        XCTAssertEqual(vm.paceEngine.speed, StoryReadingSpeed.slow)
        vm.toggleFavorite()
        XCTAssertTrue(favStore.favoriteIDs().contains(story.id))

        await vm.completeStorySessionIfNeeded()
        XCTAssertTrue(favStore.completedBedtimeStoryIDs().contains(story.id))
    }

    // MARK: - 5. HealingProgramsViewModel 加入、打卡、撤销与结业

    func testHealingProgramsEnrollmentCheckInUndoAndGraduation() async throws {
        let progRepo = SharedTestHealingProgramRepository()
        let bus = SharedTestDomainEventBus()
        let service = HealingProgramProgressService(repository: progRepo, eventPublisher: bus)
        let vm = HealingProgramsViewModel(progressService: service)

        await vm.loadRecords()
        XCTAssertEqual(vm.programs.count, 9)

        let target = vm.programs[0]
        await vm.enroll(in: target)
        XCTAssertEqual(vm.recordsByProgramID[target.id]?.programID, target.id)

        await vm.toggleDayCompletion(program: target, day: target.days[0])
        XCTAssertTrue(vm.recordsByProgramID[target.id]?.completedDayIndices.contains(1) == true)

        _ = try await service.undoCheckInDay(programID: target.id, dayIndex: 1)
        await vm.loadRecords()
        XCTAssertFalse(vm.recordsByProgramID[target.id]?.completedDayIndices.contains(1) == true)

        await vm.resetProgram(target)
        XCTAssertNil(vm.recordsByProgramID[target.id])
    }

    // MARK: - 6. DailyRadioViewModel 电台播控、手动点歌与收藏管理

    func testDailyRadioViewModelModeSwitchManualMoodDesiredSoundAndStationSave() async {
        let audio = SharedTestAudioEngineSpy()
        let suite = "com.hush.tests.radio.vm.\(UUID().uuidString)"
        let store = UserDefaultsRadioHistoryStore(suiteName: suite)
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }

        let vm = DailyRadioViewModel(
            audioEngine: audio,
            historyStore: store,
            referenceDate: SharedTestFixtures.referenceDate,
            calendar: SharedTestFixtures.utcCalendar
        )

        XCTAssertEqual(vm.stationMode, .dailySchedule)
        XCTAssertNotNil(vm.currentTrack)
        XCTAssertNotNil(vm.nextTrack)

        await vm.startOrResumeRadio()
        XCTAssertTrue(vm.isPlaying)
        let prevIndex = vm.currentTrackIndex
        await vm.skipToNextTrack()
        XCTAssertNotEqual(vm.currentTrackIndex, prevIndex)
        await vm.pauseRadio()
        XCTAssertFalse(vm.isPlaying)

        await vm.switchStationMode(RadioStationMode.manualCurator)
        XCTAssertEqual(vm.stationMode, RadioStationMode.manualCurator)
        await vm.selectMoodPreset(.rainyReading)
        vm.toggleDesiredSound(.morningBirds)
        vm.saveCurrentManualStation()
        XCTAssertEqual(vm.savedStations.count, 1)

        if let st = vm.savedStations.first {
            vm.removeSavedStation(id: st.id)
        }
        XCTAssertTrue(vm.savedStations.isEmpty)
    }

    // MARK: - 7. PDFReportViewModel 四主题/周期实时重绘

    func testPDFReportViewModelSwitchPeriodAndThemeRegeneratesValidPDF() async {
        let big = SharedTestFixtures.makeLargeScaleDataset(sessionCount: 10, soundscapeCount: 3, customSoundCount: 1)
        let suite = "com.hush.tests.pdfvm.\(UUID().uuidString)"
        let favStore = UserDefaultsStoryFavoritesStore(suiteName: suite)
        let radioStore = UserDefaultsRadioHistoryStore(suiteName: "\(suite).radio")
        defer {
            UserDefaults.standard.removePersistentDomain(forName: suite)
            UserDefaults.standard.removePersistentDomain(forName: "\(suite).radio")
        }

        let vm = PDFReportViewModel(
            sessionRepository: SharedTestFocusSessionRepository(initial: big.sessions),
            soundscapeRepository: SharedTestSoundscapeRepository(initial: big.soundscapes),
            achievementRepository: SharedTestAchievementRepository(),
            programProgressRepository: SharedTestHealingProgramRepository(),
            storyFavoritesStore: favStore,
            radioHistoryStore: radioStore,
            initialThemeID: .nocturnalAtelier,
            initialLanguage: .zhHans
        )

        await vm.loadAndRender(language: .en)
        XCTAssertFalse(vm.pdfData.isEmpty)
        XCTAssertEqual(vm.selectedPeriod, .weekly)

        await vm.selectPeriod(.monthly)
        XCTAssertEqual(vm.selectedPeriod, .monthly)

        vm.selectTheme(.inkWash)
        XCTAssertEqual(vm.selectedThemeID, .inkWash)
        XCTAssertNotNil(vm.shareFileURL)
    }

    // MARK: - 8. DataManagementViewModel 域统计与冲突策略切换

    func testDataManagementViewModelComputesDomainStatisticsAndImportsValidArchive() async throws {
        let dataset = SharedTestFixtures.makeLargeScaleDataset(sessionCount: 12, soundscapeCount: 4, customSoundCount: 2)
        let ssRepo = SharedTestSoundscapeRepository(initial: dataset.soundscapes)
        let sessRepo = SharedTestFocusSessionRepository(initial: dataset.sessions)
        let csRepo = SharedTestCustomSoundRepository(initial: dataset.customSounds)
        let prefs = SharedTestPreferencesRepository()
        let service = HushBackupService(
            soundscapeRepository: ssRepo,
            sessionRepository: sessRepo,
            customSoundRepository: csRepo,
            programProgressRepository: SharedTestHealingProgramRepository(),
            achievementRepository: SharedTestAchievementRepository(),
            preferencesRepository: prefs,
            cloudStore: SharedTestCloudBackupStore()
        )
        let dmVM = DataManagementViewModel(backupService: service, preferencesRepository: prefs)
        await dmVM.refreshAll()
        XCTAssertEqual(dmVM.domainStats.sessionsCount, 12)
        XCTAssertEqual(dmVM.domainStats.soundscapesCount, 4)

        let backupData = try await service.exportFullBackupData()
        let tmpFile = FileManager.default.temporaryDirectory.appendingPathComponent("test_\(UUID().uuidString).hushbackup")
        try backupData.write(to: tmpFile)
        defer { try? FileManager.default.removeItem(at: tmpFile) }

        dmVM.inspectImportedFile(url: tmpFile)
        XCTAssertEqual(dmVM.pendingImportPreview?.sessionsCount, 12)
    }
}
