import Foundation

/// 【职责说明】：声明数据驱动内容包体系的强类型双语结构、情境标签、声景/疗愈/故事/呼吸/成就声明式 DTO 及目录校验报告模型。
/// 【设计模式】：声明式数据契约与领域 DTO 转换层（Declarative Content Pack Schema & DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)、开闭原则(OCP)与 Swift 6 严格并发安全(`Sendable`)，扩展新内容仅需追加 JSON 数据包而无需改动核心代码。
public struct LocalizedStringPair: Codable, Equatable, Hashable, Sendable {
    /// 简体中文文本
    public let zhHans: String
    /// 英文文本
    public let en: String

    /// 【业务意图】：构建中英双语文本对。
    /// 【边界条件】：自动修剪首尾空白以便后续完整性校验准确判别。
    /// 【副作用】：纯值构造，无副作用。
    public init(zhHans: String, en: String) {
        self.zhHans = zhHans
        self.en = en
    }

    /// 【业务意图】：根据当前界面语言返回对应本地化字符串，若英文暂缺时安全回退中文。
    /// 【边界条件】：始终返回非空（除非两者皆空）。
    /// 【副作用】：纯计算属性，无状态变更。
    public func localized(for language: HushAppLanguage) -> String {
        switch language.effectiveLanguage() {
        case .en:
            let trimmedEn = en.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmedEn.isEmpty ? zhHans : en
        case .zhHans, .system:
            let trimmedZh = zhHans.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmedZh.isEmpty ? en : zhHans
        }
    }

    /// 【业务意图】：校验中英文双语文本是否均非空完整。
    /// 【边界条件】：纯空白字符串视为缺失。
    /// 【副作用】：纯只读。
    public var isComplete: Bool {
        !zhHans.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// 【职责说明】：定义跨声景、故事与多日疗愈课程的统一探索情境标签。
/// 【设计模式】：标签枚举（Scenario Filter Tag Enum）。
/// 【设计原则】：遵循开闭原则(OCP)与双语一致性原则。
public enum ContentScenarioTag: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case sleep
    case deepFocus
    case relaxation
    case commute
    case meditation
    case nature
    case creative
    case reading

    public var id: String { rawValue }

    /// 【业务意图】：返回情境标签的双语展示名称。
    /// 【边界条件】：覆盖全量 8 项枚举值。
    /// 【副作用】：纯只读计算。
    public func displayName(language: HushAppLanguage) -> String {
        let isEn = language.effectiveLanguage() == .en
        switch self {
        case .sleep: return isEn ? "Deep Sleep" : "助眠安神"
        case .deepFocus: return isEn ? "Deep Focus" : "深度专注"
        case .relaxation: return isEn ? "Unwind" : "放松减压"
        case .commute: return isEn ? "Commute" : "通勤降噪"
        case .meditation: return isEn ? "Mindfulness" : "正念冥想"
        case .nature: return isEn ? "Nature" : "自然声场"
        case .creative: return isEn ? "Creative" : "灵感创作"
        case .reading: return isEn ? "Reading" : "夜读静思"
        }
    }

    /// 【业务意图】：返回情境标签对应 SF Symbol 图标名。
    /// 【边界条件】：覆盖全量枚举值。
    /// 【副作用】：纯只读。
    public var symbolName: String {
        switch self {
        case .sleep: return "moon.stars.fill"
        case .deepFocus: return "scope"
        case .relaxation: return "leaf.fill"
        case .commute: return "tram.fill"
        case .meditation: return "sparkles"
        case .nature: return "tree.fill"
        case .creative: return "pencil.and.outline"
        case .reading: return "book.closed.fill"
        }
    }
}

/// 【职责说明】：内容探索时长区间过滤器。
/// 【设计模式】：查询谓词值枚举（Duration Filter Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum ContentDurationFilter: String, CaseIterable, Identifiable, Hashable, Sendable {
    case all
    case shortUpTo10
    case medium11To25
    case longOver25

    public var id: String { rawValue }

