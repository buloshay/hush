import SwiftUI

/// 【职责说明】：定义运行于 iPadOS 与 macOS (Catalyst / Designed for iPad) 的完整 8 栏原生菜单栏系统（App / File / Edit / View / Session / Soundscape / Window / Help），动态联动上下文启停状态并挂载声景/声层/主题三级联子菜单。
/// 【设计模式】：声明式多级菜单装配器（Declarative Native Menu Bar Commands）。
/// 【设计原则】：遵循单一职责原则(SRP)与干原则(DRY)，全部快捷键由 `HushCommandCatalog` 驱动，动作统一经 `HushCommandDispatcher` 分发。
public struct HushAppCommands: Commands {
    private let dispatcher: HushCommandDispatcher
    private let menuState: HushMenuContextState

    /// 【业务意图】：绑定全局命令分发器与实时菜单上下文，装配 8 栏完整系统菜单。
    /// 【边界条件】：支持省略 `menuState` 的传统构造以保持 100% 向后兼容。
    /// 【副作用】：向 SwiftUI `Scene` 注册标准及定制菜单栏节点。
    public init(
        dispatcher: HushCommandDispatcher,
        menuState: HushMenuContextState = HushMenuContextState()
    ) {
        self.dispatcher = dispatcher
        self.menuState = menuState
    }

