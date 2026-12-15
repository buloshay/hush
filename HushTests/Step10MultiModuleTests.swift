import Foundation
import XCTest
@testable import Hush

/// 【职责说明】：全面检验第 10 步五大新交付模块：呼吸训练状态机与统计区分、多日疗愈计划打卡、24 枚成就判定引擎、智能本地通知规划及分享长图渲染。
/// 【设计模式】：全隔离领域/基础设施/渲染综合测试套件（Step 10 Comprehensive Verification Suite）。
/// 【设计原则】：遵循单一职责原则(SRP)与可重复确定性测试规范，显式注入固定时钟与日历基准。
final class Step10MultiModuleTests: XCTestCase {
    // MARK: - 1. 呼吸训练状态机、潮汐联动与统计区分

    /// 【业务意图】：验证箱式（4-4-4-4）、4-7-8、相干（5-5）三种呼吸法相位流转、暂停恢复、音量调制安全域及 `.breathing` 统计独立核算。
    /// 【边界条件】：单轮跨越与小数余量累加不得产生相位丢失；呼吸记录不污染专注连胜天数。
    /// 【副作用】：使用纯内存 SwiftData 容器校验持久化与统计服务。
    func testBreathingStateMachineAllThreeTechniquesPhasesCyclesAndModulation() async throws {
        // 1) 箱式呼吸 4-4-4-4 两轮验证
        var boxMachine = BreathingStateMachine()
        let initialPhase = boxMachine.start(technique: .box4444, targetCycles: 2)
        XCTAssertEqual(initialPhase, .inhale)
        XCTAssertEqual(boxMachine.state, .running)
        XCTAssertEqual(boxMachine.currentStep.kind, .inhale)

        let r1 = boxMachine.advance(deltaSeconds: 4.0)
        XCTAssertEqual(r1.enteredPhase, .holdAfterInhale)
        XCTAssertEqual(boxMachine.currentStep.kind, .holdAfterInhale)

        // 暂停期间推进时间应保持冻结
        boxMachine.pause()
        XCTAssertEqual(boxMachine.state, .paused)
        let rPaused = boxMachine.advance(deltaSeconds: 10.0)
        XCTAssertEqual(rPaused, .none)
        XCTAssertEqual(boxMachine.currentStep.kind, .holdAfterInhale)

        boxMachine.resume()
        let r2 = boxMachine.advance(deltaSeconds: 4.0)
        XCTAssertEqual(r2.enteredPhase, .exhale)
        let r3 = boxMachine.advance(deltaSeconds: 4.0)
        XCTAssertEqual(r3.enteredPhase, .holdAfterExhale)
        let r4 = boxMachine.advance(deltaSeconds: 4.0)
        XCTAssertEqual(r4.completedCyclesIncrement, 1)
        XCTAssertFalse(r4.didCompleteSession)
        XCTAssertEqual(r4.enteredPhase, .inhale)

        // 跨越完整第二轮 (16s) 直接完成
        let rFinish = boxMachine.advance(deltaSeconds: 16.0)
        XCTAssertTrue(rFinish.didCompleteSession)
        XCTAssertEqual(boxMachine.completedCycles, 2)
        XCTAssertEqual(boxMachine.state, .completed)

        // 2) 4-7-8 与 5-5 相干相位长度验证
        XCTAssertEqual(BreathingTechnique.relax478.phaseSteps.map(\.durationSeconds), [4.0, 7.0, 8.0])
        XCTAssertEqual(BreathingTechnique.coherent55.phaseSteps.map(\.durationSeconds), [5.0, 5.0])

        // 3) 声景音量潮汐调制范围验证（0.84 ~ 1.12 安全收敛）
        for p in stride(from: 0.0, through: 1.0, by: 0.25) {
            let mInhale = BreathingPhaseKind.inhale.soundscapeVolumeMultiplier(phaseProgress: p)
            let mExhale = BreathingPhaseKind.exhale.soundscapeVolumeMultiplier(phaseProgress: p)
            XCTAssertGreaterThanOrEqual(mInhale, 0.83)
            XCTAssertLessThanOrEqual(mInhale, 1.13)
            XCTAssertGreaterThanOrEqual(mExhale, 0.83)
            XCTAssertLessThanOrEqual(mExhale, 1.13)
        }

        // 4) 呼吸训练记录写入 SwiftData 并校验统计独立区分，且不影响专注 Streak
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let sessionRepo = SwiftDataFocusSessionRepository(modelContainer: container)

        let refNow = fixedDate(year: 2026, month: 6, day: 15, hour: 10, minute: 0)
        let breathingSession = FocusSession(
            mode: .breathing,
            soundscapeName: "箱式稳心呼吸 · 深林雨夜",
            plannedDurationSeconds: 128,
            actualDurationSeconds: 128,
            startedAt: refNow,
            endedAt: refNow.addingTimeInterval(128),
            status: .completed,
            breathingCycles: 8
        )
        try await sessionRepo.save(breathingSession)

        let stored = try await sessionRepo.fetchAll()
        XCTAssertEqual(stored.count, 1)
        XCTAssertEqual(stored.first?.mode, .breathing)
        XCTAssertEqual(stored.first?.breathingCycles, 8)

        let overview = ProfileAnalyticsService.computeOverview(
            sessions: stored,
            now: refNow,
            calendar: utcCalendar()
        )
        XCTAssertEqual(overview.completedBreathingCount, 1)
        XCTAssertEqual(overview.totalBreathingSeconds, 128)
        XCTAssertEqual(overview.totalBreathingCycles, 8)
        XCTAssertEqual(overview.currentStreakDays, 0, "纯呼吸训练不应伪造专注连胜天数")
        XCTAssertEqual(overview.totalFocusSeconds, 0)
    }

