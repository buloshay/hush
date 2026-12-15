import Foundation

/// 【职责说明】：全量数据安全领域服务，统筹 7 大数据域的聚合导出、体量统计、冲突解决恢复（合并 vs 覆盖）与定期 iCloud Drive 自动云备份调度。
/// 【设计模式】：门面领域服务（Domain Facade Service）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与迪米特法则(LoD)。
@MainActor
public final class HushBackupService {
    private let soundscapeRepository: SoundscapeRepository
    private let sessionRepository: FocusSessionRepository
    private let customSoundRepository: CustomSoundRepository
    private let programProgressRepository: HealingProgramProgressRepository
    private let achievementRepository: AchievementRepository
    private let preferencesRepository: PreferencesRepository
    private let entitlementProvider: EntitlementProviding?
    private let cloudStore: HushCloudBackupStoring
    private let eventPublisher: DomainEventPublishing?

    /// 【业务意图】：装配数据安全领域服务，注入全量仓储与可替换云存储端口。
    /// 【边界条件】：`entitlementProvider` 与 `eventPublisher` 可选以兼容独立单测。
    /// 【副作用】：无副作用。
    public init(
        soundscapeRepository: SoundscapeRepository,
        sessionRepository: FocusSessionRepository,
        customSoundRepository: CustomSoundRepository,
        programProgressRepository: HealingProgramProgressRepository,
        achievementRepository: AchievementRepository,
        preferencesRepository: PreferencesRepository,
        entitlementProvider: EntitlementProviding? = nil,
        cloudStore: HushCloudBackupStoring = AppleICloudDriveBackupStore(),
        eventPublisher: DomainEventPublishing? = nil
    ) {
        self.soundscapeRepository = soundscapeRepository
        self.sessionRepository = sessionRepository
        self.customSoundRepository = customSoundRepository
        self.programProgressRepository = programProgressRepository
        self.achievementRepository = achievementRepository
        self.preferencesRepository = preferencesRepository
        self.entitlementProvider = entitlementProvider
        self.cloudStore = cloudStore
        self.eventPublisher = eventPublisher
    }

    /// 【业务意图】：实时盘点本机各业务域的记录计数及预估归档体积。
    /// 【边界条件】：单域查询异常不影响整体概览构建。
    /// 【副作用】：执行只读仓储聚合查询。
    public func computeDomainStatistics(now: Date = Date()) async -> HushDataDomainStatistics {
        let payload = await collectCurrentPayload()
        let estimatedSize = (try? HushBackupCodec.encodeArchive(payload: payload, createdAt: now).count) ?? 0
        return HushDataDomainStatistics(
            soundscapesCount: payload.soundscapes.count,
            customSoundscapesCount: payload.soundscapes.filter { !$0.isBuiltIn }.count,
            sessionsCount: payload.sessions.count,
            customSoundsCount: payload.customSounds.count,
            programEnrollmentsCount: payload.programEnrollments.count,
            achievementUnlocksCount: payload.achievementUnlocks.count,
            estimatedArchiveBytes: estimatedSize,
            capturedAt: now
        )
    }

    /// 【业务意图】：打包导出包含声景、会话、自定义声音、疗愈进度、成就、偏好与内购凭证参考的单文件 `.hushbackup`。
    /// 【边界条件】：若所有业务域皆为空亦生成完整带校验和的合法空档结构。
    /// 【副作用】：执行只读聚合与编码计算。
    public func exportFullBackupData(
        appVersion: String = "1.0.0",
        deviceName: String = "Hush iOS",
        createdAt: Date = Date()
    ) async throws -> Data {
        let payload = await collectCurrentPayload()
        return try HushBackupCodec.encodeArchive(
            payload: payload,
            appVersion: appVersion,
            deviceName: deviceName,
            createdAt: createdAt
        )
    }

    /// 【业务意图】：解码并验证外部导入备份的完整性及数据量预览信息。
    /// 【边界条件】：哈希校验失败、未来格式版本或畸形结构直接抛出对应 `HushBackupError`。
    /// 【副作用】：纯只读。
    public func previewBackup(data: Data) throws -> HushBackupPreviewSummary {
        try HushBackupCodec.previewArchive(data)
    }

