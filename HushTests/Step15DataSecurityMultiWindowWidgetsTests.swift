import XCTest
import Foundation
@testable import Hush

/// 【职责说明】：全面验证第 15 步交付内容：7 大业务域备份打包与 SHA-256 防篡改校验（含 v1 -> v2 自动迁移）、合并与覆盖恢复冲突策略、iCloud Drive 定期自动云备份轮换与未登录安全降级、iPad 多窗口独立状态恢复编解码与跨窗注册表、统一 URL Scheme + Universal Links 全路由编解码，以及锁屏/呼吸/随机推荐小组件扩展快照兼容性。
/// 【设计模式】：隔离 SwiftData 内存库 + 确定性模拟云端存储替身。
/// 【设计原则】：遵循单一职责原则(SRP)与独立可重复校验原则，零破坏既有 67 项测试语义。
@MainActor
final class Step15DataSecurityMultiWindowWidgetsTests: XCTestCase {
    // MARK: - 1. 全量备份打包、SHA-256 校验和防篡改与 v1 -> v2 迁移

    /// 【业务意图】：验证完整 7 域归档编码与 SHA-256 防篡改校验；人为篡改字节时准确拦截并抛出 `.checksumMismatch`，遇高版本格式抛出 `.unsupportedFutureVersion`，旧版 v1 扁平备份则无缝自动迁移至 v2。
    /// 【边界条件】：测试非法魔数、截断与空字节流。
    /// 【副作用】：纯内存计算。
    func testBackupPackingChecksumTamperDetectionAndV1ToV2Migration() throws {
        let soundID = UUID()
        let customSound = CustomSound(
            name: "山巅晚风",
            notes: "高频柔和",
            baseKind: .wind,
            volume: 0.7,
            tone: 0.45
        )
        let soundscape = Soundscape(
            id: soundID,
            name: "测试暮色声景",
            subtitle: "备份迁移验证",
            layers: [SoundLayer(kind: .rain, volume: 0.65, pan: 0.0, tone: 0.5, isMuted: false, sortOrder: 0)],
            isFavorite: true,
            isBuiltIn: false
        )
        let session = FocusSession(
            mode: .focus,
            soundscapeID: soundID,
            soundscapeName: soundscape.name,
            plannedDurationSeconds: 1500,
            actualDurationSeconds: 1500,
            status: .completed
        )
        let enrollment = ProgramEnrollmentRecord(
            programID: "deep_sleep_7d",
            completedDayIndices: [1, 2],
            checkInDates: [Date(timeIntervalSince1970: 1_733_500_000)],
            isActive: true
        )
        let unlock = AchievementUnlockRecord(
            achievementID: .firstFocus,
            unlockedAt: Date(timeIntervalSince1970: 1_733_500_000),
            hasBeenCelebrated: true
        )
        let proof = HushBackupEntitlementProof(
            tierRawValue: HushEntitlementTier.creator.rawValue,
            ownedProductIDs: [HushProductID.creatorLifetime.rawValue],
            lastVerifiedAt: Date(timeIntervalSince1970: 1_733_500_000)
        )

        let payload = HushBackupPayload(
            soundscapes: [soundscape],
            sessions: [session],
            customSounds: [customSound],
            programEnrollments: [enrollment],
            achievementUnlocks: [unlock],
            preferences: .default,
            entitlementProof: proof
        )

        let encoded = try HushBackupCodec.encodeArchive(
            payload: payload,
            appVersion: "1.5.0",
            deviceName: "iPad Pro Test",
            createdAt: Date(timeIntervalSince1970: 1_733_600_000)
        )

        let preview = try HushBackupCodec.previewArchive(encoded)
        XCTAssertTrue(preview.checksumVerified)
        XCTAssertEqual(preview.formatVersion, HushBackupFormatVersion.current)
        XCTAssertEqual(preview.soundscapesCount, 1)
        XCTAssertEqual(preview.customSoundscapesCount, 1)
        XCTAssertEqual(preview.sessionsCount, 1)
        XCTAssertEqual(preview.customSoundsCount, 1)
        XCTAssertEqual(preview.programEnrollmentsCount, 1)
        XCTAssertEqual(preview.achievementUnlocksCount, 1)
        XCTAssertTrue(preview.hasCreatorEntitlementProof)

        // 篡改 payloadJSONData 中的任意字节后应立即被 SHA-256 拒绝
        let jsonDecoder = JSONDecoder()
        jsonDecoder.dateDecodingStrategy = .iso8601
        let envelope = try jsonDecoder.decode(HushBackupArchiveEnvelope.self, from: encoded)
        var corruptedBytes = envelope.payloadJSONData
        corruptedBytes[0] = corruptedBytes[0] ^ 0x20
        let tamperedEnvelope = HushBackupArchiveEnvelope(
            magic: envelope.magic,
            formatVersion: envelope.formatVersion,
            appVersion: envelope.appVersion,
            createdAt: envelope.createdAt,
            deviceName: envelope.deviceName,
            checksumAlgorithm: envelope.checksumAlgorithm,
            payloadSHA256: envelope.payloadSHA256,
            payloadJSONData: corruptedBytes
        )
        let jsonEncoder = JSONEncoder()
        jsonEncoder.dateEncodingStrategy = .iso8601
        let tamperedData = try jsonEncoder.encode(tamperedEnvelope)

        XCTAssertThrowsError(try HushBackupCodec.decodeAndVerifyArchive(tamperedData)) { err in
            XCTAssertEqual(err as? HushBackupError, .checksumMismatch)
        }

        // 未来不支持高版本拒绝校验
        let futureEnvelope = HushBackupArchiveEnvelope(
            magic: envelope.magic,
            formatVersion: 99,
            appVersion: "9.9.0",
            createdAt: envelope.createdAt,
            deviceName: envelope.deviceName,
            checksumAlgorithm: envelope.checksumAlgorithm,
            payloadSHA256: envelope.payloadSHA256,
            payloadJSONData: envelope.payloadJSONData
        )
        let futureData = try jsonEncoder.encode(futureEnvelope)
        XCTAssertThrowsError(try HushBackupCodec.decodeAndVerifyArchive(futureData)) { err in
            XCTAssertEqual(err as? HushBackupError, .unsupportedFutureVersion(99))
        }

        // 旧版 v1 扁平备份 JSON 自动无缝迁移至 v2 结构
        let legacyJSON: [String: Any] = [
            "formatVersion": 1,
            "appVersion": "0.9.0",
            "deviceName": "iPhone 15 Pro",
            "sessions": [[
                "id": UUID().uuidString,
                "mode": "focus",
                "soundscapeName": "老版本夜雨",
                "plannedDurationSeconds": 600,
                "actualDurationSeconds": 600,
                "startedAt": "2026-11-01T10:00:00Z",
                "status": "completed"
            ]]
        ]
        let legacyData = try JSONSerialization.data(withJSONObject: legacyJSON)
        let migrated = try HushBackupCodec.decodeAndVerifyArchive(legacyData)
        XCTAssertEqual(migrated.envelope.formatVersion, 1)
        XCTAssertEqual(migrated.payload.sessions.count, 1)
        XCTAssertEqual(migrated.payload.sessions.first?.soundscapeName, "老版本夜雨")
        XCTAssertTrue(migrated.payload.customSounds.isEmpty)
    }