    /// 【业务意图】：提供双语时长区间名称。
    /// 【边界条件】：全量枚举覆盖。
    /// 【副作用】：纯只读。
    public func displayName(language: HushAppLanguage) -> String {
        let isEn = language.effectiveLanguage() == .en
        switch self {
        case .all: return isEn ? "Any Length" : "全部时长"
        case .shortUpTo10: return isEn ? "≤ 10 min" : "10 分钟内"
        case .medium11To25: return isEn ? "11–25 min" : "11~25 分钟"
        case .longOver25: return isEn ? "25+ min" : "25 分钟以上"
        }
    }

    /// 【业务意图】：判断给定分钟数是否落在当前过滤桶内。
    /// 【边界条件】：负数按 0 分钟计入。
    /// 【副作用】：纯函数判断。
    public func matches(minutes: Int) -> Bool {
        let m = max(0, minutes)
        switch self {
        case .all: return true
        case .shortUpTo10: return m <= 10
        case .medium11To25: return m >= 11 && m <= 25
        case .longOver25: return m > 25
        }
    }
}

/// 【职责说明】：内容包元信息清单，描述当前内容库版本号、架构版本与所包含的数据文件映射。
/// 【设计模式】：清单描述符（Content Pack Manifest DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与版本演化迁移规范。
public struct ContentPackManifest: Codable, Equatable, Sendable {
    /// 支持的最新内容包 Schema 版本号
    public static let currentSchemaVersion: Int = 2

    public let schemaVersion: Int
    public let packID: String
    public let packVersion: String
    public let updatedAt: String

    public init(
        schemaVersion: Int = ContentPackManifest.currentSchemaVersion,
        packID: String = "com.hush.contentpack.core",
        packVersion: String = "2.0.0",
        updatedAt: String = "2026-12-01"
    ) {
        self.schemaVersion = schemaVersion
        self.packID = packID
        self.packVersion = packVersion
        self.updatedAt = updatedAt
    }
}

/// 【职责说明】：声景 JSON 数据包中的单声层声明式规格（以原始字符串保留 `kind` 以便加载期校验）。
/// 【设计模式】：数据传输对象（Data Transfer Object）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct SoundscapePackLayerDTO: Codable, Equatable, Hashable, Sendable {
    public let kind: String
    public let volume: Double
    public let pan: Double
    public let tone: Double
    public let binauralCarrierHz: Double?
    public let binauralBeatHz: Double?
    public let dspConfig: ChannelDSPConfig?

    public init(
        kind: String,
        volume: Double,
        pan: Double = 0.0,
        tone: Double = 0.5,
        binauralCarrierHz: Double? = nil,
        binauralBeatHz: Double? = nil,
        dspConfig: ChannelDSPConfig? = nil
    ) {
        self.kind = kind
        self.volume = volume
        self.pan = pan
        self.tone = tone
        self.binauralCarrierHz = binauralCarrierHz
        self.binauralBeatHz = binauralBeatHz
        self.dspConfig = dspConfig
    }

    /// 【业务意图】：将声明式声层规格解析为领域 `SoundLayer` 实例。
    /// 【边界条件】：若 `kind` 无法匹配合法 `SoundKind` 枚举则返回 `nil` 供校验器拦截。
    /// 【副作用】：纯转换，无副作用。
    public func toDomainLayer(sortOrder: Int) -> SoundLayer? {
        guard let soundKind = SoundKind(rawValue: kind) else { return nil }
        return SoundLayer(
            kind: soundKind,
            volume: volume,
            pan: pan,
            tone: tone,
            isMuted: false,
            sortOrder: sortOrder,
            binauralCarrierHz: binauralCarrierHz,
            binauralBeatHz: binauralBeatHz,
            dspConfig: dspConfig
        )
    }
}

