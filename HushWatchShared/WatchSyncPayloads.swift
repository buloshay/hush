import Foundation

/// 【职责说明】：标识跨设备同步状态的来源设备端（iPhone 主应用或 Apple Watch 独立/伴侣端）。
/// 【设计模式】：枚举值对象（Sync Origin Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 `Sendable` 并发安全原则。
public enum WatchSyncOrigin: String, Codable, Equatable, Sendable {
    /// 来自 iPhone / iPad 主应用
    case phone
    /// 来自 Apple Watch 端
    case watch
}

/// 【职责说明】：描述 iPhone 与 Apple Watch 之间 WatchConnectivity 会话的实时连接态势，用于界面断连提示与队列兜底展示。
/// 【设计模式】：状态枚举（Connection Phase State）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum WatchConnectionPhase: String, Codable, Equatable, Sendable {
    /// 当前设备不支持 WatchConnectivity（如部分模拟器或 iPad）
    case unsupported
    /// 会话尚未完成系统激活
    case notActivated
    /// 已配对但伴侣设备当前不可直接实时可达（写入队列与上下文等待下次重连）
    case companionNotReachable
    /// 双方实时通道畅通，可即时双向收发交互报文
    case connected
}

/// 【职责说明】：表示在手腕与手机间同步的计时或正念会话类别。
/// 【设计模式】：值类型会话种类枚举（Session Kind Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum WatchSessionKind: String, Codable, Equatable, Sendable {
    /// 番茄钟式专注计时
    case focus
    /// 伴眠渐弱定时
    case sleep
    /// 呼吸引导训练
    case breathing
}

/// 【职责说明】：定义跨手机与手表统一对齐的计时器状态机阶段。
/// 【设计模式】：状态枚举（Synchronized Timer Phase）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum WatchTimerPhase: String, Codable, Equatable, Sendable {
    /// 空闲待机
    case idle
    /// 专注倒计时进行中
    case focusing
    /// 专注已暂停
    case paused
    /// 计时已完成待收尾
    case completed
    /// 伴眠定时器倒计时中
    case sleeping
    /// 伴眠末段音量渐弱收声中
    case fadingOut

    /// 【业务意图】：判断当前是否处于活跃倒计时或暂停中的会话周期内。
    /// 【边界条件】：涵盖进行、暂停、伴眠与渐弱状态。
    /// 【副作用】：纯只读计算。
    public var isSessionActive: Bool {
        switch self {
        case .focusing, .paused, .sleeping, .fadingOut:
            return true
        case .idle, .completed:
            return false
        }
    }
}

/// 【职责说明】：跨设备实时同步的当前活跃会话快照，使手表抬腕即可精确推算与显示手机或手表的倒计时进度。
/// 【设计模式】：不可变数据传输对象（DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与最小知识原则。
public struct WatchActiveSessionState: Codable, Equatable, Sendable {
    /// 会话类别
    public let kind: WatchSessionKind
    /// 当前阶段
    public let phase: WatchTimerPhase
    /// 状态起源设备端
    public let origin: WatchSyncOrigin
    /// 计划总秒数
    public let totalSeconds: Int
    /// 发送快照时刻的剩余秒数
    public let remainingSeconds: Int
    /// 若处于运行态且未暂停，预计结束绝对时间戳（支持腕上本地无通信走表推算）
    public let targetEndDate: Date?
    /// 伴随声景 UUID（可选）
    public let soundscapeID: UUID?
    /// 伴随声景名称
    public let soundscapeName: String
    /// 本快照生成时间
    public let updatedAt: Date

    /// 【业务意图】：构建活跃会话同步快照，并对秒数做非负安全钳位。
    /// 【边界条件】：`totalSeconds` 与 `remainingSeconds` 不为负数。
    /// 【副作用】：纯值构造。
    public init(
        kind: WatchSessionKind,
        phase: WatchTimerPhase,
        origin: WatchSyncOrigin,
        totalSeconds: Int,
        remainingSeconds: Int,
        targetEndDate: Date?,
        soundscapeID: UUID?,
        soundscapeName: String,
        updatedAt: Date = Date()
    ) {
        self.kind = kind
        self.phase = phase
        self.origin = origin
        self.totalSeconds = max(0, totalSeconds)
        self.remainingSeconds = max(0, remainingSeconds)
        self.targetEndDate = targetEndDate
        self.soundscapeID = soundscapeID
        self.soundscapeName = soundscapeName
        self.updatedAt = updatedAt
    }