    // MARK: - 2. 恢复冲突解决策略（合并 vs 覆盖）

    /// 【业务意图】：验证 `.merge` 在合并外部备份时保留本机历史与并集疗愈天数、不丢已有记录；验证 `.overwrite` 彻底清算本地历史并精准恢复归档快照。
    /// 【边界条件】：独立 SwiftData 内存库与隔离测试偏好域。
    /// 【副作用】：测试结束自动清理。
    func testBackupRestoreMergeAndOverwriteConflictStrategies() async throws {
        let modelContainer = try HushModelContainerFactory.makeContainer(inMemory: true)
        let soundRepo = SwiftDataSoundscapeRepository(modelContainer: modelContainer)
        let sessionRepo = SwiftDataFocusSessionRepository(modelContainer: modelContainer)
        let customRepo = SwiftDataCustomSoundRepository(modelContainer: modelContainer)
        let programRepo = SwiftDataProgramProgressRepository(modelContainer: modelContainer)
        let achieveRepo = SwiftDataAchievementRepository(modelContainer: modelContainer)
        let suite = "com.hush.tests.backup.restore.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suite)

        // 本机先存在 1 条本地会话 + 第 1 日疗愈打卡 + 本地自定义声音
        let localSession = FocusSession(
            mode: .focus,
            soundscapeName: "本机原生专注",
            plannedDurationSeconds: 1500,
            actualDurationSeconds: 1500,
            status: .completed
        )
        try await sessionRepo.save(localSession)
        try await programRepo.save(ProgramEnrollmentRecord(programID: "deep_sleep_7d", completedDayIndices: [1]))

        // 构造要导入的档案：包含第 2 日打卡 + 1 条新会话 + 1 个自定义声音 + 1 个成就
        let importedSession = FocusSession(
            mode: .breathing,
            soundscapeName: "档案呼吸引导",
            plannedDurationSeconds: 300,
            actualDurationSeconds: 300,
            status: .completed,
            breathingCycles: 6
        )
        let importedSound = CustomSound(name: "归档清泉", baseKind: .brookStream)
        let importedSoundscape = Soundscape(name: "归档声景", isBuiltIn: false)
        let archiveData = try HushBackupCodec.encodeArchive(
            payload: HushBackupPayload(
                soundscapes: [importedSoundscape],
                sessions: [importedSession],
                customSounds: [importedSound],
                programEnrollments: [ProgramEnrollmentRecord(programID: "deep_sleep_7d", completedDayIndices: [2, 3])],
                achievementUnlocks: [AchievementUnlockRecord(achievementID: .firstFocus)],
                preferences: .default,
                entitlementProof: nil
            )
        )

        let service = HushBackupService(
            soundscapeRepository: soundRepo,
            sessionRepository: sessionRepo,
            customSoundRepository: customRepo,
            programProgressRepository: programRepo,
            achievementRepository: achieveRepo,
            preferencesRepository: prefsRepo,
            cloudStore: MockCloudBackupStore(available: false)
        )

        // 1) 合并恢复：本机会话 & 导入会话共存（共 2 条），疗愈打卡并集为 [1, 2, 3]
        let mergeReport = try await service.restoreBackup(data: archiveData, strategy: .merge)
        XCTAssertEqual(mergeReport.strategy, .merge)

        let sessionsAfterMerge = try await sessionRepo.fetchAll()
        XCTAssertEqual(sessionsAfterMerge.count, 2)
        let mergedProgram = try await programRepo.fetch(programID: "deep_sleep_7d")
        XCTAssertEqual(mergedProgram?.completedDayIndices, [1, 2, 3])
        let mergedAchievements = try await achieveRepo.fetchAllUnlocks()
        XCTAssertEqual(mergedAchievements.count, 1)

        // 2) 覆盖恢复：清掉本地独有记录后仅剩归档内的 1 条会话和打卡 [2, 3]
        let overwriteReport = try await service.restoreBackup(data: archiveData, strategy: .overwrite)
        XCTAssertEqual(overwriteReport.strategy, .overwrite)

        let sessionsAfterOverwrite = try await sessionRepo.fetchAll()
        XCTAssertEqual(sessionsAfterOverwrite.count, 1)
        XCTAssertEqual(sessionsAfterOverwrite.first?.id, importedSession.id)
        let overwrittenProgram = try await programRepo.fetch(programID: "deep_sleep_7d")
        XCTAssertEqual(overwrittenProgram?.completedDayIndices, [2, 3])

        let stats = await service.computeDomainStatistics()
        XCTAssertEqual(stats.sessionsCount, 1)
        XCTAssertEqual(stats.customSoundsCount, 1)
        XCTAssertGreaterThan(stats.estimatedArchiveBytes, 100)
    }

