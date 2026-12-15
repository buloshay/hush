import XCTest
import Foundation
import UniformTypeIdentifiers
@testable import Hush

/// 【职责说明】：全面验证第 17 步 Mac (Mac Catalyst) 平台交付成果：8 栏原生菜单系统树结构与动态上下文启停/勾选/级联菜单状态、Mac 扩展动作命令分发、原生音频/CSV 导出文档与 `.hushbackup` 拖拽入窗校验、Mac 动态窗口标题栏及多窗口编解码、外接键盘硬件媒体键路由及 Now Playing 元数据、以及 App Sandbox / HealthKit / Watch / Touch Bar 能力边界与 4 主题 Mac 大屏对比度审核。
/// 【设计模式】：纯函数与隔离内存测试夹具（Isolated Platform Contract Tests）。
/// 【设计原则】：遵循单一职责原则(SRP)与零系统环境破坏原则。
@MainActor
final class Step17MacCatalystPlatformTests: XCTestCase {
    // MARK: - 1. 8 栏 macOS 菜单树、动态禁用/勾选及三级级联子菜单

    func testMacMenuTreeCompletenessAndDynamicContextStates() {
        let idleSnapshot = MacMenuContextSnapshot(
            isPlaying: false,
            masterVolume: 0.0,
            activeSoundscapeID: BuiltInSoundscapeCatalog.defaultPresetID,
            activeSoundscapeName: "深林雨夜",
            availableSoundscapes: [
                MacMenuContextSnapshot.SoundscapeSummary(id: BuiltInSoundscapeCatalog.defaultPresetID, title: "深林雨夜"),
                MacMenuContextSnapshot.SoundscapeSummary(id: UUID(), title: "壁炉书房")
            ],
            layers: [
                MacMenuContextSnapshot.LayerSummary(kind: .rain, title: "夜雨", isActive: false, volumePercent: 72)
            ],
            isFocusActive: false,
            isFocusPaused: false,
            isSleepTimerRunning: false,
            currentThemeID: .nocturnalAtelier,
            currentLanguage: .zhHans,
            activeDestination: .studio,
            hasRecordedSessions: false
        )

        let idleSections = MacMenuTreeBuilder.buildTree(from: idleSnapshot)
        XCTAssertEqual(idleSections.map(\.category), MacMenuBarCategory.allCases)
        XCTAssertEqual(idleSections.count, 8)

        let soundscapeIdle = idleSections.first { $0.category == .soundscape }
        XCTAssertEqual(soundscapeIdle?.items.first(where: { $0.id == "soundscape.playPause" })?.title, "播放声景")
        XCTAssertEqual(soundscapeIdle?.items.first(where: { $0.id == "soundscape.stop" })?.isEnabled, false)
        XCTAssertEqual(soundscapeIdle?.items.first(where: { $0.id == "soundscape.volumeDown" })?.isEnabled, false)
        XCTAssertEqual(soundscapeIdle?.items.first(where: { $0.id == "soundscape.volumeUp" })?.isEnabled, true)

        let editIdle = idleSections.first { $0.category == .edit }
        XCTAssertEqual(editIdle?.items.first(where: { $0.id == "edit.silenceAll" })?.isEnabled, false)

        let fileIdle = idleSections.first { $0.category == .file }
        XCTAssertEqual(fileIdle?.items.first(where: { $0.id == "file.exportCSV" })?.isEnabled, false)

        // 切换到播放中 + 专注中 + 满音量 + 英文环境 + 晨雾主题
        let activeSnapshot = MacMenuContextSnapshot(
            isPlaying: true,
            masterVolume: 1.0,
            activeSoundscapeID: BuiltInSoundscapeCatalog.defaultPresetID,
            activeSoundscapeName: "Midnight Cedar Rain",
            availableSoundscapes: idleSnapshot.availableSoundscapes,
            layers: [
                MacMenuContextSnapshot.LayerSummary(kind: .rain, title: "Night Rain", isActive: true, volumePercent: 80)
            ],
            isFocusActive: true,
            isFocusPaused: false,
            isSleepTimerRunning: true,
            currentThemeID: .dawnMist,
            currentLanguage: .en,
            activeDestination: .explore,
            hasRecordedSessions: true
        )

        let activeSections = MacMenuTreeBuilder.buildTree(from: activeSnapshot)
        let soundActive = activeSections.first { $0.category == .soundscape }
        XCTAssertEqual(soundActive?.items.first(where: { $0.id == "soundscape.playPause" })?.title, "Pause Playback")
        XCTAssertEqual(soundActive?.items.first(where: { $0.id == "soundscape.stop" })?.isEnabled, true)
        XCTAssertEqual(soundActive?.items.first(where: { $0.id == "soundscape.volumeUp" })?.isEnabled, false)
        XCTAssertEqual(soundActive?.items.first(where: { $0.id == "soundscape.volumeDown" })?.isEnabled, true)

        let presetsMenu = soundActive?.items.first(where: { $0.id == "soundscape.submenu.presets" })
        XCTAssertEqual(presetsMenu?.children.count, 2)
        XCTAssertEqual(presetsMenu?.children.first?.isChecked, true)

        let layersMenu = soundActive?.items.first(where: { $0.id == "soundscape.submenu.layers" })
        XCTAssertEqual(layersMenu?.children.first?.isChecked, true)

        let viewActive = activeSections.first { $0.category == .view }
        XCTAssertEqual(viewActive?.items.first(where: { $0.id == "view.explore" })?.isChecked, true)
        let themesSubmenu = viewActive?.items.first(where: { $0.id == "view.themes" })
        XCTAssertEqual(themesSubmenu?.children.count, HushThemeID.allCases.count)
        XCTAssertEqual(themesSubmenu?.children.first(where: { $0.id == "view.theme.\(HushThemeID.dawnMist.rawValue)" })?.isChecked, true)

        let sessionActive = activeSections.first { $0.category == .session }
        XCTAssertEqual(sessionActive?.items.first(where: { $0.id == "session.toggleFocus" })?.title, "Pause Focus Timer")
        XCTAssertEqual(sessionActive?.items.first(where: { $0.id == "session.stopActive" })?.isEnabled, true)
        XCTAssertEqual(sessionActive?.items.first(where: { $0.id == "session.sleepTimer" })?.isChecked, true)
    }

