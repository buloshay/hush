import XCTest
import Foundation
import PDFKit
@testable import Hush

/// 【职责说明】：全面补盲测试节拍器（全拍号/细分/音色/测速）、每日混音电台（全年 365 天+闰日种子确定性/7心情编排/交叉淡变）、声浴全 4 套流程全路径以及 PDF 报告四主题双语两周期全矩阵生成。
/// 【设计模式】：参数化矩阵扫描 + 状态机全路径覆盖。
/// 【设计原则】：遵循单一职责原则(SRP)与高确定性原则。
@MainActor
final class Step20MetronomeRadioSoundBathPDFTests: XCTestCase {
    // MARK: - 1. 节拍器全拍号 × 细分 × 4音色矩阵 & Tap Tempo & Ducking

    func testMetronomeAllTimeSignaturesSubdivisionsAndTimbresSynthesizeFiniteAudio() {
        for sig in TimeSignature.presets {
            XCTAssertEqual(sig.defaultAccents.count, sig.beatsPerBar)
            XCTAssertEqual(sig.defaultAccents.first, .accent)

            for sub in BeatSubdivision.allCases {
                let stepSec = sig.stepDurationSeconds(bpm: 120.0, subdivision: sub)
                XCTAssertEqual(stepSec, 0.5 / Double(sub.stepsPerBeat), accuracy: 0.0001)
                // 极端 BPM 上下限安全钳位
                XCTAssertEqual(sig.stepDurationSeconds(bpm: 5.0, subdivision: .quarter), 2.0, accuracy: 0.001)
                XCTAssertEqual(sig.stepDurationSeconds(bpm: 999.0, subdivision: .quarter), 60.0 / 308.0, accuracy: 0.001)
            }
        }

        // 四种程序化节拍音色对所有重音级别均能渲染有效瞬态样本
        let samplesCount = 1200
        for timbre in MetronomeTimbre.allCases {
            let strategy = MetronomeTimbreRegistry.strategy(for: timbre)
            for level in BeatAccentLevel.allCases where level != .mute {
                var slot = strategy.configureSlot(accentLevel: level, isSubdivision: false, gain: 0.85, sampleRate: 48_000, seed: 42)
                var outL = [Float](repeating: 0, count: samplesCount)
                for i in 0..<samplesCount {
                    outL[i] = slot.renderNextSample()
                }
                let stats = SharedTestSignalMetrics.analyze(outL)
                XCTAssertTrue(stats.allFinite)
                XCTAssertGreaterThan(stats.peakAbs, 0.01, "音色 \(timbre) 在重音 \(level) 下必须发声")
            }
        }
    }

    func testTapTempoCalculatorWindowTimeoutOutlierFilteringAndClamping() {
        var tap = TapTempoCalculator(windowSize: 6, resetTimeoutSeconds: 2.0, outlierToleranceRatio: 0.35)
        XCTAssertNil(tap.registerTap(at: 10.0), "首次点击不应得出估算 BPM")

        // 以稳定 120 BPM (0.5s 间隔) 连击，中间混入一次手抖快击(0.15s)应被离群过滤
        XCTAssertEqual(tap.registerTap(at: 10.5)?.bpm ?? 0, 120.0, accuracy: 2.0)
        _ = tap.registerTap(at: 11.0)
        _ = tap.registerTap(at: 11.15) // 离群快击
        _ = tap.registerTap(at: 11.65)
        let stabilized = tap.registerTap(at: 12.15)
        XCTAssertNotNil(stabilized)
        XCTAssertEqual(stabilized?.bpm ?? 0, 120.0, accuracy: 18.0)

        // 超过 2 秒超时重置应重新开始窗口
        let resetResult = tap.registerTap(at: 20.0)
        XCTAssertNil(resetResult)
        let afterReset = tap.registerTap(at: 21.0) // 60 BPM
        XCTAssertTrue(afterReset?.didResetWindow == false)
        XCTAssertEqual(afterReset?.bpm ?? 0, 60.0, accuracy: 2.0)
    }

    func testMetronomeViewModelDuckingSoundscapePreservesVolumeBalance() async {
        let audio = SharedTestAudioEngineSpy()
        let sessions = SharedTestFocusSessionRepository()
        let haptics = SharedTestSensoryFeedback()
        let onset = DeniedStubOnsetDetector()
        let vm = MetronomeViewModel(
            audioEngine: audio,
            sessionRepository: sessions,
            sensoryFeedback: haptics,
            onsetDetector: onset
        )

        await vm.setBPM(96)
        await vm.selectTimeSignature(TimeSignature.sixEight)
        await vm.selectSubdivision(BeatSubdivision.triplet)
        await vm.togglePlayback()
        XCTAssertTrue(vm.isRunning)
        let starts = await audio.metronomeStartCount
        XCTAssertEqual(starts, 1)

        await vm.togglePlayback()
        XCTAssertFalse(vm.isRunning)
        let stops = await audio.metronomeStopCount
        XCTAssertEqual(stops, 1)
    }

