import Foundation

/// 【职责说明】：集中管理全应用界面元素的可访问性标识符（`accessibilityIdentifier`）契约常量，保障多主题与双端形态变更时 XCUITest 选择器保持零脆性。
/// 【设计模式】：静态契约注册表（Accessibility Identifier Contract）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)，视觉文案可随双语/主题变更而 ID 恒定。
public enum HushAccessibilityID {
    // MARK: - 引导页
    public enum Onboarding {
        public static let root = "hush.onboarding.root"
        public static let nextButton = "hush.onboarding.nextButton"
        public static let skipButton = "hush.onboarding.skipButton"
        public static let finishButton = "hush.onboarding.finishButton"
    }

    // MARK: - 导航壳层（iPhone 悬浮坞 & iPad 侧边栏）
    public enum Navigation {
        public static func dockTab(_ tabRawValue: String) -> String {
            "hush.nav.dock.\(tabRawValue)"
        }

        public static func splitSidebarItem(_ destinationID: String) -> String {
            "hush.nav.sidebar.\(destinationID)"
        }
    }

    // MARK: - 声景工作室
    public enum Studio {
        public static let root = "hush.studio.root"
        public static let masterPlayPauseButton = "hush.studio.masterPlayPause"
        public static let saveMixButton = "hush.studio.saveMix"
        public static let editorNameField = "hush.studio.editor.nameField"
        public static let editorSaveConfirmButton = "hush.studio.editor.confirmSave"

        public static func presetCard(_ indexOrID: String) -> String {
            "hush.studio.preset.\(indexOrID)"
        }

        public static func layerToggle(_ kindRawValue: String) -> String {
            "hush.studio.layer.\(kindRawValue)"
        }
    }

    // MARK: - 专注计时 & 伴眠
    public enum Focus {
        public static let root = "hush.focus.root"
        public static let startButton = "hush.focus.start"
        public static let pauseButton = "hush.focus.pause"
        public static let resumeButton = "hush.focus.resume"
        public static let stopButton = "hush.focus.stop"
        public static let confirmAbandonButton = "hush.focus.confirmAbandon"
        public static let completionCelebrationView = "hush.focus.completionCelebration"
        public static let completionDismissButton = "hush.focus.completionDismiss"
        public static let sleepSectionToggle = "hush.sleep.sectionToggle"
        public static let sleepStartButton = "hush.sleep.start"
        public static let sleepCancelButton = "hush.sleep.cancel"
    }

    // MARK: - 探索与内容模块
    public enum Explore {
        public static let root = "hush.explore.root"
        public static let searchField = "hush.explore.searchField"
        public static let breathingEntry = "hush.explore.entry.breathing"
        public static let metronomeEntry = "hush.explore.entry.metronome"
        public static let radioEntry = "hush.explore.entry.radio"
        public static let soundBathEntry = "hush.explore.entry.soundBath"

        public static func storyCard(_ storyID: String) -> String {
            "hush.explore.story.\(storyID)"
        }
    }

    public enum Breathing {
        public static let root = "hush.breathing.root"
        public static let startStopButton = "hush.breathing.startStop"

        public static func techniqueButton(_ techniqueRawValue: String) -> String {
            "hush.breathing.technique.\(techniqueRawValue)"
        }
    }

    public enum StoryReader {
        public static let root = "hush.storyReader.root"
        public static let closeButton = "hush.storyReader.close"
        public static let playAudioButton = "hush.storyReader.playAudio"
    }

    public enum Metronome {
        public static let root = "hush.metronome.root"
        public static let toggleButton = "hush.metronome.toggle"
        public static let increaseBPMButton = "hush.metronome.increaseBPM"
    }

    public enum Radio {
        public static let root = "hush.radio.root"
        public static let playPauseButton = "hush.radio.playPause"
        public static let modeDailyButton = "hush.radio.mode.daily"
        public static let modeCustomButton = "hush.radio.mode.custom"
    }

    // MARK: - 个人主页、主题、备份与 PDF 报告
    public enum Profile {
        public static let root = "hush.profile.root"
        public static let openThemePickerButton = "hush.profile.openThemes"
        public static let openDataManagementButton = "hush.profile.openDataManagement"
        public static let openPDFReportButton = "hush.profile.openPDFReport"
        public static let exportBackupButton = "hush.data.exportBackup"
        public static let backupStatusBanner = "hush.data.backupStatus"
        public static let pdfReportSheet = "hush.pdfReport.sheet"
        public static let pdfGenerateButton = "hush.pdfReport.generate"

        public static func themeCard(_ themeID: String) -> String {
            "hush.theme.card.\(themeID)"
        }
    }
}
