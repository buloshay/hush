import Foundation

/// 【职责说明】：声明应用内帮助中心的七大文章分类枚举（快速上手 / 声景与混音 / 专注与睡眠 / 音乐创作 / 数据与备份 / 订阅与内购 / 多设备），附双语标题与语义图标。
/// 【设计模式】：强类型分类枚举（Help Category Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public enum HelpCategory: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case gettingStarted
    case soundscapeMixing
    case focusAndSleep
    case musicAndRhythm
    case dataAndBackup
    case subscriptionAndIAP
    case multiDevice

    public var id: String { rawValue }

    /// 双语分类名称
    public func displayTitle(isEnglish: Bool) -> String {
        switch self {
        case .gettingStarted: return isEnglish ? "Quick Start" : "快速上手"
        case .soundscapeMixing: return isEnglish ? "Soundscape & Mix" : "声景与混音"
        case .focusAndSleep: return isEnglish ? "Focus & Sleep" : "专注与睡眠"
        case .musicAndRhythm: return isEnglish ? "Music & Healing" : "音乐创作"
        case .dataAndBackup: return isEnglish ? "Data & Backup" : "数据与备份"
        case .subscriptionAndIAP: return isEnglish ? "Plans & Purchases" : "订阅与内购"
        case .multiDevice: return isEnglish ? "Multi-Device" : "多设备协同"
        }
    }

    /// 语义图标
    public var symbolName: String {
        switch self {
        case .gettingStarted: return "sparkles"
        case .soundscapeMixing: return "slider.horizontal.3"
        case .focusAndSleep: return "moon.stars.fill"
        case .musicAndRhythm: return "metronome.fill"
        case .dataAndBackup: return "externaldrive.fill.badge.checkmark"
        case .subscriptionAndIAP: return "seal.fill"
        case .multiDevice: return "ipad.and.iphone"
        }
    }
}

/// 【职责说明】：声明每篇帮助教程配属的程序化矢量示意图类型（全手写 `Canvas` 绘制，零外部静态位图依赖）。
/// 【设计模式】：矢量图形规格枚举（Procedural Diagram Kind Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与四主题视觉适配原则。
public enum HelpDiagramKind: String, CaseIterable, Codable, Hashable, Sendable {
    case layerMixerTopology
    case themeMorphologyMatrix
    case bilingualPipeline
    case keyboardMapLayout
    case dspSignalChain
    case shareCodeEnvelope
    case focusScoreFourAxes
    case yearInReviewTimeline
    case seasonalWheel
    case backupArchiveFlow
    case multiDeviceMesh
}

/// 【职责说明】：定义应用内各功能模块错误提示、空状态或问号按钮的强类型帮助文章锚点路由。
/// 【设计模式】：强类型深度路由锚点（Contextual Help Anchor Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与编译期全枚举覆盖检查。
public enum HelpTopicAnchor: String, CaseIterable, Hashable, Sendable {
    case generalOverview
    case studioMixing
    case shareCodeImportError
    case soundscapeMarket
    case focusScoreGrowth
    case yearInReview
    case seasonalShowcase
    case backupAndRestore
    case subscriptionTroubleshooting
    case metronomeAndSoundBath
    case multiDeviceSync

    /// 映射到帮助包内精确存在的目标文章 ID
    public var targetArticleID: String {
        switch self {
        case .generalOverview: return "help_start_first_mix"
        case .studioMixing: return "help_mix_spatial_dsp"
        case .shareCodeImportError: return "help_mix_share_code_protocol"
        case .soundscapeMarket: return "help_mix_remix_attribution"
        case .focusScoreGrowth: return "help_focus_score_growth"
        case .yearInReview: return "help_focus_year_in_review"
        case .seasonalShowcase: return "help_focus_seasonal_pack"
        case .backupAndRestore: return "help_data_backup_format"
        case .subscriptionTroubleshooting: return "help_iap_storekit_sandbox"
        case .metronomeAndSoundBath: return "help_music_metronome_rhythm"
        case .multiDeviceSync: return "help_multi_ipad_split_drag"
        }
    }
}

/// 【职责说明】：描述单篇帮助文章中的一节分步正文（含小标题、正文说明及可选实操锦囊）。
/// 【设计模式】：不可变章节值对象（Article Section DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct HelpArticleSection: Codable, Equatable, Hashable, Sendable {
    public let heading: LocalizedStringPair
    public let body: LocalizedStringPair
    public let tip: LocalizedStringPair?
}

/// 【职责说明】：帮助中心结构化双语图文教程实体模型（数据驱动 JSON 加载）。
/// 【设计模式】：不可变领域文章 DTO（Help Article DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public struct HelpArticleItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let category: HelpCategory
    public let title: LocalizedStringPair
    public let summary: LocalizedStringPair
    public let diagramKind: HelpDiagramKind
    public let keywords: [String]
    public let relatedArticleIDs: [String]
    public let sections: [HelpArticleSection]
}

public extension Notification.Name {
    /// 跨模块唤醒帮助中心并定位到指定 `HelpTopicAnchor.rawValue` 对应教学文章的轻量路由通知。
    static let hushOpenContextualHelpTopic = Notification.Name("com.hush.openContextualHelpTopic")
}