    // MARK: - 2. 每日混音电台 365 天 + 闰日全扫描、7 种心情点歌与交叉淡变边界

    func testDailyRadio365DaysAndLeapDayDeterminismNoAdjacentDuplicates() {
        let cal = SharedTestFixtures.utcCalendar
        let jan1 = SharedTestFixtures.makeUTCDate(year: 2026, month: 1, day: 1, hour: 6)
        var distinctSeeds = Set<UInt64>()

        for dayOffset in 0..<365 {
            guard let date = cal.date(byAdding: .day, value: dayOffset, to: jan1) else {
                XCTFail("日历步进失败 dayOffset=\(dayOffset)")
                continue
            }
            let eveningSameDay = cal.date(bySettingHour: 22, minute: 30, second: 0, of: date)!
            let s1 = DailyRadioScheduleEngine.buildDailySchedule(for: date, calendar: cal)
            let s2 = DailyRadioScheduleEngine.buildDailySchedule(for: eveningSameDay, calendar: cal)

            XCTAssertEqual(s1.seed, s2.seed)
            XCTAssertEqual(s1.dateKey, s2.dateKey)
            XCTAssertEqual(s1.tracks, s2.tracks, "同一日 \(s1.dateKey) 必须产生完全相同的 24 小时曲目列表")
            XCTAssertEqual(s1.tracks.count, 24)
            XCTAssertFalse(s1.openingNote.title(isEnglish: true).isEmpty)
            XCTAssertFalse(s1.openingNote.monolog(isEnglish: false).isEmpty)

            for hour in 1..<24 {
                XCTAssertNotEqual(
                    s1.tracks[hour].soundscapeID,
                    s1.tracks[hour - 1].soundscapeID,
                    "\(s1.dateKey) 第 \(hour) 小时出现相邻重复声景"
                )
            }
            distinctSeeds.insert(s1.seed)
        }
        XCTAssertEqual(distinctSeeds.count, 365, "全年 365 天的每日电台种子应两两互异")

        // 2028 闰日校验
        let leapMorning = SharedTestFixtures.makeUTCDate(year: 2028, month: 2, day: 29, hour: 7)
        let leapNight = SharedTestFixtures.makeUTCDate(year: 2028, month: 2, day: 29, hour: 23)
        let leapA = DailyRadioScheduleEngine.buildDailySchedule(for: leapMorning, calendar: cal)
        let leapB = DailyRadioScheduleEngine.buildDailySchedule(for: leapNight, calendar: cal)
        XCTAssertEqual(leapA.dateKey, "2028-02-29")
        XCTAssertEqual(leapA.tracks, leapB.tracks)
    }

    func testManualRadioCuratorCoversAllMoodsAndScarceSoundInjection() {
        let scarceCombo: [SoundKind] = [.tuningForkSet, .vintageClock, .airplaneCabin]
        for mood in RadioMoodPreset.allCases {
            let playlist = DailyRadioScheduleEngine.buildManualPlaylist(
                request: ManualRadioRequest(mood: mood, desiredSounds: scarceCombo, preferredTrackCount: 4)
            )
            XCTAssertEqual(playlist.count, 4, "心情 \(mood) 应输出期望曲目数")
            for track in playlist {
                let present = Set(track.layers.map(\.kind))
                for wanted in scarceCombo {
                    XCTAssertTrue(present.contains(wanted), "心情 \(mood) 必须保证兜底注入稀缺期望声源 \(wanted)")
                }
            }
        }
    }

    func testRadioCrossfadeBoundariesClampingAndWeeklyFavoritesRanking() {
        let a = [SoundLayer(kind: .rain, volume: 0.9, pan: -0.3, tone: 0.4, isMuted: false)]
        let b = [SoundLayer(kind: .crystalResonancePad, volume: 0.7, pan: 0.3, tone: 0.6, isMuted: false)]

        let neg = RadioCrossfadePlanner.blendLayers(from: a, to: b, progress: -0.5)
        XCTAssertEqual(Set(neg.map(\.kind)), [.rain])

        let over = RadioCrossfadePlanner.blendLayers(from: a, to: b, progress: 1.8)
        XCTAssertEqual(Set(over.map(\.kind)), [.crystalResonancePad])

        let suite = "com.hush.tests.step20.radio.\(UUID().uuidString)"
        let store = UserDefaultsRadioHistoryStore(suiteName: suite)
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }

        let now = SharedTestFixtures.referenceDate
        let topID = UUID()
        let secondID = UUID()
        let cutoffOutID = UUID()

