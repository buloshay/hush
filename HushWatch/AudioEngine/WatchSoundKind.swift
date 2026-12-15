import Foundation

/// 【职责说明】：watchOS 端本机程序化音频引擎支持的 8 种高辨识度轻量化声源，映射主应用 `SoundKind` 原始键以保持双端配方无缝互通。
/// 【设计模式】：策略键枚举（Watch Voice Catalog Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public enum WatchSoundKind: String, CaseIterable, Codable, Identifiable, Sendable {
    /// 夜雨绵绵
    case rain = "rain"
    /// 深海潮汐
    case oceanWaves = "oceanWaves"
    /// 温暖篝火
    case campfire = "campfire"
    /// 山谷松风
    case wind = "wind"
    /// 柔和粉噪
    case pinkNoise = "pinkNoise"
    /// 醇厚深棕噪
    case brownNoise = "brownNoise"
    /// 青铜颂钵
    case singingBowl = "singingBowl"
    /// 晨林鸟鸣
    case morningBirds = "morningBirds"

    public var id: String { rawValue }

    /// 【业务意图】：将来自 iPhone 端 20 路声源枚举键智能映射为 watchOS 本机可合成的最接近声音通道，保证任何 iPhone 收藏声景都能在手腕独立离线回放。
    /// 【边界条件】：未直接收录的声源（如白噪/火车/时钟/空间长音）按声学频谱近似降维映射到 8 路精选声源。
    /// 【副作用】：纯映射函数。
    public static func mapFromPhoneKey(_ key: String) -> WatchSoundKind {
        if let exact = WatchSoundKind(rawValue: key) {
            return exact
        }
        switch key {
        case "whiteNoise", "cafeAmbience", "nightCrickets":
            return .pinkNoise
        case "thunder", "airplaneCabin", "steamTrain", "heartbeat":
            return .brownNoise
        case "brookStream":
            return .rain
        case "windChimes", "spaceDrone", "binauralBeats":
            return .singingBowl
        default:
            return .pinkNoise
        }
    }

    /// 【业务意图】：返回对应中英文显示名称。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：纯计算。
    public func localizedTitle(isEnglish: Bool) -> String {
        if isEnglish {
            switch self {
            case .rain: return "Night Rain"
            case .oceanWaves: return "Ocean Surf"
            case .campfire: return "Campfire"
            case .wind: return "Alpine Wind"
            case .pinkNoise: return "Pink Noise"
            case .brownNoise: return "Deep Brown"
            case .singingBowl: return "Singing Bowl"
            case .morningBirds: return "Dawn Birds"
            }
        } else {
            switch self {
            case .rain: return "夜雨绵绵"
            case .oceanWaves: return "潮汐海浪"
            case .campfire: return "壁炉炭火"
            case .wind: return "林海微风"
            case .pinkNoise: return "温柔粉噪"
            case .brownNoise: return "深沉棕噪"
            case .singingBowl: return "青铜颂钵"
            case .morningBirds: return "清晨林鸟"
            }
        }
    }

    /// SF Symbol 图标名
    public var symbolName: String {
        switch self {
        case .rain: return "cloud.rain.fill"
        case .oceanWaves: return "water.waves"
        case .campfire: return "flame.fill"
        case .wind: return "wind"
        case .pinkNoise: return "waveform.path.ecg"
        case .brownNoise: return "speaker.wave.2.fill"
        case .singingBowl: return "bell.circle.fill"
        case .morningBirds: return "bird.fill"
        }
    }
}

