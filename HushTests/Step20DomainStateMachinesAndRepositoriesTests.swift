import XCTest
import Foundation
@testable import Hush

/// 【职责说明】：全面补盲测试核心领域状态机与持久化契约：呼吸引导三法全周期、专注计时与睡眠定时全状态转场、全量成就规则引擎、智能通知调度、统计分析服务、SwiftData 五大仓储真实 CRUD 以及 ContentPackValidator 迁移与降级隔离。
/// 【设计模式】：单一不变式单元测试集（Single-Invariant Domain & Repository Tests）。
/// 【设计原则】：遵循单一职责原则(SRP)与隔离确定性验证原则。
@MainActor
final class Step20DomainStateMachinesAndRepositoriesTests: XCTestCase {
    // MARK: - 1. BreathingStateMachine 三种呼吸法全周期与边界

    func testBreathingBox4444CompletesFullCycleAndUpdatesCount() {
        var sm = BreathingStateMachine()
        let firstPhase = sm.start(technique: .box4444, targetCycles: 2)
        XCTAssertEqual(firstPhase, .inhale)
        XCTAssertEqual(sm.state, .running)

        // 每轮 16 秒，推进两轮共 32 秒
        let res1 = sm.advance(deltaSeconds: 4.0)
        XCTAssertEqual(res1.enteredPhase, .holdAfterInhale)
        let res2 = sm.advance(deltaSeconds: 12.0)
        XCTAssertEqual(res2.completedCyclesIncrement, 1)
        XCTAssertFalse(res2.didCompleteSession)

        let res3 = sm.advance(deltaSeconds: 16.0)
        XCTAssertTrue(res3.didCompleteSession)
        XCTAssertEqual(sm.state, .completed)
        XCTAssertEqual(sm.completedCycles, 2)
        XCTAssertEqual(sm.overallProgress, 1.0, accuracy: 0.001)
    }

    func testBreathingRelax478CadenceHasCorrectPhaseOrderAndTotalDuration() {
        var sm = BreathingStateMachine()
        _ = sm.start(technique: .relax478, targetCycles: 1)
        XCTAssertEqual(BreathingTechnique.relax478.phaseSteps.map(\.durationSeconds), [4.0, 7.0, 8.0])
        _ = sm.advance(deltaSeconds: 4.5)
        XCTAssertEqual(sm.currentStep.kind, .holdAfterInhale)
        _ = sm.advance(deltaSeconds: 7.0)
        XCTAssertEqual(sm.currentStep.kind, .exhale)
        let end = sm.advance(deltaSeconds: 8.0)
        XCTAssertTrue(end.didCompleteSession)
    }

    func testBreathingCoherent55SkipsHoldPhasesAndClampsCycleBounds() {
        var sm = BreathingStateMachine()
        _ = sm.start(technique: .coherent55, targetCycles: 0) // 钳位最小为 1
        XCTAssertEqual(sm.targetCycles, 1)
        XCTAssertEqual(BreathingTechnique.coherent55.phaseSteps.count, 2)

        _ = sm.start(technique: .coherent55, targetCycles: 99) // 钳位最大为 30
        XCTAssertEqual(sm.targetCycles, 30)
    }

    func testBreathingPauseResumeResetAndHaloExpansionRanges() {
        var sm = BreathingStateMachine()
        XCTAssertEqual(sm.haloExpansion, 0.56, accuracy: 0.001)
        _ = sm.start(technique: .box4444, targetCycles: 2)
        sm.pause()
        XCTAssertEqual(sm.state, .paused)
        let pausedAdvance = sm.advance(deltaSeconds: 4.0)
        XCTAssertEqual(pausedAdvance, .none)

        sm.resume()
        XCTAssertEqual(sm.state, .running)
        _ = sm.advance(deltaSeconds: 2.0)
        XCTAssertGreaterThanOrEqual(sm.haloExpansion, 0.2)
        XCTAssertLessThanOrEqual(sm.haloExpansion, 1.2)
        XCTAssertGreaterThanOrEqual(sm.phaseRemainingSecondsInt, 1)

        sm.reset()
        XCTAssertEqual(sm.state, .idle)
        XCTAssertEqual(sm.totalElapsedSeconds, 0.0)
    }

