import Foundation

/// 【职责说明】：描述每日 24 小时混音电台的昼夜时段气候标签（凌晨至深夜六段声学节律）。
/// 【设计模式】：昼夜时段枚举（Circadian Acoustic Slot Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 并发安全原则(`Sendable`)。
public enum RadioCircadianSlot: String, CaseIterable, Codable, Identifiable, Sendable {
    /// 05:00 ~ 08:59 晨曦唤醒
    case dawnAwakening
    /// 09:00 ~ 11:59 清晨深度心流
    case morningFocus
    /// 12:00 ~ 14:59 午间栖息舒缓
    case middayDrift
    /// 15:00 ~ 17:59 午后创意续航
    case afternoonFlow
    /// 18:00 ~ 21:59 黄昏卸压松弛
    case twilightUnwind
    /// 22:00 ~ 04:59 深夜枕边助眠
    case midnightSlumber

    public var id: String { rawValue }

    /// 根据小时（0...23）确定对应的昼夜声学分区
    public static func forHour(_ hour: Int) -> RadioCircadianSlot {
        switch hour {
        case 5...8: return .dawnAwakening
        case 9...11: return .morningFocus
        case 12...14: return .middayDrift
        case 15...17: return .afternoonFlow
        case 18...21: return .twilightUnwind
        default: return .midnightSlumber
        }
    }

    public func displayTitle(isEnglish: Bool) -> String {
        switch self {
        case .dawnAwakening: return isEnglish ? "Dawn Awakening" : "晨曦启声"
        case .morningFocus: return isEnglish ? "Morning Flow" : "午前心流"
        case .middayDrift: return isEnglish ? "Midday Drift" : "午间栖息"
        case .afternoonFlow: return isEnglish ? "Afternoon Ember" : "午后续航"
        case .twilightUnwind: return isEnglish ? "Twilight Unwind" : "暮色舒展"
        case .midnightSlumber: return isEnglish ? "Midnight Slumber" : "深夜入眠"
        }
    }

    public var recommendedScenarios: [ContentScenarioTag] {
        switch self {
        case .dawnAwakening: return [.nature, .meditation, .creative]
        case .morningFocus: return [.deepFocus, .reading, .creative]
        case .middayDrift: return [.relaxation, .nature, .meditation]
        case .afternoonFlow: return [.deepFocus, .commute, .creative]
        case .twilightUnwind: return [.reading, .relaxation, .nature]
        case .midnightSlumber: return [.sleep, .meditation, .relaxation]
        }
    }
}

/// 【职责说明】：电台开场 DJ 式原创文学导语值对象，包含今日频段标题、双语导语正文、推荐频率基调与日期标识。
/// 【设计模式】：不可变值对象（Editorial Opening Note DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与全原创双语原则。
public struct RadioDJOpeningNote: Equatable, Codable, Sendable {
    public let dateKey: String
    public let stationCode: String
    public let titleZh: String
    public let titleEn: String
    public let monologZh: String
    public let monologEn: String
    public let moodTagZh: String
    public let moodTagEn: String

    public init(
        dateKey: String,
        stationCode: String,
        titleZh: String,
        titleEn: String,
        monologZh: String,
        monologEn: String,
        moodTagZh: String,
        moodTagEn: String
    ) {
        self.dateKey = dateKey
        self.stationCode = stationCode
        self.titleZh = titleZh
        self.titleEn = titleEn
        self.monologZh = monologZh
        self.monologEn = monologEn
        self.moodTagZh = moodTagZh
        self.moodTagEn = moodTagEn
    }

    public func title(isEnglish: Bool) -> String { isEnglish ? titleEn : titleZh }
    public func monolog(isEnglish: Bool) -> String { isEnglish ? monologEn : monologZh }
    public func moodTag(isEnglish: Bool) -> String { isEnglish ? moodTagEn : moodTagZh }
}

