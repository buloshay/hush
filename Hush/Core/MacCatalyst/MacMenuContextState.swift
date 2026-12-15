import Foundation
import Observation

/// 【职责说明】：描述 macOS 原生菜单栏中除 22 项核心键盘指令外的桌面专属级联动作（切声景、切声层、换主题、切语言、开新窗口、导入导出与帮助指引）。
/// 【设计模式】：扩展命令载荷枚举（Extended Mac Menu Action ADT）。
/// 【设计原则】：遵循开闭原则(OCP)与并发安全(`Sendable`)，零破坏既有 `HushAppCommand` 22 项快捷键契约。
public enum MacMenuAction: Equatable, Hashable, Sendable {
    case selectSoundscape(UUID)
    case toggleLayer(SoundKind)
    case selectTheme(HushThemeID)
    case selectLanguage(HushAppLanguage)
    case openNewWorkspaceWindow(IPadWorkspaceDestination)
    case exportAudioMix
    case exportBackupArchive
    case importBackupArchive
    case exportCSVHistory
    case openExplore
    case openStories
    case openUserGuide
    case openPrivacyPolicy
}

/// 【职责说明】：纯值语义的菜单栏上下文快照，集中反映当前播放态、音量边界、专注/睡眠运行态、选定主题/语言及声层列表，供动态更新菜单禁用态、标题与勾选态。
/// 【设计模式】：不可变上下文快照（Menu Context Snapshot DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与纯函数可测性原则。
public struct MacMenuContextSnapshot: Equatable, Sendable {
    public struct SoundscapeSummary: Identifiable, Equatable, Hashable, Sendable {
        public let id: UUID
        public let title: String

        public init(id: UUID, title: String) {
            self.id = id
            self.title = title
        }
    }

    public struct LayerSummary: Identifiable, Equatable, Hashable, Sendable {
        public let kind: SoundKind
        public let title: String
        public let isActive: Bool
        public let volumePercent: Int

        public var id: SoundKind { kind }

        public init(kind: SoundKind, title: String, isActive: Bool, volumePercent: Int) {
            self.kind = kind
            self.title = title
            self.isActive = isActive
            self.volumePercent = volumePercent
        }
    }

    public let isPlaying: Bool
    public let masterVolume: Double
    public let activeSoundscapeID: UUID?
    public let activeSoundscapeName: String
    public let availableSoundscapes: [SoundscapeSummary]
    public let layers: [LayerSummary]
    public let isFocusActive: Bool
    public let isFocusPaused: Bool
    public let isSleepTimerRunning: Bool
    public let currentThemeID: HushThemeID
    public let currentLanguage: HushAppLanguage
    public let activeDestination: IPadWorkspaceDestination
    public let hasRecordedSessions: Bool

    public static let idleDefault = MacMenuContextSnapshot(
        isPlaying: false,
        masterVolume: 0.85,
        activeSoundscapeID: BuiltInSoundscapeCatalog.defaultPresetID,
        activeSoundscapeName: "深林雨夜",
        availableSoundscapes: [],
        layers: [],
        isFocusActive: false,
        isFocusPaused: false,
        isSleepTimerRunning: false,
        currentThemeID: .nocturnalAtelier,
        currentLanguage: .zhHans,
        activeDestination: .studio,
        hasRecordedSessions: false
    )

    public init(
        isPlaying: Bool,
        masterVolume: Double,
        activeSoundscapeID: UUID?,
        activeSoundscapeName: String,
        availableSoundscapes: [SoundscapeSummary],
        layers: [LayerSummary],
        isFocusActive: Bool,
        isFocusPaused: Bool,
        isSleepTimerRunning: Bool,
        currentThemeID: HushThemeID,
        currentLanguage: HushAppLanguage,
        activeDestination: IPadWorkspaceDestination,
        hasRecordedSessions: Bool
    ) {
        self.isPlaying = isPlaying
        self.masterVolume = masterVolume
        self.activeSoundscapeID = activeSoundscapeID
        self.activeSoundscapeName = activeSoundscapeName
        self.availableSoundscapes = availableSoundscapes
        self.layers = layers
        self.isFocusActive = isFocusActive
        self.isFocusPaused = isFocusPaused
        self.isSleepTimerRunning = isSleepTimerRunning
        self.currentThemeID = currentThemeID
        self.currentLanguage = currentLanguage
        self.activeDestination = activeDestination
        self.hasRecordedSessions = hasRecordedSessions
    }