    func testBreathingViewModelLogsSessionAndTactileCues() async throws {
        let audio = SharedTestAudioEngineSpy()
        let sessions = SharedTestFocusSessionRepository()
        let prefs = SharedTestPreferencesRepository()
        let haptics = SharedTestSensoryFeedback()
        let clock = SharedTestClock()

        let vm = BreathingViewModel(
            audioEngine: audio,
            sessionRepository: sessions,
            preferencesRepository: prefs,
            sensoryFeedback: haptics,
            clock: clock
        )
        vm.selectTechnique(.coherent55)
        vm.selectTargetCycles(1)
        await vm.startTraining()
        XCTAssertTrue(haptics.events.contains(.breathingInhale))
        await vm.stopAndResetTraining()
        XCTAssertEqual(vm.machine.state, BreathingSessionState.idle)
    }

    // MARK: - 2. FocusTimerViewModel & SleepTimerController 全状态流转

    func testFocusTimerSelectMinutesCustomClampAndModeSwitching() {
        let audio = SharedTestAudioEngineSpy()
        let ssRepo = SharedTestSoundscapeRepository()
        let sessRepo = SharedTestFocusSessionRepository()
        let prefs = SharedTestPreferencesRepository()
        let sleep = SleepTimerController(audioEngine: audio, sessionRepository: sessRepo, preferencesRepository: prefs, clock: SharedTestClock())
        let vm = FocusTimerViewModel(
            sessionRepository: sessRepo,
            soundscapeLibrary: DefaultSoundscapeLibraryService(repository: ssRepo),
            preferencesRepository: prefs,
            audioEngine: audio,
            sleepTimer: sleep,
            clock: SharedTestClock()
        )

        vm.selectMode(.sleep)
        XCTAssertEqual(vm.selectedMode, .sleep)
        vm.selectMode(.focus)
        XCTAssertEqual(vm.selectedMode, .focus)

        vm.selectFocusMinutes(45)
        XCTAssertEqual(vm.selectedFocusMinutes, 45)
        vm.setCustomFocusMinutes(999)
        XCTAssertLessThanOrEqual(vm.selectedFocusMinutes, 180)
    }

    func testFocusTimerPauseResumeAndAbandonSavesCancelledSession() async throws {
        let audio = SharedTestAudioEngineSpy()
        let ssRepo = SharedTestSoundscapeRepository()
        let sessRepo = SharedTestFocusSessionRepository()
        let prefs = SharedTestPreferencesRepository()
        let clock = SharedTestClock()
        let sleep = SleepTimerController(audioEngine: audio, sessionRepository: sessRepo, preferencesRepository: prefs, clock: clock)
        let vm = FocusTimerViewModel(
            sessionRepository: sessRepo,
            soundscapeLibrary: DefaultSoundscapeLibraryService(repository: ssRepo),
            preferencesRepository: prefs,
            audioEngine: audio,
            sleepTimer: sleep,
            clock: clock
        )

        await vm.startFocus(durationSeconds: 120)
        XCTAssertEqual(vm.phase, FocusTimerPhase.focusing)

        await vm.pauseFocus()
        XCTAssertEqual(vm.phase, FocusTimerPhase.paused)

        await vm.resumeFocus()
        XCTAssertEqual(vm.phase, FocusTimerPhase.focusing)

        vm.requestAbandonFocus()
        XCTAssertTrue(vm.isAbandonConfirmationPresented)
        vm.cancelAbandonFocus()
        XCTAssertFalse(vm.isAbandonConfirmationPresented)

        vm.requestAbandonFocus()
        await vm.confirmAbandonFocus()
        XCTAssertEqual(vm.phase, .idle)
        let stored = try await sessRepo.fetchAll()
        XCTAssertEqual(stored.first?.status, .cancelled)
    }

    func testFocusTimerFastCompletionProducesCompletionSummaryAndChime() async throws {
        let audio = SharedTestAudioEngineSpy()
        let ssRepo = SharedTestSoundscapeRepository()
        let sessRepo = SharedTestFocusSessionRepository()
        var initialPrefs = AppPreferences.default
        initialPrefs.completionChimeEnabled = true
        let prefs = SharedTestPreferencesRepository(initial: initialPrefs)
        let clock = SharedTestClock()
        let sleep = SleepTimerController(audioEngine: audio, sessionRepository: sessRepo, preferencesRepository: prefs, clock: clock)

        let vm = FocusTimerViewModel(
            sessionRepository: sessRepo,
            soundscapeLibrary: DefaultSoundscapeLibraryService(repository: ssRepo),
            preferencesRepository: prefs,
            audioEngine: audio,
            sleepTimer: sleep,
            clock: clock
        )

        await vm.startFocus(durationSeconds: 1)
        try? await Task.sleep(nanoseconds: 100_000_000)

        XCTAssertEqual(vm.phase, .completed)
        XCTAssertNotNil(vm.completionSummary)
        let chimeCount = await audio.completionChimeCount
        XCTAssertEqual(chimeCount, 1)

        vm.dismissCompletionSummary()
        XCTAssertNil(vm.completionSummary)
        XCTAssertEqual(vm.phase, .idle)
    }

