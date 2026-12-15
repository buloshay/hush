import XCTest
import Foundation
@testable import Hush

/// 【职责说明】：补盲测试节奏跟练评分窗口与倾向诊断、变速阶梯进度曲线（加速/减速/闭环）、双耳脑波频段映射与边界钳位、`AchievementCoordinator` 实时事件触发与横幅队列、以及 `HushLanguageManager` 零重启双语切换与偏好持久化。
/// 【设计模式】：参数化算法验证 + 协调器集成检验。
/// 【设计原则】：遵循单一职责原则(SRP)与高确定性原则。
@MainActor
final class Step20RhythmBinauralAchievementsLanguageTests: XCTestCase {
    // MARK: - 1. 节奏打击判定窗口 & 抢拖拍倾向诊断

    func testRhythmHitJudgmentCoversAllFourPrecisionWindows() {
        XCTAssertEqual(RhythmScoringEngine.judge(offsetMs: 0.0), .perfect)
        XCTAssertEqual(RhythmScoringEngine.judge(offsetMs: -25.0), .perfect)
        XCTAssertEqual(RhythmScoringEngine.judge(offsetMs: 25.1), .great)
        XCTAssertEqual(RhythmScoringEngine.judge(offsetMs: -55.0), .great)
        XCTAssertEqual(RhythmScoringEngine.judge(offsetMs: 55.1), .good)
        XCTAssertEqual(RhythmScoringEngine.judge(offsetMs: -95.0), .good)
        XCTAssertEqual(RhythmScoringEngine.judge(offsetMs: 95.1), .miss)
        XCTAssertEqual(RhythmScoringEngine.judge(offsetMs: .nan), .miss)
    }

    func testRhythmScoringEvaluatesExactSequenceAndEarlyLateTendency() {
        let expected: [TimeInterval] = [1.0, 2.0, 3.0, 4.0]
        let perfectTaps = expected
        let perfectSummary = RhythmScoringEngine.evaluate(expectedTimes: expected, actualTaps: perfectTaps)
        XCTAssertEqual(perfectSummary.perfectCount, 4)
        XCTAssertEqual(perfectSummary.missCount, 0)
        XCTAssertEqual(perfectSummary.accuracyScore, 100)
        XCTAssertEqual(perfectSummary.maxCombo, 4)

        // 全员显著提前抢拍 (-60ms)
        let earlyTaps = expected.map { $0 - 0.060 }
        let earlySummary = RhythmScoringEngine.evaluate(expectedTimes: expected, actualTaps: earlyTaps)
        XCTAssertEqual(earlySummary.earlyCount, 4)
        XCTAssertEqual(earlySummary.tendency, .early)

        // 全员显著拖拍 (+65ms)
        let lateTaps = expected.map { $0 + 0.065 }
        let lateSummary = RhythmScoringEngine.evaluate(expectedTimes: expected, actualTaps: lateTaps)
        XCTAssertEqual(lateSummary.lateCount, 4)
        XCTAssertEqual(lateSummary.tendency, .late)
    }

    func testRhythmScoringPenalizesExcessExtraTapsAndHandlesEmptyExpected() {
        let empty = RhythmScoringEngine.evaluate(expectedTimes: [], actualTaps: [0.5, 1.0])
        XCTAssertEqual(empty.accuracyScore, 0)
        XCTAssertEqual(empty.grade, "C")

        let clean = RhythmScoringEngine.evaluate(expectedTimes: [1.0, 2.0], actualTaps: [1.0, 2.0])
        let spam = RhythmScoringEngine.evaluate(expectedTimes: [1.0, 2.0], actualTaps: [0.2, 0.4, 0.6, 1.0, 1.4, 2.0, 2.4, 2.8])
        XCTAssertLessThan(spam.accuracyScore, clean.accuracyScore)
    }

    // MARK: - 2. 变速练习渐进/渐慢/禁用日程评估

    func testTempoRampOffModeMaintainsConstantStartBPM() {
        let schedule = TempoRampSchedule.disabled
        let res0 = TempoRampEngine.evaluate(barIndex: 0, schedule: schedule)
        let res99 = TempoRampEngine.evaluate(barIndex: 99, schedule: schedule)
        XCTAssertEqual(res0.bpm, schedule.startBPM)
        XCTAssertEqual(res99.bpm, schedule.startBPM)
        XCTAssertFalse(res99.isCompleted)
    }