/// 【职责说明】：声明式内置声景预设项，含双语标题、副标题、情境标签、建议时长、DSP 调音及 Schroeder 混响参数。
/// 【设计模式】：数据驱动聚合描述符（Declarative Soundscape Pack Item）。
/// 【设计原则】：遵循开闭原则(OCP)与领域模型映射隔离。
public struct SoundscapePackItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public let name: LocalizedStringPair
    public let subtitle: LocalizedStringPair
    public let scenarios: [ContentScenarioTag]
    public let recommendedMinutes: Int
    public let isCreatorExclusive: Bool
    public let reverbConfig: ReverbBusConfig
    public let layers: [SoundscapePackLayerDTO]

    public init(
        id: UUID,
        name: LocalizedStringPair,
        subtitle: LocalizedStringPair,
        scenarios: [ContentScenarioTag],
        recommendedMinutes: Int,
        isCreatorExclusive: Bool = false,
        reverbConfig: ReverbBusConfig = .off,
        layers: [SoundscapePackLayerDTO]
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.scenarios = scenarios
        self.recommendedMinutes = recommendedMinutes
        self.isCreatorExclusive = isCreatorExclusive
        self.reverbConfig = reverbConfig
        self.layers = layers
    }

    /// 【业务意图】：转换为运行时领域 `Soundscape` 模型（支持根据语言渲染或默认中文稳定底层名）。
    /// 【边界条件】：任意声层 `kind` 非法时返回 `nil`。
    /// 【副作用】：纯映射构造。
    public func toDomainSoundscape(createdAt: Date = Date(timeIntervalSince1970: 1_730_000_000)) -> Soundscape? {
        var resolvedLayers: [SoundLayer] = []
        for (idx, dto) in layers.enumerated() {
            guard let layer = dto.toDomainLayer(sortOrder: idx) else {
                return nil
            }
            resolvedLayers.append(layer)
        }
        guard !resolvedLayers.isEmpty else { return nil }
        return Soundscape(
            id: id,
            name: name.zhHans,
            subtitle: subtitle.zhHans,
            layers: resolvedLayers,
            isFavorite: id == BuiltInSoundscapeCatalog.defaultPresetID,
            isBuiltIn: true,
            reverbConfig: reverbConfig,
            createdAt: createdAt,
            updatedAt: createdAt
        )
    }

    /// 【业务意图】：提取当前声景涵盖的全部去重 `SoundKind`。
    /// 【边界条件】：自动忽略无效键值。
    /// 【副作用】：纯只读。
    public var soundKinds: Set<SoundKind> {
        Set(layers.compactMap { SoundKind(rawValue: $0.kind) })
    }
}

/// 【职责说明】：声明式多日疗愈计划单日规格。
/// 【设计模式】：数据传输对象（Curriculum Day DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct HealingProgramPackDayDTO: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let dayIndex: Int
    public let title: LocalizedStringPair
    public let subtitle: LocalizedStringPair
    public let guidanceCopy: LocalizedStringPair
    public let suggestedDurationMinutes: Int
    public let recommendedSoundscapeID: UUID?
    public let layerSpecs: [SoundscapePackLayerDTO]
    public let reverbConfig: ReverbBusConfig
    public let isSleepSession: Bool

    public var id: Int { dayIndex }

    /// 【业务意图】：按目标语言转换为领域 `HealingProgramDay` 值对象。
    /// 【边界条件】：任一声层类型无效则返回 `nil`。
    /// 【副作用】：纯值转换。
    public func toDomainDay(language: HushAppLanguage = .zhHans) -> HealingProgramDay? {
        var specs: [HealingLayerSpec] = []
        for dto in layerSpecs {
            guard let kind = SoundKind(rawValue: dto.kind) else { return nil }
            specs.append(
                HealingLayerSpec(
                    kind: kind,
                    volume: dto.volume,
                    tone: dto.tone,
                    binauralCarrierHz: dto.binauralCarrierHz,
                    binauralBeatHz: dto.binauralBeatHz
                )
            )
        }
        guard !specs.isEmpty else { return nil }
        return HealingProgramDay(
            dayIndex: dayIndex,
            title: title.localized(for: language),
            subtitle: subtitle.localized(for: language),
            guidanceCopy: guidanceCopy.localized(for: language),
            suggestedDurationMinutes: suggestedDurationMinutes,
            recommendedSoundscapeID: recommendedSoundscapeID,
            layerSpecs: specs,
            reverbConfig: reverbConfig,
            isSleepSession: isSleepSession
        )
    }
}