    // MARK: - 3. iCloud Drive 自动备份周期限制与不可用降级

    /// 【业务意图】：验证 iCloud 未登录/容器不可用时静默安全降级不报错；可用时自动备份遵循 24 小时间隔防抖、`force: true` 可强制写入，并按最大 5 份滚动淘汰旧档。
    /// 【边界条件】：模拟时间跨度跨越 25 小时验证自动再次触发。
    /// 【副作用】：使用纯内存 Mock 云存储。
    func testICloudBackupStoreAutoBackupRotationAndUnavailableDegradation() async throws {
        let modelContainer = try HushModelContainerFactory.makeContainer(inMemory: true)
        let suite = "com.hush.tests.icloud.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suite)

        var prefs = AppPreferences.default
        prefs.iCloudAutoBackupEnabled = true
        prefsRepo.save(prefs)

        // A. 设备未启用 iCloud 时静默返回 false
        let offlineCloud = MockCloudBackupStore(available: false)
        let offlineService = HushBackupService(
            soundscapeRepository: SwiftDataSoundscapeRepository(modelContainer: modelContainer),
            sessionRepository: SwiftDataFocusSessionRepository(modelContainer: modelContainer),
            customSoundRepository: SwiftDataCustomSoundRepository(modelContainer: modelContainer),
            programProgressRepository: SwiftDataProgramProgressRepository(modelContainer: modelContainer),
            achievementRepository: SwiftDataAchievementRepository(modelContainer: modelContainer),
            preferencesRepository: prefsRepo,
            cloudStore: offlineCloud
        )
        let offlineState = await offlineService.iCloudAvailability()
        XCTAssertEqual(offlineState, .unavailable)
        let didRunOffline = await offlineService.performICloudBackupIfDue(force: true)
        XCTAssertFalse(didRunOffline)

        // B. iCloud 可用时按周期写入并限制最多保留 5 份
        let onlineCloud = MockCloudBackupStore(available: true, maxKeep: 5)
        let onlineService = HushBackupService(
            soundscapeRepository: SwiftDataSoundscapeRepository(modelContainer: modelContainer),
            sessionRepository: SwiftDataFocusSessionRepository(modelContainer: modelContainer),
            customSoundRepository: SwiftDataCustomSoundRepository(modelContainer: modelContainer),
            programProgressRepository: SwiftDataProgramProgressRepository(modelContainer: modelContainer),
            achievementRepository: SwiftDataAchievementRepository(modelContainer: modelContainer),
            preferencesRepository: prefsRepo,
            cloudStore: onlineCloud
        )
        let t0 = Date(timeIntervalSince1970: 1_733_500_000)
        let firstBackup = await onlineService.performICloudBackupIfDue(force: false, now: t0)
        XCTAssertTrue(firstBackup)

        // 仅隔 2 小时不重复执行自动备份
        let skipped = await onlineService.performICloudBackupIfDue(force: false, now: t0.addingTimeInterval(7_200))
        XCTAssertFalse(skipped)

        // 隔 25 小时后自动备份再次执行
        let nextDay = await onlineService.performICloudBackupIfDue(force: false, now: t0.addingTimeInterval(25 * 3600))
        XCTAssertTrue(nextDay)

        // 连续强制触发 5 次后总文件数不超过 5
        for idx in 1...5 {
            let ok = await onlineService.performICloudBackupIfDue(force: true, now: t0.addingTimeInterval(TimeInterval(idx * 10)))
            XCTAssertTrue(ok)
        }
        let entries = await onlineService.listICloudBackups()
        XCTAssertEqual(entries.count, 5, "云端备份目录应执行 5 份滚动保留策略")

        if let newest = entries.first {
            let cloudData = try await onlineService.loadICloudBackupData(fileName: newest.fileName)
            let cloudPreview = try onlineService.previewBackup(data: cloudData)
            XCTAssertTrue(cloudPreview.checksumVerified)
        }
    }