    func testTempoRampAccelerandoAdvancesByBarsPerStepAndCompletesAtTarget() {
        let accel = TempoRampSchedule(mode: .accelerando, startBPM: 80, targetBPM: 100, stepBPM: 10, barsPerStep: 2)
        let b0 = TempoRampEngine.evaluate(barIndex: 0, schedule: accel)
        let b2 = TempoRampEngine.evaluate(barIndex: 2, schedule: accel)
        let b4 = TempoRampEngine.evaluate(barIndex: 4, schedule: accel)
        XCTAssertEqual(b0.bpm, 80.0, accuracy: 0.01)
        XCTAssertEqual(b2.bpm, 90.0, accuracy: 0.01)
        XCTAssertEqual(b4.bpm, 100.0, accuracy: 0.01)
        XCTAssertTrue(b4.isCompleted)
    }

    func testTempoRampRitardandoStepsDownwardToTargetAndClampsExtremes() {
        let rit = TempoRampSchedule(mode: .ritardando, startBPM: 140, targetBPM: 100, stepBPM: 20, barsPerStep: 2)
        let start = TempoRampEngine.evaluate(barIndex: 0, schedule: rit)
        let mid = TempoRampEngine.evaluate(barIndex: 2, schedule: rit)
        let end = TempoRampEngine.evaluate(barIndex: 4, schedule: rit)
        XCTAssertEqual(start.bpm, 140.0, accuracy: 0.01)
        XCTAssertEqual(mid.bpm, 120.0, accuracy: 0.01)
        XCTAssertEqual(end.bpm, 100.0, accuracy: 0.01)
        XCTAssertTrue(end.isCompleted)

        let clamped = TempoRampSchedule(mode: .accelerando, startBPM: 5, targetBPM: 999, stepBPM: 10, barsPerStep: 0)
        XCTAssertEqual(clamped.startBPM, MetronomeKernelConfig.minBPM)
        XCTAssertEqual(clamped.targetBPM, MetronomeKernelConfig.maxBPM)
        XCTAssertEqual(clamped.barsPerStep, 1)
    }

    // MARK: - 3. 读谱节奏课程目录与边界

    func testRhythmLessonCatalogAllLessonsHaveValidSignaturesAndPositiveBeats() {
        let lessons = BuiltInRhythmLessonCatalog.allLessons
        XCTAssertGreaterThanOrEqual(lessons.count, 4)
        for lesson in lessons {
            XCTAssertFalse(lesson.id.isEmpty)
            XCTAssertFalse(lesson.barPattern.isEmpty)
            XCTAssertGreaterThanOrEqual(lesson.recommendedBPM, 30)
            XCTAssertLessThanOrEqual(lesson.recommendedBPM, 308)
        }
        // 未知 lessonID 回退首页预设而不崩溃
        let fallback = BuiltInRhythmLessonCatalog.lesson(id: "non_existent_lesson")
        XCTAssertEqual(fallback.id, lessons.first?.id)
    }

    // MARK: - 4. 双耳节拍载波与差频数学边界 & 脑波频段分类

    func testBinauralBrainwaveBandCategorizesFullSpectrumAndHandlesNaN() {
        XCTAssertEqual(BinauralBrainwaveBand.band(forBeatHz: 1.5), .delta)
        XCTAssertEqual(BinauralBrainwaveBand.band(forBeatHz: 6.0), .theta)
        XCTAssertEqual(BinauralBrainwaveBand.band(forBeatHz: 10.0), .alpha)
        XCTAssertEqual(BinauralBrainwaveBand.band(forBeatHz: 20.0), .beta)
        XCTAssertEqual(BinauralBrainwaveBand.band(forBeatHz: .nan), .alpha)

        for band in BinauralBrainwaveBand.allCases {
            XCTAssertTrue(band.frequencyRangeHz.contains(band.recommendedBeatHz))
            XCTAssertTrue(BinauralBeatConfig.carrierRangeHz.contains(band.recommendedCarrierHz))
        }
    }

