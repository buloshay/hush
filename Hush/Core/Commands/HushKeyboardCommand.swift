import SwiftUI

/// 【职责说明】：统一枚举应用内全部键盘快捷键与系统菜单栏可调度动作，消除按钮、Menu Bar 与速查面板之间的定义分叉。
/// 【设计模式】：命令标识枚举（Command Pattern Catalog Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public enum HushAppCommand: String, CaseIterable, Identifiable, Sendable {
    // MARK: - 播放与混音控制台
    case togglePlayback
    case stopPlayback
    case silenceAllLayers
    case volumeUp
    case volumeDown
    case previousSoundscape
    case nextSoundscape

    // MARK: - 专注、睡眠与疗愈节律
    case toggleFocusSession
    case stopFocusSession
    case toggleSleepTimer
    case toggleBreathingStudio
    case openHealingPrograms
    case toggleMetronome
    case metronomeBPMUp
    case metronomeBPMDown

    // MARK: - 工作区导航与大屏扩展工具
    case navigateStudio
    case navigateFocus
    case navigateProfile
    case openVisualizer
    case openSoundscapeCompare
    case openMetronome
    case openDailyRadio
    case openSoundBath
    case exportPDFReport
    case openSoundDesignLab
    case openAchievements
    case openThemeCenter
    case openSoundscapeMarket
    case importSoundscapeShareCode
    case openFocusGrowth
    case openWeeklyInsight
    case openSeasonalShowcase
    case openYearInReview
    case openHelpCenter
    case openSettings
    case showShortcutsCheatSheet

    public var id: String { rawValue }
}

/// 【职责说明】：键盘命令分组分类，便于菜单栏（Menu Bar）分栏组织及速查页面清晰展示。
/// 【设计模式】：分类枚举（Command Category）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum HushCommandCategory: String, CaseIterable, Identifiable, Sendable {
    case playback
    case focusAndWellness
    case workspaceAndAppearance

    public var id: String { rawValue }

    /// 分组中文标题
    public var title: String {
        switch self {
        case .playback:
            return "播放与声景混音"
        case .focusAndWellness:
            return "专注计时与身心节律"
        case .workspaceAndAppearance:
            return "工作区导航与工具"
        }
    }
}

/// 【职责说明】：描述单条命令的菜单展示标题、分类、唯一按键组合与人性化键帽文本，成为 SwiftUI `Commands` 与速查面板的唯一事实来源。
/// 【设计模式】：不可变命令元描述符（Command Metadata Descriptor）。
/// 【设计原则】：遵循单一职责原则(SRP)与干原则(DRY)。
public struct HushCommandDescriptor: Identifiable, Equatable, Sendable {
    public let command: HushAppCommand
    public let category: HushCommandCategory
    public let title: String
    public let subtitle: String
    public let symbolName: String
    /// 标准化键位字符（例如 `" "`、`"."`、`","`、`"1"`）
    public let keyCharacter: String
    /// 标准化修饰键描述集合（如 `["command"]`、`["command", "shift"]`）
    public let modifierTokens: [String]
    /// 面向用户的友好键帽标签（如 `"Space"`、`"⌘1"`、`"⌘⇧M"`）
    public let displayShortcutBadge: String

    public var id: String { command.rawValue }

    /// 用于单测校验全球快捷键无重键碰撞的标准化唯一键签名
    public var shortcutSignature: String {
        let sortedMods = modifierTokens.sorted().joined(separator: "+")
        return "\(sortedMods):\(keyCharacter.lowercased())"
    }
}