    // MARK: - 4. iPad 多窗口隔离状态恢复编解码与跨窗注册表

    /// 【业务意图】：检验多窗口恢复快照通过 `HushWindowStateCodec` 与 `NSUserActivity` 精确双向序列化、`HushWindowSessionRegistry` 维护多开窗口互不干扰的状态映射，及声景跨窗 `SoundscapeDragPayload` 编解码无损。
    /// 【边界条件】：检验空数据与无 `userInfo` 但含 Universal Link `webpageURL` 时的活动降级恢复。
    /// 【副作用】：纯内存验证。
    func testMultiWindowStateIsolationRestorationCodecAndCrossWindowRegistry() throws {
        let winAID = UUID()
        let winBID = UUID()
        let presetID = BuiltInSoundscapeCatalog.defaultPresetID

        let stateA = HushWindowRestorationState(
            windowID: winAID,
            selectedTabRawValue: AppTab.studio.rawValue,
            splitDestinationRawValue: IPadWorkspaceDestination.studio.rawValue,
            profileSectionRawValue: IPadProfileSection.allDashboard.rawValue,
            focusedSoundscapeID: presetID,
            focusedSoundscapeName: "深林雨夜",
            savedAt: Date(timeIntervalSince1970: 1_733_600_010)
        )
        let stateB = HushWindowRestorationState(
            windowID: winBID,
            selectedTabRawValue: AppTab.focus.rawValue,
            splitDestinationRawValue: IPadWorkspaceDestination.focus.rawValue,
            profileSectionRawValue: IPadProfileSection.trendAnalytics.rawValue,
            focusedSoundscapeID: nil,
            focusedSoundscapeName: nil,
            savedAt: Date(timeIntervalSince1970: 1_733_600_020)
        )

        let registry = HushWindowSessionRegistry()
        registry.registerOrUpdate(stateA)
        registry.registerOrUpdate(stateB)
        XCTAssertEqual(registry.activeWindows.count, 2)
        XCTAssertEqual(registry.activeWindowsByID[winAID]?.splitDestinationRawValue, IPadWorkspaceDestination.studio.rawValue)
        XCTAssertEqual(registry.activeWindowsByID[winBID]?.splitDestinationRawValue, IPadWorkspaceDestination.focus.rawValue)

        // SceneStorage 字节往返
        let encodedData = try XCTUnwrap(HushWindowStateCodec.encode(stateA))
        let decodedState = HushWindowStateCodec.decode(encodedData)
        XCTAssertEqual(decodedState, stateA)

        // NSUserActivity 双向恢复与 Universal Link 兜底
        let activity = NSUserActivity(activityType: HushWindowSceneID.restorationActivityType)
        HushWindowStateCodec.populateUserActivity(activity, from: stateA)
        XCTAssertEqual(activity.webpageURL, HushDeepLink.soundscape(id: presetID, autoPlay: false).universalLinkURL)
        let extracted = HushWindowStateCodec.extractState(from: activity)
        XCTAssertEqual(extracted, stateA)

        let webOnlyActivity = NSUserActivity(activityType: NSUserActivityTypeBrowsingWeb)
        webOnlyActivity.webpageURL = HushDeepLink.achievements.universalLinkURL
        let extractedWeb = HushWindowStateCodec.extractState(from: webOnlyActivity)
        XCTAssertEqual(extractedWeb?.splitDestinationRawValue, IPadWorkspaceDestination.achievements.rawValue)

        // 窗口关闭注销
        registry.unregister(windowID: winAID)
        XCTAssertEqual(registry.activeWindows.count, 1)

        // 跨窗口声景拖拽载荷序列化校验
        let preset = BuiltInSoundscapeCatalog.presets[0]
        let dragPayload = SoundscapeDragPayload(soundscape: preset)
        let dragBytes = try JSONEncoder().encode(dragPayload)
        let decodedDrag = try JSONDecoder().decode(SoundscapeDragPayload.self, from: dragBytes)
        XCTAssertEqual(decodedDrag.soundscapeID, preset.id)
        XCTAssertEqual(decodedDrag.layers.count, preset.layers.count)
    }

