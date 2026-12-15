import Foundation

/// 【职责说明】：保存用户的轻量级应用偏好设置，包括主题标识、触觉/提示音开关、默认时长预设及冷启动声景恢复快照。
/// 【设计模式】：值对象（Value Object），支持安全默认值与向后兼容的 Codable 演化解码。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)，与具体键值存储实现（如 UserDefaults）隔离。
public struct AppPreferences: Codable, Equatable, Sendable {
    /// 默认专注时长快捷预设（分钟）
    public static let defaultFocusPresets: [Int] = [15, 25, 45, 60, 90]
    /// 默认睡眠定时快捷预设（分钟）
    public static let defaultSleepPresets: [Int] = [15, 30, 45, 60, 90]

    /// 当前选中的设计主题标识
    public var themeID: String
    /// 是否开启机械触觉反馈
    public var hapticsEnabled: Bool
    /// 是否开启专注完成钵铃提示音
    public var completionChimeEnabled: Bool
    /// 睡眠定时结束前的默认音频淡出秒数
    public var defaultFadeOutSeconds: Int
    /// 默认专注时长（分钟）
    public var defaultFocusMinutes: Int
    /// 默认睡眠定时时长（分钟）
    public var defaultSleepMinutes: Int
    /// 用户显式设定的新会话默认声景 ID（可选，未设定时跟随工作室当前声景）
    public var defaultSoundscapeID: UUID?
    /// 用户自定义的专注时长预设列表（分钟）
    public var customFocusPresets: [Int]
    /// 用户自定义的睡眠时长预设列表（分钟）
    public var customSleepPresets: [Int]
    /// 最近一次激活的声景 ID（用于冷启动恢复高亮与标题）
    public var lastActiveSoundscapeID: UUID?
    /// 最近一次的主输出增益（0.0 ~ 1.0）
    public var lastMasterVolume: Double
    /// 最近一次声景工作室工作台 9 路声层参数快照（用于冷启动恢复未保存微调）
    public var lastWorkingLayers: [SoundLayer]?
    /// 是否已完成首次启动产品引导（标记后不再自动弹出）
    public var hasCompletedOnboarding: Bool
    /// 最近一次全局混响总线配置快照（冷启动恢复）
    public var lastReverbConfig: ReverbBusConfig?
    /// 智能本地通知与提醒配置（可整体或分项关闭）
    public var notificationConfig: NotificationReminderConfig?
    /// 用户显式选择的应用显示语言（`nil` 表示跟随系统；支持 `"zh-Hans"` / `"en"`）
    public var preferredLanguageCode: String?
    /// 当前选中的主题强调色变体标识（`"standard"` / `"creatorSignature"`）
    public var accentVariantRaw: String?
    /// 是否启用 Apple 健康 App 正念与入眠时段自动同步
    public var healthSyncEnabled: Bool
    /// 是否开启 iCloud Drive 定期自动全量备份
    public var iCloudAutoBackupEnabled: Bool
    /// 最近一次成功写入 iCloud Drive 自动备份的时间戳
    public var lastAutoBackupAt: Date?
    /// 用户设定的每周专注目标（Step 21 新增，向后兼容缺省 `nil`）
    public var weeklyGoalTarget: WeeklyGoalTarget?
    /// 已归档的历史周目标档案序列（Step 21 新增）
    public var weeklyGoalArchive: [WeeklyGoalArchiveEntry]?
    /// 最近一次已弹窗庆祝过的个人成长等级（Step 21 新增）
    public var lastCelebratedGrowthLevel: Int?
    /// 本地共创分享署名昵称（Step 21 新增）
    public var creatorAlias: String?
    /// 用户自选专注评分四维权重配置（Step 21 新增）
    public var focusScoreWeights: FocusScoreWeights?

    /// 【业务意图】：返回当前生效的通知配置，未设定时安全回退 `.default`。
    /// 【边界条件】：纯只读计算。
    /// 【副作用】：无副作用。
    public var resolvedNotificationConfig: NotificationReminderConfig {
        notificationConfig ?? .default
    }