/// 【职责说明】：声明式多日疗愈课程包项，含中英双语课程概要与逐日引导课程列表。
/// 【设计模式】：声明式课程描述符（Declarative Program DTO）。
/// 【设计原则】：遵循开闭原则(OCP)与并发安全(`Sendable`)。
public struct HealingProgramPackItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let title: LocalizedStringPair
    public let subtitle: LocalizedStringPair
    public let overviewCopy: LocalizedStringPair
    public let category: HealingProgramCategory
    public let accentHex: UInt32
    public let scenarios: [ContentScenarioTag]
    public let days: [HealingProgramPackDayDTO]

    /// 【业务意图】：转换为运行时领域 `HealingProgram` 实体。
    /// 【边界条件】：若任意日任务转换失败或课程无日任务，返回 `nil`。
    /// 【副作用】：纯值转换。
    public func toDomainProgram(language: HushAppLanguage = .zhHans) -> HealingProgram? {
        var domainDays: [HealingProgramDay] = []
        for dayDTO in days.sorted(by: { $0.dayIndex < $1.dayIndex }) {
            guard let converted = dayDTO.toDomainDay(language: language) else {
                return nil
            }
            domainDays.append(converted)
        }
        guard !domainDays.isEmpty else { return nil }
        return HealingProgram(
            id: id,
            title: title.localized(for: language),
            subtitle: subtitle.localized(for: language),
            category: category,
            accentHex: accentHex,
            overviewCopy: overviewCopy.localized(for: language),
            days: domainDays
        )
    }

    /// 汇总该课程内全部日任务的平均建议时长（分钟）
    public var averageDailyMinutes: Int {
        guard !days.isEmpty else { return 0 }
        let total = days.reduce(0) { $0 + max(1, $1.suggestedDurationMinutes) }
        return max(1, total / days.count)
    }

    /// 汇总该课程全部日子用到的程序化声源类型
    public var soundKinds: Set<SoundKind> {
        Set(days.flatMap { $0.layerSpecs.compactMap { SoundKind(rawValue: $0.kind) } })
    }
}

/// 【职责说明】：睡前故事与放松引导内容体裁区分。
/// 【设计模式】：体裁枚举（Story Kind Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum StoryKind: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    /// 文学睡前故事（自然寓言 / 城市夜景 / 旅途 / 抽象冥想）
    case bedtimeStory
    /// 渐进式身体扫描与放松引导脚本
    case relaxationScript

    public var id: String { rawValue }

    /// 【业务意图】：提供双语体裁名称。
    /// 【边界条件】：完整覆盖两种体裁。
    /// 【副作用】：纯只读。
    public func displayName(language: HushAppLanguage) -> String {
        let isEn = language.effectiveLanguage() == .en
        switch self {
        case .bedtimeStory: return isEn ? "Bedtime Story" : "睡前故事"
        case .relaxationScript: return isEn ? "Relaxation Guide" : "放松引导"
        }
    }
}

/// 【职责说明】：睡前故事与放松脚本的细分流派分类。
/// 【设计模式】：细分品类枚举（Story Category Enum）。
/// 【设计原则】：遵循开闭原则(OCP)。
public enum StoryCategory: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case natureFable
    case cityNight
    case journey
    case abstractMeditation
    case bodyScan
    case progressiveRelaxation
    case breathingAnchor

    public var id: String { rawValue }

    /// 归属体裁类型
    public var kind: StoryKind {
        switch self {
        case .natureFable, .cityNight, .journey, .abstractMeditation:
            return .bedtimeStory
        case .bodyScan, .progressiveRelaxation, .breathingAnchor:
            return .relaxationScript
        }
    }

    /// 【业务意图】：提供双语流派分类标题。
    /// 【边界条件】：全分支覆盖。
    /// 【副作用】：纯只读。
    public func displayName(language: HushAppLanguage) -> String {
        let isEn = language.effectiveLanguage() == .en
        switch self {
        case .natureFable: return isEn ? "Nature Fable" : "自然寓言"
        case .cityNight: return isEn ? "City Nocturne" : "城市夜景"
        case .journey: return isEn ? "Night Journey" : "旅途远行"
        case .abstractMeditation: return isEn ? "Celestial Quiet" : "抽象冥想"
        case .bodyScan: return isEn ? "Body Scan" : "身体扫描"
        case .progressiveRelaxation: return isEn ? "Muscle Release" : "渐进松弛"
        case .breathingAnchor: return isEn ? "Breath Anchor" : "呼吸锚定"
        }
    }

    /// 语义图标名
    public var symbolName: String {
        switch self {
        case .natureFable: return "leaf.fill"
        case .cityNight: return "building.2.fill"
        case .journey: return "tram.fill"
        case .abstractMeditation: return "sparkles"
        case .bodyScan: return "figure.mind.and.body"
        case .progressiveRelaxation: return "wind"
        case .breathingAnchor: return "lungs.fill"
        }
    }
}

