import XCTest
@testable import Hush

/// 【职责说明】：全面验证个人统计中心纯函数计算（Streak、趋势聚合、声层频次、RFC 4180 CSV 导出）及设置持久化与记录管理流程。
/// 【设计模式】：隔离确定性单元测试夹具（固定 UTC 时区与参考时间 + SwiftData 内存容器 + 独立 UserDefaults Suite）。
/// 【设计原则】：遵循单一职责原则(SRP)与零副作用可重复验证原则。
final class ProfileAnalyticsAndSettingsTests: XCTestCase {
    private var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    /// 【业务意图】：验证连续专注天数（currentStreakDays 与 longestStreakDays）计算，覆盖同日去重、昨日延续、断连归零与放弃/伴眠隔离。
    /// 【边界条件】：使用固定 UTC 基准时间 `2026-12-07T12:00:00Z`，验证跨天边界精准性。
    /// 【副作用】：纯内存计算。
    func testStreakCalculationCurrentAndLongestDays() {
        let cal = utcCalendar
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 12))!

        func makeDate(dayOffset: Int, hour: Int = 10) -> Date {
            let base = cal.date(byAdding: .day, value: dayOffset, to: cal.startOfDay(for: now))!
            return cal.date(byAdding: .hour, value: hour, to: base)!
        }

        // 1. 空数据 -> 0 / 0
        let emptyOverview = ProfileAnalyticsService.computeOverview(sessions: [], now: now, calendar: cal)
        XCTAssertEqual(emptyOverview.currentStreakDays, 0)
        XCTAssertEqual(emptyOverview.longestStreakDays, 0)

        // 2. 历史最长 4 天（-10, -9, -8, -7），断连后最近两天连续（-1, 0 且第 0 天有 2 次完成），外加 1 条放弃和 1 条伴眠
        let sessions: [FocusSession] = [
            FocusSession(mode: .focus, soundscapeName: "深林雨夜", plannedDurationSeconds: 1500, actualDurationSeconds: 1500, startedAt: makeDate(dayOffset: -10), status: .completed),
            FocusSession(mode: .focus, soundscapeName: "深林雨夜", plannedDurationSeconds: 1500, actualDurationSeconds: 1500, startedAt: makeDate(dayOffset: -9), status: .completed),
            FocusSession(mode: .focus, soundscapeName: "深林雨夜", plannedDurationSeconds: 1500, actualDurationSeconds: 1500, startedAt: makeDate(dayOffset: -8), status: .completed),
            FocusSession(mode: .focus, soundscapeName: "深林雨夜", plannedDurationSeconds: 1500, actualDurationSeconds: 1500, startedAt: makeDate(dayOffset: -7), status: .completed),
            // 断连期间仅有的放弃专注与伴眠不应算作连续专注
            FocusSession(mode: .focus, soundscapeName: "壁炉书房", plannedDurationSeconds: 1500, actualDurationSeconds: 300, startedAt: makeDate(dayOffset: -4), status: .cancelled),
            FocusSession(mode: .sleep, soundscapeName: "海岸日出", plannedDurationSeconds: 1800, actualDurationSeconds: 1800, startedAt: makeDate(dayOffset: -3), status: .completed),
            // 最近两天连续专注，今日 2 次应合并为 1 天
            FocusSession(mode: .focus, soundscapeName: "壁炉书房", plannedDurationSeconds: 1500, actualDurationSeconds: 1500, startedAt: makeDate(dayOffset: -1), status: .completed),
            FocusSession(mode: .focus, soundscapeName: "深林雨夜", plannedDurationSeconds: 1500, actualDurationSeconds: 1500, startedAt: makeDate(dayOffset: 0, hour: 9), status: .completed),
            FocusSession(mode: .focus, soundscapeName: "深林雨夜", plannedDurationSeconds: 1200, actualDurationSeconds: 1200, startedAt: makeDate(dayOffset: 0, hour: 11), status: .completed)
        ]

        let overview = ProfileAnalyticsService.computeOverview(sessions: sessions, now: now, calendar: cal)
        XCTAssertEqual(overview.currentStreakDays, 2)
        XCTAssertEqual(overview.longestStreakDays, 4)
        XCTAssertEqual(overview.completedFocusCount, 7)
        XCTAssertEqual(overview.cancelledFocusCount, 1)
        XCTAssertEqual(overview.completedSleepCount, 1)
        XCTAssertEqual(overview.totalSleepSeconds, 1800)

        // 3. 若今天尚未专注（把今天改为明天），锚定昨日仍保持连续 2 天；若再后天（中间空一整天）则归零
        let tomorrow = cal.date(byAdding: .day, value: 1, to: now)!
        let keptFromYesterday = ProfileAnalyticsService.computeOverview(sessions: sessions, now: tomorrow, calendar: cal)
        XCTAssertEqual(keptFromYesterday.currentStreakDays, 2, "今日尚未开始但昨日已完成时，当前连胜应继续保持")

        let dayAfterTomorrow = cal.date(byAdding: .day, value: 2, to: now)!
        let broken = ProfileAnalyticsService.computeOverview(sessions: sessions, now: dayAfterTomorrow, calendar: cal)
        XCTAssertEqual(broken.currentStreakDays, 0)
        XCTAssertEqual(broken.longestStreakDays, 4)
    }

    /// 【业务意图】：验证近 7 天与近 30 天趋势聚合日桶数量、当日汇总分钟数与窗口外数据隔离。
    /// 【边界条件】：验证第 -8 天会话不混入 7 天窗口但计入 30 天窗口，第 -40 天会话均被排除。
    /// 【副作用】：纯内存计算。
    func testTrendAggregationSevenAndThirtyDays() {
        let cal = utcCalendar
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 15))!

        func dayOffsetDate(_ offset: Int) -> Date {
            cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: now))!
                .addingTimeInterval(3_600)
        }

        let sessions: [FocusSession] = [
            FocusSession(mode: .focus, soundscapeName: "深林雨夜", plannedDurationSeconds: 1500, actualDurationSeconds: 1500, startedAt: dayOffsetDate(0), status: .completed),
            FocusSession(mode: .focus, soundscapeName: "深林雨夜", plannedDurationSeconds: 900, actualDurationSeconds: 900, startedAt: dayOffsetDate(0).addingTimeInterval(3600), status: .completed),
            FocusSession(mode: .sleep, soundscapeName: "海岸日出", plannedDurationSeconds: 1800, actualDurationSeconds: 1800, startedAt: dayOffsetDate(0), status: .completed),
            FocusSession(mode: .focus, soundscapeName: "壁炉书房", plannedDurationSeconds: 1800, actualDurationSeconds: 1800, startedAt: dayOffsetDate(-8), status: .completed),
            FocusSession(mode: .focus, soundscapeName: "壁炉书房", plannedDurationSeconds: 3600, actualDurationSeconds: 3600, startedAt: dayOffsetDate(-40), status: .completed)
        ]

        let sevenDayPoints = ProfileAnalyticsService.computeFocusTrend(sessions: sessions, range: .sevenDays, now: now, calendar: cal)
        XCTAssertEqual(sevenDayPoints.count, 7)
        XCTAssertEqual(sevenDayPoints.last?.isToday, true)
        XCTAssertEqual(sevenDayPoints.last?.shortLabel, "今")
        XCTAssertEqual(sevenDayPoints.last?.focusMinutes ?? 0.0, 40.0, accuracy: 0.001, "今天应聚合 25 + 15 = 40 分钟，忽略伴眠时长")
        XCTAssertEqual(sevenDayPoints.last?.sessionCount, 2)
        let sevenDayTotal = sevenDayPoints.reduce(0.0) { $0 + $1.focusMinutes }
        XCTAssertEqual(sevenDayTotal, 40.0, accuracy: 0.001)

        let thirtyDayPoints = ProfileAnalyticsService.computeFocusTrend(sessions: sessions, range: .thirtyDays, now: now, calendar: cal)
        XCTAssertEqual(thirtyDayPoints.count, 30)
        let thirtyDayTotal = thirtyDayPoints.reduce(0.0) { $0 + $1.focusMinutes }
        XCTAssertEqual(thirtyDayTotal, 70.0, accuracy: 0.001, "30 天窗口应包含第 -8 天的 30 分钟并排除第 -40 天记录")
    }

    /// 【业务意图】：验证声景使用排行排序与声层使用频次占比统计。
    /// 【边界条件】：验证静音声层不计入频次，且各占比之和精确等于 1.0。
    /// 【副作用】：纯内存计算。
    func testSoundLayerAndSoundscapePreferenceInsights() {
        let rainForest = BuiltInSoundscapeCatalog.presets.first(where: { $0.name == "深林雨夜" })! // rain, wind, brownNoise
        let hearth = BuiltInSoundscapeCatalog.presets.first(where: { $0.name == "壁炉书房" })!     // campfire, rain, pinkNoise

        let sessions: [FocusSession] = [
            FocusSession(mode: .focus, soundscapeID: rainForest.id, soundscapeName: rainForest.name, plannedDurationSeconds: 1500, actualDurationSeconds: 1500, status: .completed),
            FocusSession(mode: .focus, soundscapeID: rainForest.id, soundscapeName: rainForest.name, plannedDurationSeconds: 1500, actualDurationSeconds: 1500, status: .completed),
            FocusSession(mode: .sleep, soundscapeID: hearth.id, soundscapeName: hearth.name, plannedDurationSeconds: 1800, actualDurationSeconds: 1800, status: .completed)
        ]

        let insights = ProfileAnalyticsService.computeInsights(sessions: sessions, soundscapes: [rainForest, hearth])
        XCTAssertEqual(insights.topSoundscapes.count, 2)
        XCTAssertEqual(insights.topSoundscapes.first?.soundscapeName, "深林雨夜")
        XCTAssertEqual(insights.topSoundscapes.first?.sessionCount, 2)

        // rain 在深林雨夜(x2) + 壁炉书房(x1) 共出现 3 次，总层出现次数为 3*2 + 3*1 = 9
        let rainStat = insights.layerStats.first(where: { $0.kind == .rain })
        XCTAssertEqual(rainStat?.usageCount, 3)
        XCTAssertEqual(rainStat?.shareRatio ?? 0.0, 3.0 / 9.0, accuracy: 0.001)

        let sumRatio = insights.layerStats.reduce(0.0) { $0 + $1.shareRatio }
        XCTAssertEqual(sumRatio, 1.0, accuracy: 0.001)
    }

    /// 【业务意图】：验证 CSV 导出格式表头、排序及 RFC 4180 特殊字符（逗号、双引号）转义。
    /// 【边界条件】：验证空输入返回单行表头，特殊声景名正确双引号转义。
    /// 【副作用】：纯字符串生成。
    func testCSVExportFormatAndRFC4180Escaping() {
        let emptyCSV = ProfileAnalyticsService.exportCSV(sessions: [])
        XCTAssertEqual(emptyCSV, "id,mode,status,soundscape_name,planned_seconds,actual_seconds,started_at,ended_at")

        let id = UUID()
        let start = Date(timeIntervalSince1970: 1_730_000_000)
        let end = start.addingTimeInterval(1500)
        let trickySession = FocusSession(
            id: id,
            mode: .focus,
            soundscapeID: nil,
            soundscapeName: "深夜, \"静谧\"书房",
            plannedDurationSeconds: 1500,
            actualDurationSeconds: 1500,
            startedAt: start,
            endedAt: end,
            status: .completed
        )

        let csv = ProfileAnalyticsService.exportCSV(sessions: [trickySession])
        let rows = csv.components(separatedBy: "\n")
        XCTAssertEqual(rows.count, 2)
        XCTAssertTrue(rows[1].contains(id.uuidString))
        XCTAssertTrue(rows[1].contains("\"深夜, \"\"静谧\"\"书房\""), "含逗号与双引号的声景名必须符合 RFC 4180 转义规范")
        XCTAssertTrue(rows[1].contains(",1500,1500,"))
    }

    /// 【业务意图】：验证 `ProfileViewModel` 全局设置持久化（向后兼容解码）、自定义预设增删保护及单条/全量清空记录流程。
    /// 【边界条件】：使用内存 SwiftData 容器与隔离测试 Suite `UserDefaults`。
    /// 【副作用】：操作测试隔离存储。
    @MainActor
    func testProfileViewModelSettingsPersistenceAndDataManagement() async throws {
        let suiteName = "com.hush.tests.\(UUID().uuidString)"
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suiteName)

        // 先模拟写入仅含第 1 步旧字段的 JSON，校验向后兼容解码不会丢失原有配置
        let legacyJSON = """
        {"themeID":"nocturnal_atelier","hapticsEnabled":false,"defaultFadeOutSeconds":30,"defaultFocusMinutes":45,"defaultSleepMinutes":60}
        """.data(using: .utf8)!
        UserDefaults(suiteName: suiteName)?.set(legacyJSON, forKey: "com.hush.app.preferences.v1")

        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let soundscapeRepo = SwiftDataSoundscapeRepository(modelContainer: container)
        let sessionRepo = SwiftDataFocusSessionRepository(modelContainer: container)

        for preset in BuiltInSoundscapeCatalog.presets {
            try await soundscapeRepo.save(preset)
        }

        let s1 = FocusSession(mode: .focus, soundscapeID: BuiltInSoundscapeCatalog.defaultPresetID, soundscapeName: "深林雨夜", plannedDurationSeconds: 1500, actualDurationSeconds: 1500, startedAt: Date(), status: .completed)
        let s2 = FocusSession(mode: .sleep, soundscapeID: nil, soundscapeName: "海岸日出", plannedDurationSeconds: 1800, actualDurationSeconds: 1800, startedAt: Date().addingTimeInterval(-3600), status: .completed)
        try await sessionRepo.save(s1)
        try await sessionRepo.save(s2)

        let vm = ProfileViewModel(
            soundscapeRepository: soundscapeRepo,
            sessionRepository: sessionRepo,
            preferencesRepository: prefsRepo
        )
        await vm.loadProfileData()

        // 旧版 JSON 兼容校验
        XCTAssertFalse(vm.preferences.hapticsEnabled)
        XCTAssertEqual(vm.preferences.defaultFocusMinutes, 45)
        XCTAssertTrue(vm.preferences.completionChimeEnabled)
        XCTAssertEqual(vm.overview.completedFocusCount, 1)
        XCTAssertEqual(vm.overview.completedSleepCount, 1)
        XCTAssertNotNil(vm.csvExportURL)

        // 设置项更新并验证落盘
        vm.setHapticsEnabled(true)
        vm.setCompletionChimeEnabled(false)
        vm.setDefaultFadeOutSeconds(60)
        vm.setDefaultSoundscape(id: BuiltInSoundscapeCatalog.defaultPresetID)
        vm.addCustomFocusPreset(35)
        vm.removeCustomFocusPreset(15)
        vm.addCustomSleepPreset(120)

        let reloadedPrefs = prefsRepo.load()
        XCTAssertTrue(reloadedPrefs.hapticsEnabled)
        XCTAssertFalse(reloadedPrefs.completionChimeEnabled)
        XCTAssertEqual(reloadedPrefs.defaultFadeOutSeconds, 60)
        XCTAssertEqual(reloadedPrefs.defaultSoundscapeID, BuiltInSoundscapeCatalog.defaultPresetID)
        XCTAssertTrue(reloadedPrefs.customFocusPresets.contains(35))
        XCTAssertFalse(reloadedPrefs.customFocusPresets.contains(15))
        XCTAssertTrue(reloadedPrefs.customSleepPresets.contains(120))

        // 删除单条与清空全部记录
        await vm.deleteSession(id: s1.id)
        XCTAssertEqual(vm.overview.completedFocusCount, 0)
        XCTAssertEqual(vm.overview.completedSleepCount, 1)

        vm.requestClearAllSessions()
        XCTAssertTrue(vm.isClearAllConfirmationPresented)
        await vm.confirmClearAllSessions()

        XCTAssertFalse(vm.isClearAllConfirmationPresented)
        XCTAssertEqual(vm.overview.completedSleepCount, 0)
        XCTAssertTrue(vm.historyGroups.isEmpty)
        let remaining = try await sessionRepo.fetchAll()
        XCTAssertTrue(remaining.isEmpty)
    }
}
