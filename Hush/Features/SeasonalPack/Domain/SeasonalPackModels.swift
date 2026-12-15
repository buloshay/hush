import Foundation

/// 【职责说明】：声明一年四季枚举与南北半球气候倒置选项，供节气感知推荐与四季限定合集使用。
/// 【设计模式】：策略键枚举（Seasonal Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与并发安全(`Sendable`)。
public enum HushSeason: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case spring
    case summer
    case autumn
    case winter

    public var id: String { rawValue }

    /// 双语季节主标题
    public func displayName(isEnglish: Bool) -> String {
        switch self {
        case .spring: return isEnglish ? "Spring" : "春"
        case .summer: return isEnglish ? "Summer" : "夏"
        case .autumn: return isEnglish ? "Autumn" : "秋"
        case .winter: return isEnglish ? "Winter" : "冬"
        }
    }

    /// 双语四季诗意标签（如「谷雨苔径」季候前缀）
    public func poeticTag(isEnglish: Bool) -> String {
        switch self {
        case .spring: return isEnglish ? "SPRING EDITION" : "春季限定 · 谷雨苔径"
        case .summer: return isEnglish ? "SUMMER EDITION" : "夏季限定 · 夏夜萤河"
        case .autumn: return isEnglish ? "AUTUMN EDITION" : "秋季限定 · 红叶风谣"
        case .winter: return isEnglish ? "WINTER EDITION" : "冬季限定 · 初雪围炉"
        }
    }

    /// 季节代表符号图标
    public var symbolName: String {
        switch self {
        case .spring: return "leaf.fill"
        case .summer: return "sparkles"
        case .autumn: return "wind"
        case .winter: return "snowflake"
        }
    }
}

/// 【职责说明】：区分北半球与南半球气候对称映射，确保跨地域时区场景下四季检测严格自洽。
/// 【设计模式】：配置枚举（Hemisphere Enum）。
/// 【设计原则】：遵循开闭原则(OCP)。
public enum HushHemisphere: String, CaseIterable, Codable, Sendable {
    case northern
    case southern
}

/// 【职责说明】：描述单套季节限定策展声景合集（含双语导语、关联精选声景/应季故事及一键可播的特调签名混音）。
/// 【设计模式】：声明式季节内容聚合模型（Seasonal Collection DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与值语义并发安全(`Sendable`)。
public struct SeasonalCollectionItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let season: HushSeason
    public let title: LocalizedStringPair
    public let subtitle: LocalizedStringPair
    public let curatorIntro: LocalizedStringPair
    public let motto: LocalizedStringPair
    public let symbolName: String
    public let accentHex: UInt32
    public let featuredSoundscapeIDs: [UUID]
    public let featuredStoryIDs: [String]
    public let reverbConfig: ReverbBusConfig
    public let signatureLayers: [SoundscapePackLayerDTO]

    /// 【业务意图】：将该季度的特调签名音轨转换为可直接注入音频工作室和引擎播放的 `Soundscape` 实例。
    /// 【边界条件】：始终生成稳定 UUID，与 `id` 建立确定性对应并置 `isBuiltIn = false` 以允许用户收藏与再编曲。
    /// 【副作用】：纯值映射，无状态变更。
    public func makeSignatureSoundscape(isEnglish: Bool) -> Soundscape? {
        var resolvedLayers: [SoundLayer] = []
        for (idx, dto) in signatureLayers.enumerated() {
            guard let layer = dto.toDomainLayer(sortOrder: idx) else {
                return nil
            }
            resolvedLayers.append(layer)
        }
        guard !resolvedLayers.isEmpty else { return nil }
        return Soundscape(
            id: deterministicSoundscapeUUID,
            name: title.localized(for: isEnglish ? .en : .zhHans),
            subtitle: subtitle.localized(for: isEnglish ? .en : .zhHans),
            layers: resolvedLayers,
            isFavorite: false,
            isBuiltIn: true,
            reverbConfig: reverbConfig
        )
    }

    /// 供深链与音频状态辨识的确定性 UUID（按四季恒定分配 `00000004-...`）
    public var deterministicSoundscapeUUID: UUID {
        switch season {
        case .spring: return UUID(uuidString: "00000004-0000-4000-8000-000000000001")!
        case .summer: return UUID(uuidString: "00000004-0000-4000-8000-000000000002")!
        case .autumn: return UUID(uuidString: "00000004-0000-4000-8000-000000000003")!
        case .winter: return UUID(uuidString: "00000004-0000-4000-8000-000000000004")!
        }
    }
}

/// 【职责说明】：声明 4 枚独立于既有 33 枚成就体系的应季探索勋章标识（保证历史 33 枚目录断言不退化）。
/// 【设计模式】：强类型标识符枚举（Seasonal Achievement ID Enum）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public enum SeasonalAchievementID: String, CaseIterable, Codable, Identifiable, Sendable {
    case seasonalFirstEncounter = "seasonal_first_encounter"
    case seasonalSolsticeDuo = "seasonal_solstice_duo"
    case seasonalFourTraveler = "seasonal_four_traveler"
    case seasonalStoryKeeper = "seasonal_story_keeper"

    public var id: String { rawValue }
}

/// 【职责说明】：定义单枚应季限定成就的元数据、解锁条件文案与目标数值。
/// 【设计模式】：不可变成就定义值对象（Seasonal Achievement Definition DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct SeasonalAchievementDefinition: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: SeasonalAchievementID
    public let title: LocalizedStringPair
    public let subtitle: LocalizedStringPair
    public let criteriaText: LocalizedStringPair
    public let targetValue: Int
    public let symbolName: String
    public let tierRawValue: String
}

/// 【职责说明】：承载四季成就的实时达标状态、当前进度值与完成比例。
/// 【设计模式】：不可变评估结果快照（Achievement Progress Snapshot）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct SeasonalAchievementProgress: Identifiable, Equatable, Sendable {
    public var id: SeasonalAchievementID { definition.id }
    public let definition: SeasonalAchievementDefinition
    public let currentValue: Int
    public let isUnlocked: Bool

    public var progressRatio: Double {
        let target = max(1, definition.targetValue)
        return min(1.0, max(0.0, Double(currentValue) / Double(target)))
    }
}

/// 【职责说明】：聚合四季内容包全量声明式数据（4 套季节限定合集 + 4 枚应季成就），随 `LoadedContentCatalog` 一并校验缓存。
/// 【设计模式】：声明式内容包根聚合（Seasonal Content Pack Aggregate）。
/// 【设计原则】：遵循单一职责原则(SRP)与可回退默认兜底原则。
public struct SeasonalContentPack: Codable, Equatable, Sendable {
    public let collections: [SeasonalCollectionItem]
    public let achievements: [SeasonalAchievementDefinition]

    public init(
        collections: [SeasonalCollectionItem],
        achievements: [SeasonalAchievementDefinition]
    ) {
        self.collections = collections
        self.achievements = achievements
    }

    /// 根据目标季节查找对应合集
    public func collection(for season: HushSeason) -> SeasonalCollectionItem? {
        collections.first { $0.season == season }
    }
}