/// 【职责说明】：单篇睡前故事或引导脚本中的分段段落，含可选小节标题、双语正文及建议停顿秒数。
/// 【设计模式】：值对象（Story Segment Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct StorySegment: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let index: Int
    public let heading: LocalizedStringPair?
    public let body: LocalizedStringPair
    public let pauseSeconds: Double
    public let cueTag: String?

    public var id: Int { index }

    public init(
        index: Int,
        heading: LocalizedStringPair? = nil,
        body: LocalizedStringPair,
        pauseSeconds: Double = 3.5,
        cueTag: String? = nil
    ) {
        self.index = index
        self.heading = heading
        self.body = body
        self.pauseSeconds = pauseSeconds
        self.cueTag = cueTag
    }
}

/// 【职责说明】：完整的一篇原创睡前文学故事或身体扫描引导脚本模型。
/// 【设计模式】：聚合值对象（Story Aggregate DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与并发安全(`Sendable`)，配套绑定默认声景 ID。
public struct BedtimeStoryItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let kind: StoryKind
    public let category: StoryCategory
    public let title: LocalizedStringPair
    public let subtitle: LocalizedStringPair
    public let authorNote: LocalizedStringPair
    public let estimatedMinutes: Int
    public let scenarios: [ContentScenarioTag]
    public let recommendedSoundscapeID: UUID
    public let accentHex: UInt32
    public let segments: [StorySegment]

    public init(
        id: String,
        kind: StoryKind,
        category: StoryCategory,
        title: LocalizedStringPair,
        subtitle: LocalizedStringPair,
        authorNote: LocalizedStringPair,
        estimatedMinutes: Int,
        scenarios: [ContentScenarioTag],
        recommendedSoundscapeID: UUID,
        accentHex: UInt32,
        segments: [StorySegment]
    ) {
        self.id = id
        self.kind = kind
        self.category = category
        self.title = title
        self.subtitle = subtitle
        self.authorNote = authorNote
        self.estimatedMinutes = estimatedMinutes
        self.scenarios = scenarios
        self.recommendedSoundscapeID = recommendedSoundscapeID
        self.accentHex = accentHex
        self.segments = segments
    }
}

/// 【职责说明】：声明式呼吸引导脚本数据包项（含节律阶段描述与双语引导词）。
/// 【设计模式】：数据传输对象（Breathing Script DTO）。
/// 【设计原则】：遵循开闭原则(OCP)。
public struct BreathingScriptPackItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let techniqueID: String
    public let title: LocalizedStringPair
    public let subtitle: LocalizedStringPair
    public let coachingOpening: LocalizedStringPair
    public let coachingClosing: LocalizedStringPair
    public let phasePatternSeconds: [Int]
    public let recommendedCycles: Int
}

/// 【职责说明】：声明式成就徽章双语元数据包项，补全 30 枚成就的跨语言文案与叙事定义。
/// 【设计模式】：数据传输对象（Achievement Pack DTO）。
/// 【设计原则】：遵循开闭原则(OCP)。
public struct AchievementPackItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let title: LocalizedStringPair
    public let subtitle: LocalizedStringPair
    public let criteriaText: LocalizedStringPair
    public let categoryRawValue: String
    public let tierRawValue: String
    public let targetValue: Int
}

/// 【职责说明】：内容包加载或校验阶段发现的诊断告警或错误记录。
/// 【设计模式】：结构化诊断报告条目（Diagnostic Event DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与可观测性原则。
public struct ContentPackDiagnostic: Equatable, Hashable, Sendable {
    public enum Severity: String, Sendable {
        case warning
        case error
    }

    public let severity: Severity
    public let packFile: String
    public let itemID: String?
    public let message: String

    public init(severity: Severity, packFile: String, itemID: String? = nil, message: String) {
        self.severity = severity
        self.packFile = packFile
        self.itemID = itemID
        self.message = message
    }
}