    // MARK: - 2. 声景疗愈计划课程目录、打卡进度与连续天核算

    /// 【业务意图】：验证全套 4 门结构化疗愈课程有效性、SwiftData 打卡持久化、重复打卡幂等性及连续打卡与圆满完结核算。
    /// 【边界条件】：所有内置课程均具备 5~9 天渐进日程且每日均编排非空程序化声层。
    /// 【副作用】：仅操作内存 `ModelContainer`。
    func testHealingProgramEnrollmentCheckInStreakAndCompletion() async throws {
        let allPrograms = BuiltInHealingProgramCatalog.programs
        XCTAssertEqual(allPrograms.count, 4)
        for program in allPrograms {
            XCTAssertGreaterThanOrEqual(program.days.count, 5)
            XCTAssertLessThanOrEqual(program.days.count, 10)
            for day in program.days {
                XCTAssertFalse(day.layerSpecs.isEmpty, "\(program.id) 第 \(day.dayIndex) 天必须包含编排声层")
                XCTAssertFalse(day.guidanceCopy.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }

        let cal = utcCalendar()
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let repo = SwiftDataProgramProgressRepository(modelContainer: container)
        let service = HealingProgramProgressService(repository: repo, calendar: cal)

        let targetProgram = try XCTUnwrap(BuiltInHealingProgramCatalog.program(id: "focus_sprint_5"))
        let day1Date = fixedDate(year: 2026, month: 6, day: 10, hour: 9, minute: 0)
        let day2Date = fixedDate(year: 2026, month: 6, day: 11, hour: 9, minute: 30)

        try await service.checkInDay(programID: targetProgram.id, dayIndex: 1, now: day1Date)
        try await service.checkInDay(programID: targetProgram.id, dayIndex: 2, now: day2Date)
        // 同一日重复打卡第 2 天，需保证幂等不虚增计数
        let afterDup = try await service.checkInDay(programID: targetProgram.id, dayIndex: 2, now: day2Date)
        XCTAssertEqual(afterDup.completedDayIndices, [1, 2])

        let midStats = HealingProgramProgressService.computeStats(
            for: targetProgram,
            record: afterDup,
            now: day2Date,
            calendar: cal
        )
        XCTAssertEqual(midStats.completedDaysCount, 2)
        XCTAssertEqual(midStats.nextRecommendedDayIndex, 3)
        XCTAssertEqual(midStats.consecutiveCheckInDays, 2)
        XCTAssertEqual(midStats.completionRatio, 2.0 / 5.0, accuracy: 0.001)
        XCTAssertFalse(midStats.isFinished)

        // 完成剩余第 3、4、5 天验证圆满
        for dayIdx in 3...5 {
            let d = cal.date(byAdding: .day, value: dayIdx - 1, to: day1Date)!
            try await service.checkInDay(programID: targetProgram.id, dayIndex: dayIdx, now: d)
        }
        let fetchedRecord = try await repo.fetch(programID: targetProgram.id)
        let reloaded = try XCTUnwrap(fetchedRecord)
        let finalStats = HealingProgramProgressService.computeStats(
            for: targetProgram,
            record: reloaded,
            now: fixedDate(year: 2026, month: 6, day: 14, hour: 12, minute: 0),
            calendar: cal
        )
        XCTAssertTrue(finalStats.isFinished)
        XCTAssertEqual(finalStats.completionRatio, 1.0, accuracy: 0.0001)
        XCTAssertEqual(finalStats.consecutiveCheckInDays, 5)
    }

    // MARK: - 3. 24 枚成就徽章判定引擎与解锁检测验证

    /// 【业务意图】：验证成就判定引擎覆盖全部 24 枚规则，支持增量新解锁差分与 SwiftData 持久化防重覆。
    /// 【边界条件】：使用固定时间坐标验证晨曦（05:00~08:30）、深夜（22:30~03:30）、7 日连胜、呼吸大师及完整疗愈课程达标条件。
    /// 【副作用】：读写内存 `SwiftDataAchievementRepository`。
    func testAchievementEvaluationEngineAllRulesAndUnlockDetection() async throws {
        XCTAssertGreaterThanOrEqual(AchievementCatalog.all.count, 24)
        XCTAssertEqual(Set(AchievementCatalog.all.map(\.id)).count, AchievementCatalog.all.count)

        let cal = utcCalendar()
        let now = fixedDate(year: 2026, month: 6, day: 15, hour: 14, minute: 0)

        // 构造 7 天连续专注会话（含清晨 06:15 与深夜 23:10 各一条，单次 25 分钟，合计 > 100 分钟）
        var sessions: [FocusSession] = []
        for offset in 0..<7 {
            let base = cal.date(byAdding: .day, value: -offset, to: fixedDate(year: 2026, month: 6, day: 15, hour: 10, minute: 0))!
            let startTime: Date
            if offset == 0 {
                startTime = fixedDate(year: 2026, month: 6, day: 15, hour: 6, minute: 15)
            } else if offset == 1 {
                startTime = fixedDate(year: 2026, month: 6, day: 14, hour: 23, minute: 10)
            } else {
                startTime = base
            }
            sessions.append(
                FocusSession(
                    mode: .focus,
                    soundscapeName: "夜雨",
                    plannedDurationSeconds: 1_500,
                    actualDurationSeconds: 1_500,
                    startedAt: startTime,
                    endedAt: startTime.addingTimeInterval(1_500),
                    status: .completed
                )
            )
        }
        // 加入 5 次睡眠会话与 15 次共 120 轮呼吸训练
        for idx in 0..<5 {
            let t = cal.date(byAdding: .day, value: -idx, to: fixedDate(year: 2026, month: 6, day: 15, hour: 22, minute: 45))!
            sessions.append(
                FocusSession(
                    mode: .sleep,
                    soundscapeName: "深林雨夜",
                    plannedDurationSeconds: 1_800,
                    actualDurationSeconds: 1_800,
                    startedAt: t,
                    endedAt: t.addingTimeInterval(1_800),
                    status: .completed
                )
            )
        }
        for idx in 0..<15 {
            let t = cal.date(byAdding: .hour, value: -idx, to: now)!
            sessions.append(
                FocusSession(
                    mode: .breathing,
                    soundscapeName: "箱式稳心呼吸",
                    plannedDurationSeconds: 128,
                    actualDurationSeconds: 128,
                    startedAt: t,
                    endedAt: t.addingTimeInterval(128),
                    status: .completed,
                    breathingCycles: 8
                )
            )
        }

        // 3 个收藏内置声景 + 1 个自定义声景 + 1 个自定义声音 + 圆满完成 5 日疗愈计划
        var soundscapes = BuiltInSoundscapeCatalog.presets.prefix(3).map { item -> Soundscape in
            var copy = item
            copy.isFavorite = true
            return copy
        }
        soundscapes.append(
            Soundscape(
                name: "我的自建工作室",
                subtitle: "测试自定义",
                layers: [SoundLayer(kind: .rain, volume: 0.6, isMuted: false)],
                isBuiltIn: false
            )
        )
        let customSounds = [CustomSound(name: "脆响屋檐雨", baseKind: .rain)]
        let finishedRecord = ProgramEnrollmentRecord(
            programID: "focus_sprint_5",
            startedAt: cal.date(byAdding: .day, value: -4, to: now)!,
            completedDayIndices: [1, 2, 3, 4, 5],
            checkInDates: [now],
            lastCheckInAt: now,
            isActive: true
        )

        let input = AchievementEvaluationInput(
            sessions: sessions,
            soundscapes: soundscapes,
            customSounds: customSounds,
            programRecords: [finishedRecord],
            programs: BuiltInHealingProgramCatalog.programs
        )

        // 模拟 `.firstFocus` 在十天前已解锁，核对评估引擎保留原时间且不再重复列入 newlyUnlocked
        let oldUnlockDate = cal.date(byAdding: .day, value: -10, to: now)!
        let preUnlocked = [AchievementUnlockRecord(achievementID: .firstFocus, unlockedAt: oldUnlockDate, hasBeenCelebrated: true)]

        let report = AchievementEvaluationEngine.evaluate(
            input: input,
            existingUnlocks: preUnlocked,
            now: now,
            calendar: cal
        )

        let newlyIDs = Set(report.newlyUnlocked.map(\.id))
        XCTAssertFalse(newlyIDs.contains(.firstFocus), "此前已解锁的成就不应再次加入新解锁庆祝队列")
        XCTAssertTrue(newlyIDs.contains(.focus5))
        XCTAssertTrue(newlyIDs.contains(.focus100Min))
        XCTAssertTrue(newlyIDs.contains(.streak3))
        XCTAssertTrue(newlyIDs.contains(.streak7))
        XCTAssertTrue(newlyIDs.contains(.favorite3))
        XCTAssertTrue(newlyIDs.contains(.customSoundscape1))
        XCTAssertTrue(newlyIDs.contains(.customSound1))
        XCTAssertTrue(newlyIDs.contains(.firstBreathing))
        XCTAssertTrue(newlyIDs.contains(.breathingCycles30))
        XCTAssertTrue(newlyIDs.contains(.breathingMaster))
        XCTAssertTrue(newlyIDs.contains(.programDay1))
        XCTAssertTrue(newlyIDs.contains(.programDays5))
        XCTAssertTrue(newlyIDs.contains(.programCompleted1))
        XCTAssertTrue(newlyIDs.contains(.earlyBird))
        XCTAssertTrue(newlyIDs.contains(.nightOwl))
        XCTAssertTrue(newlyIDs.contains(.sleepVoyager5))

        // 验证旧解锁原始时间保留，以及持久化仓库存储往返
        let firstFocusSnap = try XCTUnwrap(report.snapshots.first(where: { $0.id == .firstFocus }))
        XCTAssertEqual(firstFocusSnap.unlockedAt, oldUnlockDate)

        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let repo = SwiftDataAchievementRepository(modelContainer: container)
        for rec in preUnlocked + report.newlyCreatedRecords {
            try await repo.saveUnlock(rec)
        }
        try await repo.markCelebrated(id: .breathingMaster)
        let persisted = try await repo.fetchAllUnlocks()
        XCTAssertEqual(persisted.count, report.unlockedCount)
        XCTAssertTrue(persisted.first(where: { $0.achievementID == .breathingMaster })?.hasBeenCelebrated == true)
    }

    // MARK: - 4. 智能本地通知规划与调度器契约验证

    /// 【业务意图】：验证总开关静默、周期工作日过滤、连胜防断（当天未完成才触发、当天已完成或已过点自动抑制）、睡前被动打断及活跃疗愈计划条件调度。
    /// 【边界条件】：全面采用显式注入日期与测试桩，绝不触发系统 UI 通知弹窗。
    /// 【副作用】：纯内存单元测试。
    @MainActor
    func testSmartNotificationPlannerAndCoordinatorScheduling() async throws {
        let cal = utcCalendar()
        let todayAfternoon = fixedDate(year: 2026, month: 6, day: 15, hour: 17, minute: 0)
        let yesterdayMorning = fixedDate(year: 2026, month: 6, day: 14, hour: 9, minute: 0)

        var config = NotificationReminderConfig(
            isMasterEnabled: false,
            focusReminder: FocusReminderSettings(
                isEnabled: true,
                time: ReminderTimeOfDay(hour: 9, minute: 0),
                weekdays: [2, 4, 6],
                customMessage: "开启今日心流"
            ),
            streakProtection: StreakProtectionSettings(
                isEnabled: true,
                time: ReminderTimeOfDay(hour: 20, minute: 30),
                minimumStreakDays: 1
            ),
            bedtimeCue: BedtimeCueSettings(
                isEnabled: true,
                time: ReminderTimeOfDay(hour: 22, minute: 45),
                suggestedSoundscapeName: "深林雨夜"
            ),
            programReminder: ProgramCheckInReminderSettings(
                isEnabled: true,
                time: ReminderTimeOfDay(hour: 19, minute: 30)
            )
        )

        let yesterdaySession = FocusSession(
            mode: .focus,
            soundscapeName: "夜雨",
            plannedDurationSeconds: 1_500,
            actualDurationSeconds: 1_500,
            startedAt: yesterdayMorning,
            endedAt: yesterdayMorning.addingTimeInterval(1_500),
            status: .completed
        )
        let activeProgram = ProgramEnrollmentRecord(
            programID: "deep_sleep_7",
            startedAt: yesterdayMorning,
            completedDayIndices: [1],
            checkInDates: [yesterdayMorning],
            lastCheckInAt: yesterdayMorning,
            isActive: true
        )

        // 1) 总开关关闭必须返回 0 条计划
        let disabledPlans = SmartNotificationPlanner.buildPlans(
            config: config,
            sessions: [yesterdaySession],
            programRecords: [activeProgram],
            now: todayAfternoon,
            calendar: cal
        )
        XCTAssertTrue(disabledPlans.isEmpty)

        // 2) 总开关开启：昨日有连胜且今天尚未专注 + 当前 17:00 早于 20:30 -> 3 Focus + 1 Streak(timeSensitive) + 1 Bedtime(passive) + 1 Program
        config.isMasterEnabled = true
        let activePlans = SmartNotificationPlanner.buildPlans(
            config: config,
            sessions: [yesterdaySession],
            programRecords: [activeProgram],
            now: todayAfternoon,
            calendar: cal
        )
        XCTAssertEqual(activePlans.filter { $0.category == .focusReminder }.count, 3)
        let streakPlan = try XCTUnwrap(activePlans.first { $0.category == .streakProtection })
        XCTAssertEqual(streakPlan.interruptionTier, .timeSensitive)
        let bedtimePlan = try XCTUnwrap(activePlans.first { $0.category == .bedtimeCue })
        XCTAssertEqual(bedtimePlan.interruptionTier, .passive)
        XCTAssertEqual(activePlans.filter { $0.category == .programCheckIn }.count, 1)

        // 3) 当今天也已经完成一次专注，连胜防断自动静默不骚扰
        let todayFocus = FocusSession(
            mode: .focus,
            soundscapeName: "夜雨",
            plannedDurationSeconds: 1_500,
            actualDurationSeconds: 1_500,
            startedAt: fixedDate(year: 2026, month: 6, day: 15, hour: 11, minute: 0),
            status: .completed
        )
        let plansWhenFocusedToday = SmartNotificationPlanner.buildPlans(
            config: config,
            sessions: [yesterdaySession, todayFocus],
            programRecords: [activeProgram],
            now: todayAfternoon,
            calendar: cal
        )
        XCTAssertNil(plansWhenFocusedToday.first { $0.category == .streakProtection })

        // 4) Coordinator + Stub 调度闭环测试
        let suiteName = "HushStep10NotifTest-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suiteName, storageKey: "prefs")
        var prefs = AppPreferences.default
        prefs.notificationConfig = config
        prefsRepo.save(prefs)

        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let sessionRepo = SwiftDataFocusSessionRepository(modelContainer: container)
        let progRepo = SwiftDataProgramProgressRepository(modelContainer: container)
        try await sessionRepo.save(yesterdaySession)
        try await progRepo.save(activeProgram)

        let stubScheduler = NotificationSchedulerSpy(initialStatus: .authorized)
        let coordinator = SmartNotificationCoordinator(
            scheduler: stubScheduler,
            preferencesRepository: prefsRepo,
            sessionRepository: sessionRepo,
            programProgressRepository: progRepo
        )
        let committed = await coordinator.refreshSchedules(now: todayAfternoon)
        XCTAssertFalse(committed.isEmpty)
        let pendingCount = await coordinator.pendingCount()
        XCTAssertEqual(pendingCount, committed.count)
    }

    // MARK: - 5. 分享卡片数据源构建与 ImageRenderer PNG 离屏导出验证

    /// 【业务意图】：验证声景海报数据源筛选/排序与专注完成海报数据构建，以及 `ImageRenderer` 真实导出 PNG 图片落盘可读性。
    /// 【边界条件】：导出图片落地在临时隔离测试目录并在结束时清理。
    /// 【副作用】：生成并删除临时 PNG 图片。
    @MainActor
    func testShareCardDataBuilderAndImageRendererOutput() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("HushShareRenderTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let soundscape = Soundscape(
            name: "山雨松风定制场",
            subtitle: "伴随高频气泡泉水与青铜钵",
            layers: [
                SoundLayer(kind: .whiteNoise, volume: 0.2, isMuted: true, sortOrder: 0),
                SoundLayer(kind: .brookStream, volume: 0.45, isMuted: false, sortOrder: 1),
                SoundLayer(kind: .rain, volume: 0.80, isMuted: false, sortOrder: 2, customSoundName: "檐雨定制")
            ],
            reverbConfig: .intimateWoodRoom
        )
        let overview = ProfileStatisticsOverview(
            totalFocusSeconds: 7_200,
            totalSleepSeconds: 3_600,
            completedFocusCount: 6,
            cancelledFocusCount: 0,
            completedSleepCount: 2,
            currentStreakDays: 4,
            longestStreakDays: 4
        )

        let posterData = ShareCardDataBuilder.buildSoundscapeCardData(
            soundscape: soundscape,
            overview: overview,
            includePersonalStats: true
        )
        XCTAssertEqual(posterData.layers.count, 2, "已静音声层应当自动排除")
        XCTAssertEqual(posterData.layers.first?.displayName, "檐雨定制", "应按音量降序排列并保留自定义声音名称")
        XCTAssertEqual(posterData.layers.first?.volumePercent, 80)
        XCTAssertNotNil(posterData.reverbName)
        XCTAssertEqual(posterData.streakDays, 4)

        let summary = FocusCompletionSummary(
            id: UUID(),
            soundscapeName: soundscape.name,
            plannedSeconds: 1_500,
            actualSeconds: 1_500,
            completedAt: Date()
        )
        let completionData = ShareCardDataBuilder.buildFocusCompletionCardData(
            summary: summary,
            streakDays: 4
        )
        XCTAssertEqual(completionData.completionPercentage, 100)
        XCTAssertEqual(completionData.streakDays, 4)

        // 真实渲染导出 PNG 文件并校验 PNG 签名与文件体积
        let soundscapePNG = try ShareCardImageRenderer.renderPNG(
            view: SoundscapeSharePosterView(data: posterData, style: .nocturnalBasalt),
            fileNamePrefix: "TestSoundscape",
            scale: 2.0,
            outputDirectory: tempDir
        )
        let focusPNG = try ShareCardImageRenderer.renderPNG(
            view: FocusCompletionSharePosterView(data: completionData, style: .mistyFjord),
            fileNamePrefix: "TestFocus",
            scale: 2.0,
            outputDirectory: tempDir
        )

        for url in [soundscapePNG, focusPNG] {
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
            let data = try Data(contentsOf: url)
            XCTAssertGreaterThan(data.count, 2_048, "导出的海报 PNG 体积必须为非空有效图像")
            XCTAssertEqual([UInt8](data.prefix(4)), [0x89, 0x50, 0x4E, 0x47], "导出文件头必须是标准 PNG 魔数")
        }
    }

    // MARK: - 测试日历与测试桩辅助

    private func utcCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private func fixedDate(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> Date {
        let comps = DateComponents(
            calendar: utcCalendar(),
            timeZone: TimeZone(secondsFromGMT: 0)!,
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute
        )
        return comps.date!
    }
}

/// 【职责说明】：隔离真实系统的本地通知调度测试桩。
/// 【设计模式】：测试替身（Spy / Stub）。
/// 【设计原则】：遵循依赖倒置原则(DIP)。
private actor NotificationSchedulerSpy: NotificationCenterScheduling {
    private var status: NotificationPermissionStatus
    private(set) var scheduledPlans: [ScheduledNotificationPlan] = []

    init(initialStatus: NotificationPermissionStatus) {
        self.status = initialStatus
    }

    func registerCategories() async {}

    func authorizationStatus() async -> NotificationPermissionStatus {
        status
    }

    func requestAuthorization() async -> Bool {
        status = .authorized
        return true
    }

    func replaceScheduledReminders(with plans: [ScheduledNotificationPlan]) async throws {
        scheduledPlans = plans
    }

    func removeAllReminders() async {
        scheduledPlans = []
    }

    func pendingReminderCount() async -> Int {
        scheduledPlans.count
    }
}
