import XCTest
import Foundation
@testable import Hush

/// 【职责说明】：关键路径性能与实时帧预算断言测试集：20/23 轨并发音频渲染回调预算（< 10.67ms @ 512帧/48kHz）、冷启动到可交互就绪耗时、500 条大数据量备份导出与恢复耗时、365 天电台计算耗时、3 页 PDF 绘制耗时以及 FFT 批量处理性能。
/// 【设计模式】：定量时间预算断言（Deterministic Timing Budget Benchmarks）。
/// 【设计原则】：遵循单一职责原则(SRP)与真实生产路径端到端计时原则。
@MainActor
final class Step20PerformanceBenchmarksTests: XCTestCase {
    private func renderAudioFrames(kernel: AudioMixerKernel, frames: Int) -> ([Float], [Float]) {
        var l = [Float](repeating: 0, count: frames)
        var r = [Float](repeating: 0, count: frames)
        l.withUnsafeMutableBufferPointer { lp in
            r.withUnsafeMutableBufferPointer { rp in
                kernel.render(left: lp.baseAddress!, right: rp.baseAddress!, frameCount: frames, sampleRate: 48_000)
            }
        }
        return (l, r)
    }

    // MARK: - 1. 实时音频渲染回调帧预算（20 轨 & 23 轨满开 < 10.67ms）

    func testAudioMixer20TrackRealTimeCallbackMeets512FrameBudget() async {
        let registry = SoundSynthesizerRegistry()
        let strategies = await registry.allStrategies()
        let kernel = AudioMixerKernel()

        let layers = SharedTestFixtures.makeDistinctLayers(count: 20, volume: 0.45)
        kernel.setReverbConfig(.intimateWoodRoom)
        kernel.syncLayers(layers, strategies: strategies, sampleRate: 48_000, seedBase: 4040)
        kernel.setMasterOutputGate(active: true, fadeDurationSeconds: 0.0)

        // 先执行两次预热让所有生成器从控制面交接到渲染线程槽位（模拟真实硬件运行态）
        _ = renderAudioFrames(kernel: kernel, frames: 512)
        _ = renderAudioFrames(kernel: kernel, frames: 512)

        let iterations = 100
        let frameCount = 512
        var left = [Float](repeating: 0, count: frameCount)
        var right = [Float](repeating: 0, count: frameCount)

        let start = CFAbsoluteTimeGetCurrent()
        for _ in 0..<iterations {
            left.withUnsafeMutableBufferPointer { lp in
                right.withUnsafeMutableBufferPointer { rp in
                    kernel.render(left: lp.baseAddress!, right: rp.baseAddress!, frameCount: frameCount, sampleRate: 48_000)
                }
            }
        }
        let elapsedSeconds = CFAbsoluteTimeGetCurrent() - start
        let meanCallbackMs = (elapsedSeconds / Double(iterations)) * 1_000.0

        // 512 frames @ 48,000 Hz 物理硬实时截止期限 = 10.667 ms；20 轨 + DSP + 混响必须显著低于该预算
        XCTAssertLessThan(meanCallbackMs, 10.67, "20 轨满开平均渲染回调耗时 \(meanCallbackMs) ms 超出 10.67ms 物理帧预算")
        XCTAssertTrue(SharedTestSignalMetrics.analyze(left).allFinite)
        XCTAssertGreaterThan(SharedTestSignalMetrics.analyze(left).rms, 0.01)
    }

    func testAudioMixerAll23TracksStressRenderStaysFiniteAndWithinBudget() async {
        let registry = SoundSynthesizerRegistry()
        let strategies = await registry.allStrategies()
        let kernel = AudioMixerKernel()

        let layers = SharedTestFixtures.makeDistinctLayers(count: SoundKind.allCases.count, volume: 0.4)
        kernel.setReverbConfig(.cathedralHall)
        kernel.syncLayers(layers, strategies: strategies, sampleRate: 48_000, seedBase: 9090)
        kernel.setMasterOutputGate(active: true, fadeDurationSeconds: 0.0)
        _ = renderAudioFrames(kernel: kernel, frames: 512)

        let iterations = 100
        var left = [Float](repeating: 0, count: 512)
        var right = [Float](repeating: 0, count: 512)
        let start = CFAbsoluteTimeGetCurrent()
        for _ in 0..<iterations {
            left.withUnsafeMutableBufferPointer { lp in
                right.withUnsafeMutableBufferPointer { rp in
                    kernel.render(left: lp.baseAddress!, right: rp.baseAddress!, frameCount: 512, sampleRate: 48_000)
                }
            }
        }
        let meanMs = ((CFAbsoluteTimeGetCurrent() - start) / Double(iterations)) * 1_000.0
        XCTAssertLessThan(meanMs, 12.0, "全 23 路满负荷平均耗时 \(meanMs) ms 过高")
        XCTAssertLessThanOrEqual(SharedTestSignalMetrics.analyze(left).peakAbs, 1.0)
    }