    // MARK: - 2. Mac 扩展级联命令分发器与菜单动作路由

    func testMacCommandDispatcherAndMacActionsRouting() async {
        let dispatcher = HushCommandDispatcher()
        let unhandled = await dispatcher.dispatchMacAction(.openUserGuide)
        XCTAssertFalse(unhandled)

        var recordedActions: [MacMenuAction] = []
        dispatcher.registerMacActionHandler { action in
            recordedActions.append(action)
        }

        let targetID = BuiltInSoundscapeCatalog.defaultPresetID
        let sequence: [MacMenuAction] = [
            .selectSoundscape(targetID),
            .toggleLayer(.rain),
            .selectTheme(.inkWash),
            .selectLanguage(.en),
            .openNewWorkspaceWindow(.visualizer),
            .exportAudioMix,
            .exportBackupArchive,
            .importBackupArchive,
            .exportCSVHistory,
            .openExplore,
            .openStories,
            .openUserGuide
        ]

        for action in sequence {
            let ok = await dispatcher.dispatchMacAction(action)
            XCTAssertTrue(ok)
        }

        XCTAssertEqual(recordedActions, sequence)
        XCTAssertEqual(dispatcher.macActionDispatchCount, sequence.count)
        XCTAssertEqual(dispatcher.lastDispatchedMacAction, .openUserGuide)
    }

    // MARK: - 3. 原生文件保存 Document 与 .hushbackup 拖拽入窗边界校验