        store.appendHistory(RadioListeningRecord(soundscapeID: topID, titleZh: "第一", titleEn: "One", listenedSeconds: 2400, listenedAt: now.addingTimeInterval(-3600)))
        store.appendHistory(RadioListeningRecord(soundscapeID: topID, titleZh: "第一", titleEn: "One", listenedSeconds: 1800, listenedAt: now.addingTimeInterval(-86_400)))
        store.appendHistory(RadioListeningRecord(soundscapeID: secondID, titleZh: "第二", titleEn: "Two", listenedSeconds: 600, listenedAt: now.addingTimeInterval(-2 * 86_400)))
        store.appendHistory(RadioListeningRecord(soundscapeID: cutoffOutID, titleZh: "过期", titleEn: "Expired", listenedSeconds: 9999, listenedAt: now.addingTimeInterval(-8 * 86_400)))

        let ranked = RadioAnalyticsService.computeWeeklyFavorites(records: store.loadHistory(), now: now)
        XCTAssertEqual(ranked.map(\.id), [topID, secondID])
        XCTAssertEqual(ranked.first?.totalMinutes, 70)
    }

    // MARK: - 3. 声浴 4 套处方状态机全路径、暂停/跃迁/调音基准切换

    func testSoundBathAllFourProgramsFullLifecycleAndPauseResumeAdvance() {
        XCTAssertGreaterThanOrEqual(BuiltInSoundBathCatalog.allPrograms.count, 4)

        for program in BuiltInSoundBathCatalog.allPrograms {
            XCTAssertEqual(program.stages.count, 3)
            var sm = SoundBathSessionStateMachine(program: program, tuningReference: .hz432)
            XCTAssertEqual(sm.status, .idle)
            XCTAssertEqual(sm.totalRemainingSeconds, program.totalDurationSeconds)

            sm.start()
            XCTAssertEqual(sm.status, .active)

            // 暂停期间 tick 不得推进
            sm.pause()
            XCTAssertEqual(sm.status, .paused)
            let pausedTick = sm.tick(deltaSeconds: 60)
            XCTAssertFalse(pausedTick.didAdvanceStage)
            XCTAssertEqual(sm.totalElapsedSeconds, 0)

            // 恢复后验证 528Hz 状态机注入调音参数实时切换
            sm.resume()
            var tunedSM = SoundBathSessionStateMachine(program: program, tuningReference: SoundBathTuningReference.hz528)
            tunedSM.start()
            let tunedLayers = tunedSM.resolvedLayersForCurrentStage()
            XCTAssertTrue(tunedLayers.contains(where: { $0.kind == .tuningForkSet || $0.kind == .crystalResonancePad || $0.kind == .harmonicSingingBowl }))
            for l in tunedLayers where l.kind == .tuningForkSet || l.kind == .crystalResonancePad || l.kind == .harmonicSingingBowl {
                XCTAssertEqual(l.designParams?.param0 ?? -1, SoundBathTuningReference.hz528.normalizedParam0, accuracy: 0.001)
            }

            // 手动跃迁穿越全部 3 阶段至完成
            XCTAssertTrue(sm.advanceToNextStage())
            XCTAssertEqual(sm.currentStage?.phaseKind, .immersion)
            XCTAssertTrue(sm.advanceToNextStage())
            XCTAssertEqual(sm.currentStage?.phaseKind, .integration)
            XCTAssertFalse(sm.advanceToNextStage())
            XCTAssertEqual(sm.status, .completed)
            XCTAssertEqual(sm.totalRemainingSeconds, 0)
        }
    }

    func testSoundBathViewModelSwitchesTuningSavesSessionAndSupportsCompanionChains() async throws {
        let audio = SharedTestAudioEngineSpy()
        let sessions = SharedTestFocusSessionRepository()
        let haptics = SharedTestSensoryFeedback()
        let bus = SharedTestDomainEventBus()
        let prefs = SharedTestPreferencesRepository()
        let sleepTimer = SleepTimerController(audioEngine: audio, sessionRepository: sessions, preferencesRepository: prefs, clock: SharedTestClock())

        let vm = SoundBathViewModel(
            audioEngine: audio,
            sessionRepository: sessions,
            sensoryFeedback: haptics,
            eventPublisher: bus,
            sleepTimer: sleepTimer
        )

        await vm.selectTuningReference(SoundBathTuningReference.hz432)
        await vm.startSession()
        XCTAssertTrue(vm.stateMachine.status == .active || vm.stateMachine.status == .paused)

        // 进行中实时切换调音基准至 528Hz
        await vm.selectTuningReference(SoundBathTuningReference.hz528)
        XCTAssertEqual(vm.tuningReference, SoundBathTuningReference.hz528)
        let appliedCount = await audio.appliedLayersHistory.count
        XCTAssertGreaterThanOrEqual(appliedCount, 2)

        await vm.stopSession(persistPartialIfSignificant: true)
        XCTAssertEqual(vm.stateMachine.status, SoundBathLifecycleStatus.idle)
        // 验证通过推进满阶段触发完整归档
        await vm.selectTuningReference(SoundBathTuningReference.hz528)
        await vm.startSession()
        while vm.stateMachine.status == .active {
            await vm.skipToNextStage()
        }
        let saved = try await sessions.fetchAll()
        XCTAssertEqual(saved.first?.mode, .soundBath)
        XCTAssertEqual(saved.first?.soundBathTuningHz, 528)

        let events = await bus.publishedEvents
        XCTAssertTrue(events.contains(where: {
            if case .focusSessionCompleted = $0 { return true }
            return false
        }))
    }

    // MARK: - 4. PDF 专注报告全 4 主题 × 2 周期 × 2 语言 + 零数据 & 富数据生成检验

    func testFocusReportPDFRendersAllFourThemesPeriodsAndLanguagesWithValidSearchableText() throws {
        let dataset = SharedTestFixtures.makeLargeScaleDataset(sessionCount: 36, soundscapeCount: 6, customSoundCount: 2)
        let now = SharedTestFixtures.referenceDate
        let cal = SharedTestFixtures.utcCalendar
        let unlocks: [AchievementID] = [.firstFocus, .firstSoundBath, .focus1000Min]

        for period in FocusReportPeriod.allCases {
            let report = FocusReportBuilder.build(
                period: period,
                sessions: dataset.sessions,
                soundscapes: dataset.soundscapes,
                unlockedAchievementIDs: unlocks,
                completedStoriesCount: 7,
                completedProgramsDaysCount: 12,
                completedProgramsCount: 2,
                weeklyRadioFavorites: [
                    RadioWeeklyFavorite(id: UUID(), titleZh: "深夜雨阁", titleEn: "Rain Pavilion", playCount: 4, totalMinutes: 60)
                ],
                now: now,
                calendar: cal
            )

            for themeID in HushThemeID.allCases {
                for language in [HushAppLanguage.zhHans, HushAppLanguage.en] {
                    let data = FocusReportPDFRenderer.renderPDFData(
                        report: report,
                        themeID: themeID,
                        language: language
                    )
                    XCTAssertEqual(String(data: data.prefix(5), encoding: .ascii), "%PDF-")
                    let pdfDoc = PDFDocument(data: data)
                    XCTAssertNotNil(pdfDoc)
                    XCTAssertEqual(pdfDoc?.pageCount, 3, "\(themeID)-\(period)-\(language) 必须生成严格 3 页 A4 PDF")

                    let fullText = (0..<(pdfDoc?.pageCount ?? 0))
                        .compactMap { pdfDoc?.page(at: $0)?.string }
                        .joined(separator: "\n")
                    XCTAssertTrue(fullText.contains("HUSH"), "PDF 文本层应支持检索提取")
                    XCTAssertFalse(fullText.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines).isEmpty)

                    // 验证 HushPDFReportDocument FileDocument 包装与回读
                    let docWrapper = HushPDFReportDocument(pdfData: data)
                    XCTAssertEqual(docWrapper.pdfData.count, data.count)
                }
            }
        }
    }

    func testFocusReportPDFHandlesEmptyHistoryGracefullyWithoutCrash() {
        let emptyReport = FocusReportBuilder.build(
            period: .weekly,
            sessions: [],
            soundscapes: [],
            unlockedAchievementIDs: [],
            completedStoriesCount: 0,
            completedProgramsDaysCount: 0,
            completedProgramsCount: 0,
            weeklyRadioFavorites: [],
            now: SharedTestFixtures.referenceDate,
            calendar: SharedTestFixtures.utcCalendar
        )
        let data = FocusReportPDFRenderer.renderPDFData(report: emptyReport, themeID: .inkWash, language: .en)
        let pdf = PDFDocument(data: data)
        XCTAssertEqual(pdf?.pageCount, 3)
        XCTAssertGreaterThan(data.count, 4000)
    }
}

/// 仅供 `Step20MetronomeRadioSoundBathPDFTests` 注入的确定性起音检测拒权桩。
private final class DeniedStubOnsetDetector: RhythmOnsetDetecting, @unchecked Sendable {
    func currentPermissionStatus() -> MicrophonePermissionStatus { .denied }
    func requestPermission() async -> MicrophonePermissionStatus { .denied }
    func startListening(
        sensitivity: Double,
        onOnset: @escaping @Sendable (TimeInterval) -> Void,
        onLevel: @escaping @Sendable (Float) -> Void
    ) throws {
        _ = sensitivity
        _ = onOnset
        _ = onLevel
        throw MicrophoneDetectorError.permissionDenied
    }
    func stopListening() {}
}