    /// 【业务意图】：返回当前生效的每周专注目标，缺省安全回退标准档位。
    /// 【边界条件】：纯只读计算。
    /// 【副作用】：无副作用。
    public var resolvedWeeklyGoalTarget: WeeklyGoalTarget {
        weeklyGoalTarget ?? .standard
    }

    /// 【业务意图】：返回已归档的多周专注目标历史记录列表。
    /// 【边界条件】：未存档时返回空数组。
    /// 【副作用】：无副作用。
    public var resolvedWeeklyGoalArchive: [WeeklyGoalArchiveEntry] {
        weeklyGoalArchive ?? []
    }

    /// 【业务意图】：返回当前生效的专注评分权重配置，未设定时回退标准权重。
    /// 【边界条件】：纯只读计算。
    /// 【副作用】：无副作用。
    public var resolvedFocusScoreWeights: FocusScoreWeights {
        focusScoreWeights ?? .standard
    }

    /// 【职责说明】：显式编码键集合，确保新增字段向后兼容旧版持久化 JSON。
    /// 【设计模式】：序列化映射键（CodingKeys）。
    /// 【设计原则】：遵循单一职责原则(SRP)。
    private enum CodingKeys: String, CodingKey {
        case themeID
        case hapticsEnabled
        case completionChimeEnabled
        case defaultFadeOutSeconds
        case defaultFocusMinutes
        case defaultSleepMinutes
        case defaultSoundscapeID
        case customFocusPresets
        case customSleepPresets
        case lastActiveSoundscapeID
        case lastMasterVolume
        case lastWorkingLayers
        case hasCompletedOnboarding
        case lastReverbConfig
        case notificationConfig
        case preferredLanguageCode
        case accentVariantRaw
        case healthSyncEnabled
        case iCloudAutoBackupEnabled
        case lastAutoBackupAt
        case weeklyGoalTarget
        case weeklyGoalArchive
        case lastCelebratedGrowthLevel
        case creatorAlias
        case focusScoreWeights
    }

    /// 【业务意图】：提供开箱即用的默认偏好配置，确保首次冷启动无需额外迁移。
    /// 【边界条件】：默认参数均处于合法业务区间内。
    /// 【副作用】：静态只读配置，无副作用。
    public static let `default` = AppPreferences(
        themeID: "nocturnal_atelier",
        hapticsEnabled: true,
        completionChimeEnabled: true,
        defaultFadeOutSeconds: 15,
        defaultFocusMinutes: 25,
        defaultSleepMinutes: 30,
        defaultSoundscapeID: nil,
        customFocusPresets: defaultFocusPresets,
        customSleepPresets: defaultSleepPresets,
        lastActiveSoundscapeID: nil,
        lastMasterVolume: 0.85,
        lastWorkingLayers: nil,
        hasCompletedOnboarding: false,
        lastReverbConfig: nil,
        notificationConfig: nil,
        preferredLanguageCode: nil,
        accentVariantRaw: nil,
        healthSyncEnabled: false,
        iCloudAutoBackupEnabled: false,
        lastAutoBackupAt: nil,
        weeklyGoalTarget: nil,
        weeklyGoalArchive: nil,
        lastCelebratedGrowthLevel: nil,
        creatorAlias: nil,
        focusScoreWeights: nil
    )