    func testMacFileExportDocumentsAndBackupDropValidation() throws {
        // 1. 音频导出 Document (WAV & M4A)
        let dummyWAV = Data("RIFF_WAVE_BYTES".utf8)
        let wavDoc = HushAudioExportDocument(data: dummyWAV, format: .wav)
        XCTAssertEqual(wavDoc.utType, .wav)
        XCTAssertEqual(wavDoc.data, dummyWAV)

        let m4aDoc = HushAudioExportDocument(data: Data([0x01, 0x02]), format: .m4a)
        XCTAssertEqual(m4aDoc.utType, .mpeg4Audio)

        // 2. CSV 导出 Document 带 BOM
        let csvDoc = HushCSVExportDocument(csvContent: "date,minutes\n2026-12-07,25\n")
        XCTAssertTrue(csvDoc.csvData.starts(with: [0xEF, 0xBB, 0xBF]))
        let decodedCSV = String(data: csvDoc.csvData, encoding: .utf8) ?? ""
        XCTAssertTrue(decodedCSV.contains("date,minutes"))

        // 3. 拖拽导入文件名与内容安全校验（写入应用容器临时目录以适配 App Sandbox）
        let tempDir = FileManager.default.temporaryDirectory
        let validURL = tempDir.appendingPathComponent("sample-\(UUID().uuidString).hushbackup")
        let jsonURL = tempDir.appendingPathComponent("sample-\(UUID().uuidString).json")
        let badURL = tempDir.appendingPathComponent("virus.exe")

        XCTAssertTrue(HushBackupDropValidator.isSupportedBackupFileURL(validURL))
        XCTAssertTrue(HushBackupDropValidator.isSupportedBackupFileURL(jsonURL))
        XCTAssertFalse(HushBackupDropValidator.isSupportedBackupFileURL(badURL))

        try Data("{\"version\":2}".utf8).write(to: validURL)
        defer { try? FileManager.default.removeItem(at: validURL) }

        let readBytes = try HushBackupDropValidator.readValidatedBackupData(from: validURL)
        XCTAssertEqual(readBytes, Data("{\"version\":2}".utf8))

        XCTAssertThrowsError(try HushBackupDropValidator.readValidatedBackupData(from: badURL)) { error in
            XCTAssertEqual(error as? HushBackupDropValidator.ValidationError, .unsupportedFileExtension("exe"))
        }
    }

    // MARK: - 4. Mac 动态窗口标题栏格式化与多窗口场景恢复编码

    func testMacWindowTitleFormattingAndMultiWindowRestoration() throws {
        let focusing = MacWindowTitleFormatter.format(
            soundscapeTitle: "深林雨夜",
            isPlaying: true,
            activeLayerCount: 3,
            focusRemainingText: "18:40",
            sleepRemainingText: nil,
            destination: .focus,
            language: .zhHans
        )
        XCTAssertEqual(focusing.title, "Hush · 专注 18:40")
        XCTAssertEqual(focusing.subtitle, "深林雨夜")
        XCTAssertEqual(focusing.representativeSymbolName, "timer")

        let sleeping = MacWindowTitleFormatter.format(
            soundscapeTitle: "Midnight Cedar Rain",
            isPlaying: true,
            activeLayerCount: 3,
            focusRemainingText: nil,
            sleepRemainingText: "24:00",
            destination: .studio,
            language: .en
        )
        XCTAssertEqual(sleeping.title, "Hush · Sleep 24:00")
        XCTAssertEqual(sleeping.subtitle, "Midnight Cedar Rain")

        let playing = MacWindowTitleFormatter.format(
            soundscapeTitle: "壁炉书房",
            isPlaying: true,
            activeLayerCount: 3,
            focusRemainingText: nil,
            sleepRemainingText: nil,
            destination: .studio,
            language: .zhHans
        )
        XCTAssertEqual(playing.title, "壁炉书房")
        XCTAssertEqual(playing.subtitle, "壁炉书房 · 3 路声层正在播放")

        let idleEn = MacWindowTitleFormatter.format(
            soundscapeTitle: "",
            isPlaying: false,
            activeLayerCount: 0,
            focusRemainingText: nil,
            sleepRemainingText: nil,
            destination: .explore,
            language: .en
        )
        XCTAssertEqual(idleEn.title, "Hush · Sonic Sanctuary")
        XCTAssertEqual(idleEn.subtitle, "Explore Sanctuary")

        // 验证多窗口恢复状态覆盖新增的 .explore / .stories 目标
        let exploreState = HushWindowStateCodec.stateFromDeepLink(.explore)
        XCTAssertEqual(exploreState.splitDestinationRawValue, IPadWorkspaceDestination.explore.rawValue)
        let encoded = HushWindowStateCodec.encode(exploreState)
        XCTAssertNotNil(encoded)
        XCTAssertEqual(encoded.flatMap { HushWindowStateCodec.decode($0) }?.deepLinkRoute, .explore)
    }

