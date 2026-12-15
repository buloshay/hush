import Foundation

/// 【职责说明】：定义「声景市场」策展合集与配方作品的主题分类（专注 / 助眠 / 自然生态 / 冥想调音 / 城际旅途）。
/// 【设计模式】：目录分类枚举（Market Category Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与值语义并发安全(`Sendable`)。
public enum SoundscapeMarketCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    case all
    case focus
    case sleep
    case nature
    case meditation
    case urban

    public var id: String { rawValue }

    /// 返回中英双语分类名
    public func displayTitle(isEnglish: Bool) -> String {
        switch self {
        case .all: return isEnglish ? "All" : "全部"
        case .focus: return isEnglish ? "Deep Focus" : "深度专注"
        case .sleep: return isEnglish ? "Night Slumber" : "安眠入梦"
        case .nature: return isEnglish ? "Wildscape" : "旷野自然"
        case .meditation: return isEnglish ? "Sound Bath" : "冥想调音"
        case .urban: return isEnglish ? "Kinetic Shelter" : "旅途庇护"
        }
    }

    public var symbolName: String {
        switch self {
        case .all: return "square.grid.2x2.fill"
        case .focus: return "scope"
        case .sleep: return "moon.stars.fill"
        case .nature: return "leaf.fill"
        case .meditation: return "tuningfork"
        case .urban: return "tram.fill"
        }
    }
}

/// 【职责说明】：声景市场排序方式枚举（按策展热度、最新发布日期、Remix 衍生活跃度）。
/// 【设计模式】：排序策略枚举（Sort Strategy Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum SoundscapeMarketSortOrder: String, CaseIterable, Identifiable, Sendable {
    case popular
    case newest
    case mostRemixed

    public var id: String { rawValue }

    /// 双语展示标签
    public func displayTitle(isEnglish: Bool) -> String {
        switch self {
        case .popular: return isEnglish ? "Popular" : "最受欢迎"
        case .newest: return isEnglish ? "Newest" : "最新发布"
        case .mostRemixed: return isEnglish ? "Most Remixed" : "最多改编"
        }
    }
}

/// 【职责说明】：声景市场策展精品合集，将不同场景心情的配方组织为带有双语原创导语的策展专题。
/// 【设计模式】：策展合集值对象（Curated Collection Descriptor）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct SoundscapeMarketCollection: Identifiable, Equatable, Sendable {
    public let id: String
    public let category: SoundscapeMarketCategory
    public let titleZH: String
    public let titleEN: String
    public let curatedIntroZH: String
    public let curatedIntroEN: String
    public let moodTagZH: String
    public let moodTagEN: String
    public let symbolName: String
    public let accentHex: String

    public func title(isEnglish: Bool) -> String { isEnglish ? titleEN : titleZH }
    public func curatedIntro(isEnglish: Bool) -> String { isEnglish ? curatedIntroEN : curatedIntroZH }
    public func moodTag(isEnglish: Bool) -> String { isEnglish ? moodTagEN : moodTagZH }
}

/// 【职责说明】：声景市场中的单条精选社区共创配方，内置完整多轨声源/DSP/混响配比、原作者署名与即拷即用的 `HUSH1-` 分享码。
/// 【设计模式】：不可变市场清单模型（Immutable Market Listing Model）。
/// 【设计原则】：遵循单一职责原则(SRP)与零服务端静态目录可测原则。
public struct SoundscapeMarketListing: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let collectionID: String
    public let category: SoundscapeMarketCategory
    public let titleZH: String
    public let titleEN: String
    public let subtitleZH: String
    public let subtitleEN: String
    public let curatorNoteZH: String
    public let curatorNoteEN: String
    public let moodZH: String
    public let moodEN: String
    public let creatorAlias: String
    public let popularityScore: Int
    public let remixCount: Int
    public let publishedAt: Date
    public let layers: [SoundLayer]
    public let reverbConfig: ReverbBusConfig

    public func title(isEnglish: Bool) -> String { isEnglish ? titleEN : titleZH }
    public func subtitle(isEnglish: Bool) -> String { isEnglish ? subtitleEN : subtitleZH }
    public func curatorNote(isEnglish: Bool) -> String { isEnglish ? curatorNoteEN : curatorNoteZH }
    public func moodTag(isEnglish: Bool) -> String { isEnglish ? moodEN : moodZH }

    /// 转换为对应语言的标准 `Soundscape` 实例（供导入、试听、Remix 与编码分享）
    public func asSoundscape(isEnglish: Bool) -> Soundscape {
        Soundscape(
            id: id,
            name: title(isEnglish: isEnglish),
            subtitle: subtitle(isEnglish: isEnglish),
            layers: layers,
            isFavorite: false,
            isBuiltIn: false,
            reverbConfig: reverbConfig,
            remixAttribution: SoundscapeRemixAttribution(
                sourceSoundscapeID: id,
                sourceTitle: title(isEnglish: isEnglish),
                originalCreatorName: creatorAlias,
                remixDepth: 0,
                lineageTrail: [creatorAlias],
                remixedAt: publishedAt
            ),
            createdAt: publishedAt,
            updatedAt: publishedAt
        )
    }

    /// 实时编码生成带 CRC-32 校验与署名血缘的可复制 `HUSH1-...` 分享码
    public func shareCode(isEnglish: Bool = false) -> String {
        (try? SoundscapeShareCodeCodec.encode(asSoundscape(isEnglish: isEnglish))) ?? ""
    }
}