    /// 【业务意图】：按照用户选定的冲突解决策略（`.merge` 智能合并 / `.overwrite` 全量覆写）把已校验备份恢复到本地全量仓库。
    /// 【边界条件】：先执行严格校验与解密，检验失败绝不破坏当前本机任何一条已有记录；恢复后自动播发 `.preferencesUpdated` 刷新桌面组件与全局主题/语言。
    /// 【副作用】：更新本地全部 SwiftData 仓储与偏好设置并广播刷新事件。
    @discardableResult
    public func restoreBackup(
        data: Data,
        strategy: HushRestoreConflictStrategy,
        executedAt: Date = Date()
    ) async throws -> HushRestoreReport {
        let (_, payload) = try HushBackupCodec.decodeAndVerifyArchive(data)

        do {
            switch strategy {
            case .merge:
                try await applyMergeRestore(payload)
            case .overwrite:
                try await applyOverwriteRestore(payload)
            }
        } catch let backupErr as HushBackupError {
            throw backupErr
        } catch {
            throw HushBackupError.persistenceWriteFailed(error.localizedDescription)
        }

        await eventPublisher?.publish(.preferencesUpdated)

        return HushRestoreReport(
            strategy: strategy,
            restoredSoundscapes: payload.soundscapes.count,
            restoredSessions: payload.sessions.count,
            restoredCustomSounds: payload.customSounds.count,
            restoredPrograms: payload.programEnrollments.count,
            restoredAchievements: payload.achievementUnlocks.count,
            hadCreatorEntitlementProof: payload.entitlementProof?.tierRawValue == HushEntitlementTier.creator.rawValue,
            executedAt: executedAt
        )
    }

    // MARK: - iCloud Drive 自动与手动云备份

    /// 查询当前 iCloud Drive 容器可用性
    public func iCloudAvailability() async -> HushICloudAvailabilityState {
        await cloudStore.availabilityState()
    }

    /// 罗列存放在 iCloud Drive 中的自动与手动备份条目
    public func listICloudBackups() async -> [HushCloudBackupEntry] {
        await cloudStore.listBackups()
    }

    /// 读取指定的云端归档文件字节流用于预览与恢复
    public func loadICloudBackupData(fileName: String) async throws -> Data {
        try await cloudStore.loadBackupData(fileName: fileName)
    }