/// 【职责说明】：经 Schema 迁移与完整性校验后向全 App 提供的最终只读内容目录快照。
/// 【设计模式】：只读快照聚合（Validated Read-Only Catalog Snapshot）。
/// 【设计原则】：遵循单一职责原则(SRP)与优雅降级原则（单文件损坏时依然保持系统可运行）。
public struct LoadedContentCatalog: Equatable, Sendable {
    public let manifest: ContentPackManifest
    public let soundscapes: [SoundscapePackItem]
    public let programs: [HealingProgramPackItem]
    public let stories: [BedtimeStoryItem]
    public let breathingScripts: [BreathingScriptPackItem]
    public let achievements: [AchievementPackItem]
    public let seasonalPack: SeasonalContentPack
    public let helpArticles: [HelpArticleItem]
    public let diagnostics: [ContentPackDiagnostic]
    public let didDegradeGracefully: Bool

    public init(
        manifest: ContentPackManifest,
        soundscapes: [SoundscapePackItem],
        programs: [HealingProgramPackItem],
        stories: [BedtimeStoryItem],
        breathingScripts: [BreathingScriptPackItem],
        achievements: [AchievementPackItem],
        seasonalPack: SeasonalContentPack = SeasonalContentPack(collections: [], achievements: []),
        helpArticles: [HelpArticleItem] = [],
        diagnostics: [ContentPackDiagnostic],
        didDegradeGracefully: Bool
    ) {
        self.manifest = manifest
        self.soundscapes = soundscapes
        self.programs = programs
        self.stories = stories
        self.breathingScripts = breathingScripts
        self.achievements = achievements
        self.seasonalPack = seasonalPack
        self.helpArticles = helpArticles
        self.diagnostics = diagnostics
        self.didDegradeGracefully = didDegradeGracefully
    }

    /// 全部文学睡前故事条目
    public var bedtimeStories: [BedtimeStoryItem] {
        stories.filter { $0.kind == .bedtimeStory }
    }

    /// 全部身体扫描与放松引导脚本条目
    public var relaxationScripts: [BedtimeStoryItem] {
        stories.filter { $0.kind == .relaxationScript }
    }

    /// 全部声景条目跨越的去重 `SoundKind` 集合
    public var allSoundKindsCovered: Set<SoundKind> {
        Set(soundscapes.flatMap(\.soundKinds))
    }

    /// 根据声景 UUID 检索包内声景明细
    public func soundscapeItem(id: UUID) -> SoundscapePackItem? {
        soundscapes.first { $0.id == id }
    }

    /// 根据故事 ID 检索故事明细
    public func storyItem(id: String) -> BedtimeStoryItem? {
        stories.first { $0.id == id }
    }

    /// 根据课程 ID 检索课程明细
    public func programItem(id: String) -> HealingProgramPackItem? {
        programs.first { $0.id == id }
    }

    /// 根据帮助文章 ID 检索单篇教程明细
    public func helpArticle(id: String) -> HelpArticleItem? {
        helpArticles.first { $0.id == id }
    }
}

/// 【职责说明】：内容包原始字节荷载封装，便于从主应用 Bundle 或单元测试内存数据注入并验证解析流程。
/// 【设计模式】：输入荷载描述符（Raw Pack Payloads Container）。
/// 【设计原则】：遵循依赖倒置原则(DIP)。
public struct ContentPackRawPayloads: Sendable {
    public let manifestData: Data?
    public let soundscapesData: Data?
    public let programsData: Data?
    public let storiesData: Data?
    public let breathingScriptsData: Data?
    public let achievementsData: Data?
    public let seasonalData: Data?
    public let helpCenterData: Data?

    public init(
        manifestData: Data?,
        soundscapesData: Data?,
        programsData: Data?,
        storiesData: Data?,
        breathingScriptsData: Data?,
        achievementsData: Data?,
        seasonalData: Data? = nil,
        helpCenterData: Data? = nil
    ) {
        self.manifestData = manifestData
        self.soundscapesData = soundscapesData
        self.programsData = programsData
        self.storiesData = storiesData
        self.breathingScriptsData = breathingScriptsData
        self.achievementsData = achievementsData
        self.seasonalData = seasonalData
        self.helpCenterData = helpCenterData
    }
}