    /// 活跃（未静音）声层数
    public var activeLayerCount: Int {
        layers.filter(\.isActive).count
    }

    /// 主音量是否还可以调高
    public var canIncreaseVolume: Bool {
        masterVolume < 0.99
    }

    /// 主音量是否还可以降低
    public var canDecreaseVolume: Bool {
        masterVolume > 0.01
    }

    /// 是否存在任一正在进行的专注或伴眠计时会话
    public var hasAnyRunningTimer: Bool {
        isFocusActive || isSleepTimerRunning
    }
}

/// 【职责说明】：描述 macOS 原生菜单条中 8 大顶层菜单栏分组标识，与 `NSMenu` 完整映射树一一对应。
/// 【设计模式】：菜单树分类枚举（macOS 8-Menu Section Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum MacMenuBarCategory: String, CaseIterable, Identifiable, Sendable {
    case app
    case file
    case edit
    case view
    case session
    case soundscape
    case window
    case help

    public var id: String { rawValue }

    /// 【业务意图】：提供各顶层菜单在当前界面语言下的展示标题。
    /// 【边界条件】：全分支覆盖。
    /// 【副作用】：纯只读。
    public func localizedTitle(language: HushAppLanguage) -> String {
        let isEn = language.effectiveLanguage() == .en
        switch self {
        case .app: return isEn ? "Hush" : "Hush · 声屿"
        case .file: return isEn ? "File" : "文件"
        case .edit: return isEn ? "Edit" : "编辑"
        case .view: return isEn ? "View" : "视图"
        case .session: return isEn ? "Session" : "专注与疗愈"
        case .soundscape: return isEn ? "Soundscape" : "声景"
        case .window: return isEn ? "Window" : "窗口"
        case .help: return isEn ? "Help" : "帮助"
        }
    }
}

/// 【职责说明】：菜单树中单条菜单项的可验证状态描述（标题、启用态、勾选态与可选子菜单），用于 UI 构建校验及纯函数测试。
/// 【设计模式】：不可变菜单结构描述符（Menu Node DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与 `Sendable`。
public struct MacMenuItemDescriptor: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let isEnabled: Bool
    public let isChecked: Bool
    public let shortcutBadge: String?
    public let children: [MacMenuItemDescriptor]

    public init(
        id: String,
        title: String,
        isEnabled: Bool = true,
        isChecked: Bool = false,
        shortcutBadge: String? = nil,
        children: [MacMenuItemDescriptor] = []
    ) {
        self.id = id
        self.title = title
        self.isEnabled = isEnabled
        self.isChecked = isChecked
        self.shortcutBadge = shortcutBadge
        self.children = children
    }
}

/// 【职责说明】：完整的一级菜单栏分组节点，对应苹果人机指南的 8 栏顶层菜单。
/// 【设计模式】：不可变菜单区段 DTO。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct MacMenuBarSection: Identifiable, Equatable, Sendable {
    public let category: MacMenuBarCategory
    public let title: String
    public let items: [MacMenuItemDescriptor]

    public var id: MacMenuBarCategory { category }

    public init(category: MacMenuBarCategory, title: String, items: [MacMenuItemDescriptor]) {
        self.category = category
        self.title = title
        self.items = items
    }
}