    func testBinauralBeatConfigLeftRightFrequenciesMaintainExactBeatSeparation() {
        let cfg = BinauralBeatConfig(carrierFrequencyHz: 200.0, beatFrequencyHz: 10.0)
        XCTAssertEqual(cfg.leftFrequencyHz, 195.0, accuracy: 0.001)
        XCTAssertEqual(cfg.rightFrequencyHz, 205.0, accuracy: 0.001)
        XCTAssertEqual(cfg.rightFrequencyHz - cfg.leftFrequencyHz, 10.0, accuracy: 0.001)

        // 极低非法输入安全钳位且保证左耳 >= 20Hz
        let low = BinauralBeatConfig(carrierFrequencyHz: .nan, beatFrequencyHz: -99.0)
        XCTAssertGreaterThanOrEqual(low.leftFrequencyHz, 20.0)
        XCTAssertTrue(low.carrierFrequencyHz.isFinite)
    }

    // MARK: - 5. AchievementCoordinator 异步评测与庆祝队列

    func testAchievementCoordinatorEvaluatesPersistsAndQueuesCelebrationBanner() async throws {
        let achRepo = SharedTestAchievementRepository()
        let sessRepo = SharedTestFocusSessionRepository(initial: [SharedTestFixtures.makeSession(mode: .focus, minutes: 25)])
        let ssRepo = SharedTestSoundscapeRepository()
        let csRepo = SharedTestCustomSoundRepository()
        let progRepo = SharedTestHealingProgramRepository()
        let haptics = SharedTestSensoryFeedback()
        let bus = SharedTestDomainEventBus()

        let coord = AchievementCoordinator(
            achievementRepository: achRepo,
            sessionRepository: sessRepo,
            soundscapeRepository: ssRepo,
            customSoundRepository: csRepo,
            programProgressRepository: progRepo,
            sensoryFeedback: haptics,
            eventSubscribing: bus
        )

        let newly = await coord.evaluateNow(suppressCelebrationIfBulk: false)
        XCTAssertFalse(newly.isEmpty)
        XCTAssertNotNil(coord.activeBannerAchievement)
        XCTAssertTrue(haptics.events.contains(.achievementUnlocked))
        let persisted = try await achRepo.fetchAllUnlocks()
        XCTAssertEqual(persisted.count, newly.count)

        coord.dismissActiveBanner()
    }

    // MARK: - 6. HushLanguageManager 双语实时切换与 `.system` 存储还原

    func testLanguageManagerSwitchesBetweenZhEnAndSystemAndPublishesEvent() async {
        let prefs = SharedTestPreferencesRepository()
        let bus = SharedTestDomainEventBus()
        let haptics = SharedTestSensoryFeedback()
        let mgr = HushLanguageManager(preferencesRepository: prefs, eventPublisher: bus, sensoryFeedback: haptics)

        await mgr.selectLanguage(.en)
        XCTAssertTrue(mgr.isEnglish)
        XCTAssertEqual(prefs.load().preferredLanguageCode, "en")

        await mgr.selectLanguage(.zhHans)
        XCTAssertFalse(mgr.isEnglish)
        XCTAssertEqual(prefs.load().preferredLanguageCode, "zh-Hans")

        await mgr.selectLanguage(.system)
        XCTAssertNil(prefs.load().preferredLanguageCode)

        let events = await bus.publishedEvents
        XCTAssertGreaterThanOrEqual(events.filter { $0 == .preferencesUpdated }.count, 3)
    }

    // MARK: - 7. 音频格式展示属性与声层默认兜底边界

    func testSoundscapeAndSoundLayerSanitizeEmptyTitlesAndOutOfBoundsNumerics() {
        let layer = SoundLayer(kind: .oceanWaves, volume: 3.5, pan: -4.2, tone: -1.0, sortOrder: -3, customSoundName: "   ")
        XCTAssertEqual(layer.volume, 1.0)
        XCTAssertEqual(layer.pan, -1.0)
        XCTAssertEqual(layer.tone, 0.0)
        XCTAssertEqual(layer.sortOrder, 0)
        XCTAssertNil(layer.customSoundName)

        let ss = Soundscape(name: "   ", layers: [layer])
        XCTAssertEqual(ss.name, "未命名声景")
    }

    func testCustomSoundFreeTextTrimmingAndEmptyNameFallback() {
        let cs = CustomSound(name: "   ", notes: "  warm  ", baseKind: .campfire, volume: .nan, tone: 2.0)
        XCTAssertEqual(cs.name, "篝火 · 自定")
        XCTAssertEqual(cs.notes, "warm")
        XCTAssertEqual(cs.volume, 0.65)
        XCTAssertEqual(cs.tone, 1.0)
    }