    public var body: some Commands {
        let snap = menuState.snapshot
        let lang = snap.currentLanguage
        let isEn = lang.effectiveLanguage() == .en

        // 1. App 菜单
        CommandGroup(replacing: .appSettings) {
            commandButton(for: .openSettings, titleOverride: isEn ? "Preferences…" : "偏好设置…")
            commandButton(for: .openThemeCenter, titleOverride: isEn ? "Theme Center" : "视觉主题中心")
            Divider()
            commandButton(for: .showShortcutsCheatSheet, titleOverride: isEn ? "Keyboard Shortcuts" : "快捷键速查")
        }

        // 2. File 菜单（多窗口 + 原生导出导入）
        CommandGroup(replacing: .newItem) {
            macActionButton(
                title: isEn ? "New Workspace Window" : "新建声景工作区窗口",
                symbol: "plus.rectangle.on.rectangle",
                action: .openNewWorkspaceWindow(.studio),
                key: "n",
                modifiers: .command
            )
            Divider()
            macActionButton(
                title: isEn ? "Export Audio Mix…" : "离线渲染导出音频…",
                symbol: "waveform.badge.plus",
                action: .exportAudioMix,
                key: "e",
                modifiers: .command
            )
            .disabled(snap.activeLayerCount == 0 && snap.availableSoundscapes.isEmpty)
        }

        CommandGroup(replacing: .importExport) {
            macActionButton(
                title: isEn ? "Export Full Backup (.hushbackup)…" : "导出全量备份 (.hushbackup)…",
                symbol: "externaldrive.badge.plus",
                action: .exportBackupArchive,
                key: "e",
                modifiers: [.command, .option]
            )
            macActionButton(
                title: isEn ? "Import & Restore Backup…" : "导入并恢复备份档案…",
                symbol: "square.and.arrow.down",
                action: .importBackupArchive,
                key: "i",
                modifiers: .command
            )
            Divider()
            macActionButton(
                title: isEn ? "Export Session History (CSV)…" : "导出历史记录为 CSV…",
                symbol: "tablecells",
                action: .exportCSVHistory,
                key: "c",
                modifiers: [.command, .option]
            )
            .disabled(!snap.hasRecordedSessions)
            commandButton(for: .exportPDFReport, titleOverride: isEn ? "Focus Summary PDF Report…" : "生成 PDF 专注周期报告…")
        }

        // 3. Edit 菜单（音频快速静音）
        CommandGroup(after: .undoRedo) {
            Divider()
            commandButton(
                for: .silenceAllLayers,
                titleOverride: isEn ? "Silence All Layers" : "静音全部声层"
            )
            .disabled(snap.activeLayerCount == 0)
        }

        // 4. View 菜单（工作区切换 + 主题级联 + 语言切换）
        CommandMenu(MacMenuBarCategory.view.localizedTitle(language: lang)) {
            viewCheckedButton(for: .navigateStudio, isChecked: snap.activeDestination == .studio, title: isEn ? "Soundscape Studio" : "声景工作室")
            macActionCheckedButton(
                title: isEn ? "Explore Sanctuary" : "探索声景与故事",
                symbol: "safari.fill",
                isChecked: snap.activeDestination == .explore,
                action: .openExplore
            )
            macActionCheckedButton(
                title: isEn ? "Bedtime Stories & Guides" : "睡前故事与放松引导",
                symbol: "book.closed.fill",
                isChecked: snap.activeDestination == .stories,
                action: .openStories
            )
            viewCheckedButton(for: .navigateFocus, isChecked: snap.activeDestination == .focus, title: isEn ? "Focus & Slumber" : "专注与助眠")
            viewCheckedButton(for: .navigateProfile, isChecked: snap.activeDestination == .profile, title: isEn ? "Statistics & Profile" : "统计与个人档案")

            Divider()

            viewCheckedButton(for: .openVisualizer, isChecked: snap.activeDestination == .visualizer, title: isEn ? "Full-Screen Visualizer" : "全屏声波可视化")
            viewCheckedButton(for: .openSoundscapeCompare, isChecked: snap.activeDestination == .compareAB, title: isEn ? "A/B Mix Compare" : "A/B 对比试听")
            viewCheckedButton(for: .openMetronome, isChecked: snap.activeDestination == .metronome, title: isEn ? "Metronome & Rhythm Lab" : "节拍器与节奏训练")
            viewCheckedButton(for: .openDailyRadio, isChecked: snap.activeDestination == .radio, title: isEn ? "Daily Mix Radio" : "每日混音电台")
            viewCheckedButton(for: .openSoundBath, isChecked: snap.activeDestination == .soundBath, title: isEn ? "Sound Bath Healing" : "声浴与调音疗愈")
            viewCheckedButton(for: .openSoundscapeMarket, isChecked: snap.activeDestination == .soundscapeMarket, title: isEn ? "Co-Creation Market" : "声景共创市场")
            viewCheckedButton(for: .openSeasonalShowcase, isChecked: snap.activeDestination == .seasonal, title: isEn ? "Seasonal Showcase" : "四季声屿特辑")
            viewCheckedButton(for: .openFocusGrowth, isChecked: snap.activeDestination == .focusGrowth, title: isEn ? "Focus Score & Growth" : "专注评分与成长")
            viewCheckedButton(for: .openYearInReview, isChecked: snap.activeDestination == .yearInReview, title: isEn ? "Year in Review" : "个人年度回顾")
            commandButton(for: .openWeeklyInsight, titleOverride: isEn ? "Personal Weekly Insight" : "个人洞察周报")
            viewCheckedButton(for: .openSoundDesignLab, isChecked: snap.activeDestination == .soundDesign, title: isEn ? "Sound Design Lab" : "声音设计实验室")
            viewCheckedButton(for: .openAchievements, isChecked: snap.activeDestination == .achievements, title: isEn ? "Achievement Vault" : "成就收藏馆")

            Divider()

            Menu(isEn ? "Visual Theme" : "视觉主题切换") {
                ForEach(HushThemeID.allCases) { themeID in
                    macActionCheckedButton(
                        title: HushBilingualContentCatalog.themeDisplayName(themeID, language: lang),
                        symbol: "paintpalette.fill",
                        isChecked: snap.currentThemeID == themeID,
                        action: .selectTheme(themeID)
                    )
                }
            }

            Menu(isEn ? "Language" : "界面语言") {
                ForEach(HushAppLanguage.allCases) { candidate in
                    macActionCheckedButton(
                        title: candidate.displayTitle(in: lang),
                        symbol: "globe",
                        isChecked: snap.currentLanguage == candidate,
                        action: .selectLanguage(candidate)
                    )
                }
            }
        }

        // 5. Session 菜单（专注与睡眠疗愈动态上下文）
        CommandMenu(MacMenuBarCategory.session.localizedTitle(language: lang)) {
            let focusTitle: String = {
                if snap.isFocusActive && !snap.isFocusPaused {
                    return isEn ? "Pause Focus Timer" : "暂停专注计时"
                } else if snap.isFocusPaused {
                    return isEn ? "Resume Focus Timer" : "继续专注计时"
                }
                return isEn ? "Start Focus Session" : "开始专注计时"
            }()

            commandButton(for: .toggleFocusSession, titleOverride: focusTitle)
            commandButton(
                for: .stopFocusSession,
                titleOverride: isEn ? "End Current Timer" : "结束当前计时会话"
            )
            .disabled(!snap.hasAnyRunningTimer)

            Divider()

            macCommandCheckedButton(
                for: .toggleSleepTimer,
                isChecked: snap.isSleepTimerRunning,
                titleOverride: snap.isSleepTimerRunning
                    ? (isEn ? "Cancel Sleep Timer" : "取消睡眠定时")
                    : (isEn ? "Start Sleep Timer" : "开启睡眠定时")
            )

            Divider()

            commandButton(for: .toggleBreathingStudio, titleOverride: isEn ? "Breathing Studio" : "呼吸引导室")
            commandButton(for: .openHealingPrograms, titleOverride: isEn ? "Healing Programs" : "多日疗愈计划")
            Divider()
            commandButton(for: .toggleMetronome, titleOverride: isEn ? "Toggle Metronome" : "启动 / 停止节拍器")
            commandButton(for: .metronomeBPMUp, titleOverride: isEn ? "Metronome BPM +2" : "节拍器 BPM +2")
            commandButton(for: .metronomeBPMDown, titleOverride: isEn ? "Metronome BPM -2" : "节拍器 BPM -2")
        }

        // 6. Soundscape 菜单（播控 + 音量 + 声景/声层两级联子菜单）
        CommandMenu(MacMenuBarCategory.soundscape.localizedTitle(language: lang)) {
            commandButton(
                for: .togglePlayback,
                titleOverride: snap.isPlaying ? (isEn ? "Pause Soundscape" : "暂停声景") : (isEn ? "Play Soundscape" : "播放声景")
            )
            commandButton(for: .stopPlayback, titleOverride: isEn ? "Stop Audio Engine" : "停止声景引擎")
                .disabled(!snap.isPlaying)

            Divider()

            commandButton(for: .volumeUp, titleOverride: isEn ? "Volume Up" : "提高主音量")
                .disabled(!snap.canIncreaseVolume)
            commandButton(for: .volumeDown, titleOverride: isEn ? "Volume Down" : "降低主音量")
                .disabled(!snap.canDecreaseVolume)

            Divider()

            commandButton(for: .previousSoundscape, titleOverride: isEn ? "Previous Soundscape" : "上一套声景")
                .disabled(snap.availableSoundscapes.isEmpty)
            commandButton(for: .nextSoundscape, titleOverride: isEn ? "Next Soundscape" : "下一套声景")
                .disabled(snap.availableSoundscapes.isEmpty)
            Divider()
            commandButton(for: .importSoundscapeShareCode, titleOverride: isEn ? "Import HUSH1 Share Code…" : "粘贴 HUSH1 分享码导入声景…")

            if !snap.availableSoundscapes.isEmpty {
                Divider()
                Menu(isEn ? "Switch Soundscape" : "切换内置声景") {
                    ForEach(snap.availableSoundscapes) { item in
                        macActionCheckedButton(
                            title: item.title,
                            symbol: "waveform",
                            isChecked: snap.activeSoundscapeID == item.id,
                            action: .selectSoundscape(item.id)
                        )
                    }
                }
            }

            if !snap.layers.isEmpty {
                Menu(isEn ? "Toggle Sound Layers" : "快捷开关声层") {
                    ForEach(snap.layers) { layer in
                        macActionCheckedButton(
                            title: "\(layer.title) (\(layer.volumePercent)%)",
                            symbol: layer.isActive ? "speaker.wave.2.fill" : "speaker.slash",
                            isChecked: layer.isActive,
                            action: .toggleLayer(layer.kind)
                        )
                    }
                }
            }
        }

        // 7. Window 菜单（多工作区新开窗入口）
        CommandGroup(after: .windowArrangement) {
            Divider()
            macActionButton(
                title: isEn ? "Open Studio Window" : "新开声景工作室窗口",
                symbol: "slider.horizontal.3",
                action: .openNewWorkspaceWindow(.studio)
            )
            macActionButton(
                title: isEn ? "Open Explore Window" : "新开探索中心窗口",
                symbol: "safari.fill",
                action: .openNewWorkspaceWindow(.explore)
            )
            macActionButton(
                title: isEn ? "Open Focus Window" : "新开专注计时窗口",
                symbol: "timer",
                action: .openNewWorkspaceWindow(.focus)
            )
            macActionButton(
                title: isEn ? "Open Visualizer Window" : "新开声波可视化窗口",
                symbol: "waveform.path.ecg",
                action: .openNewWorkspaceWindow(.visualizer)
            )
        }

        // 8. Help 菜单（快捷键速查 + 应用内帮助中心 + Mac 使用指南）
        CommandGroup(replacing: .help) {
            commandButton(for: .openHelpCenter, titleOverride: isEn ? "Hush Help Center & Search…" : "帮助中心与双语教程检索…")
            commandButton(for: .showShortcutsCheatSheet, titleOverride: isEn ? "Keyboard Shortcuts Reference" : "快捷键与菜单速查")
            macActionButton(
                title: isEn ? "Hush Mac User Guide & Capabilities" : "Hush Mac 使用指南与沙盒边界",
                symbol: "macwindow.and.cursorarrow",
                action: .openUserGuide
            )
            Divider()
            macActionButton(
                title: isEn ? "Explore Soundscapes & Stories" : "前往探索声景与故事目录",
                symbol: "safari",
                action: .openExplore
            )
        }
    }