    func testSleepTimerControllerStartsCountsDownAndTriggersFadeOutAndCancel() async {
        let audio = SharedTestAudioEngineSpy()
        let sessRepo = SharedTestFocusSessionRepository()
        let prefs = SharedTestPreferencesRepository()
        let clock = SharedTestClock()

        let controller = SleepTimerController(
            audioEngine: audio,
            sessionRepository: sessRepo,
            preferencesRepository: prefs,
            clock: clock
        )
        controller.selectFadeOutSeconds(15)
        XCTAssertEqual(controller.fadeOutSeconds, 15)

        await controller.start(totalSeconds: 3, fadeOutSeconds: 1, soundscapeID: nil, soundscapeName: "测试")
        XCTAssertTrue(controller.phase == SleepTimerPhase.counting || controller.phase == SleepTimerPhase.fadingOut || controller.phase == SleepTimerPhase.completed)

        await controller.cancel()
        XCTAssertEqual(controller.phase, .idle)
    }

    // MARK: - 3. AchievementEvaluationEngine 全分类规则与防回退验证

    func testAchievementEngineEvaluatesEarlyBirdNightOwlAndFocusMilestones() {
        let cal = SharedTestFixtures.utcCalendar
        let morning = SharedTestFixtures.makeUTCDate(year: 2026, month: 12, day: 7, hour: 6, minute: 15)
        let lateNight = SharedTestFixtures.makeUTCDate(year: 2026, month: 12, day: 7, hour: 23, minute: 45)

        let morningSess = FocusSession(mode: .focus, soundscapeName: "晨", plannedDurationSeconds: 1500, actualDurationSeconds: 1500, startedAt: morning, endedAt: morning.addingTimeInterval(1500), status: .completed)
        let nightSess = FocusSession(mode: .focus, soundscapeName: "夜", plannedDurationSeconds: 1500, actualDurationSeconds: 1500, startedAt: lateNight, endedAt: lateNight.addingTimeInterval(1500), status: .completed)

        let report = AchievementEvaluationEngine.evaluate(
            input: AchievementEvaluationInput(sessions: [morningSess, nightSess], soundscapes: [], customSounds: [], programRecords: [], programs: BuiltInHealingProgramCatalog.programs),
            existingUnlocks: [],
            now: lateNight,
            calendar: cal
        )
        let newlyUnlockedIDs = Set(report.newlyUnlocked.map(\.id))
        XCTAssertTrue(newlyUnlockedIDs.contains(.firstFocus))
        XCTAssertTrue(newlyUnlockedIDs.contains(.earlyBird))
        XCTAssertTrue(newlyUnlockedIDs.contains(.nightOwl))
        XCTAssertEqual(report.totalCount, AchievementCatalog.all.count)
    }

    func testAchievementEnginePreservesExistingUnlockTimestampEvenIfHistoryDeleted() {
        let originalDate = SharedTestFixtures.makeUTCDate(year: 2026, month: 1, day: 1, hour: 8)
        let existing = [AchievementUnlockRecord(achievementID: .firstFocus, unlockedAt: originalDate, hasBeenCelebrated: true)]

        let report = AchievementEvaluationEngine.evaluate(
            input: AchievementEvaluationInput(sessions: [], soundscapes: [], customSounds: [], programRecords: [], programs: BuiltInHealingProgramCatalog.programs),
            existingUnlocks: existing,
            now: SharedTestFixtures.referenceDate,
            calendar: SharedTestFixtures.utcCalendar
        )
        let snap = report.snapshots.first { $0.definition.id == .firstFocus }
        XCTAssertEqual(snap?.isUnlocked, true)
        XCTAssertEqual(snap?.unlockedAt, originalDate, "已成就绝不因历史记录清空而回退丢失")
        XCTAssertTrue(report.newlyUnlocked.isEmpty)
    }