    // MARK: - 5. 统一深链与 Universal Links 全路由校验

    /// 【业务意图】：确保新旧全部 10 条 `HushDeepLink` 路由同时兼容自定义协议 `hush://...` 与通用链接 `https://hush.soundscape.app/...`，并对外部不受信任域安全拦截。
    /// 【边界条件】：覆盖无参、带 `autoplay` 查询及带 `technique` 参数的全部分支。
    /// 【副作用】：纯计算。
    func testUnifiedDeepLinkAndUniversalLinksAllRoutesRoundTrip() {
        let sampleID = UUID()
        let routes: [HushDeepLink] = [
            .soundscape(id: sampleID, autoPlay: true),
            .soundscape(id: sampleID, autoPlay: false),
            .focus,
            .sleep,
            .profile,
            .breathing(technique: "box4444"),
            .breathing(technique: nil),
            .achievements,
            .themes,
            .stats,
            .randomSoundscape(autoPlay: true),
            .dataManagement
        ]

        for route in routes {
            XCTAssertEqual(HushDeepLink.parse(route.url), route, "URL Scheme 往返解析失配: \(route.url)")
            XCTAssertEqual(HushDeepLink.parse(route.universalLinkURL), route, "Universal Link 往返解析失配: \(route.universalLinkURL)")
        }

        XCTAssertNil(HushDeepLink.parse(URL(string: "https://evil.example.com/focus")!))
        XCTAssertNil(HushDeepLink.parse(URL(string: "hush://soundscape/invalid-uuid")!))
        XCTAssertNil(HushDeepLink.parse(URL(string: "https://hush.soundscape.app/unknown-route")!))
    }

    // MARK: - 6. 锁屏、呼吸快捷与声景随机小组件扩展快照数据