    // MARK: - 菜单项构造辅件

    private func commandButton(for command: HushAppCommand, titleOverride: String? = nil) -> some View {
        let desc = HushCommandCatalog.descriptor(for: command)
        let keyChar = desc.keyCharacter.first ?? " "
        return Button {
            Task { @MainActor in
                _ = await dispatcher.dispatch(command)
            }
        } label: {
            Label(titleOverride ?? desc.title, systemImage: desc.symbolName)
        }
        .keyboardShortcut(
            KeyEquivalent(keyChar),
            modifiers: resolvedModifiers(from: desc.modifierTokens)
        )
    }

    private func viewCheckedButton(for command: HushAppCommand, isChecked: Bool, title: String) -> some View {
        macCommandCheckedButton(for: command, isChecked: isChecked, titleOverride: title)
    }

    private func macCommandCheckedButton(
        for command: HushAppCommand,
        isChecked: Bool,
        titleOverride: String? = nil
    ) -> some View {
        let desc = HushCommandCatalog.descriptor(for: command)
        let keyChar = desc.keyCharacter.first ?? " "
        let prefix = isChecked ? "✓ " : ""
        return Button {
            Task { @MainActor in
                _ = await dispatcher.dispatch(command)
            }
        } label: {
            Label("\(prefix)\(titleOverride ?? desc.title)", systemImage: isChecked ? "checkmark" : desc.symbolName)
        }
        .keyboardShortcut(
            KeyEquivalent(keyChar),
            modifiers: resolvedModifiers(from: desc.modifierTokens)
        )
    }