    /// 【业务意图】：基于 `targetEndDate` 与当前时刻实时推算剩余秒数，确保手表息屏重亮或断连瞬间读秒依然精确。
    /// 【边界条件】：暂停、空闲或无结束时间戳时直接返回锁定值 `remainingSeconds`。
    /// 【副作用】：纯时间差计算，无副作用。
    public func effectiveRemainingSeconds(at referenceDate: Date = Date()) -> Int {
        guard phase == .focusing || phase == .sleeping || phase == .fadingOut,
              let targetEndDate else {
            return remainingSeconds
        }
        return max(0, Int(ceil(targetEndDate.timeIntervalSince(referenceDate))))
    }

    /// 【业务意图】：计算当前已完成比例（0.0 ~ 1.0），驱动腕上圆环表盘进度绘制。
    /// 【边界条件】：总时长为零时返回 0。
    /// 【副作用】：纯计算。
    public func progress(at referenceDate: Date = Date()) -> Double {
        guard totalSeconds > 0 else { return 0 }
        let rem = Double(effectiveRemainingSeconds(at: referenceDate))
        return min(1.0, max(0.0, 1.0 - rem / Double(totalSeconds)))
    }
}

/// 【职责说明】：描述面向 watchOS 的轻量化声层预设摘要，保留核心声源键、初始开关与默认音量。
/// 【设计模式】：数据传输值对象（DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与最小依赖原则（不耦合主工程 SwiftData 实体）。
public struct WatchSoundscapeLayerPreset: Codable, Equatable, Hashable, Sendable, Identifiable {
    /// 声层标识（用于 SwiftUI 稳定渲染）
    public let id: UUID
    /// 对应声源枚举原始键（如 `rain` / `oceanWaves` / `singingBowl`）
    public let soundKindKey: String
    /// 默认响度（0.0 ~ 1.0）
    public let volume: Double
    /// 默认是否激活
    public let isEnabled: Bool

    /// 【业务意图】：构造手表声层配置项并钳位音量合法区间。
    /// 【边界条件】：音量约束在 `0.0 ... 1.0`。
    /// 【副作用】：纯值构造。
    public init(id: UUID = UUID(), soundKindKey: String, volume: Double, isEnabled: Bool) {
        self.id = id
        self.soundKindKey = soundKindKey
        self.volume = min(1.0, max(0.0, volume))
        self.isEnabled = isEnabled
    }
}

/// 【职责说明】：供 WatchConnectivity 传输并在手表声景列表展示的轻量化声景预设模型（支持识别来源收藏与内置标签）。
/// 【设计模式】：数据传输值对象（DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct WatchSoundscapePresetDTO: Codable, Equatable, Hashable, Sendable, Identifiable {
    /// 声景唯一标识符（与 iPhone 端对齐，支持遥控直切指定声景）
    public let id: UUID
    /// 简体中文名称
    public let zhName: String
    /// 英文名称
    public let enName: String
    /// 简体中文氛围副标题
    public let zhSubtitle: String
    /// 英文氛围副标题
    public let enSubtitle: String
    /// 是否收藏
    public let isFavorite: Bool
    /// 是否由 iPhone 自定义创建同步而来
    public let isCustomFromPhone: Bool
    /// 代表性 SF Symbol
    public let symbolName: String
    /// 包含声层摘要
    public let layers: [WatchSoundscapeLayerPreset]

    /// 【业务意图】：构造双端可解析的声景摘要对象。
    /// 【边界条件】：空符号自动兜底为 `"waveform"`。
    /// 【副作用】：纯值构造。
    public init(
        id: UUID,
        zhName: String,
        enName: String,
        zhSubtitle: String,
        enSubtitle: String,
        isFavorite: Bool,
        isCustomFromPhone: Bool = false,
        symbolName: String = "waveform",
        layers: [WatchSoundscapeLayerPreset]
    ) {
        self.id = id
        self.zhName = zhName
        self.enName = enName
        self.zhSubtitle = zhSubtitle
        self.enSubtitle = enSubtitle
        self.isFavorite = isFavorite
        self.isCustomFromPhone = isCustomFromPhone
        self.symbolName = symbolName.isEmpty ? "waveform" : symbolName
        self.layers = layers
    }

    /// 【业务意图】：按指定英文偏好标志返回本地化名称。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：纯计算。
    public func localizedName(isEnglish: Bool) -> String {
        isEnglish ? (enName.isEmpty ? zhName : enName) : (zhName.isEmpty ? enName : zhName)
    }

    /// 【业务意图】：按指定英文偏好标志返回本地化副标题。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：纯计算。
    public func localizedSubtitle(isEnglish: Bool) -> String {
        isEnglish ? (enSubtitle.isEmpty ? zhSubtitle : enSubtitle) : (zhSubtitle.isEmpty ? enSubtitle : zhSubtitle)
    }
}

