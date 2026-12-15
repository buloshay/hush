import Foundation
import Observation

/// 【职责说明】：watchOS 端本地会话记录、统计归并、用户偏好（每日目标、专注/伴眠默认分钟数）及表盘复杂功能快照推送仓储。
/// 【设计模式】：本地仓储与快照聚合器（Local Store + Snapshot Aggregator）。
/// 【设计原则】：遵循单一职责原则(SRP)与离线优先设计准则。
@MainActor
@Observable
public final class WatchLocalSessionStore {
    private static let localRecordsKey = "com.hush.watch.localRecords.v1"
    private static let phoneEnvelopeKey = "com.hush.watch.lastPhoneEnvelope.v1"
    private static let focusDurationKey = "com.hush.watch.defaultFocusMinutes.v1"
    private static let sleepDurationKey = "com.hush.watch.defaultSleepMinutes.v1"

    private let userDefaults: UserDefaults
    private let complicationStore: WatchComplicationSharedStore

    /// 本手表离线上产生的全部会话记录
    public private(set) var localSessions: [WatchSessionRecordSummary]
    /// 最近一次自 iPhone 下发的状态信封
    public private(set) var lastPhoneEnvelope: WatchSyncStateEnvelope?
    /// 聚合 iPhone 与手表本地记录后的最终「今日概览」统计快照
    public private(set) var todayStats: WatchTodayStatsSnapshot = .empty
    /// 合并后的可用声景列表（手机收藏 + 手表内置精选）
    public private(set) var soundscapes: [WatchSoundscapePresetDTO] = WatchSoundscapeCatalog.builtInPresets

    /// 【业务意图】：构造手表端本地存储并在冷启动瞬间恢复上次缓存会话及手机列表，做到抬腕即看。
    /// 【边界条件】：允许传入隔离 `UserDefaults` 与 `WatchComplicationSharedStore` 用于单元测试。
    /// 【副作用】：从磁盘加载并计算初始快照。
    public init(
        userDefaults: UserDefaults = .standard,
        complicationStore: WatchComplicationSharedStore = .shared
    ) {
        self.userDefaults = userDefaults
        self.complicationStore = complicationStore
        self.localSessions = Self.decode([WatchSessionRecordSummary].self, from: userDefaults, key: Self.localRecordsKey) ?? []
        self.lastPhoneEnvelope = Self.decode(WatchSyncStateEnvelope.self, from: userDefaults, key: Self.phoneEnvelopeKey)
        recomputeAggregates(activeSoundscapeName: lastPhoneEnvelope?.activeSoundscapeName ?? "深林雨夜", isPlaying: false, activePhase: .idle, activeEndDate: nil, reloadWidgets: false)
    }

    public var savedFocusMinutes: Int {
        get {
            let v = userDefaults.integer(forKey: Self.focusDurationKey)
            return v > 0 ? v : 25
        }
        set {
            userDefaults.set(max(5, min(90, newValue)), forKey: Self.focusDurationKey)
        }
    }

    public var savedSleepMinutes: Int {
        get {
            let v = userDefaults.integer(forKey: Self.sleepDurationKey)
            return v > 0 ? v : 30
        }
        set {
            userDefaults.set(max(5, min(90, newValue)), forKey: Self.sleepDurationKey)
        }
    }

    /// 【业务意图】：在手腕独立完成专注、呼吸或伴眠会话后立即入账并刷新今日统计与表盘复杂功能。
    /// 【边界条件】：按 `id` 严格去重，并保留最近 80 条记录避免膨胀。
    /// 【副作用】：写盘本地会话列表、更新 `todayStats` 并刷新表盘 WidgetKit。
    public func appendWatchSession(
        _ record: WatchSessionRecordSummary,
        activeSoundscapeName: String,
        isAudioPlaying: Bool,
        referenceDate: Date = Date()
    ) {
        guard !localSessions.contains(where: { $0.id == record.id }) else { return }
        localSessions.insert(record, at: 0)
        if localSessions.count > 80 {
            localSessions = Array(localSessions.prefix(80))
        }
        Self.encode(localSessions, to: userDefaults, key: Self.localRecordsKey)
        recomputeAggregates(
            activeSoundscapeName: activeSoundscapeName,
            isPlaying: isAudioPlaying,
            activePhase: .idle,
            activeEndDate: nil,
            referenceDate: referenceDate,
            reloadWidgets: true
        )
    }

    /// 【业务意图】：接收来自 iPhone 的完整同步信封，更新声景目录、融合双方当日数据并驱动复杂功能刷新。
    /// 【边界条件】：保留腕上独有但手机尚未回流完成的本地完成会话，保证数据绝不因全量覆盖而倒退。
    /// 【副作用】：落盘最新手机信封、刷新声景目录与统计摘要并重载手表复杂功能。
    public func applyPhoneEnvelope(_ envelope: WatchSyncStateEnvelope, reloadWidgets: Bool = true) {
        lastPhoneEnvelope = envelope
        Self.encode(envelope, to: userDefaults, key: Self.phoneEnvelopeKey)
        soundscapes = WatchSoundscapeCatalog.mergedCatalog(phonePresets: envelope.featuredSoundscapes)

        let activePhase = envelope.activeSession?.phase ?? .idle
        let activeEnd = envelope.activeSession?.targetEndDate
        recomputeAggregates(
            activeSoundscapeName: envelope.activeSoundscapeName,
            isPlaying: envelope.isPhoneAudioPlaying,
            activePhase: activePhase,
            activeEndDate: activeEnd,
            reloadWidgets: reloadWidgets
        )
    }

