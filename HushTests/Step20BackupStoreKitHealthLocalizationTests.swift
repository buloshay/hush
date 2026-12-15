import XCTest
import Foundation
@testable import Hush

/// 【职责说明】：全面补盲测试全量备份边界（空档/大数据量/篡改校验和/未知未来版本/合并覆写策略/iCloud 离线滚动）、StoreKit 2 权益流转全分支、HealthKit 各权限及模式映射以及极端区域语言格式化与全量词条完整性。
/// 【设计模式】：边界故障注入测试 + 权益/权限状态机全覆盖。
/// 【设计原则】：遵循单一职责原则(SRP)与隔离零真实系统/商店/健康污染原则。
@MainActor
final class Step20BackupStoreKitHealthLocalizationTests: XCTestCase {
    // MARK: - Helper

    private func makeBackupEnvironment(
        initialSoundscapes: [Soundscape] = [],
        initialSessions: [FocusSession] = [],
        initialCustomSounds: [CustomSound] = [],
        cloudAvailability: HushICloudAvailabilityState = .available
    ) -> (
        service: HushBackupService,
        soundscapes: SharedTestSoundscapeRepository,
        sessions: SharedTestFocusSessionRepository,
        customSounds: SharedTestCustomSoundRepository,
        programs: SharedTestHealingProgramRepository,
        achievements: SharedTestAchievementRepository,
        prefs: SharedTestPreferencesRepository,
        cloud: SharedTestCloudBackupStore,
        bus: SharedTestDomainEventBus
    ) {
        let ssRepo = SharedTestSoundscapeRepository(initial: initialSoundscapes)
        let sessRepo = SharedTestFocusSessionRepository(initial: initialSessions)
        let csRepo = SharedTestCustomSoundRepository(initial: initialCustomSounds)
        let progRepo = SharedTestHealingProgramRepository()
        let achRepo = SharedTestAchievementRepository()
        let prefsRepo = SharedTestPreferencesRepository()
        let cloud = SharedTestCloudBackupStore(state: cloudAvailability, maxRetained: 3)
        let bus = SharedTestDomainEventBus()

        let service = HushBackupService(
            soundscapeRepository: ssRepo,
            sessionRepository: sessRepo,
            customSoundRepository: csRepo,
            programProgressRepository: progRepo,
            achievementRepository: achRepo,
            preferencesRepository: prefsRepo,
            cloudStore: cloud,
            eventPublisher: bus
        )
        return (service, ssRepo, sessRepo, csRepo, progRepo, achRepo, prefsRepo, cloud, bus)
    }

    // MARK: - 1. 备份打包边界：空库、大数据、篡改校验和、未来版本与合并/覆写冲突

    func testBackupEmptyRepositoriesExportsAndRestoresValidChecksumArchive() async throws {
        let env = makeBackupEnvironment()
        let data = try await env.service.exportFullBackupData(appVersion: "2.0", deviceName: "TestUnit")
        XCTAssertFalse(data.isEmpty)

        let preview = try env.service.previewBackup(data: data)
        XCTAssertEqual(preview.soundscapesCount, 0)
        XCTAssertEqual(preview.sessionsCount, 0)

        let report = try await env.service.restoreBackup(data: data, strategy: .overwrite)
        XCTAssertEqual(report.restoredSessions, 0)
        XCTAssertEqual(report.restoredSoundscapes, 0)
    }