    func testAudioExportFormatAndDurationPresetsExposeCompleteMetadata() {
        for fmt in AudioExportFormat.allCases {
            XCTAssertFalse(fmt.displayTitle.isEmpty)
            XCTAssertFalse(fmt.fileExtension.isEmpty)
        }
        for preset in AudioExportDurationPreset.allCases {
            XCTAssertGreaterThan(preset.rawValue, 0)
        }
    }

    func testRadioCircadianSlotCoversAll24HoursCleanly() {
        var covered = Set<RadioCircadianSlot>()
        for h in 0..<24 {
            let slot = RadioCircadianSlot.forHour(h)
            covered.insert(slot)
            XCTAssertFalse(slot.displayTitle(isEnglish: false).isEmpty)
            XCTAssertFalse(slot.displayTitle(isEnglish: true).isEmpty)
            XCTAssertFalse(slot.recommendedScenarios.isEmpty)
        }
        XCTAssertEqual(covered.count, RadioCircadianSlot.allCases.count)
    }

    func testFocusSessionSanitizesNegativeNumbersAndBlankSoundscapeName() {
        let s = FocusSession(
            mode: .rhythm,
            soundscapeName: "   ",
            plannedDurationSeconds: -50,
            actualDurationSeconds: -10,
            startedAt: SharedTestFixtures.referenceDate,
            status: .completed,
            rhythmBPM: 110,
            rhythmAccuracyScore: 150
        )
        XCTAssertEqual(s.soundscapeName, "自由声景")
        XCTAssertEqual(s.plannedDurationSeconds, 0)
        XCTAssertEqual(s.actualDurationSeconds, 0)
        XCTAssertEqual(s.rhythmAccuracyScore, 100)
    }

    func testProgramEnrollmentRecordDeduplicatesAndSortsDayIndices() {
        let rec = ProgramEnrollmentRecord(
            programID: "p1",
            startedAt: SharedTestFixtures.referenceDate,
            completedDayIndices: [3, 1, 3, -2, 0, 2]
        )
        XCTAssertEqual(rec.completedDayIndices, [1, 2, 3])
    }

    func testAppPreferencesDecodeLegacyJSONMissingNewOptionalFields() throws {
        let legacyJSON = """
        {
          "themeID": "nocturnal_atelier",
          "hapticsEnabled": true,
          "completionChimeEnabled": true,
          "defaultFadeOutSeconds": 30,
          "defaultFocusMinutes": 25,
          "defaultSleepMinutes": 45,
          "customFocusPresets": [15, 25, 45],
          "customSleepPresets": [15, 30, 45],
          "lastMasterVolume": 0.75,
          "hasCompletedOnboarding": true
        }
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: legacyJSON)
        XCTAssertEqual(decoded.themeID, "nocturnal_atelier")
        XCTAssertTrue(decoded.hasCompletedOnboarding)
        XCTAssertNil(decoded.preferredLanguageCode)
        XCTAssertFalse(decoded.healthSyncEnabled)
        XCTAssertFalse(decoded.iCloudAutoBackupEnabled)
    }

    func testMacMenuAndKeyboardShortcutsRegistryAlignsWithCommands() {
        for descriptor in HushCommandCatalog.allDescriptors {
            XCTAssertFalse(descriptor.title.isEmpty)
            XCTAssertFalse(descriptor.displayShortcutBadge.isEmpty)
        }
        XCTAssertEqual(HushCommandCategory.allCases.count, 3)
    }

    func testDeterministicSplitMix64ProducesUniformIndependentStreams() {
        var rngA1 = DeterministicSplitMix64(seed: 0)
        var rngA2 = DeterministicSplitMix64(seed: 0)
        var rngB = DeterministicSplitMix64(seed: 123456)

        let seqA1 = (0..<16).map { _ in rngA1.nextUInt64() }
        let seqA2 = (0..<16).map { _ in rngA2.nextUInt64() }
        let seqB = (0..<16).map { _ in rngB.nextUInt64() }

        XCTAssertEqual(seqA1, seqA2)
        XCTAssertNotEqual(seqA1, seqB)
        var rngOnce = DeterministicSplitMix64(seed: 9)
        XCTAssertEqual(rngOnce.nextInt(upperBound: 1), 0)
    }
}