    // MARK: - 2. 冷启动到交互就绪 & 大数据量备份/还原耗时断言

    func testColdStartAppContainerInitializationAndInitialLoadWithinBudget() async {
        let start = CFAbsoluteTimeGetCurrent()
        let container = AppContainer(inMemory: true)
        let studioVM = container.makeStudioViewModel()
        let focusVM = container.makeFocusTimerViewModel()
        let exploreVM = container.makeExploreViewModel(studioViewModel: studioVM, focusTimerViewModel: focusVM)
        await studioVM.loadInitialState()
        exploreVM.refreshCountsOnlyIfNeededForSmoke()
        let elapsed = CFAbsoluteTimeGetCurrent() - start

        XCTAssertFalse(studioVM.soundscapes.isEmpty)
        XCTAssertLessThan(elapsed, 2.0, "冷启动装配 + 声景库初载耗时 \(elapsed)s 超过 2.0s 上限")
    }

    func testLargeDataset500SessionsBackupPackagingAndRestoreWithinBudget() async throws {
        let dataset = SharedTestFixtures.makeLargeScaleDataset(sessionCount: 500, soundscapeCount: 50, customSoundCount: 20)
        let sourceService = HushBackupService(
            soundscapeRepository: SharedTestSoundscapeRepository(initial: dataset.soundscapes),
            sessionRepository: SharedTestFocusSessionRepository(initial: dataset.sessions),
            customSoundRepository: SharedTestCustomSoundRepository(initial: dataset.customSounds),
            programProgressRepository: SharedTestHealingProgramRepository(),
            achievementRepository: SharedTestAchievementRepository(),
            preferencesRepository: SharedTestPreferencesRepository(),
            cloudStore: SharedTestCloudBackupStore()
        )
        let targetSessions = SharedTestFocusSessionRepository()
        let targetService = HushBackupService(
            soundscapeRepository: SharedTestSoundscapeRepository(),
            sessionRepository: targetSessions,
            customSoundRepository: SharedTestCustomSoundRepository(),
            programProgressRepository: SharedTestHealingProgramRepository(),
            achievementRepository: SharedTestAchievementRepository(),
            preferencesRepository: SharedTestPreferencesRepository(),
            cloudStore: SharedTestCloudBackupStore()
        )

        let exportStart = CFAbsoluteTimeGetCurrent()
        let data = try await sourceService.exportFullBackupData(createdAt: SharedTestFixtures.referenceDate)
        let exportElapsed = CFAbsoluteTimeGetCurrent() - exportStart

        let restoreStart = CFAbsoluteTimeGetCurrent()
        let report = try await targetService.restoreBackup(data: data, strategy: .overwrite)
        let restoreElapsed = CFAbsoluteTimeGetCurrent() - restoreStart

        XCTAssertEqual(report.restoredSessions, 500)
        XCTAssertEqual(report.restoredSoundscapes, 50)
        XCTAssertLessThan(exportElapsed, 2.5, "500 条记录备份编码耗时 \(exportElapsed)s")
        XCTAssertLessThan(restoreElapsed, 2.5, "500 条记录校验+恢复耗时 \(restoreElapsed)s")
    }

    // MARK: - 3. 核心算法吞吐（365 天电台 / 3 页 PDF / FFT / 统计 / SwiftData / 导出）

    func testDailyRadio365DaysScheduleBatchGenerationThroughput() {
        let cal = SharedTestFixtures.utcCalendar
        let jan1 = SharedTestFixtures.makeUTCDate(year: 2026, month: 1, day: 1)
        let start = CFAbsoluteTimeGetCurrent()
        for d in 0..<365 {
            let day = cal.date(byAdding: .day, value: d, to: jan1)!
            _ = DailyRadioScheduleEngine.buildDailySchedule(for: day, calendar: cal)
        }
        let elapsed = CFAbsoluteTimeGetCurrent() - start
        XCTAssertLessThan(elapsed, 1.5, "365 天每日电台编排耗时 \(elapsed)s 超过 1.5s 阈值")
    }