/// 【职责说明】：内嵌零服务端「声景共创市场」静态策展精选目录与纯函数筛选排序引擎（16 套高精度混音配方 + 5 大策展专题）。
/// 【设计模式】：静态目录工厂 + 纯函数筛选排序引擎（Catalog + Stateless Filter Engine）。
/// 【设计原则】：遵循单一职责原则(SRP)与「不收集数据」隐私承诺。
public enum SoundscapeMarketCatalog: Sendable {
    private static let baseAnchor = Date(timeIntervalSince1970: 1_760_000_000)

    private static func daysAgo(_ days: Int) -> Date {
        baseAnchor.addingTimeInterval(TimeInterval(-days * 86_400))
    }

    /// 5 大双语策展精选合集
    public static let curatedCollections: [SoundscapeMarketCollection] = [
        SoundscapeMarketCollection(
            id: "col_midnight_desk",
            category: .focus,
            titleZH: "子夜书桌 · 心流建筑学",
            titleEN: "Midnight Desk Architecture",
            curatedIntroZH: "为深度写代码、文献阅读与精密思考调制的低倦怠声墙：截去刺耳齿音，以机械节律和 Alpha 差频托稳注意力。",
            curatedIntroEN: "Low-fatigue acoustic walls sculpted for coding, synthesis, and long-form writing—taming harsh transients behind steady mechanical anchors.",
            moodTagZH: "清晰克制",
            moodTagEN: "Crisp Flow",
            symbolName: "lamp.desk.fill",
            accentHex: "F0B061"
        ),
        SoundscapeMarketCollection(
            id: "col_warm_slumber",
            category: .sleep,
            titleZH: "微暖绒夜 · 慢波入眠集",
            titleEN: "Velvet Twilight Slumber",
            curatedIntroZH: "用宽频粉红声幕、呼吸窦性心搏与低混响炉火，将寝室转化为零尖峰突变的恒温声学茧房。",
            curatedIntroEN: "Pink-spectrum blankets, physiological heartbeat modulation, and damped hearth warmth shaped into a transient-free sleep sanctuary.",
            moodTagZH: "温润安神",
            moodTagEN: "Warm Drift",
            symbolName: "bed.double.fill",
            accentHex: "6BC4BE"
        ),
        SoundscapeMarketCollection(
            id: "col_nordic_wild",
            category: .nature,
            titleZH: "极地与寒苔 · 原野拾音志",
            titleEN: "Nordic Moss & Fjord Fieldnotes",
            curatedIntroZH: "纯粹由多频段风洞共振、山涧气泡上滑音与偶发金属风铃构筑的数字荒野，无需外出也能置身林间。",
            curatedIntroEN: "Synthesized wilderness woven from gust formants, tumbling brook glissandos, and sparse metallic chimes—far beyond looping tape.",
            moodTagZH: "凛冽清澈",
            moodTagEN: "Alpine Mist",
            symbolName: "mountain.2.fill",
            accentHex: "5CCB8E"
        ),
        SoundscapeMarketCollection(
            id: "col_resonance_hall",
            category: .meditation,
            titleZH: "泛音圣殿 · 静观与声浴",
            titleEN: "Harmonic Resonance & Stillness",
            curatedIntroZH: "以 432Hz/528Hz 调音叉叠加非谐青铜颂钵与石英共振垫，经长预延时礼堂混响拉开立体包络。",
            curatedIntroEN: "432/528 Hz tuning forks layered over inharmonic bronze overtones and quartz pads, suspended inside a spacious Schroeder cathedral.",
            moodTagZH: "空灵余韵",
            moodTagEN: "Sacred Bloom",
            symbolName: "sparkles",
            accentHex: "A594F9"
        ),
        SoundscapeMarketCollection(
            id: "col_kinetic_rails",
            category: .urban,
            titleZH: "移动庇护所 · 铁轨与咖啡香",
            titleEN: "Moving Shelters & Night Trains",
            curatedIntroZH: "把旧式绿皮车的四拍铁轨、高空机舱平稳压差与雨夜咖啡馆人声气泡，装进口袋里的避风角落。",
            curatedIntroEN: "Pocket refuges of four-beat steel rails, high-altitude cabin pressuring, and warm espresso bar murmurs beneath rainy glass.",
            moodTagZH: "在途松弛",
            moodTagEN: "Transit Calm",
            symbolName: "train.side.front.car",
            accentHex: "E68A6E"
        )
    ]

