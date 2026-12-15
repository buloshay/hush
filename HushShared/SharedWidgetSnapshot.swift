import Foundation

/// 【职责说明】：供 WidgetKit 扩展读取的轻量声景摘要值对象，与主应用 SwiftData 实体隔离。
/// 【设计模式】：数据传输值对象（DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与最小依赖原则（不依赖主应用业务模块）。
public struct SharedSoundscapeSummary: Codable, Equatable, Sendable, Identifiable {
    /// 声景唯一 ID（对应 Deep Link 目标）
    public let id: UUID
    /// 声景名称
    public let name: String
    /// 简短氛围描述
    public let subtitle: String
    /// 是否收藏
    public let isFavorite: Bool
    /// 包含的活跃声层语义图标名列表（最多前 3 个）
    public let layerSymbols: [String]
    /// 活跃声层总数
    public let layerCount: Int

    /// 【业务意图】：构造共享声景摘要对象。
    /// 【边界条件】：`layerCount` 与 `layerSymbols` 均受安全截取约束。
    /// 【副作用】：纯值构造。
    public init(
        id: UUID,
        name: String,
        subtitle: String,
        isFavorite: Bool,
        layerSymbols: [String],
        layerCount: Int
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.isFavorite = isFavorite
        self.layerSymbols = Array(layerSymbols.prefix(3))
        self.layerCount = max(0, layerCount)
    }
}

/// 【职责说明】：供桌面专注统计小组件读取的当日与连续专注汇总快照。
/// 【设计模式】：数据传输值对象（DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct SharedFocusStatsSummary: Codable, Equatable, Sendable {
    /// 今日已完成的专注总分钟数
    public let todayFocusMinutes: Int
    /// 当前连续专注天数（Streak）
    public let currentStreakDays: Int
    /// 历史最长连续专注天数
    public let longestStreakDays: Int
    /// 累计已完成专注总次数
    public let totalCompletedFocusCount: Int
    /// 最常陪伴声景名称
    public let topSoundscapeName: String

    /// 【业务意图】：提供默认零值或空白态统计兜底快照。
    /// 【边界条件】：所有数值非负。
    /// 【副作用】：静态只读常量。
    public static let empty = SharedFocusStatsSummary(
        todayFocusMinutes: 0,
        currentStreakDays: 0,
        longestStreakDays: 0,
        totalCompletedFocusCount: 0,
        topSoundscapeName: "深林雨夜"
    )

    /// 【业务意图】：构建共享统计摘要。
    /// 【边界条件】：非负钳位与空字符串兜底。
    /// 【副作用】：纯值构造。
    public init(
        todayFocusMinutes: Int,
        currentStreakDays: Int,
        longestStreakDays: Int,
        totalCompletedFocusCount: Int,
        topSoundscapeName: String
    ) {
        self.todayFocusMinutes = max(0, todayFocusMinutes)
        self.currentStreakDays = max(0, currentStreakDays)
        self.longestStreakDays = max(0, longestStreakDays)
        self.totalCompletedFocusCount = max(0, totalCompletedFocusCount)
        let trimmed = topSoundscapeName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.topSoundscapeName = trimmed.isEmpty ? "深林雨夜" : trimmed
    }
}

/// 【职责说明】：主 App 写入 App Group 共享容器、供全部 Widget 扩展读取的统一快照根模型。
/// 【设计模式】：共享快照聚合根（Shared Snapshot Root）。
/// 【设计原则】：遵循单一职责原则(SRP)与跨进程并发安全原则(`Sendable`)。
public struct SharedWidgetSnapshot: Codable, Equatable, Sendable {
    /// 快照最后更新时间
    public let updatedAt: Date
    /// 当前选中或正在播放的声景 ID
    public let activeSoundscapeID: UUID?
    /// 当前声景名称
    public let activeSoundscapeName: String
    /// 当前引擎是否正在播放音频
    public let isAudioPlaying: Bool
    /// 用于快捷卡片展示的精选/收藏声景列表（最多 3 组）
    public let featuredSoundscapes: [SharedSoundscapeSummary]
    /// 今日专注统计汇总
    public let focusStats: SharedFocusStatsSummary
    /// 主 App 当前激活的主题标识（用于跨进程同步 Widget 与实时活动主题配色）
    public let activeThemeID: String
    /// 主 App 当前语言偏好码（`nil` / `"zh-Hans"` / `"en"`）
    public let preferredLanguageCode: String?
    /// 供「声景随机」小组件轮换展示的最多 6 套推荐声景
    public let recommendedSoundscapes: [SharedSoundscapeSummary]
    /// 每日专注目标分钟数（用于锁屏圆形 Gauge 计算完成度）
    public let dailyGoalMinutes: Int
    /// 偏好默认呼吸法标识（用于呼吸快捷组件文案提示）
    public let preferredBreathingTechniqueRaw: String