    func testAchievementEngineEvaluatesStoriesProgramsBreathingCustomSoundsAndSoundBath() {
        let bathSessions = (0..<5).map { idx in
            SharedTestFixtures.makeSession(mode: .soundBath, minutes: 14, daysAgo: idx, tuningHz: 528)
        }
        let breatheSess = FocusSession(
            mode: .breathing,
            soundscapeName: "呼吸",
            plannedDurationSeconds: 180,
            actualDurationSeconds: 180,
            startedAt: SharedTestFixtures.referenceDate,
            endedAt: SharedTestFixtures.referenceDate.addingTimeInterval(180),
            status: .completed,
            breathingCycles: 12
        )
        let customSounds = (0..<3).map { SharedTestFixtures.makeCustomSound(index: $0, baseKind: .rain) }
        let favorites = (0..<3).map { idx in
            Soundscape(name: "Fav\(idx)", layers: [SoundLayer(kind: .rain)], isFavorite: true, isBuiltIn: false)
        }

        let report = AchievementEvaluationEngine.evaluate(
            input: AchievementEvaluationInput(
                sessions: bathSessions + [breatheSess],
                soundscapes: favorites,
                customSounds: customSounds,
                programRecords: [],
                programs: BuiltInHealingProgramCatalog.programs,
                completedStoriesCount: 5,
                completedRelaxationScriptsCount: 4
            ),
            existingUnlocks: [],
            now: SharedTestFixtures.referenceDate,
            calendar: SharedTestFixtures.utcCalendar
        )

        let ids = Set(report.newlyUnlocked.map(\.id))
        XCTAssertTrue(ids.contains(.firstSoundBath))
        XCTAssertTrue(ids.contains(.soundBathResonator5))
        XCTAssertTrue(ids.contains(.harmonicAlchemist))
        XCTAssertTrue(ids.contains(.firstBreathing))
        XCTAssertTrue(ids.contains(.customSound1))
    }

    // MARK: - 4. SmartNotificationPlanner & SmartNotificationCoordinator

    func testSmartNotificationPlannerMasterSwitchOffReturnsEmpty() {
        let config = NotificationReminderConfig(isMasterEnabled: false, focusReminder: FocusReminderSettings(isEnabled: true), streakProtection: StreakProtectionSettings(isEnabled: true), bedtimeCue: BedtimeCueSettings(isEnabled: true), programReminder: ProgramCheckInReminderSettings(isEnabled: true))
        let plans = SmartNotificationPlanner.buildPlans(config: config, sessions: [], programRecords: [])
        XCTAssertTrue(plans.isEmpty)
    }

    func testSmartNotificationPlannerSkipsStreakProtectionWhenAlreadyFocusedToday() {
        let cal = SharedTestFixtures.utcCalendar
        let morning = SharedTestFixtures.makeUTCDate(year: 2026, month: 12, day: 7, hour: 9)
        let noon = SharedTestFixtures.makeUTCDate(year: 2026, month: 12, day: 7, hour: 12)
        let yesterday = SharedTestFixtures.makeUTCDate(year: 2026, month: 12, day: 6, hour: 9)

        let sessionsWithToday = [
            FocusSession(mode: .focus, soundscapeName: "A", plannedDurationSeconds: 1500, actualDurationSeconds: 1500, startedAt: yesterday, endedAt: yesterday.addingTimeInterval(1500), status: .completed),
            FocusSession(mode: .focus, soundscapeName: "B", plannedDurationSeconds: 1500, actualDurationSeconds: 1500, startedAt: morning, endedAt: morning.addingTimeInterval(1500), status: .completed)
        ]

        let cfg = NotificationReminderConfig(
            isMasterEnabled: true,
            focusReminder: FocusReminderSettings(isEnabled: true, weekdays: [2, 4]),
            streakProtection: StreakProtectionSettings(isEnabled: true, time: ReminderTimeOfDay(hour: 21, minute: 0), minimumStreakDays: 1),
            bedtimeCue: BedtimeCueSettings(isEnabled: true),
            programReminder: ProgramCheckInReminderSettings(isEnabled: false)
        )

        let focusedPlans = SmartNotificationPlanner.buildPlans(config: cfg, sessions: sessionsWithToday, programRecords: [], now: noon, calendar: cal)
        XCTAssertFalse(focusedPlans.contains(where: { $0.category == .streakProtection }), "当日已专注则不应重复推送连胜断档警告")
        XCTAssertTrue(focusedPlans.contains(where: { $0.category == .bedtimeCue && $0.interruptionTier == .passive }))

        let unfocusedPlans = SmartNotificationPlanner.buildPlans(config: cfg, sessions: [sessionsWithToday[0]], programRecords: [], now: noon, calendar: cal)
        XCTAssertTrue(unfocusedPlans.contains(where: { $0.category == .streakProtection && $0.interruptionTier == .timeSensitive }))
    }