    /// 16 套高精细度社区共创配方（每套均附带完整声层与可真实出声的 DSP/混响调校）
    public static let featuredListings: [SoundscapeMarketListing] = [
        // 1
        SoundscapeMarketListing(
            id: UUID(uuidString: "A2100001-0000-4000-8000-000000000001")!,
            collectionID: "col_midnight_desk",
            category: .focus,
            titleZH: "柏林旧书店雨窗",
            titleEN: "Berlin Rainy Bookshop",
            subtitleZH: "压低齿音的窗外夜雨 + 发条钟表 + 温厚深棕底幕",
            subtitleEN: "De-essed window rain, escapement clockwork, and velvet brown veil",
            curatorNoteZH: "中频压低 3dB 给思维留白，复古时钟滴答声充当不紧迫的时间节拍器。",
            curatorNoteEN: "Attenuates harsh 1.2 kHz chatter so inner monologue stays crisp alongside soft clockwork ticks.",
            moodZH: "书卷沉思",
            moodEN: "Scholarly",
            creatorAlias: "Linus · 声学编辑室",
            popularityScore: 980,
            remixCount: 142,
            publishedAt: daysAgo(3),
            layers: [
                SoundLayer(kind: .rain, volume: 0.68, pan: -0.15, tone: 0.42, sortOrder: 0, dspConfig: ChannelDSPConfig(isBypassed: false, eq: ChannelEQConfig(isBypassed: false, lowShelfFreqHz: 110, lowShelfGainDB: 2.0, midPeakFreqHz: 1200, midPeakGainDB: -3.2, midPeakQ: 1.4, highShelfFreqHz: 6000, highShelfGainDB: -2.0), reverbSend: 0.28)),
                SoundLayer(kind: .vintageClock, volume: 0.34, pan: 0.25, tone: 0.48, sortOrder: 1),
                SoundLayer(kind: .brownNoise, volume: 0.42, pan: 0.0, tone: 0.35, sortOrder: 2)
            ],
            reverbConfig: .intimateWoodRoom
        ),
        // 2
        SoundscapeMarketListing(
            id: UUID(uuidString: "A2100001-0000-4000-8000-000000000002")!,
            collectionID: "col_midnight_desk",
            category: .focus,
            titleZH: "量子冲刺 · 10Hz Alpha",
            titleEN: "Quantum Sprint · 10Hz Alpha",
            subtitleZH: "Alpha 清醒心流差频 + 柔化粉噪 + 深空脉冲衬底",
            subtitleEN: "10 Hz Alpha binaural beat cushioned by sculpted pink air and orbital drone",
            curatorNoteZH: "佩戴耳机时 210Hz 载波与 10Hz 差频平稳诱导警觉而放松的编码状态。",
            curatorNoteEN: "210 Hz carrier modulated at 10 Hz locks headphones into alert, strain-free flow.",
            moodZH: "极客心流",
            moodEN: "Deep Code",
            creatorAlias: "Kira Takahashi",
            popularityScore: 945,
            remixCount: 168,
            publishedAt: daysAgo(1),
            layers: [
                SoundLayer(kind: .binauralBeats, volume: 0.48, pan: 0.0, tone: 0.50, sortOrder: 0, binauralCarrierHz: 210, binauralBeatHz: 10),
                SoundLayer(kind: .pinkNoise, volume: 0.56, pan: 0.0, tone: 0.46, sortOrder: 1, dspConfig: ChannelDSPConfig(isBypassed: false, spatial: ChannelSpatialConfig(isBypassed: false, azimuth: 0, stereoWidth: 1.35, binauralDecorrelation: 0.45), reverbSend: 0.15)),
                SoundLayer(kind: .spaceDrone, volume: 0.32, pan: 0.0, tone: 0.40, sortOrder: 2)
            ],
            reverbConfig: ReverbBusConfig(isEnabled: true, wetMix: 0.22, roomSize: 0.62, preDelayMs: 16, damping: 0.55)
        ),
        // 3
        SoundscapeMarketListing(
            id: UUID(uuidString: "A2100001-0000-4000-8000-000000000003")!,
            collectionID: "col_midnight_desk",
            category: .focus,
            titleZH: "京都雨檐写作局",
            titleEN: "Kyoto Eaves Study",
            subtitleZH: "稀疏屋檐水滴 + 山风吹过杉林 + 偶发风铃回响",
            subtitleEN: "Sparse eaves droplets, cedar breeze, and distant bronze chimes",
            curatorNoteZH: "给风铃留出 45% 混响尾巴，像从远处庭院传来的轻微清音。",
            curatorNoteEN: "Generous 45% reverb send pushes faint wind chimes out into an imagined courtyard.",
            moodZH: "雅致凝神",
            moodEN: "Contemplative",
            creatorAlias: "Haruka · 声景匠人",
            popularityScore: 890,
            remixCount: 95,
            publishedAt: daysAgo(6),
            layers: [
                SoundLayer(kind: .rain, volume: 0.55, pan: -0.2, tone: 0.52, sortOrder: 0),
                SoundLayer(kind: .wind, volume: 0.38, pan: 0.25, tone: 0.44, sortOrder: 1),
                SoundLayer(kind: .windChimes, volume: 0.22, pan: 0.35, tone: 0.62, sortOrder: 2, dspConfig: ChannelDSPConfig(isBypassed: false, reverbSend: 0.45))
            ],
            reverbConfig: .intimateWoodRoom
        ),
        // 4
        SoundscapeMarketListing(
            id: UUID(uuidString: "A2100001-0000-4000-8000-000000000004")!,
            collectionID: "col_warm_slumber",
            category: .sleep,
            titleZH: "炉边心搏茧房",
            titleEN: "Hearth & Heartbeat Cocoon",
            subtitleZH: "呼吸窦性心律 + 木柴慢燃 + 超低通粉红帷幕",
            subtitleEN: "Respiration-linked heartbeat, embers, and low-passed pink veil",
            curatorNoteZH: "低音棚轻微抬升 3dB 模拟毛毯包裹感，适合易惊醒的浅睡者。",
            curatorNoteEN: "Warm 3 dB low-shelf lift wraps sharp edges in a dense acoustic duvet for light sleepers.",
            moodZH: "安全包裹",
            moodEN: "Protected",
            creatorAlias: "Dr. M. Zhou · 睡眠声学",
            popularityScore: 962,
            remixCount: 121,
            publishedAt: daysAgo(2),
            layers: [
                SoundLayer(kind: .heartbeat, volume: 0.58, pan: 0.0, tone: 0.30, sortOrder: 0, dspConfig: ChannelDSPConfig(isBypassed: false, eq: ChannelEQConfig(isBypassed: false, lowShelfFreqHz: 100, lowShelfGainDB: 3.0, highShelfFreqHz: 3500, highShelfGainDB: -5.0), reverbSend: 0.12)),
                SoundLayer(kind: .campfire, volume: 0.46, pan: -0.1, tone: 0.36, sortOrder: 1),
                SoundLayer(kind: .pinkNoise, volume: 0.44, pan: 0.0, tone: 0.28, sortOrder: 2)
            ],
            reverbConfig: .intimateWoodRoom
        ),
        // 5
        SoundscapeMarketListing(
            id: UUID(uuidString: "A2100001-0000-4000-8000-000000000005")!,
            collectionID: "col_warm_slumber",
            category: .sleep,
            titleZH: "北冰洋慢波夜航",
            titleEN: "Arctic Slow-Wave Drift",
            subtitleZH: "极缓深海长潮 + 2.5Hz Delta 脑波 + 远穹风幕",
            subtitleEN: "Slow oceanic swells, 2.5 Hz Delta modulation, and sub-zero wind horizon",
            curatorNoteZH: "动态压缩器柔和压平海浪波峰，保证整夜音量曲线平坦温柔。",
            curatorNoteEN: "Gentle 3:1 compression smooths wave crests so overnight loudness stays predictably tranquil.",
            moodZH: "深睡无梦",
            moodEN: "Deep Rest",
            creatorAlias: "Soren Lindqvist",
            popularityScore: 912,
            remixCount: 84,
            publishedAt: daysAgo(5),
            layers: [
                SoundLayer(kind: .oceanWaves, volume: 0.64, pan: 0.0, tone: 0.34, sortOrder: 0, dspConfig: ChannelDSPConfig(isBypassed: false, dynamics: ChannelDynamicsConfig(isBypassed: false, compressorThresholdDB: -18, compressorRatio: 3.0, attackMs: 25, releaseMs: 320, gateEnabled: false, gateThresholdDB: -60), reverbSend: 0.20)),
                SoundLayer(kind: .binauralBeats, volume: 0.32, pan: 0.0, tone: 0.38, sortOrder: 1, binauralCarrierHz: 144, binauralBeatHz: 2.5),
                SoundLayer(kind: .brownNoise, volume: 0.38, pan: 0.0, tone: 0.30, sortOrder: 2)
            ],
            reverbConfig: ReverbBusConfig(isEnabled: true, wetMix: 0.28, roomSize: 0.72, preDelayMs: 24, damping: 0.68)
        ),
        // 6
        SoundscapeMarketListing(
            id: UUID(uuidString: "A2100001-0000-4000-8000-000000000006")!,
            collectionID: "col_warm_slumber",
            category: .sleep,
            titleZH: "仲夏稻田听蝉夜",
            titleEN: "Midsummer Cricket Porch",
            subtitleZH: "夏夜虫鸣大合唱 + 远天闷雷 + 暖廊细雨",
            subtitleEN: "Dusk cricket chorus layered with distant thunder and gentle porch rain",
            curatorNoteZH: "轻微左偏的雨帘与右偏的虫鸣交织，重现小时候夏夜凉席上的风。",
            curatorNoteEN: "Counter-panned rain and dusk crickets reconstruct a nostalgic summer veranda soundfield.",
            moodZH: "怀旧好眠",
            moodEN: "Nostalgic",
            creatorAlias: "阿青 · 声景邮差",
            popularityScore: 874,
            remixCount: 109,
            publishedAt: daysAgo(8),
            layers: [
                SoundLayer(kind: .nightCrickets, volume: 0.45, pan: 0.35, tone: 0.46, sortOrder: 0),
                SoundLayer(kind: .rain, volume: 0.56, pan: -0.25, tone: 0.40, sortOrder: 1),
                SoundLayer(kind: .thunder, volume: 0.35, pan: 0.0, tone: 0.25, sortOrder: 2)
            ],
            reverbConfig: .mistyCavern
        ),
        // 7
        SoundscapeMarketListing(
            id: UUID(uuidString: "A2100001-0000-4000-8000-000000000007")!,
            collectionID: "col_nordic_wild",
            category: .nature,
            titleZH: "格陵兰冰川熔洞",
            titleEN: "Glacier Melt Cavern",
            subtitleZH: "山涧冰泉激流 + 深邃长风 + 溶洞长尾混响",
            subtitleEN: "Sub-glacial meltwater tumbling beneath sweeping winds and cavern tails",
            curatorNoteZH: "利用 48ms 预延时溶洞混响放大水滴折射质感，极度提神。",
            curatorNoteEN: "A 48 ms pre-delayed cavern bus magnifies icy droplet reflections for crisp mental reset.",
            moodZH: "冰澈清醒",
            moodEN: "Glacial Clear",
            creatorAlias: "Freja Nystrom",
            popularityScore: 860,
            remixCount: 73,
            publishedAt: daysAgo(10),
            layers: [
                SoundLayer(kind: .brookStream, volume: 0.70, pan: 0.1, tone: 0.64, sortOrder: 0, dspConfig: ChannelDSPConfig(isBypassed: false, reverbSend: 0.42)),
                SoundLayer(kind: .wind, volume: 0.48, pan: -0.25, tone: 0.50, sortOrder: 1),
                SoundLayer(kind: .whiteNoise, volume: 0.22, pan: 0.0, tone: 0.58, sortOrder: 2)
            ],
            reverbConfig: .mistyCavern
        ),
        // 8
        SoundscapeMarketListing(
            id: UUID(uuidString: "A2100001-0000-4000-8000-000000000008")!,
            collectionID: "col_nordic_wild",
            category: .nature,
            titleZH: "五点半的高山林窗",
            titleEN: "5:30 AM Alpine Clearing",
            subtitleZH: "清晨多物种鸟鸣 + 松溪活水 + 微风穿枝",
            subtitleEN: "Dawn songbirds, cold mountain creek, and pine-needle breeze",
            curatorNoteZH: "适合晨间开启第一轮呼吸训练，干净明亮且不喧闹。",
            curatorNoteEN: "Designed for early morning breathing sessions—bright, airy, and never intrusive.",
            moodZH: "晨曦觉醒",
            moodEN: "Dawn Fresh",
            creatorAlias: "MeadowLab",
            popularityScore: 835,
            remixCount: 64,
            publishedAt: daysAgo(12),
            layers: [
                SoundLayer(kind: .morningBirds, volume: 0.60, pan: 0.22, tone: 0.62, sortOrder: 0),
                SoundLayer(kind: .brookStream, volume: 0.54, pan: -0.22, tone: 0.56, sortOrder: 1),
                SoundLayer(kind: .wind, volume: 0.34, pan: 0.0, tone: 0.52, sortOrder: 2)
            ],
            reverbConfig: ReverbBusConfig(isEnabled: true, wetMix: 0.26, roomSize: 0.66, preDelayMs: 22, damping: 0.42)
        ),
        // 9
        SoundscapeMarketListing(
            id: UUID(uuidString: "A2100001-0000-4000-8000-000000000009")!,
            collectionID: "col_nordic_wild",
            category: .nature,
            titleZH: "暴风雪山中小屋",
            titleEN: "Blizzard Timber Cabin",
            subtitleZH: "呼啸山风 + 旺盛壁炉 + 隔窗白噪音底幕",
            subtitleEN: "Howling ridge winds, roaring hearth timbers, and insulated snow veil",
            curatorNoteZH: "越是外面寒风呼啸，屋内壁炉越让人专注当下；强烈建议配合琥珀主题聆听。",
            curatorNoteEN: "Contrast sharp alpine gusts against crackling fireplace warmth to lock onto deep indoor tasks.",
            moodZH: "对比庇护",
            moodEN: "Cozy Storm",
            creatorAlias: "Nordic Timber Collective",
            popularityScore: 905,
            remixCount: 117,
            publishedAt: daysAgo(4),
            layers: [
                SoundLayer(kind: .wind, volume: 0.62, pan: -0.30, tone: 0.55, sortOrder: 0),
                SoundLayer(kind: .campfire, volume: 0.66, pan: 0.25, tone: 0.48, sortOrder: 1),
                SoundLayer(kind: .whiteNoise, volume: 0.28, pan: 0.0, tone: 0.38, sortOrder: 2)
            ],
            reverbConfig: .intimateWoodRoom
        ),
        // 10
        SoundscapeMarketListing(
            id: UUID(uuidString: "A2100001-0000-4000-8000-000000000010")!,
            collectionID: "col_resonance_hall",
            category: .meditation,
            titleZH: "528Hz 晨光水晶殿",
            titleEN: "528Hz Solfeggio Crystal Sanctuary",
            subtitleZH: "528Hz 调音叉 + 石英共振垫 + 7Hz Theta 意象",
            subtitleEN: "528 Hz tuning fork, luminous quartz resonance pad, and 7 Hz Theta",
            curatorNoteZH: "调音叉与石英钵体形成清澈五度空间共振，推荐在 15 分钟午休或正念前播放。",
            curatorNoteEN: "Pure quartz overtones meet 528 Hz forks for restorative 15-minute midday resets.",
            moodZH: "清明共振",
            moodEN: "Luminous",
            creatorAlias: "Clara Voss · 声浴实验室",
            popularityScore: 930,
            remixCount: 134,
            publishedAt: daysAgo(0),
            layers: [
                SoundLayer(kind: .tuningForkSet, volume: 0.56, pan: 0.0, tone: 0.68, sortOrder: 0, designParams: SoundDesignParameterSet(param0: 0.55, param1: 0.85, param2: 0.6, param3: 0.5)),
                SoundLayer(kind: .crystalResonancePad, volume: 0.60, pan: 0.0, tone: 0.58, sortOrder: 1, dspConfig: ChannelDSPConfig(isBypassed: false, spatial: ChannelSpatialConfig(isBypassed: false, azimuth: 0, stereoWidth: 1.5, binauralDecorrelation: 0.65), reverbSend: 0.48)),
                SoundLayer(kind: .binauralBeats, volume: 0.30, pan: 0.0, tone: 0.45, sortOrder: 2, binauralCarrierHz: 192, binauralBeatHz: 7.0)
            ],
            reverbConfig: .cathedralHall
        ),
        // 11
        SoundscapeMarketListing(
            id: UUID(uuidString: "A2100001-0000-4000-8000-000000000011")!,
            collectionID: "col_resonance_hall",
            category: .meditation,
            titleZH: "喜马拉雅古铜夜颂",
            titleEN: "Himalayan Bronze Evening",
            subtitleZH: "非谐青铜谐波颂钵 + 经典颂钵揉声 + 山谷深风",
            subtitleEN: "Inharmonic bronze singing bowls with soft rim friction and valley breath",
            curatorNoteZH: "双颂钵差频泛音产生极慢速的声波拍频起伏，天然适配 4-7-8 深呼吸节奏。",
            curatorNoteEN: "Slow beating partials between dual bronze bowls naturally pace 4-7-8 breathwork.",
            moodZH: "深沉静观",
            moodEN: "Zen Calm",
            creatorAlias: "Tenzin Acoustic",
            popularityScore: 882,
            remixCount: 89,
            publishedAt: daysAgo(7),
            layers: [
                SoundLayer(kind: .harmonicSingingBowl, volume: 0.62, pan: -0.1, tone: 0.50, sortOrder: 0, dspConfig: ChannelDSPConfig(isBypassed: false, reverbSend: 0.44)),
                SoundLayer(kind: .singingBowl, volume: 0.52, pan: 0.12, tone: 0.46, sortOrder: 1),
                SoundLayer(kind: .wind, volume: 0.25, pan: 0.0, tone: 0.35, sortOrder: 2)
            ],
            reverbConfig: .cathedralHall
        ),
        // 12
        SoundscapeMarketListing(
            id: UUID(uuidString: "A2100001-0000-4000-8000-000000000012")!,
            collectionID: "col_resonance_hall",
            category: .meditation,
            titleZH: "432Hz 星际穹顶漫游",
            titleEN: "432Hz Orbital Dome",
            subtitleZH: "深空漂移长音 + 432Hz 基准叉 + 银色风铃",
            subtitleEN: "Orbital drone continuum tuned to 432 Hz forks with gossamer chimes",
            curatorNoteZH: "适合深夜读睡前故事时作为背景声垫，营造悬停无重力的浩瀚寂静。",
            curatorNoteEN: "Spacious harmonic backdrop calibrated for nighttime bedtime stories and weightless unwinding.",
            moodZH: "无重漂浮",
            moodEN: "Weightless",
            creatorAlias: "Nova Soundworks",
            popularityScore: 848,
            remixCount: 77,
            publishedAt: daysAgo(11),
            layers: [
                SoundLayer(kind: .spaceDrone, volume: 0.62, pan: 0.0, tone: 0.44, sortOrder: 0, dspConfig: ChannelDSPConfig(isBypassed: false, spatial: ChannelSpatialConfig(isBypassed: false, azimuth: 0, stereoWidth: 1.65, binauralDecorrelation: 0.72), reverbSend: 0.5)),
                SoundLayer(kind: .tuningForkSet, volume: 0.36, pan: -0.15, tone: 0.54, sortOrder: 1, designParams: SoundDesignParameterSet(param0: 0.45, param1: 0.1, param2: 0.5, param3: 0.4)),
                SoundLayer(kind: .windChimes, volume: 0.22, pan: 0.3, tone: 0.60, sortOrder: 2)
            ],
            reverbConfig: .cathedralHall
        ),
        // 13
        SoundscapeMarketListing(
            id: UUID(uuidString: "A2100001-0000-4000-8000-000000000013")!,
            collectionID: "col_kinetic_rails",
            category: .urban,
            titleZH: "西伯利亚雪夜列车",
            titleEN: "Trans-Siberian Night Express",
            subtitleZH: "四拍铁轨撞击声 + 窗外风雪 + 车厢怀表滴答",
            subtitleEN: "Four-beat rail cadence rolling past steppe wind and sleeper pocketwatch",
            curatorNoteZH: "极具画面感的匀速行进感，适合冲刺处理冗长邮件或整理文档。",
            curatorNoteEN: "Steady locomotive motion propels repetitive administrative sprints without anxiety.",
            moodZH: "行进节奏",
            moodEN: "Locomotive",
            creatorAlias: "Ivan · 铁道旅人",
            popularityScore: 918,
            remixCount: 151,
            publishedAt: daysAgo(2),
            layers: [
                SoundLayer(kind: .steamTrain, volume: 0.68, pan: 0.0, tone: 0.46, sortOrder: 0),
                SoundLayer(kind: .wind, volume: 0.42, pan: -0.35, tone: 0.42, sortOrder: 1),
                SoundLayer(kind: .vintageClock, volume: 0.26, pan: 0.30, tone: 0.50, sortOrder: 2)
            ],
            reverbConfig: .intimateWoodRoom
        ),
        // 14
        SoundscapeMarketListing(
            id: UUID(uuidString: "A2100001-0000-4000-8000-000000000014")!,
            collectionID: "col_kinetic_rails",
            category: .urban,
            titleZH: "维也纳雨后咖啡馆",
            titleEN: "Vienna Rainy Cafe Corner",
            subtitleZH: "轻柔人声共振与瓷杯声 + 窗外骤雨 + 温润木质混响",
            subtitleEN: "Warm espresso bar chatter, porcelain clinks, and street rain outside",
            curatorNoteZH: "不想出门去咖啡馆时的完美替代品，高频齿音经平滑过滤不打断阅读。",
            curatorNoteEN: "Instant coffeehouse presence at home—highs are softened so conversations stay a cosy blur.",
            moodZH: "人文暖意",
            moodEN: "Cafe Muse",
            creatorAlias: "Elena & Co.",
            popularityScore: 896,
            remixCount: 112,
            publishedAt: daysAgo(5),
            layers: [
                SoundLayer(kind: .cafeAmbience, volume: 0.66, pan: 0.05, tone: 0.48, sortOrder: 0, dspConfig: ChannelDSPConfig(isBypassed: false, eq: ChannelEQConfig(isBypassed: false, lowShelfFreqHz: 140, lowShelfGainDB: 1.5, midPeakFreqHz: 2400, midPeakGainDB: -2.5, midPeakQ: 1.2, highShelfFreqHz: 5500, highShelfGainDB: -2.0), reverbSend: 0.24)),
                SoundLayer(kind: .rain, volume: 0.50, pan: -0.25, tone: 0.45, sortOrder: 1),
                SoundLayer(kind: .pinkNoise, volume: 0.28, pan: 0.0, tone: 0.40, sortOrder: 2)
            ],
            reverbConfig: .intimateWoodRoom
        ),
        // 15
        SoundscapeMarketListing(
            id: UUID(uuidString: "A2100001-0000-4000-8000-000000000015")!,
            collectionID: "col_kinetic_rails",
            category: .urban,
            titleZH: "平流层夜间航班",
            titleEN: "Stratosphere Red-Eye Cabin",
            subtitleZH: "万米巡航双涡扇压差幕 + 14Hz Beta 清醒伴随",
            subtitleEN: "Pressurized twin-turbofan hum paired with subtle 14 Hz Beta focus drift",
            curatorNoteZH: "隔离外部嘈杂会议室或城市交通噪点的强力平直频谱屏障。",
            curatorNoteEN: "A wide broadband shield calibrated to mask nearby chatter and street traffic instantly.",
            moodZH: "强效遮蔽",
            moodEN: "Noise Shield",
            creatorAlias: "Captain K.",
            popularityScore: 815,
            remixCount: 58,
            publishedAt: daysAgo(14),
            layers: [
                SoundLayer(kind: .airplaneCabin, volume: 0.72, pan: 0.0, tone: 0.40, sortOrder: 0),
                SoundLayer(kind: .brownNoise, volume: 0.40, pan: 0.0, tone: 0.34, sortOrder: 1),
                SoundLayer(kind: .binauralBeats, volume: 0.24, pan: 0.0, tone: 0.50, sortOrder: 2, binauralCarrierHz: 230, binauralBeatHz: 14.0)
            ],
            reverbConfig: .off
        ),
        // 16
        SoundscapeMarketListing(
            id: UUID(uuidString: "A2100001-0000-4000-8000-000000000016")!,
            collectionID: "col_midnight_desk",
            category: .focus,
            titleZH: "远雷实验室 · 暴雨架构",
            titleEN: "Distant Storm Lab",
            subtitleZH: "重雨幕 + 远处滚雷 + 暖炉安全基准点",
            subtitleEN: "Heavy storm curtain, distant thunder rolls, and hearth anchor",
            curatorNoteZH: "为需要高强情绪张力的创意设计或攻坚任务提供戏剧化却稳定的背景张力。",
            curatorNoteEN: "Dramatic yet unintrusive background energy tailored for creative sprints and late design crits.",
            moodZH: "张力蓄能",
            moodEN: "Charged Flow",
            creatorAlias: "Studio Obsidian",
            popularityScore: 879,
            remixCount: 91,
            publishedAt: daysAgo(9),
            layers: [
                SoundLayer(kind: .rain, volume: 0.72, pan: 0.0, tone: 0.52, sortOrder: 0),
                SoundLayer(kind: .thunder, volume: 0.46, pan: -0.2, tone: 0.34, sortOrder: 1, dspConfig: ChannelDSPConfig(isBypassed: false, reverbSend: 0.36)),
                SoundLayer(kind: .campfire, volume: 0.40, pan: 0.25, tone: 0.45, sortOrder: 2)
            ],
            reverbConfig: .mistyCavern
        )
    ]