    /// 【业务意图】：检验扩展版 `SharedWidgetSnapshot` 兼容解码、锁屏每日目标环形进度、双语标记、`recommendedSoundscape(forSlotIndex:)` 轮换确定性及 4 主题调色板解析。
    /// 【边界条件】：旧版本仅含核心键的 JSON 不应触发解码失败。
    /// 【副作用】：纯计算。
    func testExpandedWidgetSnapshotLockScreenAndRandomRotationData() throws {
        // 旧版 v1 JSON 兼容性解码测试
        let legacyJSON = """
        {
          "updatedAt": "2026-12-01T10:00:00Z",
          "activeSoundscapeName": "深林雨夜",
          "isAudioPlaying": true,
          "featuredSoundscapes": [],
          "focusStats": {
            "todayFocusMinutes": 30,
            "currentStreakDays": 4,
            "longestStreakDays": 8,
            "totalCompletedFocusCount": 10,
            "topSoundscapeName": "深林雨夜"
          },
          "activeThemeID": "dawn_mist"
        }
        """.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decodedLegacy = try decoder.decode(SharedWidgetSnapshot.self, from: legacyJSON)
        XCTAssertEqual(decodedLegacy.activeThemeID, "dawn_mist")
        XCTAssertEqual(decodedLegacy.dailyGoalMinutes, 60)
        XCTAssertEqual(decodedLegacy.dailyGoalProgress, 0.5, accuracy: 0.001)

        // 构建新版完整快照并验证旋转轮播与双语标识
        let snapshot = WidgetSnapshotBuilder.buildSnapshot(
            soundscapes: BuiltInSoundscapeCatalog.presets,
            sessions: [],
            activeSoundscapeID: BuiltInSoundscapeCatalog.defaultPresetID,
            isAudioPlaying: false,
            activeThemeID: HushThemeID.inkWash.rawValue,
            preferredLanguageCode: "en"
        )
        XCTAssertTrue(snapshot.isEnglishPreferred)
        XCTAssertEqual(snapshot.recommendedSoundscapes.count, 6)
        let pick0 = snapshot.recommendedSoundscape(forSlotIndex: 0)
        let pick1 = snapshot.recommendedSoundscape(forSlotIndex: 1)
        let pickWrap = snapshot.recommendedSoundscape(forSlotIndex: 6)
        XCTAssertNotEqual(pick0.id, pick1.id)
        XCTAssertEqual(pick0.id, pickWrap.id)

        // 四主题映射验证（确保锁屏/随机/呼吸新组件与主应用四主题一致）
        for themeID in HushThemeID.allCases {
            let palette = HushWidgetThemePalette.palette(forThemeID: themeID.rawValue)
            XCTAssertEqual(palette.isLight, themeID == .dawnMist || themeID == .inkWash)
        }
    }
}

// MARK: - 确定性模拟云端存储替身

private actor MockCloudBackupStore: HushCloudBackupStoring {
    private let isAvailable: Bool
    private let maxKeep: Int
    private var storage: [HushCloudBackupEntry] = []
    private var payloads: [String: Data] = [:]

    init(available: Bool, maxKeep: Int = 5) {
        self.isAvailable = available
        self.maxKeep = maxKeep
    }

    func availabilityState() async -> HushICloudAvailabilityState {
        isAvailable ? .available : .unavailable
    }

    func saveBackupData(_ data: Data, fileName: String) async throws -> HushCloudBackupEntry {
        guard isAvailable else { throw HushBackupError.iCloudUnavailable }
        let entry = HushCloudBackupEntry(
            fileName: fileName,
            fileURL: URL(fileURLWithPath: "/tmp/\(fileName)"),
            createdAt: Date().addingTimeInterval(TimeInterval(storage.count)),
            sizeBytes: data.count
        )
        payloads[fileName] = data
        storage.insert(entry, at: 0)
        if storage.count > maxKeep {
            let removed = storage.dropFirst(maxKeep)
            for item in removed {
                payloads.removeValue(forKey: item.fileName)
            }
            storage = Array(storage.prefix(maxKeep))
        }
        return entry
    }

    func listBackups() async -> [HushCloudBackupEntry] {
        guard isAvailable else { return [] }
        return storage
    }

    func loadBackupData(fileName: String) async throws -> Data {
        guard isAvailable else { throw HushBackupError.iCloudUnavailable }
        guard let data = payloads[fileName] else {
            throw HushBackupError.cloudFileNotFound(fileName)
        }
        return data
    }

    func deleteBackup(fileName: String) async throws {
        storage.removeAll { $0.fileName == fileName }
        payloads.removeValue(forKey: fileName)
    }
}