    func testSmartNotificationCoordinatorHandlesDeniedPermissionGracefully() async {
        let scheduler = SharedTestNotificationScheduler(permissionStatus: .denied, authorizationGrantedResult: false)
        var prefsVal = AppPreferences.default
        prefsVal.notificationConfig = NotificationReminderConfig(isMasterEnabled: true)
        let prefs = SharedTestPreferencesRepository(initial: prefsVal)
        let sessRepo = SharedTestFocusSessionRepository()
        let progRepo = SharedTestHealingProgramRepository()

        let coord = SmartNotificationCoordinator(
            scheduler: scheduler,
            preferencesRepository: prefs,
            sessionRepository: sessRepo,
            programProgressRepository: progRepo
        )
        let granted = await coord.requestAuthorizationAndSync()
        XCTAssertFalse(granted)
        let pending = await coord.pendingCount()
        XCTAssertEqual(pending, 0)
    }

    // MARK: - 5. ProfileAnalyticsService 统计与极端边界

    func testProfileAnalyticsEmptyDatasetYieldsZeroOverviewAndEmptyInsights() {
        let cal = SharedTestFixtures.utcCalendar
        let now = SharedTestFixtures.referenceDate
        let overview = ProfileAnalyticsService.computeOverview(sessions: [], now: now, calendar: cal)
        XCTAssertEqual(overview.totalFocusSeconds, 0)
        XCTAssertEqual(overview.currentStreakDays, 0)
        XCTAssertEqual(overview.longestStreakDays, 0)

        let trend = ProfileAnalyticsService.computeFocusTrend(sessions: [], range: .thirtyDays, now: now, calendar: cal)
        XCTAssertEqual(trend.count, 30)
        XCTAssertTrue(trend.allSatisfy { $0.focusMinutes == 0 })

        let insights = ProfileAnalyticsService.computeInsights(sessions: [], soundscapes: [])
        XCTAssertTrue(insights.topSoundscapes.isEmpty)
        XCTAssertTrue(insights.layerStats.isEmpty)
    }

    func testProfileAnalyticsStreakSurvivesYesterdayAndBreaksAfterGap() {
        let cal = SharedTestFixtures.utcCalendar
        let today = SharedTestFixtures.referenceDate
        // 昨天 + 前天完成，今天未开始 -> 当前连胜 2 天
        let yesterdayOnly = [
            SharedTestFixtures.makeSession(mode: .focus, minutes: 20, daysAgo: 1),
            SharedTestFixtures.makeSession(mode: .focus, minutes: 20, daysAgo: 2),
            SharedTestFixtures.makeSession(mode: .focus, minutes: 20, daysAgo: 5)
        ]
        let ovActive = ProfileAnalyticsService.computeOverview(sessions: yesterdayOnly, now: today, calendar: cal)
        XCTAssertEqual(ovActive.currentStreakDays, 2)
        XCTAssertEqual(ovActive.longestStreakDays, 2)

        // 最近完成都在 2 天以前 -> 当前连胜 0，历史最长仍保留 3
        let oldStreak = [
            SharedTestFixtures.makeSession(mode: .focus, minutes: 20, daysAgo: 3),
            SharedTestFixtures.makeSession(mode: .focus, minutes: 20, daysAgo: 4),
            SharedTestFixtures.makeSession(mode: .focus, minutes: 20, daysAgo: 5)
        ]
        let ovBroken = ProfileAnalyticsService.computeOverview(sessions: oldStreak, now: today, calendar: cal)
        XCTAssertEqual(ovBroken.currentStreakDays, 0)
        XCTAssertEqual(ovBroken.longestStreakDays, 3)
    }

    func testProfileAnalyticsCSVExportEscapesQuotesAndIncludesHeaders() {
        let s = FocusSession(mode: .focus, soundscapeName: "Night \"Rain\", Study", plannedDurationSeconds: 1500, actualDurationSeconds: 1500, startedAt: SharedTestFixtures.referenceDate, endedAt: SharedTestFixtures.referenceDate.addingTimeInterval(1500), status: .completed)
        let csv = ProfileAnalyticsService.exportCSV(sessions: [s])
        XCTAssertTrue(csv.contains("Night \"\"Rain\"\", Study"))
        XCTAssertGreaterThan(csv.split(separator: "\n").count, 1)
    }