    private enum CodingKeys: String, CodingKey {
        case updatedAt
        case activeSoundscapeID
        case activeSoundscapeName
        case isAudioPlaying
        case featuredSoundscapes
        case focusStats
        case activeThemeID
        case preferredLanguageCode
        case recommendedSoundscapes
        case dailyGoalMinutes
        case preferredBreathingTechniqueRaw
    }

    /// 【业务意图】：为 WidgetKit 画廊预览及首次冷启动尚未同步时提供优质占位快照。
    /// 【边界条件】：内置确定性 ID 与「夜幕声屿」示例内容。
    /// 【副作用】：静态只读常量。
    public static let placeholder = SharedWidgetSnapshot(
        updatedAt: Date(timeIntervalSince1970: 1_730_000_000),
        activeSoundscapeID: UUID(uuidString: "00000001-0000-4000-8000-000000000001"),
        activeSoundscapeName: "深林雨夜",
        isAudioPlaying: false,
        featuredSoundscapes: [
            SharedSoundscapeSummary(
                id: UUID(uuidString: "00000001-0000-4000-8000-000000000001")!,
                name: "深林雨夜",
                subtitle: "细雨穿透枝叶落在林间",
                isFavorite: true,
                layerSymbols: ["cloud.rain", "wind", "aqi.low"],
                layerCount: 3
            ),
            SharedSoundscapeSummary(
                id: UUID(uuidString: "00000001-0000-4000-8000-000000000002")!,
                name: "壁炉书房",
                subtitle: "窗外疏雨，暖炉木柴作响",
                isFavorite: false,
                layerSymbols: ["flame", "cloud.rain", "waveform.path.ecg"],
                layerCount: 3
            ),
            SharedSoundscapeSummary(
                id: UUID(uuidString: "00000001-0000-4000-8000-000000000003")!,
                name: "海岸日出",
                subtitle: "潮汐拍岸与晨风铜铃",
                isFavorite: false,
                layerSymbols: ["water.waves", "wind", "bell.and.waves.left.and.right"],
                layerCount: 3
            )
        ],
        focusStats: SharedFocusStatsSummary(
            todayFocusMinutes: 50,
            currentStreakDays: 3,
            longestStreakDays: 7,
            totalCompletedFocusCount: 12,
            topSoundscapeName: "深林雨夜"
        ),
        activeThemeID: "nocturnal_atelier",
        preferredLanguageCode: nil,
        recommendedSoundscapes: [],
        dailyGoalMinutes: 60,
        preferredBreathingTechniqueRaw: "box4444"
    )

    /// 【业务意图】：构建完整的跨进程共享小组件快照。
    /// 【边界条件】：限制快捷声景最多保留前 4 条、随机推荐池最多保留前 6 条控制载荷体积；`dailyGoalMinutes` 至少为 15 分钟防止除零。
    /// 【副作用】：纯值构造。
    public init(
        updatedAt: Date = Date(),
        activeSoundscapeID: UUID?,
        activeSoundscapeName: String,
        isAudioPlaying: Bool,
        featuredSoundscapes: [SharedSoundscapeSummary],
        focusStats: SharedFocusStatsSummary,
        activeThemeID: String = "nocturnal_atelier",
        preferredLanguageCode: String? = nil,
        recommendedSoundscapes: [SharedSoundscapeSummary] = [],
        dailyGoalMinutes: Int = 60,
        preferredBreathingTechniqueRaw: String = "box4444"
    ) {
        self.updatedAt = updatedAt
        self.activeSoundscapeID = activeSoundscapeID
        let trimmed = activeSoundscapeName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.activeSoundscapeName = trimmed.isEmpty ? "深林雨夜" : trimmed
        self.isAudioPlaying = isAudioPlaying
        self.featuredSoundscapes = Array(featuredSoundscapes.prefix(4))
        self.focusStats = focusStats
        let trimmedTheme = activeThemeID.trimmingCharacters(in: .whitespacesAndNewlines)
        self.activeThemeID = trimmedTheme.isEmpty ? "nocturnal_atelier" : trimmedTheme
        self.preferredLanguageCode = preferredLanguageCode
        self.recommendedSoundscapes = recommendedSoundscapes.isEmpty
            ? Array(featuredSoundscapes.prefix(6))
            : Array(recommendedSoundscapes.prefix(6))
        self.dailyGoalMinutes = max(15, dailyGoalMinutes)
        let trimmedTech = preferredBreathingTechniqueRaw.trimmingCharacters(in: .whitespacesAndNewlines)
        self.preferredBreathingTechniqueRaw = trimmedTech.isEmpty ? "box4444" : trimmedTech
    }