/// 【职责说明】：全应用键盘命令单一目录中心，保障菜单栏按钮、页面快捷绑定与快捷键速查页面始终严格一致且无热键冲突。
/// 【设计模式】：目录登记表（Central Command Catalog）。
/// 【设计原则】：遵循单一职责原则(SRP)与确定性验证原则。
public enum HushCommandCatalog: Sendable {
    /// 覆盖全量 22 个核心操作的完整命令清单
    public static let allDescriptors: [HushCommandDescriptor] = [
        // 1. 播放与声景混音
        HushCommandDescriptor(
            command: .togglePlayback,
            category: .playback,
            title: "播放 / 暂停声景",
            subtitle: "控制当前工作室所有激活声层的总输出",
            symbolName: "playpause.fill",
            keyCharacter: " ",
            modifierTokens: ["command"],
            displayShortcutBadge: "⌘ Space"
        ),
        HushCommandDescriptor(
            command: .stopPlayback,
            category: .playback,
            title: "平滑停止播放",
            subtitle: "淡出停止音频引擎并保持声层配方",
            symbolName: "stop.fill",
            keyCharacter: ".",
            modifierTokens: ["command"],
            displayShortcutBadge: "⌘ ."
        ),
        HushCommandDescriptor(
            command: .silenceAllLayers,
            category: .playback,
            title: "一键静音全部声层",
            subtitle: "快速归零所有当前正在发声的独立通道",
            symbolName: "speaker.slash.fill",
            keyCharacter: "m",
            modifierTokens: ["command", "shift"],
            displayShortcutBadge: "⌘⇧M"
        ),
        HushCommandDescriptor(
            command: .volumeUp,
            category: .playback,
            title: "调高主音量",
            subtitle: "主控输出增益上调 8%",
            symbolName: "speaker.wave.3.fill",
            keyCharacter: "=",
            modifierTokens: ["command"],
            displayShortcutBadge: "⌘ +"
        ),
        HushCommandDescriptor(
            command: .volumeDown,
            category: .playback,
            title: "降低主音量",
            subtitle: "主控输出增益下调 8%",
            symbolName: "speaker.wave.1.fill",
            keyCharacter: "-",
            modifierTokens: ["command"],
            displayShortcutBadge: "⌘ -"
        ),
        HushCommandDescriptor(
            command: .previousSoundscape,
            category: .playback,
            title: "上一套声景预设",
            subtitle: "无缝平滑切换至声景库上一套方案",
            symbolName: "chevron.left.circle",
            keyCharacter: "[",
            modifierTokens: ["command"],
            displayShortcutBadge: "⌘ ["
        ),
        HushCommandDescriptor(
            command: .nextSoundscape,
            category: .playback,
            title: "下一套声景预设",
            subtitle: "无缝平滑切换至声景库下一套方案",
            symbolName: "chevron.right.circle",
            keyCharacter: "]",
            modifierTokens: ["command"],
            displayShortcutBadge: "⌘ ]"
        ),

        // 2. 专注计时与身心节律
        HushCommandDescriptor(
            command: .toggleFocusSession,
            category: .focusAndWellness,
            title: "开始 / 暂停专注",
            subtitle: "启动番茄专注计时或暂停正在进行的专注射线",
            symbolName: "timer",
            keyCharacter: "f",
            modifierTokens: ["command", "shift"],
            displayShortcutBadge: "⌘⇧F"
        ),
        HushCommandDescriptor(
            command: .stopFocusSession,
            category: .focusAndWellness,
            title: "结束当前专注",
            subtitle: "提前结束专注或睡眠定时并平稳淡出",
            symbolName: "xmark.octagon",
            keyCharacter: "k",
            modifierTokens: ["command", "shift"],
            displayShortcutBadge: "⌘⇧K"
        ),
        HushCommandDescriptor(
            command: .toggleSleepTimer,
            category: .focusAndWellness,
            title: "开启 / 取消睡眠定时",
            subtitle: "快速按默认时长开启助眠倒计时或取消定时",
            symbolName: "moon.zzz.fill",
            keyCharacter: "s",
            modifierTokens: ["command", "shift"],
            displayShortcutBadge: "⌘⇧S"
        ),
        HushCommandDescriptor(
            command: .toggleBreathingStudio,
            category: .focusAndWellness,
            title: "打开呼吸引导室",
            subtitle: "进入全屏箱式/4-7-8/相干呼吸引导练习",
            symbolName: "wind",
            keyCharacter: "b",
            modifierTokens: ["command", "shift"],
            displayShortcutBadge: "⌘⇧B"
        ),
        HushCommandDescriptor(
            command: .openHealingPrograms,
            category: .focusAndWellness,
            title: "打开声景疗愈计划",
            subtitle: "浏览并开启多日深眠/减压疗愈课程",
            symbolName: "leaf.fill",
            keyCharacter: "p",
            modifierTokens: ["command", "shift"],
            displayShortcutBadge: "⌘⇧P"
        ),
        HushCommandDescriptor(
            command: .toggleMetronome,
            category: .focusAndWellness,
            title: "启动 / 停止节拍器",
            subtitle: "激活程序化节拍总线并支持叠加于任意声景",
            symbolName: "metronome.fill",
            keyCharacter: " ",
            modifierTokens: ["option"],
            displayShortcutBadge: "⌥ Space"
        ),
        HushCommandDescriptor(
            command: .metronomeBPMUp,
            category: .focusAndWellness,
            title: "节拍器 BPM +2",
            subtitle: "快速小幅提高节拍器脉冲速度",
            symbolName: "plus.circle",
            keyCharacter: "]",
            modifierTokens: ["option"],
            displayShortcutBadge: "⌥ ]"
        ),
        HushCommandDescriptor(
            command: .metronomeBPMDown,
            category: .focusAndWellness,
            title: "节拍器 BPM -2",
            subtitle: "快速小幅放缓节拍器脉冲速度",
            symbolName: "minus.circle",
            keyCharacter: "[",
            modifierTokens: ["option"],
            displayShortcutBadge: "⌥ ["
        ),

        // 3. 工作区导航与大屏工具
        HushCommandDescriptor(
            command: .navigateStudio,
            category: .workspaceAndAppearance,
            title: "切换至声景工作室",
            subtitle: "查看混音台网格与声景库",
            symbolName: "slider.horizontal.3",
            keyCharacter: "1",
            modifierTokens: ["command"],
            displayShortcutBadge: "⌘ 1"
        ),
        HushCommandDescriptor(
            command: .navigateFocus,
            category: .workspaceAndAppearance,
            title: "切换至专注计时",
            subtitle: "管理番茄计时、呼吸引导与睡眠定时",
            symbolName: "timer.circle",
            keyCharacter: "2",
            modifierTokens: ["command"],
            displayShortcutBadge: "⌘ 2"
        ),
        HushCommandDescriptor(
            command: .navigateProfile,
            category: .workspaceAndAppearance,
            title: "切换至统计中心",
            subtitle: "查看专注档案、趋势图表与声景洞察",
            symbolName: "chart.bar.xaxis",
            keyCharacter: "3",
            modifierTokens: ["command"],
            displayShortcutBadge: "⌘ 3"
        ),
        HushCommandDescriptor(
            command: .openVisualizer,
            category: .workspaceAndAppearance,
            title: "全屏声波频谱可视化",
            subtitle: "iPad 专属沉浸式实时频谱/声波律动画布",
            symbolName: "waveform.path.ecg",
            keyCharacter: "4",
            modifierTokens: ["command"],
            displayShortcutBadge: "⌘ 4"
        ),
        HushCommandDescriptor(
            command: .openSoundscapeCompare,
            category: .workspaceAndAppearance,
            title: "双栏声景 A/B 对比试听",
            subtitle: "支持拖拽对比两套声景并实时交叉混合",
            symbolName: "arrow.left.arrow.right.square",
            keyCharacter: "5",
            modifierTokens: ["command"],
            displayShortcutBadge: "⌘ 5"
        ),
        HushCommandDescriptor(
            command: .openMetronome,
            category: .workspaceAndAppearance,
            title: "打开节拍器与节奏训练",
            subtitle: "启动多音色程序化节拍器与读谱评分工作室",
            symbolName: "metronome.fill",
            keyCharacter: "6",
            modifierTokens: ["command"],
            displayShortcutBadge: "⌘ 6"
        ),
        HushCommandDescriptor(
            command: .openDailyRadio,
            category: .workspaceAndAppearance,
            title: "打开每日混音电台",
            subtitle: "收听当日确定性 24h 电台或调配心情专属台标",
            symbolName: "radio.fill",
            keyCharacter: "7",
            modifierTokens: ["command"],
            displayShortcutBadge: "⌘ 7"
        ),
        HushCommandDescriptor(
            command: .openSoundBath,
            category: .workspaceAndAppearance,
            title: "打开声浴与调音疗愈",
            subtitle: "开启 432/440/528Hz 调音叉与多阶段铜钵声浴",
            symbolName: "tuningfork",
            keyCharacter: "8",
            modifierTokens: ["command"],
            displayShortcutBadge: "⌘ 8"
        ),
        HushCommandDescriptor(
            command: .exportPDFReport,
            category: .workspaceAndAppearance,
            title: "生成 PDF 专注周报/月报",
            subtitle: "手写矢量导出三页图文专注报告与成就档案",
            symbolName: "doc.richtext.fill",
            keyCharacter: "r",
            modifierTokens: ["command", "shift"],
            displayShortcutBadge: "⌘⇧R"
        ),
        HushCommandDescriptor(
            command: .openSoundDesignLab,
            category: .workspaceAndAppearance,
            title: "打开声音设计工作室",
            subtitle: "精调合成宏参数、参量 EQ 与 Schroeder 混响",
            symbolName: "tuningfork",
            keyCharacter: "d",
            modifierTokens: ["command", "shift"],
            displayShortcutBadge: "⌘⇧D"
        ),
        HushCommandDescriptor(
            command: .openAchievements,
            category: .workspaceAndAppearance,
            title: "打开成就收藏馆",
            subtitle: "检视 24 枚程序化矢量印记解锁进度",
            symbolName: "seal.fill",
            keyCharacter: "a",
            modifierTokens: ["command", "shift"],
            displayShortcutBadge: "⌘⇧A"
        ),
        HushCommandDescriptor(
            command: .openThemeCenter,
            category: .workspaceAndAppearance,
            title: "打开视觉主题中心",
            subtitle: "瞬切夜幕/晨雾/苔原/水墨四套全链路视觉系统",
            symbolName: "paintpalette.fill",
            keyCharacter: "t",
            modifierTokens: ["command", "shift"],
            displayShortcutBadge: "⌘⇧T"
        ),
        HushCommandDescriptor(
            command: .openSoundscapeMarket,
            category: .workspaceAndAppearance,
            title: "打开声景共创市场",
            subtitle: "浏览策展声景配方合集、实时试听、Remix 署名与一键收藏导入",
            symbolName: "sparkles.rectangle.stack.fill",
            keyCharacter: "e",
            modifierTokens: ["command", "shift"],
            displayShortcutBadge: "⌘⇧E"
        ),
        HushCommandDescriptor(
            command: .importSoundscapeShareCode,
            category: .workspaceAndAppearance,
            title: "粘贴口令导入声景",
            subtitle: "识别 HUSH1- 分享码并校验 CRC-32 后无损恢复或合并声层",
            symbolName: "barcode.viewfinder",
            keyCharacter: "i",
            modifierTokens: ["command", "shift"],
            displayShortcutBadge: "⌘⇧I"
        ),
        HushCommandDescriptor(
            command: .openFocusGrowth,
            category: .workspaceAndAppearance,
            title: "打开专注评分与成长中心",
            subtitle: "查看 0~100 四维评分仪表、Lv.1–Lv.10 成长称号与每周目标",
            symbolName: "chart.line.uptrend.xyaxis.circle.fill",
            keyCharacter: "g",
            modifierTokens: ["command", "shift"],
            displayShortcutBadge: "⌘⇧G"
        ),
        HushCommandDescriptor(
            command: .openWeeklyInsight,
            category: .workspaceAndAppearance,
            title: "查看个人洞察周报",
            subtitle: "由确定性规则生成本周量化亮点、趋势解读与下周改善建议",
            symbolName: "text.badge.star",
            keyCharacter: "w",
            modifierTokens: ["command", "shift"],
            displayShortcutBadge: "⌘⇧W"
        ),
        HushCommandDescriptor(
            command: .openSeasonalShowcase,
            category: .workspaceAndAppearance,
            title: "打开四季声屿特辑",
            subtitle: "查看今日应季推荐、四时限定声景合集与应季成就",
            symbolName: "leaf.fill",
            keyCharacter: "l",
            modifierTokens: ["command", "shift"],
            displayShortcutBadge: "⌘⇧L"
        ),
        HushCommandDescriptor(
            command: .openYearInReview,
            category: .workspaceAndAppearance,
            title: "开启个人年度回顾",
            subtitle: "重温全年 12 个月专注节律、年度关键词与四页 PDF 年报",
            symbolName: "sparkles",
            keyCharacter: "y",
            modifierTokens: ["command", "shift"],
            displayShortcutBadge: "⌘⇧Y"
        ),
        HushCommandDescriptor(
            command: .openHelpCenter,
            category: .workspaceAndAppearance,
            title: "打开应用内帮助中心",
            subtitle: "搜索 7 大分类 28 篇双语教程与邮件支持入口",
            symbolName: "questionmark.circle.fill",
            keyCharacter: "/",
            modifierTokens: ["command", "shift"],
            displayShortcutBadge: "⌘⇧/"
        ),
        HushCommandDescriptor(
            command: .openSettings,
            category: .workspaceAndAppearance,
            title: "打开全局设置",
            subtitle: "调整触觉反馈、默认声景与隐私备份",
            symbolName: "gearshape.fill",
            keyCharacter: ",",
            modifierTokens: ["command"],
            displayShortcutBadge: "⌘ ,"
        ),
        HushCommandDescriptor(
            command: .showShortcutsCheatSheet,
            category: .workspaceAndAppearance,
            title: "键盘快捷键速查",
            subtitle: "查阅全套 iPad 外接键盘快捷键并快速试运行",
            symbolName: "keyboard",
            keyCharacter: "/",
            modifierTokens: ["command"],
            displayShortcutBadge: "⌘ /"
        )
    ]

    /// 【业务意图】：按分类返回顺序稳定的命令列表。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：纯筛选映射。
    public static func descriptors(in category: HushCommandCategory) -> [HushCommandDescriptor] {
        allDescriptors.filter { $0.category == category }
    }

    /// 【业务意图】：快速检索单个命令元数据。
    /// 【边界条件】：覆盖全部枚举成员，不存在时降级返回首项元数据而不崩溃。
    /// 【副作用】：纯查找。
    public static func descriptor(for command: HushAppCommand) -> HushCommandDescriptor {
        allDescriptors.first(where: { $0.command == command }) ?? allDescriptors[0]
    }
}