    // MARK: - 6. SwiftData 五大仓储完整内存库 CRUD 闭环

    func testSwiftDataAllFiveRepositoriesFullCRUDRoundTrip() async throws {
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)

        // 1) SoundscapeRepo
        let ssRepo = SwiftDataSoundscapeRepository(modelContainer: container)
        let ss = SharedTestFixtures.makeSoundscape(name: "SwiftData 声景")
        try await ssRepo.save(ss)
        let fetchedSS = try await ssRepo.fetch(id: ss.id)
        XCTAssertEqual(fetchedSS?.name, "SwiftData 声景")
        try await ssRepo.delete(id: ss.id)
        let afterDeleteSS = try await ssRepo.fetch(id: ss.id)
        XCTAssertNil(afterDeleteSS)

        // 2) FocusSessionRepo
        let sessRepo = SwiftDataFocusSessionRepository(modelContainer: container)
        let sess = SharedTestFixtures.makeSession(mode: .soundBath, minutes: 20, tuningHz: 528)
        try await sessRepo.save(sess)
        let allSess = try await sessRepo.fetchAll()
        XCTAssertEqual(allSess.first?.soundBathTuningHz, 528)
        try await sessRepo.deleteAll()
        let emptySess = try await sessRepo.fetchAll()
        XCTAssertTrue(emptySess.isEmpty)

        // 3) CustomSoundRepo
        let csRepo = SwiftDataCustomSoundRepository(modelContainer: container)
        let cs = SharedTestFixtures.makeCustomSound(index: 5, baseKind: .tuningForkSet)
        try await csRepo.save(cs)
        let loadedCS = try await csRepo.fetch(id: cs.id)
        XCTAssertEqual(loadedCS?.baseKind, .tuningForkSet)
        try await csRepo.delete(id: cs.id)
        let deletedCS = try await csRepo.fetch(id: cs.id)
        XCTAssertNil(deletedCS)

        // 4) ProgramProgressRepo
        let progRepo = SwiftDataProgramProgressRepository(modelContainer: container)
        let rec = ProgramEnrollmentRecord(programID: "prog_deep_sleep", startedAt: SharedTestFixtures.referenceDate, completedDayIndices: [1, 2, 3])
        try await progRepo.save(rec)
        let fetchedRec = try await progRepo.fetch(programID: "prog_deep_sleep")
        XCTAssertEqual(fetchedRec?.completedDayIndices, [1, 2, 3])
        try await progRepo.delete(programID: "prog_deep_sleep")
        let deletedRec = try await progRepo.fetch(programID: "prog_deep_sleep")
        XCTAssertNil(deletedRec)

        // 5) AchievementRepo 幂等首 unlock + 庆祝更新
        let achRepo = SwiftDataAchievementRepository(modelContainer: container)
        let firstDate = SharedTestFixtures.makeUTCDate(year: 2026, month: 5, day: 1)
        try await achRepo.saveUnlock(AchievementUnlockRecord(achievementID: .firstFocus, unlockedAt: firstDate, hasBeenCelebrated: false))
        try await achRepo.saveUnlock(AchievementUnlockRecord(achievementID: .firstFocus, unlockedAt: Date(), hasBeenCelebrated: true))
        let unlocks = try await achRepo.fetchAllUnlocks()
        XCTAssertEqual(unlocks.count, 1)
        XCTAssertEqual(unlocks.first?.unlockedAt, firstDate)
        try await achRepo.markCelebrated(id: .firstFocus)
        let celebrated = try await achRepo.fetchAllUnlocks()
        XCTAssertEqual(celebrated.first?.hasBeenCelebrated, true)
    }

    // MARK: - 7. ContentPackValidator 损坏数据隔离与兜底回滚

    func testContentPackValidatorRecoversGracefullyFromCorruptedPayloads() {
        let corrupted = SharedTestFixtures.makeCorruptedContentPayloads()
        let catalog = HushContentPackRegistry.load(from: corrupted)
        XCTAssertTrue(catalog.didDegradeGracefully)
        XCTAssertFalse(catalog.diagnostics.isEmpty)
        XCTAssertFalse(catalog.soundscapes.isEmpty, "损坏内容包必须兜底回落启用内建核心声景")
    }
}