/// 【职责说明】：电台播放序列中的单首实时生成曲目单元，携带所属时段、关联声景配方及过渡主持短句。
/// 【设计模式】：不可变节目单曲目对象（Radio Program Track Item）。
/// 【设计原则】：遵循单一职责原则(SRP)与 `Sendable`。
public struct RadioTrackItem: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public let hourSlot: Int
    public let circadianSlot: RadioCircadianSlot
    public let soundscapeID: UUID
    public let titleZh: String
    public let titleEn: String
    public let subtitleZh: String
    public let subtitleEn: String
    public let curatorLineZh: String
    public let curatorLineEn: String
    public let durationMinutes: Int
    public let layers: [SoundLayer]
    public let reverbConfig: ReverbBusConfig

    public init(
        id: UUID = UUID(),
        hourSlot: Int,
        circadianSlot: RadioCircadianSlot,
        soundscapeID: UUID,
        titleZh: String,
        titleEn: String,
        subtitleZh: String,
        subtitleEn: String,
        curatorLineZh: String,
        curatorLineEn: String,
        durationMinutes: Int,
        layers: [SoundLayer],
        reverbConfig: ReverbBusConfig
    ) {
        self.id = id
        self.hourSlot = max(0, min(23, hourSlot))
        self.circadianSlot = circadianSlot
        self.soundscapeID = soundscapeID
        self.titleZh = titleZh
        self.titleEn = titleEn
        self.subtitleZh = subtitleZh
        self.subtitleEn = subtitleEn
        self.curatorLineZh = curatorLineZh
        self.curatorLineEn = curatorLineEn
        self.durationMinutes = max(5, durationMinutes)
        self.layers = layers
        self.reverbConfig = reverbConfig
    }

    public func title(isEnglish: Bool) -> String { isEnglish ? titleEn : titleZh }
    public func subtitle(isEnglish: Bool) -> String { isEnglish ? subtitleEn : subtitleZh }
    public func curatorLine(isEnglish: Bool) -> String { isEnglish ? curatorLineEn : curatorLineZh }
}

/// 【职责说明】：确定性 24 小时每日电台节目总表，保证同一自然日全球生成完全一致的 24 时段曲目序列与 DJ 导语。
/// 【设计模式】：聚合值对象（Daily Schedule Aggregate）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct DailyRadioSchedule: Equatable, Sendable {
    public let dateKey: String
    public let seed: UInt64
    public let openingNote: RadioDJOpeningNote
    public let tracks: [RadioTrackItem]

    public init(
        dateKey: String,
        seed: UInt64,
        openingNote: RadioDJOpeningNote,
        tracks: [RadioTrackItem]
    ) {
        self.dateKey = dateKey
        self.seed = seed
        self.openingNote = openingNote
        self.tracks = tracks
    }

    public func track(atHour hour: Int) -> RadioTrackItem? {
        tracks.first { $0.hourSlot == ((hour % 24) + 24) % 24 }
    }
}

/// 【职责说明】：手动即时电台的七大心情/场景预设。
/// 【设计模式】：心情预设枚举（Mood Preset Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与 `Sendable`。
public enum RadioMoodPreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case rainyReading
    case woodlandBirds
    case deepConcentration
    case hearthWarmth
    case nocturnalDream
    case crystalTuning
    case maskingShield

    public var id: String { rawValue }

    public func displayTitle(isEnglish: Bool) -> String {
        switch self {
        case .rainyReading: return isEnglish ? "Rainy Night Reading" : "雨夜阅读"
        case .woodlandBirds: return isEnglish ? "Touch of Birdsong" : "想听一点鸟鸣"
        case .deepConcentration: return isEnglish ? "Unbroken Flow" : "深度专注白幕"
        case .hearthWarmth: return isEnglish ? "Fireside Reverie" : "壁炉暖意放空"
        case .nocturnalDream: return isEnglish ? "Night Tide Slumber" : "星夜潮汐入眠"
        case .crystalTuning: return isEnglish ? "Bowl & Tuning Bath" : "铜钵泛音静心"
        case .maskingShield: return isEnglish ? "Quiet Transit Cabin" : "屏蔽喧嚣旅途"
        }
    }

    public var symbolName: String {
        switch self {
        case .rainyReading: return "book.closed.fill"
        case .woodlandBirds: return "bird.fill"
        case .deepConcentration: return "scope"
        case .hearthWarmth: return "flame.fill"
        case .nocturnalDream: return "moon.stars.fill"
        case .crystalTuning: return "tuningfork"
        case .maskingShield: return "headphones"
        }
    }

    public var preferredKinds: [SoundKind] {
        switch self {
        case .rainyReading: return [.rain, .campfire, .brownNoise]
        case .woodlandBirds: return [.morningBirds, .brookStream, .wind]
        case .deepConcentration: return [.pinkNoise, .binauralBeats, .brownNoise]
        case .hearthWarmth: return [.campfire, .cafeAmbience, .vintageClock]
        case .nocturnalDream: return [.oceanWaves, .nightCrickets, .heartbeat]
        case .crystalTuning: return [.tuningForkSet, .harmonicSingingBowl, .crystalResonancePad]
        case .maskingShield: return [.airplaneCabin, .steamTrain, .whiteNoise]
        }
    }
}