/// 【职责说明】：无状态构建器，根据实时 `MacMenuContextSnapshot` 推导完整 8 栏 macOS 菜单树（含动态启用态、勾选态与声景/声层/主题级联子菜单）。
/// 【设计模式】：纯函数构建器（Stateless Menu Tree Builder）。
/// 【设计原则】：遵循单一职责原则(SRP)与零 AppKit 耦合可单测原则。
public enum MacMenuTreeBuilder: Sendable {
    /// 【业务意图】：构建覆盖 App / File / Edit / View / Session / Soundscape / Window / Help 的完整 8 栏原生菜单模型。
    /// 【边界条件】：所有状态均只从入参快照派生；菜单项启用与勾选随上下文动态更新。
    /// 【副作用】：纯计算，无副作用。
    public static func buildTree(from snapshot: MacMenuContextSnapshot) -> [MacMenuBarSection] {
        let lang = snapshot.currentLanguage
        let isEn = lang.effectiveLanguage() == .en

        let appItems: [MacMenuItemDescriptor] = [
            MacMenuItemDescriptor(id: "app.about", title: isEn ? "About Hush" : "关于 Hush · 声屿"),
            MacMenuItemDescriptor(id: "app.settings", title: isEn ? "Preferences..." : "偏好设置…", shortcutBadge: "⌘,"),
            MacMenuItemDescriptor(id: "app.shortcuts", title: isEn ? "Keyboard Shortcuts" : "快捷键速查", shortcutBadge: "⌘/")
        ]

        let fileItems: [MacMenuItemDescriptor] = [
            MacMenuItemDescriptor(id: "file.newWindow", title: isEn ? "New Workspace Window" : "新建声景工作区窗口", shortcutBadge: "⌘N"),
            MacMenuItemDescriptor(
                id: "file.exportMix",
                title: isEn ? "Export Audio Mix..." : "离线渲染导出音频…",
                isEnabled: snapshot.activeLayerCount > 0 || !snapshot.availableSoundscapes.isEmpty,
                shortcutBadge: "⌘E"
            ),
            MacMenuItemDescriptor(id: "file.exportBackup", title: isEn ? "Export Full Backup (.hushbackup)..." : "导出全量备份 (.hushbackup)…", shortcutBadge: "⌘⌥E"),
            MacMenuItemDescriptor(id: "file.importBackup", title: isEn ? "Import & Restore Backup..." : "导入并恢复备份档案…", shortcutBadge: "⌘I"),
            MacMenuItemDescriptor(
                id: "file.exportCSV",
                title: isEn ? "Export History to CSV..." : "导出历史记录为 CSV…",
                isEnabled: snapshot.hasRecordedSessions,
                shortcutBadge: "⌘⌥C"
            ),
            MacMenuItemDescriptor(
                id: "file.exportPDF",
                title: isEn ? "Export PDF Focus Report..." : "生成 PDF 专注总结报告…",
                shortcutBadge: "⌘⇧R"
            )
        ]

        let editItems: [MacMenuItemDescriptor] = [
            MacMenuItemDescriptor(
                id: "edit.silenceAll",
                title: isEn ? "Silence All Active Layers" : "静音全部声层",
                isEnabled: snapshot.activeLayerCount > 0,
                shortcutBadge: "⌘⇧M"
            )
        ]

        let themeChildren = HushThemeID.allCases.map { themeID in
            MacMenuItemDescriptor(
                id: "view.theme.\(themeID.rawValue)",
                title: HushBilingualContentCatalog.themeDisplayName(themeID, language: lang),
                isChecked: snapshot.currentThemeID == themeID
            )
        }

        let languageChildren = HushAppLanguage.allCases.map { appLang in
            MacMenuItemDescriptor(
                id: "view.language.\(appLang.rawValue)",
                title: appLang.displayTitle(in: lang),
                isChecked: snapshot.currentLanguage == appLang
            )
        }

        let viewItems: [MacMenuItemDescriptor] = [
            MacMenuItemDescriptor(id: "view.studio", title: isEn ? "Soundscape Studio" : "声景工作室", isChecked: snapshot.activeDestination == .studio, shortcutBadge: "⌘1"),
            MacMenuItemDescriptor(id: "view.explore", title: isEn ? "Explore Sanctuary" : "探索声景与故事", isChecked: snapshot.activeDestination == .explore),
            MacMenuItemDescriptor(id: "view.stories", title: isEn ? "Bedtime Stories & Guides" : "睡前故事与放松引导", isChecked: snapshot.activeDestination == .stories),
            MacMenuItemDescriptor(id: "view.focus", title: isEn ? "Focus & Slumber" : "专注与助眠", isChecked: snapshot.activeDestination == .focus, shortcutBadge: "⌘2"),
            MacMenuItemDescriptor(id: "view.profile", title: isEn ? "Statistics & Profile" : "统计与个人档案", isChecked: snapshot.activeDestination == .profile, shortcutBadge: "⌘3"),
            MacMenuItemDescriptor(id: "view.visualizer", title: isEn ? "Full-Screen Visualizer" : "全屏声波可视化", isChecked: snapshot.activeDestination == .visualizer, shortcutBadge: "⌘4"),
            MacMenuItemDescriptor(id: "view.compareAB", title: isEn ? "A/B Mix Compare" : "A/B 对比试听", isChecked: snapshot.activeDestination == .compareAB, shortcutBadge: "⌘5"),
            MacMenuItemDescriptor(id: "view.metronome", title: isEn ? "Metronome & Rhythm Lab" : "节拍器与节奏训练", isChecked: snapshot.activeDestination == .metronome, shortcutBadge: "⌘6"),
            MacMenuItemDescriptor(id: "view.radio", title: isEn ? "Daily Mix Radio" : "每日混音电台", isChecked: snapshot.activeDestination == .radio, shortcutBadge: "⌘7"),
            MacMenuItemDescriptor(id: "view.soundBath", title: isEn ? "Sound Bath Healing" : "声浴与调音疗愈", isChecked: snapshot.activeDestination == .soundBath, shortcutBadge: "⌘8"),
            MacMenuItemDescriptor(id: "view.soundDesign", title: isEn ? "Sound Design Lab" : "声音设计实验室", isChecked: snapshot.activeDestination == .soundDesign, shortcutBadge: "⌘⇧D"),
            MacMenuItemDescriptor(id: "view.achievements", title: isEn ? "Achievement Vault" : "成就收藏馆", isChecked: snapshot.activeDestination == .achievements, shortcutBadge: "⌘⇧A"),
            MacMenuItemDescriptor(id: "view.themes", title: isEn ? "Visual Theme" : "视觉主题切换", children: themeChildren),
            MacMenuItemDescriptor(id: "view.language", title: isEn ? "Language" : "界面语言", children: languageChildren)
        ]

        let focusTitle: String = {
            if snapshot.isFocusActive && !snapshot.isFocusPaused {
                return isEn ? "Pause Focus Timer" : "暂停专注计时"
            } else if snapshot.isFocusPaused {
                return isEn ? "Resume Focus Timer" : "继续专注计时"
            } else {
                return isEn ? "Start Focus Session" : "开始专注计时"
            }
        }()

        let sessionItems: [MacMenuItemDescriptor] = [
            MacMenuItemDescriptor(id: "session.toggleFocus", title: focusTitle, isChecked: snapshot.isFocusActive, shortcutBadge: "⌘R"),
            MacMenuItemDescriptor(
                id: "session.stopActive",
                title: isEn ? "End Current Timer" : "结束当前计时会话",
                isEnabled: snapshot.hasAnyRunningTimer,
                shortcutBadge: "⌘⇧."
            ),
            MacMenuItemDescriptor(
                id: "session.sleepTimer",
                title: snapshot.isSleepTimerRunning
                    ? (isEn ? "Cancel Sleep Fade Timer" : "取消睡眠定时")
                    : (isEn ? "Start Sleep Fade Timer" : "开启睡眠定时"),
                isChecked: snapshot.isSleepTimerRunning,
                shortcutBadge: "⌘L"
            ),
            MacMenuItemDescriptor(id: "session.breathing", title: isEn ? "Breathing Coach Studio" : "呼吸引导室", shortcutBadge: "⌘⇧B"),
            MacMenuItemDescriptor(id: "session.programs", title: isEn ? "Curated Healing Programs" : "多日疗愈计划", shortcutBadge: "⌘⇧P"),
            MacMenuItemDescriptor(id: "session.toggleMetronome", title: isEn ? "Toggle Metronome" : "启停节拍器", shortcutBadge: "⌥Space")
        ]

        let soundscapeChildren = snapshot.availableSoundscapes.map { item in
            MacMenuItemDescriptor(
                id: "soundscape.select.\(item.id.uuidString)",
                title: item.title,
                isChecked: snapshot.activeSoundscapeID == item.id
            )
        }

        let layerChildren = snapshot.layers.map { layer in
            MacMenuItemDescriptor(
                id: "soundscape.layer.\(layer.kind.rawValue)",
                title: "\(layer.title) (\(layer.volumePercent)%)",
                isChecked: layer.isActive
            )
        }

        let soundscapeItems: [MacMenuItemDescriptor] = [
            MacMenuItemDescriptor(
                id: "soundscape.playPause",
                title: snapshot.isPlaying ? (isEn ? "Pause Playback" : "暂停声景") : (isEn ? "Play Soundscape" : "播放声景"),
                shortcutBadge: "Space"
            ),
            MacMenuItemDescriptor(
                id: "soundscape.stop",
                title: isEn ? "Stop Engine" : "完全停止音频",
                isEnabled: snapshot.isPlaying,
                shortcutBadge: "⌘."
            ),
            MacMenuItemDescriptor(
                id: "soundscape.volumeUp",
                title: isEn ? "Increase Master Volume" : "提高主音量",
                isEnabled: snapshot.canIncreaseVolume,
                shortcutBadge: "⌘+"
            ),
            MacMenuItemDescriptor(
                id: "soundscape.volumeDown",
                title: isEn ? "Decrease Master Volume" : "降低主音量",
                isEnabled: snapshot.canDecreaseVolume,
                shortcutBadge: "⌘-"
            ),
            MacMenuItemDescriptor(
                id: "soundscape.previous",
                title: isEn ? "Previous Soundscape" : "上一套声景",
                isEnabled: !snapshot.availableSoundscapes.isEmpty,
                shortcutBadge: "⌘["
            ),
            MacMenuItemDescriptor(
                id: "soundscape.next",
                title: isEn ? "Next Soundscape" : "下一套声景",
                isEnabled: !snapshot.availableSoundscapes.isEmpty,
                shortcutBadge: "⌘]"
            ),
            MacMenuItemDescriptor(
                id: "soundscape.submenu.presets",
                title: isEn ? "Switch Soundscape" : "切换内置声景",
                isEnabled: !soundscapeChildren.isEmpty,
                children: soundscapeChildren
            ),
            MacMenuItemDescriptor(
                id: "soundscape.submenu.layers",
                title: isEn ? "Toggle Sound Layers" : "快捷开关声层",
                isEnabled: !layerChildren.isEmpty,
                children: layerChildren
            )
        ]

        let windowItems: [MacMenuItemDescriptor] = [
            MacMenuItemDescriptor(id: "window.studio", title: isEn ? "New Studio Window" : "打开声景工作室窗口"),
            MacMenuItemDescriptor(id: "window.explore", title: isEn ? "New Explore Window" : "打开探索中心窗口"),
            MacMenuItemDescriptor(id: "window.focus", title: isEn ? "New Focus Window" : "打开专注计时窗口"),
            MacMenuItemDescriptor(id: "window.visualizer", title: isEn ? "New Visualizer Window" : "打开全屏可视化窗口")
        ]

        let helpItems: [MacMenuItemDescriptor] = [
            MacMenuItemDescriptor(id: "help.shortcuts", title: isEn ? "Keyboard Shortcuts Reference" : "快捷键与菜单速查", shortcutBadge: "⌘/"),
            MacMenuItemDescriptor(id: "help.userGuide", title: isEn ? "Hush Mac User Guide & Sandbox" : "Hush Mac 使用指南与能力说明"),
            MacMenuItemDescriptor(id: "help.explore", title: isEn ? "Browse All Soundscapes & Stories" : "打开探索目录 (Deep Link)")
        ]

        return [
            MacMenuBarSection(category: .app, title: MacMenuBarCategory.app.localizedTitle(language: lang), items: appItems),
            MacMenuBarSection(category: .file, title: MacMenuBarCategory.file.localizedTitle(language: lang), items: fileItems),
            MacMenuBarSection(category: .edit, title: MacMenuBarCategory.edit.localizedTitle(language: lang), items: editItems),
            MacMenuBarSection(category: .view, title: MacMenuBarCategory.view.localizedTitle(language: lang), items: viewItems),
            MacMenuBarSection(category: .session, title: MacMenuBarCategory.session.localizedTitle(language: lang), items: sessionItems),
            MacMenuBarSection(category: .soundscape, title: MacMenuBarCategory.soundscape.localizedTitle(language: lang), items: soundscapeItems),
            MacMenuBarSection(category: .window, title: MacMenuBarCategory.window.localizedTitle(language: lang), items: windowItems),
            MacMenuBarSection(category: .help, title: MacMenuBarCategory.help.localizedTitle(language: lang), items: helpItems)
        ]
    }
}

/// 【职责说明】：供 SwiftUI `HushAppCommands` 菜单栏消费的实时响应式上下文协调对象，随窗口、混音台与计时器变化实时更新菜单栏状态。
/// 【设计模式】：可观察菜单状态模型（Observable Menu Context）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)。
@MainActor
@Observable
public final class HushMenuContextState {
    public private(set) var snapshot: MacMenuContextSnapshot = .idleDefault

    public init(snapshot: MacMenuContextSnapshot = .idleDefault) {
        self.snapshot = snapshot
    }

    /// 【业务意图】：使用最新上下文快照刷新全套菜单条状态。
    /// 【边界条件】：相同快照不触发冗余 SwiftUI 重绘。
    /// 【副作用】：可能驱动顶部菜单条更新标题、禁用与勾选标记。
    public func updateSnapshot(_ next: MacMenuContextSnapshot) {
        guard next != snapshot else { return }
        snapshot = next
    }
}