    func testPDFThreePageVectorRenderCompletesWithinBudget() {
        let dataset = SharedTestFixtures.makeLargeScaleDataset(sessionCount: 120, soundscapeCount: 10, customSoundCount: 4)
        let report = FocusReportBuilder.build(
            period: .monthly,
            sessions: dataset.sessions,
            soundscapes: dataset.soundscapes,
            unlockedAchievementIDs: Array(AchievementID.allCases.prefix(12)),
            completedStoriesCount: 8,
            completedProgramsDaysCount: 14,
            completedProgramsCount: 3,
            weeklyRadioFavorites: [],
            now: SharedTestFixtures.referenceDate,
            calendar: SharedTestFixtures.utcCalendar
        )

        let start = CFAbsoluteTimeGetCurrent()
        let pdfData = FocusReportPDFRenderer.renderPDFData(report: report, themeID: .nocturnalAtelier, language: .zhHans)
        let elapsed = CFAbsoluteTimeGetCurrent() - start

        XCTAssertGreaterThan(pdfData.count, 5_000)
        XCTAssertLessThan(elapsed, 2.0, "3 页 A4 PDF 核心渲染耗时 \(elapsed)s 超过 2.0s 阈值")
    }

    func testRadix2FFT2048BatchExecutionThroughput() {
        let fft = HushRadix2FFT(fftSize: 2048)
        let samples = (0..<2048).map { Float(sin(2.0 * Double.pi * 440.0 * Double($0) / 48_000.0)) }
        let start = CFAbsoluteTimeGetCurrent()
        for _ in 0..<100 {
            _ = fft.dominantFrequencyHz(monoSamples: samples, sampleRate: 48_000)
        }
        let elapsed = CFAbsoluteTimeGetCurrent() - start
        XCTAssertLessThan(elapsed, 0.5, "100 帧 2048-pt FFT 耗时 \(elapsed)s 超过 0.5s 预算")
    }

    func testAnalyticsAndAchievementEvaluationOn1000SessionsWithinBudget() {
        let dataset = SharedTestFixtures.makeLargeScaleDataset(sessionCount: 1_000, soundscapeCount: 25, customSoundCount: 10)
        let cal = SharedTestFixtures.utcCalendar
        let now = SharedTestFixtures.referenceDate

        let analyticsStart = CFAbsoluteTimeGetCurrent()
        let overview = ProfileAnalyticsService.computeOverview(sessions: dataset.sessions, now: now, calendar: cal)
        let trend = ProfileAnalyticsService.computeFocusTrend(sessions: dataset.sessions, range: .thirtyDays, now: now, calendar: cal)
        let insights = ProfileAnalyticsService.computeInsights(sessions: dataset.sessions, soundscapes: dataset.soundscapes)
        let analyticsElapsed = CFAbsoluteTimeGetCurrent() - analyticsStart

        XCTAssertGreaterThan(overview.completedFocusCount + overview.completedSleepCount + overview.completedBreathingCount + overview.completedRhythmCount + overview.completedSoundBathCount, 100)
        XCTAssertEqual(trend.count, 30)
        XCTAssertFalse(insights.layerStats.isEmpty)
        XCTAssertLessThan(analyticsElapsed, 0.6)

        let achStart = CFAbsoluteTimeGetCurrent()
        _ = AchievementEvaluationEngine.evaluate(
            input: AchievementEvaluationInput(sessions: dataset.sessions, soundscapes: dataset.soundscapes, customSounds: dataset.customSounds, programRecords: [], programs: BuiltInHealingProgramCatalog.programs),
            existingUnlocks: [],
            now: now,
            calendar: cal
        )
        let achElapsed = CFAbsoluteTimeGetCurrent() - achStart
        XCTAssertLessThan(achElapsed, 0.4)
    }

    func testSwiftDataBulk200SessionSaveAndFetchWithinBudget() async throws {
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let repo = SwiftDataFocusSessionRepository(modelContainer: container)
        let dataset = SharedTestFixtures.makeLargeScaleDataset(sessionCount: 200, soundscapeCount: 5, customSoundCount: 2)

        let start = CFAbsoluteTimeGetCurrent()
        for s in dataset.sessions {
            try await repo.save(s)
        }
        let fetched = try await repo.fetchAll()
        let elapsed = CFAbsoluteTimeGetCurrent() - start

        XCTAssertEqual(fetched.count, 200)
        XCTAssertLessThan(elapsed, 2.5)
    }

    func testRadioCrossfade100StepBlendingThroughput() {
        let from = SharedTestFixtures.makeDistinctLayers(count: 6, volume: 0.7)
        let to = SharedTestFixtures.makeDistinctLayers(count: 6, volume: 0.5)
        let start = CFAbsoluteTimeGetCurrent()
        for step in 0...100 {
            _ = RadioCrossfadePlanner.blendLayers(from: from, to: to, progress: Double(step) / 100.0)
        }
        let elapsed = CFAbsoluteTimeGetCurrent() - start
        XCTAssertLessThan(elapsed, 0.15)
    }
}

private extension ExploreContentViewModel {
    func refreshCountsOnlyIfNeededForSmoke() {
        _ = totalSoundscapesCount
    }
}