    /// 【业务意图】：纯函数过滤与排序声景市场精选清单，支持关键词（中英文名/简介/心情/作者）、合集、分类、音色、收藏态及三重排序。
    /// 【边界条件】：始终稳定排序（同值按发布时间倒序、再按 UUID 稳定兜底），确保界面渲染与单测零抖动。
    /// 【副作用】：纯只读函数。
    public static func filterAndSort(
        listings: [SoundscapeMarketListing] = featuredListings,
        category: SoundscapeMarketCategory = .all,
        collectionID: String? = nil,
        requiredSoundKind: SoundKind? = nil,
        searchQuery: String = "",
        favoritesOnly: Bool = false,
        favoriteIDs: Set<UUID> = [],
        sortOrder: SoundscapeMarketSortOrder = .popular
    ) -> [SoundscapeMarketListing] {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let filtered = listings.filter { item in
            if category != .all && item.category != category {
                return false
            }
            if let collectionID, !collectionID.isEmpty, item.collectionID != collectionID {
                return false
            }
            if favoritesOnly && !favoriteIDs.contains(item.id) {
                return false
            }
            if let requiredSoundKind {
                guard item.layers.contains(where: { $0.kind == requiredSoundKind && !$0.isMuted }) else {
                    return false
                }
            }
            if !trimmed.isEmpty {
                let haystack = [
                    item.titleZH,
                    item.titleEN,
                    item.subtitleZH,
                    item.subtitleEN,
                    item.curatorNoteZH,
                    item.curatorNoteEN,
                    item.moodZH,
                    item.moodEN,
                    item.creatorAlias
                ].joined(separator: " ").lowercased()
                guard haystack.contains(trimmed) else { return false }
            }
            return true
        }

        return filtered.sorted { lhs, rhs in
            switch sortOrder {
            case .popular:
                if lhs.popularityScore != rhs.popularityScore {
                    return lhs.popularityScore > rhs.popularityScore
                }
            case .newest:
                if lhs.publishedAt != rhs.publishedAt {
                    return lhs.publishedAt > rhs.publishedAt
                }
            case .mostRemixed:
                if lhs.remixCount != rhs.remixCount {
                    return lhs.remixCount > rhs.remixCount
                }
            }
            if lhs.publishedAt != rhs.publishedAt {
                return lhs.publishedAt > rhs.publishedAt
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }
}
