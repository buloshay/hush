import Foundation

/// 【职责说明】：分享海报视觉风格枚举（与官方 4 套视觉主题一一对齐：夜幕声屿 / 晨雾微光 / 苔原森林 / 水墨留白）。
/// 【设计模式】：视觉主题策略枚举（Poster Style Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public enum SharePosterStyle: String, CaseIterable, Identifiable, Sendable {
    /// 夜幕声屿（玄武岩与暖琥珀）
    case nocturnalAtelier
    /// 晨雾微光（浅色暖灰宣纸）
    case dawnMist
    /// 苔原森林（暗绿地衣与生物荧光）
    case tundralMoss
    /// 水墨留白（黑灰宣纸与朱砂印章）
    case inkWash

    /// 兼容第 10 步旧版别名的静态快捷入口
    public static let nocturnalBasalt: SharePosterStyle = .nocturnalAtelier
    public static let mistyFjord: SharePosterStyle = .dawnMist
    public static let warmInstrument: SharePosterStyle = .tundralMoss

    public var id: String { rawValue }

    /// 【业务意图】：映射到对应的完整 `HushTheme` 令牌包。
    /// 【边界条件】：覆盖全量枚举项。
    /// 【副作用】：纯只读。
    public var theme: HushTheme {
        switch self {
        case .nocturnalAtelier: return .nocturnalAtelier
        case .dawnMist: return .dawnMist
        case .tundralMoss: return .tundralMoss
        case .inkWash: return .inkWash
        }
    }

    /// 【业务意图】：由当前应用 `HushThemeID` 自动推导出默认分享风格。
    /// 【边界条件】：严格一对一匹配。
    /// 【副作用】：纯只读。
    public static func from(themeID: HushThemeID) -> SharePosterStyle {
        switch themeID {
        case .nocturnalAtelier: return .nocturnalAtelier
        case .dawnMist: return .dawnMist
        case .tundralMoss: return .tundralMoss
        case .inkWash: return .inkWash
        }
    }

    /// 【业务意图】：提供中文风格标签。
    /// 【边界条件】：覆盖全部分支。
    /// 【副作用】：纯只读。
    public var displayName: String {
        theme.name
    }

    /// 海报背景主色调（由主题标识自动推算十六进制）
    public var backgroundHex: UInt32 {
        switch self {
        case .nocturnalAtelier: return 0x0B0E11
        case .dawnMist: return 0xFAF8F3
        case .tundralMoss: return 0x0A110E
        case .inkWash: return 0xFBF9F5
        }
    }

    /// 海报主强调高光色
    public var accentHex: UInt32 {
        switch self {
        case .nocturnalAtelier: return 0xE8A85A
        case .dawnMist: return 0x9C5312
        case .tundralMoss: return 0x7EE09B
        case .inkWash: return 0xB52F24
        }
    }
}

/// 【职责说明】：承载声景海报卡片展示所需的声层构成铭牌项。
/// 【设计模式】：展示层值对象（Layer Badge DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct ShareCardLayerItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let kind: SoundKind
    public let displayName: String
    public let volumePercent: Int

    public init(kind: SoundKind, displayName: String, volumePercent: Int) {
        self.id = kind.rawValue
        self.kind = kind
        self.displayName = displayName
        self.volumePercent = min(max(0, volumePercent), 100)
    }
}

/// 【职责说明】：封装声景品牌海报分享卡所需的全量数据载荷（名称、声层配方、混响标识、可选个人统计）。
/// 【设计模式】：不可变视图数据契约（Poster View Data DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与可测试性原则。
public struct SoundscapeShareCardData: Equatable, Sendable {
    public let soundscapeID: UUID
    public let title: String
    public let subtitle: String
    public let isBuiltIn: Bool
    public let layers: [ShareCardLayerItem]
    public let reverbName: String?
    public let includePersonalStats: Bool
    public let streakDays: Int
    public let totalFocusText: String
    public let createdAtText: String

    public init(
        soundscapeID: UUID,
        title: String,
        subtitle: String,
        isBuiltIn: Bool,
        layers: [ShareCardLayerItem],
        reverbName: String?,
        includePersonalStats: Bool,
        streakDays: Int,
        totalFocusText: String,
        createdAtText: String
    ) {
        self.soundscapeID = soundscapeID
        self.title = title
        self.subtitle = subtitle
        self.isBuiltIn = isBuiltIn
        self.layers = layers
        self.reverbName = reverbName
        self.includePersonalStats = includePersonalStats
        self.streakDays = max(0, streakDays)
        self.totalFocusText = totalFocusText
        self.createdAtText = createdAtText
    }
}