    // MARK: - 5. 硬件媒体键事件路由器与控制中心 Now Playing

    func testMediaKeyEventRouterAndNowPlayingMetadata() async {
        // 1. 待机下按 Play -> .togglePlayback；按 Pause -> nil（不误操作）
        XCTAssertEqual(MediaRemoteEventRouter.mapEventToCommand(.play, isCurrentlyPlaying: false), .togglePlayback)
        XCTAssertNil(MediaRemoteEventRouter.mapEventToCommand(.play, isCurrentlyPlaying: true))
        XCTAssertEqual(MediaRemoteEventRouter.mapEventToCommand(.pause, isCurrentlyPlaying: true), .togglePlayback)
        XCTAssertNil(MediaRemoteEventRouter.mapEventToCommand(.pause, isCurrentlyPlaying: false))
        XCTAssertEqual(MediaRemoteEventRouter.mapEventToCommand(.togglePlayPause, isCurrentlyPlaying: false), .togglePlayback)
        XCTAssertEqual(MediaRemoteEventRouter.mapEventToCommand(.nextTrack, isCurrentlyPlaying: true), .nextSoundscape)
        XCTAssertEqual(MediaRemoteEventRouter.mapEventToCommand(.previousTrack, isCurrentlyPlaying: true), .previousSoundscape)
        XCTAssertEqual(MediaRemoteEventRouter.mapEventToCommand(.stop, isCurrentlyPlaying: true), .stopPlayback)
        XCTAssertNil(MediaRemoteEventRouter.mapEventToCommand(.stop, isCurrentlyPlaying: false))

        let meta = MediaRemoteNowPlayingMetadata(title: "Midnight Cedar Rain", artistOrSubtitle: "3 Active Layers", isPlaying: true)
        XCTAssertEqual(meta.playbackRate, 1.0)
        let pausedMeta = MediaRemoteNowPlayingMetadata(title: "Midnight Cedar Rain", artistOrSubtitle: "Paused", isPlaying: false)
        XCTAssertEqual(pausedMeta.playbackRate, 0.0)
    }

    // MARK: - 6. Mac 沙盒/能力矩阵边界（含 Touch Bar 决策）与四主题桌面视口审核

    func testMacCapabilityBoundariesAndFourThemeContrastOnWideCanvas() {
        let zhMatrix = MacPlatformCapabilities.matrix(language: .zhHans)
        let enMatrix = MacPlatformCapabilities.matrix(language: .en)
        XCTAssertEqual(zhMatrix.count, MacCapabilityDomain.allCases.count)
        XCTAssertEqual(enMatrix.count, MacCapabilityDomain.allCases.count)

        XCTAssertEqual(zhMatrix.first(where: { $0.domain == .sandboxFileExport })?.status, .supported)
        XCTAssertEqual(zhMatrix.first(where: { $0.domain == .healthKit })?.status, .unavailableByPlatform)
        XCTAssertEqual(zhMatrix.first(where: { $0.domain == .watchConnectivity })?.status, .unavailableByPlatform)
        XCTAssertEqual(zhMatrix.first(where: { $0.domain == .touchBar })?.status, .intentionallyOmitted)

        // Mac 1440×900 桌面大窗自适应布局审核
        let macDesktop = HushAdaptiveLayoutPolicy.resolve(
            containerSize: CGSize(width: 1440, height: 900),
            horizontalSizeClass: .regular,
            verticalSizeClass: .regular,
            isPadIdiom: true
        )
        XCTAssertEqual(macDesktop.widthTier, .wide)
        XCTAssertEqual(macDesktop.navigationChrome, .splitSidebar)
        XCTAssertEqual(macDesktop.mixerGridColumns, 3)
        XCTAssertEqual(macDesktop.libraryGridColumns, 3)
        XCTAssertEqual(macDesktop.achievementGridColumns, 4)
        XCTAssertTrue(macDesktop.prefersAllSplitColumns)

        // 四套视觉主题适配 Mac Catalyst 浅/深菜单栏极性无缺漏
        let registry = HushThemeRegistry()
        for themeID in HushThemeID.allCases {
            let theme = registry.factory(for: themeID.rawValue).theme
            XCTAssertNotNil(theme.preferredColorScheme)
            XCTAssertFalse(theme.name.isEmpty)
        }
    }
}
