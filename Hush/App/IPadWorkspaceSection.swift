import Foundation

/// 【职责说明】：声明 iPad 三栏 `NavigationSplitView` 架构下的一级模块与大屏工具导航目标，覆盖全功能工作区直达。
/// 【设计模式】：导航路由目标枚举（iPad Split Destination Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)。
public enum IPadWorkspaceDestination: String, CaseIterable, Identifiable, Hashable, Sendable {
    /// Tab 1：声景混音台与声景库
    case studio
    /// Tab 2：内容探索中心（声景、睡前故事与多日课程统一浏览）
    case explore
    /// 夜间故事阁：睡前故事与身体扫描放松引导
    case stories
    /// Tab 3：专注番茄钟、呼吸训练与睡眠定时
    case focus
    /// Tab 3：个人统计中心与历史归档
    case profile
    /// iPad 专属：全屏程序化声波频谱画布
    case visualizer
    /// iPad 专属：双栏声景 A/B 对比试听与交叉混合
    case compareAB
    /// 节拍器与读谱节奏训练工作室
    case metronome
    /// 每日混音电台（Hush FM 全天候确定性与手动点台）
    case radio
    /// 声浴与调音疗愈（432/440/528Hz 多阶段共振疗程）
    case soundBath
    /// 声景共创市场（双语策展专题与 HUSH1 口令互传）
    case soundscapeMarket
    /// 专注评分与个人成长中心（四维评分 · 10 阶称号 · 周目标 · 洞察周报）
    case focusGrowth
    /// 四季限定内容特辑（春/夏/秋/冬策展声景与应季成就）
    case seasonal
    /// 全屏仪式感个人年度回顾与四页矢量 PDF 年报
    case yearInReview
    /// 应用内帮助中心（7 大分类 28 篇双语教程）
    case helpCenter
    /// 声音设计工作室（宏参数 + 通道 DSP + 混响）
    case soundDesign
    /// 成就收藏馆（24 枚程序化矢量徽章）
    case achievements
    /// 视觉主题中心（四套完整视觉体系）
    case themeCenter
    /// 全局偏好与隐私备份设置
    case settings
    /// 键盘快捷键与菜单命令速查表
    case shortcuts

    public var id: String { rawValue }

    /// 中文主标题
    public var title: String {
        switch self {
        case .studio: return "声景工作室"
        case .explore: return "内容探索"
        case .stories: return "睡前故事与引导"
        case .focus: return "专注与助眠"
        case .profile: return "统计中心"
        case .visualizer: return "全屏声波可视化"
        case .compareAB: return "A/B 对比试听"
        case .metronome: return "节拍器与节奏"
        case .radio: return "每日混音电台"
        case .soundBath: return "声浴调音疗愈"
        case .soundscapeMarket: return "声景共创市场"
        case .focusGrowth: return "专注评分成长"
        case .seasonal: return "四季声屿特辑"
        case .yearInReview: return "个人年度回顾"
        case .helpCenter: return "帮助中心"
        case .soundDesign: return "声音设计实验室"
        case .achievements: return "成就收藏馆"
        case .themeCenter: return "视觉主题中心"
        case .settings: return "全局设置"
        case .shortcuts: return "快捷键速查"
        }
    }

    /// 语义图标
    public var symbolName: String {
        switch self {
        case .studio: return "slider.horizontal.3"
        case .explore: return "safari.fill"
        case .stories: return "book.closed.fill"
        case .focus: return "timer"
        case .profile: return "chart.bar.xaxis"
        case .visualizer: return "waveform.path.ecg"
        case .compareAB: return "arrow.left.arrow.right.square"
        case .metronome: return "metronome.fill"
        case .radio: return "radio.fill"
        case .soundBath: return "tuningfork"
        case .soundscapeMarket: return "sparkles.rectangle.stack.fill"
        case .focusGrowth: return "chart.line.uptrend.xyaxis.circle.fill"
        case .seasonal: return "leaf.fill"
        case .yearInReview: return "sparkles"
        case .helpCenter: return "questionmark.circle.fill"
        case .soundDesign: return "tuningfork"
        case .achievements: return "seal.fill"
        case .themeCenter: return "paintpalette.fill"
        case .settings: return "gearshape.fill"
        case .shortcuts: return "keyboard"
        }
    }

    /// 菜单短快捷键提示
    public var shortcutHint: String? {
        switch self {
        case .studio: return "⌘1"
        case .explore: return nil
        case .stories: return nil
        case .focus: return "⌘2"
        case .profile: return "⌘3"
        case .visualizer: return "⌘4"
        case .compareAB: return "⌘5"
        case .metronome: return "⌘6"
        case .radio: return "⌘7"
        case .soundBath: return "⌘8"
        case .soundscapeMarket: return "⌘⇧E"
        case .focusGrowth: return "⌘⇧G"
        case .seasonal: return "⌘⇧L"
        case .yearInReview: return "⌘⇧Y"
        case .helpCenter: return "⌘⇧/"
        case .soundDesign: return "⌘⇧D"
        case .achievements: return "⌘⇧A"
        case .themeCenter: return "⌘⇧T"
        case .settings: return "⌘,"
        case .shortcuts: return "⌘/"
        }
    }

    /// 是否归属主核心工作台分组（区别于下方工具栏分组）
    public var isPrimaryGroup: Bool {
        switch self {
        case .studio, .explore, .stories, .focus, .profile, .visualizer, .compareAB, .metronome, .radio, .soundBath, .soundscapeMarket, .focusGrowth, .seasonal, .yearInReview:
            return true
        case .soundDesign, .achievements, .themeCenter, .helpCenter, .settings, .shortcuts:
            return false
        }
    }

    /// 关联的移动端主 Tab（供在 Split View 退回 Compact 窄分屏时平滑衔接高亮页签）
    public var correspondingAppTab: AppTab {
        switch self {
        case .studio, .visualizer, .compareAB, .soundDesign:
            return .studio
        case .explore, .stories, .metronome, .radio, .soundBath, .soundscapeMarket, .seasonal:
            return .explore
        case .focus:
            return .focus
        case .profile, .focusGrowth, .yearInReview, .achievements, .themeCenter, .helpCenter, .settings, .shortcuts:
            return .profile
        }
    }
}

/// 【职责说明】：iPad 中栏快速检索「统计中心」的子面板分类标识。
/// 【设计模式】：二级栏目导航枚举（Profile Column Filter）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum IPadProfileSection: String, CaseIterable, Identifiable, Sendable {
    case allDashboard
    case trendAnalytics
    case soundscapeInsights
    case sessionArchive

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .allDashboard: return "全景仪表盘"
        case .trendAnalytics: return "专注趋势图表"
        case .soundscapeInsights: return "声景偏好洞察"
        case .sessionArchive: return "历史会话档案"
        }
    }

    public var symbolName: String {
        switch self {
        case .allDashboard: return "square.grid.2x2.fill"
        case .trendAnalytics: return "chart.xyaxis.line"
        case .soundscapeInsights: return "waveform.circle.fill"
        case .sessionArchive: return "clock.arrow.circlepath"
        }
    }
}