    /// 【业务意图】：根据用户设置决定是否执行周期性（默认每隔 >= 24 小时）或强制手动的 iCloud Drive 自动全量备份。
    /// 【边界条件】：未开启自动开关（非 `force`）、距上次不足 24 小时或 iCloud 不可用时安全静默返回 `false`，绝不打扰用户。
    /// 【副作用】：生成归档并写入 iCloud Drive，同步刷新偏好中的 `lastAutoBackupAt`。
    @discardableResult
    public func performICloudBackupIfDue(
        force: Bool = false,
        now: Date = Date(),
        deviceName: String = "Hush iOS"
    ) async -> Bool {
        var prefs = preferencesRepository.load()
        if !force {
            guard prefs.iCloudAutoBackupEnabled else { return false }
            if let last = prefs.lastAutoBackupAt, now.timeIntervalSince(last) < 24 * 3600 {
                return false
            }
        }
        guard await cloudStore.availabilityState() == .available else {
            return false
        }
        guard let data = try? await exportFullBackupData(deviceName: deviceName, createdAt: now) else {
            return false
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = formatter.string(from: now)
        let fileName = "Hush-\(stamp).hushbackup"

        do {
            _ = try await cloudStore.saveBackupData(data, fileName: fileName)
            prefs.lastAutoBackupAt = now
            preferencesRepository.save(prefs)
            return true
        } catch {
            return false
        }
    }

    // MARK: - 私有聚合与冲突解决内核

    private func collectCurrentPayload() async -> HushBackupPayload {
        let soundscapes = (try? await soundscapeRepository.fetchAll()) ?? []
        let sessions = (try? await sessionRepository.fetchAll()) ?? []
        let customSounds = (try? await customSoundRepository.fetchAll()) ?? []
        let programs = (try? await programProgressRepository.fetchAll()) ?? []
        let achievements = (try? await achievementRepository.fetchAllUnlocks()) ?? []
        let prefs = preferencesRepository.load()
        let proof = entitlementProvider.map { HushBackupEntitlementProof(from: $0.entitlementSnapshot) }

        return HushBackupPayload(
            soundscapes: soundscapes,
            sessions: sessions,
            customSounds: customSounds,
            programEnrollments: programs,
            achievementUnlocks: achievements,
            preferences: prefs,
            entitlementProof: proof
        )
    }

    private func applyMergeRestore(_ payload: HushBackupPayload) async throws {
        // 1. 声景按 ID 合并：新记录直接写入；同 ID 取 updatedAt 更新者，收藏标志取并集
        let existingSoundscapes = Dictionary(
            uniqueKeysWithValues: (try await soundscapeRepository.fetchAll()).map { ($0.id, $0) }
        )
        for incoming in payload.soundscapes {
            if let current = existingSoundscapes[incoming.id] {
                var chosen = incoming.updatedAt >= current.updatedAt ? incoming : current
                chosen.isFavorite = current.isFavorite || incoming.isFavorite
                try await soundscapeRepository.save(chosen)
            } else {
                try await soundscapeRepository.save(incoming)
            }
        }

        // 2. 会话记录按 ID 合并（保留本地并追加远端未记录历史）
        let existingSessionIDs = Set((try await sessionRepository.fetchAll()).map(\.id))
        for session in payload.sessions where !existingSessionIDs.contains(session.id) {
            try await sessionRepository.save(session)
        }

        // 3. 自定义声音按 ID 合并（同 ID 取 updatedAt 较新版本）
        let existingSounds = Dictionary(
            uniqueKeysWithValues: (try await customSoundRepository.fetchAll()).map { ($0.id, $0) }
        )
        for sound in payload.customSounds {
            if let current = existingSounds[sound.id] {
                let newer = sound.updatedAt >= current.updatedAt ? sound : current
                try await customSoundRepository.save(newer)
            } else {
                try await customSoundRepository.save(sound)
            }
        }

        // 4. 疗愈计划按 programID 合并：已完成天数与打卡日期取并集，较早加入日期胜出
        let existingPrograms = Dictionary(
            uniqueKeysWithValues: (try await programProgressRepository.fetchAll()).map { ($0.programID, $0) }
        )
        for incoming in payload.programEnrollments {
            if let current = existingPrograms[incoming.programID] {
                let mergedDays = Array(Set(current.completedDayIndices).union(incoming.completedDayIndices)).sorted()
                let mergedDates = Array(Set(current.checkInDates).union(incoming.checkInDates)).sorted()
                let mergedRecord = ProgramEnrollmentRecord(
                    programID: current.programID,
                    startedAt: min(current.startedAt, incoming.startedAt),
                    completedDayIndices: mergedDays,
                    checkInDates: mergedDates,
                    lastCheckInAt: mergedDates.last ?? current.lastCheckInAt ?? incoming.lastCheckInAt,
                    isActive: current.isActive || incoming.isActive
                )
                try await programProgressRepository.save(mergedRecord)
            } else {
                try await programProgressRepository.save(incoming)
            }
        }

        // 5. 成就解锁按 ID 幂等并入
        let existingAchievements = Set((try await achievementRepository.fetchAllUnlocks()).map(\.achievementID))
        for unlock in payload.achievementUnlocks where !existingAchievements.contains(unlock.achievementID) {
            try await achievementRepository.saveUnlock(unlock)
        }

        // 6. 偏好合并：保留本机当前活跃主题与语言、合并并集自定义时长预设
        let localPrefs = preferencesRepository.load()
        var mergedPrefs = localPrefs
        mergedPrefs.customFocusPresets = Array(Set(localPrefs.customFocusPresets).union(payload.preferences.customFocusPresets)).sorted()
        mergedPrefs.customSleepPresets = Array(Set(localPrefs.customSleepPresets).union(payload.preferences.customSleepPresets)).sorted()
        preferencesRepository.save(mergedPrefs)
    }

    private func applyOverwriteRestore(_ payload: HushBackupPayload) async throws {
        // 1. 清空现有声景（内置预设将被恢复档案覆写或安全兜底）
        let oldSoundscapes = try await soundscapeRepository.fetchAll()
        for item in oldSoundscapes {
            try await soundscapeRepository.delete(id: item.id)
        }
        let soundscapesToWrite = payload.soundscapes.isEmpty ? BuiltInSoundscapeCatalog.presets : payload.soundscapes
        for item in soundscapesToWrite {
            try await soundscapeRepository.save(item)
        }

        // 2. 清空并全量恢复会话
        try await sessionRepository.deleteAll()
        for session in payload.sessions {
            try await sessionRepository.save(session)
        }

        // 3. 清空并恢复自定义声音
        let oldCustomSounds = try await customSoundRepository.fetchAll()
        for sound in oldCustomSounds {
            try await customSoundRepository.delete(id: sound.id)
        }
        for sound in payload.customSounds {
            try await customSoundRepository.save(sound)
        }

        // 4. 清空并恢复疗愈计划
        let oldPrograms = try await programProgressRepository.fetchAll()
        for prog in oldPrograms {
            try await programProgressRepository.delete(programID: prog.programID)
        }
        for prog in payload.programEnrollments {
            try await programProgressRepository.save(prog)
        }

        // 5. 清空并恢复成就解锁记录
        try await achievementRepository.deleteAll()
        for unlock in payload.achievementUnlocks {
            try await achievementRepository.saveUnlock(unlock)
        }

        // 6. 直接恢复偏好设置（延续本机已开启的自动云备份状态时间戳）
        preferencesRepository.save(payload.preferences)
    }
}