    /// 【业务意图】：构造并归一化应用偏好设置。
    /// 【边界条件】：淡出秒数至少为 0 秒，默认专注与睡眠分钟数至少为 1 分钟，自定义预设自动去重升序并限定在 `1...180`。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        themeID: String = "nocturnal_atelier",
        hapticsEnabled: Bool = true,
        completionChimeEnabled: Bool = true,
        defaultFadeOutSeconds: Int = 15,
        defaultFocusMinutes: Int = 25,
        defaultSleepMinutes: Int = 30,
        defaultSoundscapeID: UUID? = nil,
        customFocusPresets: [Int] = defaultFocusPresets,
        customSleepPresets: [Int] = defaultSleepPresets,
        lastActiveSoundscapeID: UUID? = nil,
        lastMasterVolume: Double = 0.85,
        lastWorkingLayers: [SoundLayer]? = nil,
        hasCompletedOnboarding: Bool = false,
        lastReverbConfig: ReverbBusConfig? = nil,
        notificationConfig: NotificationReminderConfig? = nil,
        preferredLanguageCode: String? = nil,
        accentVariantRaw: String? = nil,
        healthSyncEnabled: Bool = false,
        iCloudAutoBackupEnabled: Bool = false,
        lastAutoBackupAt: Date? = nil,
        weeklyGoalTarget: WeeklyGoalTarget? = nil,
        weeklyGoalArchive: [WeeklyGoalArchiveEntry]? = nil,
        lastCelebratedGrowthLevel: Int? = nil,
        creatorAlias: String? = nil,
        focusScoreWeights: FocusScoreWeights? = nil
    ) {
        let trimmedTheme = themeID.trimmingCharacters(in: .whitespacesAndNewlines)
        self.themeID = trimmedTheme.isEmpty ? "nocturnal_atelier" : trimmedTheme
        self.hapticsEnabled = hapticsEnabled
        self.completionChimeEnabled = completionChimeEnabled
        self.defaultFadeOutSeconds = max(0, defaultFadeOutSeconds)
        self.defaultFocusMinutes = min(max(1, defaultFocusMinutes), 180)
        self.defaultSleepMinutes = min(max(1, defaultSleepMinutes), 180)
        self.defaultSoundscapeID = defaultSoundscapeID
        self.customFocusPresets = Self.normalizePresets(customFocusPresets, fallback: Self.defaultFocusPresets)
        self.customSleepPresets = Self.normalizePresets(customSleepPresets, fallback: Self.defaultSleepPresets)
        self.lastActiveSoundscapeID = lastActiveSoundscapeID
        let safeVolume = lastMasterVolume.isFinite ? lastMasterVolume : 0.85
        self.lastMasterVolume = min(max(safeVolume, 0.0), 1.0)
        self.lastWorkingLayers = lastWorkingLayers
        self.hasCompletedOnboarding = hasCompletedOnboarding
        self.lastReverbConfig = lastReverbConfig
        self.notificationConfig = notificationConfig
        self.preferredLanguageCode = preferredLanguageCode
        self.accentVariantRaw = accentVariantRaw
        self.healthSyncEnabled = healthSyncEnabled
        self.iCloudAutoBackupEnabled = iCloudAutoBackupEnabled
        self.lastAutoBackupAt = lastAutoBackupAt
        self.weeklyGoalTarget = weeklyGoalTarget
        self.weeklyGoalArchive = weeklyGoalArchive
        self.lastCelebratedGrowthLevel = lastCelebratedGrowthLevel
        self.creatorAlias = creatorAlias
        self.focusScoreWeights = focusScoreWeights
    }

    /// 【业务意图】：向后兼容反序列化，旧版 JSON 缺失新字段时平滑回退默认配置而非整条丢失。
    /// 【边界条件】：使用 `decodeIfPresent` 逐字段容错。
    /// 【副作用】：纯解码构造，无副作用。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let themeID = try container.decodeIfPresent(String.self, forKey: .themeID) ?? "nocturnal_atelier"
        let hapticsEnabled = try container.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? true
        let completionChimeEnabled = try container.decodeIfPresent(Bool.self, forKey: .completionChimeEnabled) ?? true
        let defaultFadeOutSeconds = try container.decodeIfPresent(Int.self, forKey: .defaultFadeOutSeconds) ?? 15
        let defaultFocusMinutes = try container.decodeIfPresent(Int.self, forKey: .defaultFocusMinutes) ?? 25
        let defaultSleepMinutes = try container.decodeIfPresent(Int.self, forKey: .defaultSleepMinutes) ?? 30
        let defaultSoundscapeID = try container.decodeIfPresent(UUID.self, forKey: .defaultSoundscapeID)
        let focusPresets = try container.decodeIfPresent([Int].self, forKey: .customFocusPresets) ?? Self.defaultFocusPresets
        let sleepPresets = try container.decodeIfPresent([Int].self, forKey: .customSleepPresets) ?? Self.defaultSleepPresets
        let lastActiveID = try container.decodeIfPresent(UUID.self, forKey: .lastActiveSoundscapeID)
        let lastVolume = try container.decodeIfPresent(Double.self, forKey: .lastMasterVolume) ?? 0.85
        let lastLayers = try container.decodeIfPresent([SoundLayer].self, forKey: .lastWorkingLayers)
        let hasCompletedOnboarding = try container.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? false
        let lastReverbConfig = try container.decodeIfPresent(ReverbBusConfig.self, forKey: .lastReverbConfig)
        let notificationConfig = try container.decodeIfPresent(NotificationReminderConfig.self, forKey: .notificationConfig)
        let preferredLanguageCode = try container.decodeIfPresent(String.self, forKey: .preferredLanguageCode)
        let accentVariantRaw = try container.decodeIfPresent(String.self, forKey: .accentVariantRaw)
        let healthSyncEnabled = try container.decodeIfPresent(Bool.self, forKey: .healthSyncEnabled) ?? false
        let iCloudAutoBackupEnabled = try container.decodeIfPresent(Bool.self, forKey: .iCloudAutoBackupEnabled) ?? false
        let lastAutoBackupAt = try container.decodeIfPresent(Date.self, forKey: .lastAutoBackupAt)
        let weeklyGoalTarget = try container.decodeIfPresent(WeeklyGoalTarget.self, forKey: .weeklyGoalTarget)
        let weeklyGoalArchive = try container.decodeIfPresent([WeeklyGoalArchiveEntry].self, forKey: .weeklyGoalArchive)
        let lastCelebratedGrowthLevel = try container.decodeIfPresent(Int.self, forKey: .lastCelebratedGrowthLevel)
        let creatorAlias = try container.decodeIfPresent(String.self, forKey: .creatorAlias)
        let focusScoreWeights = try container.decodeIfPresent(FocusScoreWeights.self, forKey: .focusScoreWeights)

        self.init(
            themeID: themeID,
            hapticsEnabled: hapticsEnabled,
            completionChimeEnabled: completionChimeEnabled,
            defaultFadeOutSeconds: defaultFadeOutSeconds,
            defaultFocusMinutes: defaultFocusMinutes,
            defaultSleepMinutes: defaultSleepMinutes,
            defaultSoundscapeID: defaultSoundscapeID,
            customFocusPresets: focusPresets,
            customSleepPresets: sleepPresets,
            lastActiveSoundscapeID: lastActiveID,
            lastMasterVolume: lastVolume,
            lastWorkingLayers: lastLayers,
            hasCompletedOnboarding: hasCompletedOnboarding,
            lastReverbConfig: lastReverbConfig,
            notificationConfig: notificationConfig,
            preferredLanguageCode: preferredLanguageCode,
            accentVariantRaw: accentVariantRaw,
            healthSyncEnabled: healthSyncEnabled,
            iCloudAutoBackupEnabled: iCloudAutoBackupEnabled,
            lastAutoBackupAt: lastAutoBackupAt,
            weeklyGoalTarget: weeklyGoalTarget,
            weeklyGoalArchive: weeklyGoalArchive,
            lastCelebratedGrowthLevel: lastCelebratedGrowthLevel,
            creatorAlias: creatorAlias,
            focusScoreWeights: focusScoreWeights
        )
    }

    /// 【业务意图】：对时长预设数组执行区间合法化、去重并升序排序，空列表时自动回退默认值。
    /// 【边界条件】：仅保留 `1...180` 分钟合法区间。
    /// 【副作用】：纯函数，无副作用。
    private static func normalizePresets(_ raw: [Int], fallback: [Int]) -> [Int] {
        let valid = Set(raw.filter { (1...180).contains($0) })
        if valid.isEmpty {
            return fallback
        }
        return valid.sorted()
    }
}