/// 【职责说明】：watchOS 端内置 6 套原生精选声景目录，支持离线冷启动即刻发声，并与从 iPhone 同步的收藏配方智能去重合并。
/// 【设计模式】：静态目录工厂（Curated Preset Catalog）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum WatchSoundscapeCatalog {
    /// 内置 6 套适合手表小屏速播与陪伴的声景，UUID 前缀与主工程 `BuiltInSoundscapeCatalog` 对齐
    public static let builtInPresets: [WatchSoundscapePresetDTO] = [
        WatchSoundscapePresetDTO(
            id: UUID(uuidString: "00000001-0000-4000-8000-000000000001")!,
            zhName: "深林雨夜",
            enName: "Midnight Forest Rain",
            zhSubtitle: "细雨落叶伴林间夜风",
            enSubtitle: "Steady rain & pine canopy",
            isFavorite: true,
            symbolName: "cloud.rain.fill",
            layers: [
                WatchSoundscapeLayerPreset(soundKindKey: WatchSoundKind.rain.rawValue, volume: 0.72, isEnabled: true),
                WatchSoundscapeLayerPreset(soundKindKey: WatchSoundKind.wind.rawValue, volume: 0.34, isEnabled: true),
                WatchSoundscapeLayerPreset(soundKindKey: WatchSoundKind.brownNoise.rawValue, volume: 0.28, isEnabled: false)
            ]
        ),
        WatchSoundscapePresetDTO(
            id: UUID(uuidString: "00000001-0000-4000-8000-000000000002")!,
            zhName: "海岸日出",
            enName: "Sunrise Cove",
            zhSubtitle: "平缓海浪与早林鸟鸣",
            enSubtitle: "Rolling surf & dawn songbirds",
            isFavorite: true,
            symbolName: "water.waves",
            layers: [
                WatchSoundscapeLayerPreset(soundKindKey: WatchSoundKind.oceanWaves.rawValue, volume: 0.74, isEnabled: true),
                WatchSoundscapeLayerPreset(soundKindKey: WatchSoundKind.morningBirds.rawValue, volume: 0.42, isEnabled: true),
                WatchSoundscapeLayerPreset(soundKindKey: WatchSoundKind.wind.rawValue, volume: 0.25, isEnabled: false)
            ]
        ),
        WatchSoundscapePresetDTO(
            id: UUID(uuidString: "00000001-0000-4000-8000-000000000003")!,
            zhName: "木屋炉火",
            enName: "Hearthside Cabin",
            zhSubtitle: "柴火噼啪隔绝户外风雪",
            enSubtitle: "Crackling embers & cabin warmth",
            isFavorite: false,
            symbolName: "flame.fill",
            layers: [
                WatchSoundscapeLayerPreset(soundKindKey: WatchSoundKind.campfire.rawValue, volume: 0.78, isEnabled: true),
                WatchSoundscapeLayerPreset(soundKindKey: WatchSoundKind.wind.rawValue, volume: 0.30, isEnabled: true),
                WatchSoundscapeLayerPreset(soundKindKey: WatchSoundKind.pinkNoise.rawValue, volume: 0.22, isEnabled: false)
            ]
        ),
        WatchSoundscapePresetDTO(
            id: UUID(uuidString: "00000001-0000-4000-8000-000000000004")!,
            zhName: "禅寺颂钵",
            enName: "Temple Bronze Bowl",
            zhSubtitle: "泛音延绵唤醒深度专注",
            enSubtitle: "Warm bronze resonance & still air",
            isFavorite: false,
            symbolName: "bell.circle.fill",
            layers: [
                WatchSoundscapeLayerPreset(soundKindKey: WatchSoundKind.singingBowl.rawValue, volume: 0.68, isEnabled: true),
                WatchSoundscapeLayerPreset(soundKindKey: WatchSoundKind.pinkNoise.rawValue, volume: 0.26, isEnabled: true)
            ]
        ),
        WatchSoundscapePresetDTO(
            id: UUID(uuidString: "00000001-0000-4000-8000-000000000005")!,
            zhName: "深度棕噪舱",
            enName: "Deep Brown Shield",
            zhSubtitle: "低频声幕屏蔽琐碎干扰",
            enSubtitle: "Velvet low-pass noise blanket",
            isFavorite: false,
            symbolName: "waveform.path.ecg",
            layers: [
                WatchSoundscapeLayerPreset(soundKindKey: WatchSoundKind.brownNoise.rawValue, volume: 0.80, isEnabled: true),
                WatchSoundscapeLayerPreset(soundKindKey: WatchSoundKind.pinkNoise.rawValue, volume: 0.35, isEnabled: true)
            ]
        ),
        WatchSoundscapePresetDTO(
            id: UUID(uuidString: "00000001-0000-4000-8000-000000000006")!,
            zhName: "林间晨光",
            enName: "Morning Meadow",
            zhSubtitle: "微风草梢与稀疏晨啼",
            enSubtitle: "Breeze & meadow dawn chorus",
            isFavorite: false,
            symbolName: "bird.fill",
            layers: [
                WatchSoundscapeLayerPreset(soundKindKey: WatchSoundKind.morningBirds.rawValue, volume: 0.65, isEnabled: true),
                WatchSoundscapeLayerPreset(soundKindKey: WatchSoundKind.wind.rawValue, volume: 0.45, isEnabled: true),
                WatchSoundscapeLayerPreset(soundKindKey: WatchSoundKind.rain.rawValue, volume: 0.22, isEnabled: false)
            ]
        )
    ]

    /// 【业务意图】：将手机同步下来的声景摘要与手表内置 6 套预设融合，收藏与手机自建优先置前且按 `id` 严格去重。
    /// 【边界条件】：手机同步为空时直接返回手表内置目录，确保 100% 离线可用。
    /// 【副作用】：纯组合运算，无持久化修改。
    public static func mergedCatalog(phonePresets: [WatchSoundscapePresetDTO]) -> [WatchSoundscapePresetDTO] {
        var result: [WatchSoundscapePresetDTO] = []
        var seen: Set<UUID> = []

        for item in phonePresets where !seen.contains(item.id) {
            seen.insert(item.id)
            result.append(item)
        }
        for preset in builtInPresets where !seen.contains(preset.id) {
            seen.insert(preset.id)
            result.append(preset)
        }
        return result
    }
}