    private func macActionButton(
        title: String,
        symbol: String,
        action: MacMenuAction,
        key: Character? = nil,
        modifiers: EventModifiers = []
    ) -> some View {
        let base = Button {
            Task { @MainActor in
                _ = await dispatcher.dispatchMacAction(action)
            }
        } label: {
            Label(title, systemImage: symbol)
        }

        if let key {
            return AnyView(base.keyboardShortcut(KeyEquivalent(key), modifiers: modifiers))
        }
        return AnyView(base)
    }

    private func macActionCheckedButton(
        title: String,
        symbol: String,
        isChecked: Bool,
        action: MacMenuAction
    ) -> some View {
        let prefix = isChecked ? "✓ " : ""
        return Button {
            Task { @MainActor in
                _ = await dispatcher.dispatchMacAction(action)
            }
        } label: {
            Label("\(prefix)\(title)", systemImage: isChecked ? "checkmark" : symbol)
        }
    }

    private func resolvedModifiers(from tokens: [String]) -> EventModifiers {
        var result: EventModifiers = []
        for token in tokens {
            switch token {
            case "command":
                result.insert(.command)
            case "shift":
                result.insert(.shift)
            case "option":
                result.insert(.option)
            case "control":
                result.insert(.control)
            default:
                break
            }
        }
        return result
    }
}