    /// 【业务意图】：供锁屏及新增双语小组件判断当前是否处于英文输出环境。
    /// 【边界条件】：先查 `preferredLanguageCode`，为跟随系统时回查 `Locale.preferredLanguages`。
    /// 【副作用】：纯只读。
    public var isEnglishPreferred: Bool {
        if let code = preferredLanguageCode?.lowercased() {
            if code == "en" { return true }
            if code == "zh-hans" { return false }
        }
        return Locale.preferredLanguages.first?.lowercased().hasPrefix("en") ?? false
    }

    /// 【业务意图】：计算当日专注目标达成进度（0.0 ~ 1.0），供锁屏环形仪表 Gauge 渲染。
    /// 【边界条件】：上限钳位为 1.0。
    /// 【副作用】：纯计算。
    public var dailyGoalProgress: Double {
        guard dailyGoalMinutes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(focusStats.todayFocusMinutes) / Double(dailyGoalMinutes)))
    }

    /// 【业务意图】：按 WidgetKit 时间线槽位确定性轮转推荐一套声景，实现每次刷新的自然随机推荐感受。
    /// 【边界条件】：候选列表均为空时安全回落占位首套声景。
    /// 【副作用】：纯只读查询。
    public func recommendedSoundscape(forSlotIndex index: Int) -> SharedSoundscapeSummary {
        let pool = recommendedSoundscapes.isEmpty ? featuredSoundscapes : recommendedSoundscapes
        guard !pool.isEmpty else {
            return SharedWidgetSnapshot.placeholder.featuredSoundscapes[0]
        }
        let safeIndex = abs(index) % pool.count
        return pool[safeIndex]
    }

    /// 【业务意图】：向后兼容反序列化，旧版共享快照缺失新增扩展字段时无缝回落默认值。
    /// 【边界条件】：使用 `decodeIfPresent`。
    /// 【副作用】：纯解码构造。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        let activeSoundscapeID = try container.decodeIfPresent(UUID.self, forKey: .activeSoundscapeID)
        let activeSoundscapeName = try container.decodeIfPresent(String.self, forKey: .activeSoundscapeName) ?? "深林雨夜"
        let isAudioPlaying = try container.decodeIfPresent(Bool.self, forKey: .isAudioPlaying) ?? false
        let featuredSoundscapes = try container.decodeIfPresent([SharedSoundscapeSummary].self, forKey: .featuredSoundscapes) ?? []
        let focusStats = try container.decodeIfPresent(SharedFocusStatsSummary.self, forKey: .focusStats) ?? .empty
        let activeThemeID = try container.decodeIfPresent(String.self, forKey: .activeThemeID) ?? "nocturnal_atelier"
        let preferredLanguageCode = try container.decodeIfPresent(String.self, forKey: .preferredLanguageCode)
        let recommendedSoundscapes = try container.decodeIfPresent([SharedSoundscapeSummary].self, forKey: .recommendedSoundscapes) ?? []
        let dailyGoalMinutes = try container.decodeIfPresent(Int.self, forKey: .dailyGoalMinutes) ?? 60
        let preferredBreathingTechniqueRaw = try container.decodeIfPresent(String.self, forKey: .preferredBreathingTechniqueRaw) ?? "box4444"

        self.init(
            updatedAt: updatedAt,
            activeSoundscapeID: activeSoundscapeID,
            activeSoundscapeName: activeSoundscapeName,
            isAudioPlaying: isAudioPlaying,
            featuredSoundscapes: featuredSoundscapes,
            focusStats: focusStats,
            activeThemeID: activeThemeID,
            preferredLanguageCode: preferredLanguageCode,
            recommendedSoundscapes: recommendedSoundscapes,
            dailyGoalMinutes: dailyGoalMinutes,
            preferredBreathingTechniqueRaw: preferredBreathingTechniqueRaw
        )
    }
}