/// 【职责说明】：记录单次已完成的专注/伴眠/呼吸会话摘要，既用于手表当日清单展示，也用于离线后向 iPhone 补账同步。
/// 【设计模式】：不可变事件记录摘要（Session Record Summary DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与幂等同步去重原则（携带全局 `id`）。
public struct WatchSessionRecordSummary: Codable, Equatable, Sendable, Identifiable {
    /// 会话全局唯一 ID（用于双端合并及 HealthKit 写入防重）
    public let id: UUID
    /// 会话类型
    public let kind: WatchSessionKind
    /// 起源设备端
    public let origin: WatchSyncOrigin
    /// 关联声景或呼吸法名称
    public let title: String
    /// 持续秒数
    public let durationSeconds: Int
    /// 开始时间
    public let startedAt: Date
    /// 结束时间
    public let endedAt: Date
    /// 若为呼吸训练，记录完成呼吸轮数
    public let completedCycles: Int

    /// 【业务意图】：构建单次会话记录摘要。
    /// 【边界条件】：持续时间与轮数非负。
    /// 【副作用】：纯值构造。
    public init(
        id: UUID = UUID(),
        kind: WatchSessionKind,
        origin: WatchSyncOrigin,
        title: String,
        durationSeconds: Int,
        startedAt: Date,
        endedAt: Date,
        completedCycles: Int = 0
    ) {
        self.id = id
        self.kind = kind
        self.origin = origin
        self.title = title
        self.durationSeconds = max(0, durationSeconds)
        self.startedAt = startedAt
        self.endedAt = max(startedAt, endedAt)
        self.completedCycles = max(0, completedCycles)
    }
}

/// 【职责说明】：手腕端「今日概览」与表盘复杂功能共用的轻量化统计快照。
/// 【设计模式】：统计聚合快照 DTO（Today Stats Snapshot）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct WatchTodayStatsSnapshot: Codable, Equatable, Sendable {
    /// 今日累计专注分钟数
    public let todayFocusMinutes: Int
    /// 今日累计伴眠分钟数
    public let todaySleepMinutes: Int
    /// 今日累计呼吸分钟数
    public let todayBreathingMinutes: Int
    /// 当前连续专注天数（Streak）
    public let currentStreakDays: Int
    /// 历史最长连续天数
    public let longestStreakDays: Int
    /// 每日专注目标分钟数（用于圆形表盘进度环分母）
    public let dailyGoalMinutes: Int
    /// 最常使用的声景名称
    public let topSoundscapeName: String
    /// 最近 7 天（左旧右新）每日专注分钟数柱状序列
    public let weeklyMinutes: [Int]
    /// 最近数条会话记录（最多保留最近 12 条供腕上浏览）
    public let recentSessions: [WatchSessionRecordSummary]

    /// 空数据兜底实例
    public static let empty = WatchTodayStatsSnapshot(
        todayFocusMinutes: 0,
        todaySleepMinutes: 0,
        todayBreathingMinutes: 0,
        currentStreakDays: 0,
        longestStreakDays: 0,
        dailyGoalMinutes: 60,
        topSoundscapeName: "深林雨夜",
        weeklyMinutes: Array(repeating: 0, count: 7),
        recentSessions: []
    )

    /// 【业务意图】：构造统计汇总快照并归一化七日数组长度及边界正值。
    /// 【边界条件】：`dailyGoalMinutes` 至少为 15 分钟防止除零；`weeklyMinutes` 恒为 7 项。
    /// 【副作用】：纯值构造。
    public init(
        todayFocusMinutes: Int,
        todaySleepMinutes: Int,
        todayBreathingMinutes: Int,
        currentStreakDays: Int,
        longestStreakDays: Int,
        dailyGoalMinutes: Int = 60,
        topSoundscapeName: String,
        weeklyMinutes: [Int] = Array(repeating: 0, count: 7),
        recentSessions: [WatchSessionRecordSummary] = []
    ) {
        self.todayFocusMinutes = max(0, todayFocusMinutes)
        self.todaySleepMinutes = max(0, todaySleepMinutes)
        self.todayBreathingMinutes = max(0, todayBreathingMinutes)
        self.currentStreakDays = max(0, currentStreakDays)
        self.longestStreakDays = max(0, longestStreakDays)
        self.dailyGoalMinutes = max(15, dailyGoalMinutes)
        let trimmed = topSoundscapeName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.topSoundscapeName = trimmed.isEmpty ? "深林雨夜" : trimmed
        let normalizedWeek = Array(weeklyMinutes.suffix(7))
        if normalizedWeek.count < 7 {
            self.weeklyMinutes = Array(repeating: 0, count: 7 - normalizedWeek.count) + normalizedWeek.map { max(0, $0) }
        } else {
            self.weeklyMinutes = normalizedWeek.map { max(0, $0) }
        }
        self.recentSessions = Array(recentSessions.prefix(12))
    }
}