/// 【职责说明】：封装专注完成庆祝海报卡所需的全量数据载荷。
/// 【设计模式】：不可变视图数据契约（Completion Poster DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct FocusCompletionShareCardData: Equatable, Sendable {
    public let durationText: String
    public let completionPercentage: Int
    public let soundscapeName: String
    public let streakDays: Int
    public let completedAtText: String

    public init(
        durationText: String,
        completionPercentage: Int,
        soundscapeName: String,
        streakDays: Int,
        completedAtText: String
    ) {
        self.durationText = durationText
        self.completionPercentage = min(max(0, completionPercentage), 100)
        self.soundscapeName = soundscapeName
        self.streakDays = max(0, streakDays)
        self.completedAtText = completedAtText
    }
}

/// 【职责说明】：纯确定性分享卡数据源组装器，负责声层过滤排序、混响标签匹配与统计快照格式化。
/// 【设计模式】：无状态建造器（Stateless Data Builder）。
/// 【设计原则】：遵循单一职责原则(SRP)与单元测试纯函数隔离原则。
public enum ShareCardDataBuilder: Sendable {
    /// 【业务意图】：把任意内置或自定义声景转换为标准海报渲染数据集。
    /// 【边界条件】：自动过滤已静音与零音量声层，并按音量降序排列（上限展示前 6 路最核心声源以免卡片溢出）。
    /// 【副作用】：纯值计算，无副作用。
    public static func buildSoundscapeCardData(
        soundscape: Soundscape,
        overview: ProfileStatisticsOverview?,
        includePersonalStats: Bool,
        now: Date = Date()
    ) -> SoundscapeShareCardData {
        let activeLayers = soundscape.layers
            .filter { !$0.isMuted && $0.volume > 0.001 }
            .sorted { lhs, rhs in
                if abs(lhs.volume - rhs.volume) > 0.001 {
                    return lhs.volume > rhs.volume
                }
                return lhs.sortOrder < rhs.sortOrder
            }
            .prefix(6)
            .map { layer in
                let label = layer.customSoundName?.isEmpty == false
                    ? (layer.customSoundName ?? layer.kind.displayName)
                    : layer.kind.displayName
                return ShareCardLayerItem(
                    kind: layer.kind,
                    displayName: label,
                    volumePercent: Int((layer.volume * 100).rounded())
                )
            }

        let reverb = soundscape.resolvedReverbConfig
        let reverbName: String? = reverb.isEnabled
            ? "空间混响 · 湿声 \(Int((reverb.wetMix * 100).rounded()))%"
            : nil

        let totalFocusText = ProfileAnalyticsService.formatDuration(
            seconds: overview?.totalFocusSeconds ?? 0
        )

        return SoundscapeShareCardData(
            soundscapeID: soundscape.id,
            title: soundscape.name,
            subtitle: soundscape.subtitle,
            isBuiltIn: soundscape.isBuiltIn,
            layers: Array(activeLayers),
            reverbName: reverbName,
            includePersonalStats: includePersonalStats,
            streakDays: overview?.currentStreakDays ?? 0,
            totalFocusText: totalFocusText,
            createdAtText: now.formatted(.dateTime.year().month(.twoDigits).day(.twoDigits))
        )
    }

    /// 【业务意图】：把专注完成摘要与连胜数据转换为专注分享海报数据集。
    /// 【边界条件】：自动保底 `streakDays >= 0` 与合法日期格式。
    /// 【副作用】：纯值计算，无副作用。
    public static func buildFocusCompletionCardData(
        summary: FocusCompletionSummary,
        streakDays: Int
    ) -> FocusCompletionShareCardData {
        FocusCompletionShareCardData(
            durationText: summary.formattedDurationText,
            completionPercentage: summary.completionPercentage,
            soundscapeName: summary.soundscapeName,
            streakDays: streakDays,
            completedAtText: summary.completedAt.formatted(.dateTime.year().month(.twoDigits).day(.twoDigits).hour().minute())
        )
    }
}