/// 【职责说明】：手动即时电台算法编排请求参数（心情 + 用户自选期望声源 + 单曲建议轮播时长）。
/// 【设计模式】：查询指令值对象（Curator Request Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct ManualRadioRequest: Equatable, Codable, Sendable {
    public var mood: RadioMoodPreset
    public var desiredSounds: [SoundKind]
    public var preferredTrackCount: Int

    public init(
        mood: RadioMoodPreset = .rainyReading,
        desiredSounds: [SoundKind] = [],
        preferredTrackCount: Int = 6
    ) {
        self.mood = mood
        self.desiredSounds = desiredSounds
        self.preferredTrackCount = min(max(preferredTrackCount, 3), 12)
    }
}

/// 【职责说明】：用户收藏的自定义手动电台配方，支持随时一键回放与统计追踪。
/// 【设计模式】：持久值实体（Saved Station Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct SavedRadioStation: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public let titleZh: String
    public let titleEn: String
    public let mood: RadioMoodPreset
    public let desiredSounds: [SoundKind]
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        titleZh: String,
        titleEn: String,
        mood: RadioMoodPreset,
        desiredSounds: [SoundKind],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.titleZh = titleZh
        self.titleEn = titleEn
        self.mood = mood
        self.desiredSounds = desiredSounds
        self.createdAt = createdAt
    }

    public func title(isEnglish: Bool) -> String { isEnglish ? titleEn : titleZh }
}

/// 【职责说明】：电台收听历史明细记录，支撑「本周最爱」与长期听觉档案回溯。
/// 【设计模式】：不可变流水实体（Listening History Record）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct RadioListeningRecord: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public let soundscapeID: UUID
    public let titleZh: String
    public let titleEn: String
    public let listenedSeconds: Int
    public let listenedAt: Date
    public let isManualStation: Bool

    public init(
        id: UUID = UUID(),
        soundscapeID: UUID,
        titleZh: String,
        titleEn: String,
        listenedSeconds: Int,
        listenedAt: Date = Date(),
        isManualStation: Bool = false
    ) {
        self.id = id
        self.soundscapeID = soundscapeID
        self.titleZh = titleZh
        self.titleEn = titleEn
        self.listenedSeconds = max(1, listenedSeconds)
        self.listenedAt = listenedAt
        self.isManualStation = isManualStation
    }
}

/// 【职责说明】：「本周最爱」电台曲目统计排行项。
/// 【设计模式】：汇总分析值对象（Weekly Favorite Summary）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct RadioWeeklyFavorite: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let titleZh: String
    public let titleEn: String
    public let playCount: Int
    public let totalMinutes: Int

    public init(
        id: UUID,
        titleZh: String,
        titleEn: String,
        playCount: Int,
        totalMinutes: Int
    ) {
        self.id = id
        self.titleZh = titleZh
        self.titleEn = titleEn
        self.playCount = playCount
        self.totalMinutes = totalMinutes
    }

    public func title(isEnglish: Bool) -> String { isEnglish ? titleEn : titleZh }
}