/// 【职责说明】：通过 `WCSession.updateApplicationContext` / `sendMessage` / `transferUserInfo` 在手机与手表之间传输的整包状态信封。
/// 【设计模式】：版本化数据信封（Versioned Wire Envelope）。
/// 【设计原则】：遵循开闭原则(OCP)与跨版本兼容原则。
public struct WatchSyncStateEnvelope: Codable, Equatable, Sendable {
    /// Wire 字典封装键名
    public static let wireDictionaryKey = "hush_watch_envelope_v1"

    /// 协议版本号
    public let schemaVersion: Int
    /// 本帧发出时间
    public let generatedAt: Date
    /// 发送方设备端
    public let origin: WatchSyncOrigin
    /// 当前选中或正在播放的声景 ID
    public let activeSoundscapeID: UUID?
    /// 当前声景名称
    public let activeSoundscapeName: String
    /// 手机音频引擎当前是否处于播放状态
    public let isPhoneAudioPlaying: Bool
    /// 手机主音量（0.0 ~ 1.0）
    public let phoneMasterVolume: Double
    /// 活跃会话状态（无进行中会话时为 `nil`）
    public let activeSession: WatchActiveSessionState?
    /// 统计汇总快照
    public let todayStats: WatchTodayStatsSnapshot
    /// 收藏及精选声景列表（供手腕展示与一键触发）
    public let featuredSoundscapes: [WatchSoundscapePresetDTO]
    /// 当前主题标识
    public let activeThemeID: String
    /// 当前语言代码偏好（nil / "zh-Hans" / "en"）
    public let preferredLanguageCode: String?

    /// 【业务意图】：构建跨设备状态信封对象。
    /// 【边界条件】：音量约束在 `0.0 ... 1.0`；版本号默认 1。
    /// 【副作用】：纯值构造。
    public init(
        schemaVersion: Int = 1,
        generatedAt: Date = Date(),
        origin: WatchSyncOrigin,
        activeSoundscapeID: UUID?,
        activeSoundscapeName: String,
        isPhoneAudioPlaying: Bool,
        phoneMasterVolume: Double,
        activeSession: WatchActiveSessionState?,
        todayStats: WatchTodayStatsSnapshot,
        featuredSoundscapes: [WatchSoundscapePresetDTO],
        activeThemeID: String,
        preferredLanguageCode: String?
    ) {
        self.schemaVersion = schemaVersion
        self.generatedAt = generatedAt
        self.origin = origin
        self.activeSoundscapeID = activeSoundscapeID
        self.activeSoundscapeName = activeSoundscapeName
        self.isPhoneAudioPlaying = isPhoneAudioPlaying
        self.phoneMasterVolume = min(1.0, max(0.0, phoneMasterVolume))
        self.activeSession = activeSession
        self.todayStats = todayStats
        self.featuredSoundscapes = featuredSoundscapes
        self.activeThemeID = activeThemeID
        self.preferredLanguageCode = preferredLanguageCode
    }

    /// 【业务意图】：将强类型状态信封编码为 WatchConnectivity 要求的 Property-List 兼容 `[String: Any]` 字典。
    /// 【边界条件】：依赖标准 `JSONEncoder` 将完整负荷压缩为单键 `Data`，彻底规避嵌套数组含 `UUID`/`Date` 的转换失败。
    /// 【副作用】：纯编码计算。
    public func encodeToWireDictionary() -> [String: Any] {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(self) else { return [:] }
        return [
            Self.wireDictionaryKey: data,
            "kind": "envelope",
            "version": schemaVersion
        ]
    }

    /// 【业务意图】：从 WatchConnectivity 收到的任意字典解码回 `WatchSyncStateEnvelope`。
    /// 【边界条件】：非信封报文或格式损坏时安全返回 `nil`，绝不抛出或崩溃。
    /// 【副作用】：纯解码计算。
    public static func decodeFromWireDictionary(_ dictionary: [String: Any]) -> WatchSyncStateEnvelope? {
        guard let data = dictionary[Self.wireDictionaryKey] as? Data else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(WatchSyncStateEnvelope.self, from: data)
    }
}