    /// 【业务意图】：当本机开始/暂停音频或本地计时状态变更时刷新表盘实时快照。
    /// 【边界条件】：可节流或由状态切换精确触发。
    /// 【副作用】：写入表盘共享快照并通知 WidgetKit 刷新。
    public func publishComplicationState(
        activeSoundscapeName: String,
        isAudioPlaying: Bool,
        activeTimerPhase: WatchTimerPhase,
        activeTimerEndDate: Date?,
        preferredLanguageCode: String? = nil,
        reloadWidgets: Bool = true
    ) {
        let snapshot = WatchComplicationSnapshot(
            updatedAt: Date(),
            todayFocusMinutes: todayStats.todayFocusMinutes,
            dailyGoalMinutes: todayStats.dailyGoalMinutes,
            currentStreakDays: todayStats.currentStreakDays,
            activeSoundscapeName: activeSoundscapeName,
            isAudioPlaying: isAudioPlaying,
            activeTimerPhase: activeTimerPhase,
            activeTimerEndDate: activeTimerEndDate,
            weeklyMinutes: todayStats.weeklyMinutes,
            activeThemeID: lastPhoneEnvelope?.activeThemeID ?? "nocturnal_atelier",
            preferredLanguageCode: preferredLanguageCode ?? lastPhoneEnvelope?.preferredLanguageCode
        )
        complicationStore.saveSnapshot(snapshot, reloadTimelines: reloadWidgets)
    }

    private func recomputeAggregates(
        activeSoundscapeName: String,
        isPlaying: Bool,
        activePhase: WatchTimerPhase,
        activeEndDate: Date?,
        referenceDate: Date = Date(),
        reloadWidgets: Bool
    ) {
        let calendar = Calendar.current
        let phoneStats = lastPhoneEnvelope?.todayStats ?? .empty
        let phoneKnownIDs = Set(phoneStats.recentSessions.map(\.id))

        // 仅叠加手机尚未知晓的腕端离线会话，防止双倍叠加计数
        let unmergedLocalToday = localSessions.filter { record in
            !phoneKnownIDs.contains(record.id) && calendar.isDate(record.endedAt, inSameDayAs: referenceDate)
        }

        let extraFocusSec = unmergedLocalToday.filter { $0.kind == .focus }.reduce(0) { $0 + $1.durationSeconds }
        let extraSleepSec = unmergedLocalToday.filter { $0.kind == .sleep }.reduce(0) { $0 + $1.durationSeconds }
        let extraBreathSec = unmergedLocalToday.filter { $0.kind == .breathing }.reduce(0) { $0 + $1.durationSeconds }

        let mergedFocusMin = phoneStats.todayFocusMinutes + (extraFocusSec / 60)
        let mergedSleepMin = phoneStats.todaySleepMinutes + (extraSleepSec / 60)
        let mergedBreathMin = phoneStats.todayBreathingMinutes + (extraBreathSec / 60)

        var combinedSessions = localSessions
        for remote in phoneStats.recentSessions where !combinedSessions.contains(where: { $0.id == remote.id }) {
            combinedSessions.append(remote)
        }
        combinedSessions.sort { $0.endedAt > $1.endedAt }

        var weekBars = phoneStats.weeklyMinutes
        if weekBars.count == 7 {
            weekBars[6] = max(weekBars[6], mergedFocusMin)
        }

        let streakBase = phoneStats.currentStreakDays > 0
            ? phoneStats.currentStreakDays
            : (mergedFocusMin > 0 || mergedBreathMin > 0 ? 1 : 0)

        todayStats = WatchTodayStatsSnapshot(
            todayFocusMinutes: mergedFocusMin,
            todaySleepMinutes: mergedSleepMin,
            todayBreathingMinutes: mergedBreathMin,
            currentStreakDays: streakBase,
            longestStreakDays: max(phoneStats.longestStreakDays, streakBase),
            dailyGoalMinutes: phoneStats.dailyGoalMinutes,
            topSoundscapeName: phoneStats.topSoundscapeName,
            weeklyMinutes: weekBars,
            recentSessions: combinedSessions
        )

        if let envelope = lastPhoneEnvelope {
            soundscapes = WatchSoundscapeCatalog.mergedCatalog(phonePresets: envelope.featuredSoundscapes)
        }

        publishComplicationState(
            activeSoundscapeName: activeSoundscapeName,
            isAudioPlaying: isPlaying,
            activeTimerPhase: activePhase,
            activeTimerEndDate: activeEndDate,
            reloadWidgets: reloadWidgets
        )
    }

    private static func decode<T: Decodable>(_ type: T.Type, from defaults: UserDefaults, key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(T.self, from: data)
    }

    private static func encode<T: Encodable>(_ value: T, to defaults: UserDefaults, key: String) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(value) {
            defaults.set(data, forKey: key)
        }
    }
}