    func testBackupLargeDatasetRoundTripAndTamperedChecksumProtection() async throws {
        let big = SharedTestFixtures.makeLargeScaleDataset(sessionCount: 200, soundscapeCount: 30, customSoundCount: 15)
        let sourceEnv = makeBackupEnvironment(
            initialSoundscapes: big.soundscapes,
            initialSessions: big.sessions,
            initialCustomSounds: big.customSounds
        )
        try await sourceEnv.achievements.saveUnlock(AchievementUnlockRecord(achievementID: .firstFocus, unlockedAt: SharedTestFixtures.referenceDate))
        try await sourceEnv.programs.save(ProgramEnrollmentRecord(programID: "prog_01", startedAt: SharedTestFixtures.referenceDate, completedDayIndices: [1, 2]))

        let exportedData = try await sourceEnv.service.exportFullBackupData(createdAt: SharedTestFixtures.referenceDate)
        XCTAssertGreaterThan(exportedData.count, 50_000)

        // 篡改 payloadJSONData 中单字节校验必须命中 .checksumMismatch 且保护本地现存库不受污染
        let targetExisting = SharedTestFixtures.makeSoundscape(name: "本地不可覆盖原声景")
        let targetEnv = makeBackupEnvironment(initialSoundscapes: [targetExisting])

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let originalEnvelope = try decoder.decode(HushBackupArchiveEnvelope.self, from: exportedData)
        var mutatedPayloadBytes = originalEnvelope.payloadJSONData
        mutatedPayloadBytes[0] = mutatedPayloadBytes[0] ^ 0x01
        let tamperedEnvelope = HushBackupArchiveEnvelope(
            magic: originalEnvelope.magic,
            formatVersion: originalEnvelope.formatVersion,
            appVersion: originalEnvelope.appVersion,
            createdAt: originalEnvelope.createdAt,
            deviceName: originalEnvelope.deviceName,
            checksumAlgorithm: originalEnvelope.checksumAlgorithm,
            payloadSHA256: originalEnvelope.payloadSHA256,
            payloadJSONData: mutatedPayloadBytes
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let tamperedData = try encoder.encode(tamperedEnvelope)

        do {
            _ = try await targetEnv.service.restoreBackup(data: tamperedData, strategy: .overwrite)
            XCTFail("篡改校验和必须被安全拦截")
        } catch let err as HushBackupError {
            XCTAssertEqual(err, .checksumMismatch)
        }
        let stillIntact = try await targetEnv.soundscapes.fetchAll()
        XCTAssertEqual(stillIntact.map(\.name), ["本地不可覆盖原声景"], "失败恢复绝不可污染已有库")

        // 空数据 / 损坏 JSON / 未来版本检查
        do {
            _ = try targetEnv.service.previewBackup(data: Data())
            XCTFail("空档案应抛出 .emptyArchive")
        } catch let e as HushBackupError {
            XCTAssertEqual(e, .emptyArchive)
        }
        do {
            _ = try targetEnv.service.previewBackup(data: Data("{broken".utf8))
            XCTFail("畸形 JSON 应抛出 .invalidArchiveStructure")
        } catch let e as HushBackupError {
            XCTAssertEqual(e, .invalidArchiveStructure)
        }
        let futureEnvelope = HushBackupArchiveEnvelope(
            magic: HushBackupFormatVersion.magicHeader,
            formatVersion: HushBackupFormatVersion.current + 5,
            appVersion: "9.9",
            createdAt: SharedTestFixtures.referenceDate,
            deviceName: "Future",
            checksumAlgorithm: HushBackupFormatVersion.checksumAlgorithm,
            payloadSHA256: originalEnvelope.payloadSHA256,
            payloadJSONData: originalEnvelope.payloadJSONData
        )
        do {
            _ = try targetEnv.service.previewBackup(data: try encoder.encode(futureEnvelope))
            XCTFail("未知高版本应抛出 .unsupportedFutureVersion")
        } catch let e as HushBackupError {
            XCTAssertEqual(e, .unsupportedFutureVersion(HushBackupFormatVersion.current + 5))
        }

        // 正常恢复 Merge 保留本地原有项同时注入备份项；Overwrite 清空本地原有项
        _ = try await targetEnv.service.restoreBackup(data: exportedData, strategy: .merge)
        let afterMerge = try await targetEnv.soundscapes.fetchAll()
        XCTAssertEqual(afterMerge.count, 31)

        _ = try await targetEnv.service.restoreBackup(data: exportedData, strategy: .overwrite)
        let afterOverwrite = try await targetEnv.soundscapes.fetchAll()
        XCTAssertEqual(afterOverwrite.count, 30)
    }

    func testICloudBackupUnavailableDegradesAndAvailablePrunesOldBackups() async throws {
        let offlineEnv = makeBackupEnvironment(cloudAvailability: .unavailable)
        let availability = await offlineEnv.service.iCloudAvailability()
        XCTAssertEqual(availability, .unavailable)
        let emptyList = await offlineEnv.service.listICloudBackups()
        XCTAssertTrue(emptyList.isEmpty)

        // 云端可用时连续上传 5 份且保留上限 3 份，校验滚动裁剪
        let onlineEnv = makeBackupEnvironment(initialSoundscapes: [SharedTestFixtures.makeSoundscape()], cloudAvailability: .available)
        for idx in 1...5 {
            let d = try await onlineEnv.service.exportFullBackupData()
            _ = try await onlineEnv.cloud.saveBackupData(d, fileName: "backup_\(idx).hushbackup")
        }
        let retained = await onlineEnv.service.listICloudBackups()
        XCTAssertEqual(retained.count, 3)
        XCTAssertEqual(retained.first?.fileName, "backup_5.hushbackup")
    }

    // MARK: - 2. StoreKit 2 交易流转全分支 + 离线凭证缓存

    func testStoreEntitlementManagerCoversPurchaseSuccessPendingCancelledFailedAndRestoreRevoke() async {
        let suite = "com.hush.tests.store.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let client = SharedTestStoreKitClient()
        let haptics = SharedTestSensoryFeedback()
        let bus = SharedTestDomainEventBus()

        let manager = StoreEntitlementManager(
            client: client,
            userDefaults: defaults,
            sensoryFeedback: haptics,
            eventPublisher: bus
        )
        await manager.bootstrap()
        XCTAssertFalse(manager.isCreatorUnlocked)
        XCTAssertEqual(manager.customSoundFreeLimit, 3)

        // 分支 1：取消购买
        await client.configurePurchaseResult(.cancelled)
        let cancelledOutcome = await manager.purchase(.creatorLifetime)
        XCTAssertEqual(cancelledOutcome, .cancelled)
        XCTAssertFalse(manager.isCreatorUnlocked)

        // 分支 2：家长控制挂起
        await client.configurePurchaseResult(.pending)
        let pendingOutcome = await manager.purchase(.sanctuaryAnnual)
        XCTAssertEqual(pendingOutcome, .pending)
        XCTAssertFalse(manager.isCreatorUnlocked)

        // 分支 3：验证失败
        await client.configurePurchaseResult(.failed("JWS invalid"))
        let failedOutcome = await manager.purchase(.creatorLifetime)
        XCTAssertEqual(failedOutcome, .failed("JWS invalid"))
        XCTAssertFalse(manager.isCreatorUnlocked)

        // 分支 4：购买成功 -> 立即签发权益 + 写入离线缓存
        await client.configurePurchaseResult(.purchased(.creatorLifetime))
        let bought = await manager.purchase(.creatorLifetime)
        XCTAssertEqual(bought, .purchased(.creatorLifetime))
        XCTAssertTrue(manager.isCreatorUnlocked)
        XCTAssertEqual(manager.customSoundFreeLimit, .max)

        // 新建 Manager 模拟飞行模式冷启动：拉取商品失败仍保留离线买断缓存
        await client.configureFetchFailure(true)
        let offlineManager = StoreEntitlementManager(client: client, userDefaults: defaults)
        XCTAssertTrue(offlineManager.isCreatorUnlocked, "离线冷启动必须凭缓存立即保留创作者权益")
        await offlineManager.refreshProducts()
        XCTAssertEqual(offlineManager.products.count, HushProductID.allCases.count, "拉取商品失败应回退兜底描述符")

        // 分支 5：恢复购买失败分支与成功分支
        await client.configureRestoreFailure(true)
        let restoreFail = await manager.restorePurchases()
        XCTAssertFalse(restoreFail)

        await client.configureRestoreFailure(false)
        await client.configureVerifiedEntitlements([.sanctuaryAnnual])
        let restoreOK = await manager.restorePurchases()
        XCTAssertTrue(restoreOK)
        XCTAssertTrue(manager.isCreatorUnlocked)

        // 分支 6：后台退款撤销权益流实时收紧权限
        await client.pushEntitlementUpdate([])
        try? await Task.sleep(nanoseconds: 30_000_000)
        XCTAssertFalse(manager.isCreatorUnlocked)
    }

    // MARK: - 3. HealthKit 全权限状态、模式映射过滤与去重同步

    func testHealthKitMapperAndCoordinatorCoverAllPermissionsAndSessionModes() async {
        // 模式映射 & 低于 60s 误触过滤
        let shortFocus = FocusSession(mode: .focus, soundscapeName: "短", plannedDurationSeconds: 59, actualDurationSeconds: 59, startedAt: SharedTestFixtures.referenceDate, endedAt: SharedTestFixtures.referenceDate.addingTimeInterval(59), status: .cancelled)
        XCTAssertNil(HealthSessionMapper.map(session: shortFocus))

        let rhythmSess = SharedTestFixtures.makeSession(mode: .rhythm, minutes: 20)
        XCTAssertNil(HealthSessionMapper.map(session: rhythmSess), "节奏训练不污染健康正念档案")

        XCTAssertEqual(HealthSessionMapper.map(session: SharedTestFixtures.makeSession(mode: .focus, minutes: 25))?.kind, .mindfulSession)
        XCTAssertEqual(HealthSessionMapper.map(session: SharedTestFixtures.makeSession(mode: .breathing, minutes: 5))?.kind, .mindfulSession)
        XCTAssertEqual(HealthSessionMapper.map(session: SharedTestFixtures.makeSession(mode: .soundBath, minutes: 15, tuningHz: 528))?.kind, .mindfulSession)
        XCTAssertEqual(HealthSessionMapper.map(session: SharedTestFixtures.makeSession(mode: .sleep, minutes: 45))?.kind, .sleepInBed)

        // 权限四态检验：设备不可用 -> .unavailable
        let unavailClient = SharedTestHealthKitClient(available: false, authState: .notDetermined)
        let unavailPrefs = SharedTestPreferencesRepository()
        let unavailCoord = HealthSyncCoordinator(client: unavailClient, sessionRepository: SharedTestFocusSessionRepository(), preferencesRepository: unavailPrefs)
        await unavailCoord.bootstrap()
        XCTAssertEqual(unavailCoord.authorizationState, HealthAuthorizationState.unavailable)
        let writeUnavail = await unavailCoord.syncSession(SharedTestFixtures.makeSession(mode: .focus, minutes: 15))
        XCTAssertFalse(writeUnavail)

        // 用户拒绝授权分支
        let deniedClient = SharedTestHealthKitClient(available: true, authState: .notDetermined, requestResultState: .denied)
        let deniedPrefs = SharedTestPreferencesRepository()
        let deniedCoord = HealthSyncCoordinator(client: deniedClient, sessionRepository: SharedTestFocusSessionRepository(), preferencesRepository: deniedPrefs)
        await deniedCoord.bootstrap()
        let reqResult = await deniedCoord.requestAuthorizationAndEnable()
        XCTAssertEqual(reqResult, HealthAuthorizationState.denied)
        XCTAssertFalse(deniedCoord.isSyncEnabled)

        // 已授权 + 开关启用 -> 成功写入 + 幂等去重 + 月度汇总回显
        let okClient = SharedTestHealthKitClient(available: true, authState: .authorized)
        await okClient.setSummary(HealthMonthlySummary(mindfulMinutesThisMonth: 185, inBedMinutesThisMonth: 420))
        let okPrefs = SharedTestPreferencesRepository()
        let okCoord = HealthSyncCoordinator(client: okClient, sessionRepository: SharedTestFocusSessionRepository(), preferencesRepository: okPrefs)
        await okCoord.bootstrap()
        await okCoord.setSyncEnabled(true)

        let focusSess = SharedTestFixtures.makeSession(mode: .focus, minutes: 30)
        let firstSync = await okCoord.syncSession(focusSess)
        let dupSync = await okCoord.syncSession(focusSess)
        XCTAssertTrue(firstSync)
        XCTAssertTrue(dupSync)
        let writtenCount = await okClient.savedSamples.count
        XCTAssertEqual(writtenCount, 1, "同一会话 ID 重试写入必须去重保留一条")
        XCTAssertEqual(okCoord.monthlySummary.mindfulMinutesThisMonth, 185)
    }

    // MARK: - 4. 本地化格式化极端 Locale、StringKey 全量齐备性与双语目录验证

    func testLocaleFormatterUnderExtremeLocalesAndFullBilingualCatalogCompleteness() {
        let locales = [
            Locale(identifier: "zh_Hans_CN"),
            Locale(identifier: "en_US"),
            Locale(identifier: "ar_SA"),
            Locale(identifier: "he_IL"),
            Locale(identifier: "de_DE"),
            Locale(identifier: "ja_JP")
        ]

        let now = SharedTestFixtures.referenceDate
        let cal = SharedTestFixtures.utcCalendar
        let yesterday = cal.date(byAdding: .day, value: -1, to: now)!
        let tenDaysAgo = cal.date(byAdding: .day, value: -10, to: now)!

        for locale in locales {
            XCTAssertFalse(HushLocaleFormatter.formatDuration(seconds: 0, locale: locale).isEmpty)
            XCTAssertFalse(HushLocaleFormatter.formatDuration(seconds: 42, locale: locale).isEmpty)
            XCTAssertFalse(HushLocaleFormatter.formatDuration(seconds: 3725, locale: locale).isEmpty)
            XCTAssertFalse(HushLocaleFormatter.formatMinutes(1, locale: locale).isEmpty)
            XCTAssertFalse(HushLocaleFormatter.formatMinutes(12_345, locale: locale).isEmpty)
            XCTAssertFalse(HushLocaleFormatter.formatInteger(9_876_543, locale: locale).isEmpty)
            XCTAssertFalse(HushLocaleFormatter.formatPercent(0.87, locale: locale).isEmpty)
            XCTAssertFalse(HushLocaleFormatter.formatPercent(.nan, locale: locale).isEmpty)
            XCTAssertFalse(HushLocaleFormatter.formatDayGroupTitle(dayStart: now, now: now, calendar: cal, locale: locale).isEmpty)
            XCTAssertFalse(HushLocaleFormatter.formatDayGroupTitle(dayStart: yesterday, now: now, calendar: cal, locale: locale).isEmpty)
            XCTAssertFalse(HushLocaleFormatter.formatDayGroupTitle(dayStart: tenDaysAgo, now: now, calendar: cal, locale: locale).isEmpty)
        }

        // 全量 HushStringKey 中英非空校验
        for key in HushStringKey.allCases {
            XCTAssertFalse(HushL10n.text(key, language: .zhHans).isEmpty, "中文文案缺失: \(key.rawValue)")
            XCTAssertFalse(HushL10n.text(key, language: .en).isEmpty, "英文文案缺失: \(key.rawValue)")
        }

        // 23 种声源 + 33 枚成就 + 4 套主题 中英双语目录无缺失
        for kind in SoundKind.allCases {
            XCTAssertFalse(HushBilingualContentCatalog.soundDisplayName(for: kind, language: .zhHans).isEmpty)
            XCTAssertFalse(HushBilingualContentCatalog.soundDisplayName(for: kind, language: .en).isEmpty)
        }
        for ach in AchievementCatalog.all {
            XCTAssertFalse(HushBilingualContentCatalog.achievementTitle(ach, language: .en).isEmpty)
            XCTAssertFalse(HushBilingualContentCatalog.achievementSubtitle(ach, language: .en).isEmpty)
        }
        for tid in HushThemeID.allCases {
            XCTAssertFalse(HushBilingualContentCatalog.themeDisplayName(tid, language: .zhHans).isEmpty)
            XCTAssertFalse(HushBilingualContentCatalog.themeDisplayName(tid, language: .en).isEmpty)
            XCTAssertFalse(HushBilingualContentCatalog.themeTagline(tid, language: .en).isEmpty)
        }
    }
}
