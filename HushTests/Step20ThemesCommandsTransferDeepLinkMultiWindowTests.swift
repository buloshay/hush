import XCTest
import Foundation
@testable import Hush

/// 【职责说明】：全面补盲测试四主题资产全映射与 OCP 扩展、29 项命令系统全映射与 Mac Action、拖拽 Transferable 编解码往返、深链/Universal Link 全路由、WatchConnectivity 载荷与队列、多窗口状态隔离以及可视化性能调节全五档策略。
/// 【设计模式】：全枚举映射检验 + 协议往返完整性验证。
/// 【设计原则】：遵循单一职责原则(SRP)与高边界覆盖率原则。
@MainActor
final class Step20ThemesCommandsTransferDeepLinkMultiWindowTests: XCTestCase {
    // MARK: - 1. 主题切换全资产映射 & OCP 扩展零改核心

    func testAllFourThemesSwitchPersistAndSyncAppPreferences() async {
        let prefs = SharedTestPreferencesRepository()
        let bus = SharedTestDomainEventBus()
        let haptics = SharedTestSensoryFeedback()
        let appIcon = Step20StubAppIconService()
        let manager = HushThemeManager(
            registry: HushThemeRegistry(),
            preferencesRepository: prefs,
            eventPublisher: bus,
            sensoryFeedback: haptics,
            appIconService: appIcon
        )

        // 默认初始主题为 nocturnalAtelier，从 dawnMist 开始依次切换确保每次均为真实跨主题迁移
        let orderedTransitions: [HushThemeID] = [.dawnMist, .tundralMoss, .inkWash, .nocturnalAtelier]
        for tid in orderedTransitions {
            let switched = await manager.selectTheme(id: tid.rawValue, syncAppIcon: false)
            XCTAssertTrue(switched)
            XCTAssertEqual(manager.currentTheme.id, tid.rawValue)
            XCTAssertEqual(prefs.load().themeID, tid.rawValue)
            XCTAssertEqual(manager.currentTheme.isLight, tid.isLightTheme)
        }
    }

    func testAllFourThemesMapAll23SoundPalettesAndVisualizerPalettesCleanly() {
        let registry = HushThemeRegistry()
        for factory in registry.allFactories() {
            let theme = factory.theme
            let viz = VisualizerThemePaletteMapper.palette(for: theme)
            XCTAssertNotEqual(String(describing: viz.lowBandColor), "")
            XCTAssertNotEqual(String(describing: viz.highBandColor), "")
            for kind in SoundKind.allCases {
                let soundPalette = HushSoundPaletteMapper.palette(for: kind, in: theme)
                XCTAssertGreaterThanOrEqual(soundPalette.strokeOpacity, 0.25)
                XCTAssertLessThanOrEqual(soundPalette.strokeOpacity, 1.0)
            }
        }
    }

    func testThemeAccentVariantPersistenceAndUnknownThemeFallback() async {
        let prefs = SharedTestPreferencesRepository()
        let appIcon = Step20StubAppIconService()
        let registry = HushThemeRegistry()
        let manager = HushThemeManager(registry: registry, preferencesRepository: prefs, appIconService: appIcon)

        _ = await manager.selectAccentVariant(HushAccentVariant.creatorSignature)
        XCTAssertEqual(prefs.load().accentVariantRaw, HushAccentVariant.creatorSignature.rawValue)

        let fallbackFactory = registry.factory(for: "non_existent_theme_999")
        XCTAssertEqual(fallbackFactory.theme.id, HushThemeID.nocturnalAtelier.rawValue)
    }

    // MARK: - 2. 29 项命令系统、唯一快捷键签名与分发器路由

    func testCommandCatalogCoversAll29CommandsWithUniqueShortcuts() {
        let descriptors = HushCommandCatalog.allDescriptors
        XCTAssertEqual(descriptors.count, HushAppCommand.allCases.count)
        XCTAssertEqual(Set(descriptors.map(\.command)), Set(HushAppCommand.allCases))

        let signatures = descriptors.map(\.shortcutSignature)
        XCTAssertEqual(signatures.count, Set(signatures).count, "全局快捷键签名严禁存在重复碰撞")
    }

    func testCommandDispatcherDispatchesEveryAppCommandAndClearsSafely() async {
        let dispatcher = HushCommandDispatcher()
        var received: [HushAppCommand] = []
        dispatcher.registerHandler { cmd in
            received.append(cmd)
        }

        for cmd in HushAppCommand.allCases {
            let ok = await dispatcher.dispatch(cmd)
            XCTAssertTrue(ok)
        }
        XCTAssertEqual(received, HushAppCommand.allCases)

        dispatcher.clearHandler()
        let afterClear = await dispatcher.dispatch(.togglePlayback)
        XCTAssertFalse(afterClear)
    }

    func testCommandDispatcherRoutesMacMenuActionsIndependently() async {
        let dispatcher = HushCommandDispatcher()
        var receivedActions: [MacMenuAction] = []
        dispatcher.registerMacActionHandler { action in
            receivedActions.append(action)
        }
        let ok = await dispatcher.dispatchMacAction(.exportAudioMix)
        XCTAssertTrue(ok)
        XCTAssertEqual(receivedActions, [.exportAudioMix])
    }

    // MARK: - 3. 拖拽 Transferable 载荷编解码往返 & 备份文件后缀判定

    func testSoundscapeDragPayloadEncodesAndDecodesAllLayersAndDSP() throws {
        let custom = SharedTestFixtures.makeCustomSound(index: 7, baseKind: .crystalResonancePad)
        let ss = SharedTestFixtures.makeSoundscape(
            name: "拖拽组合",
            layers: [
                SoundLayer(kind: .rain, volume: 0.72, pan: -0.2, tone: 0.45, isMuted: false, sortOrder: 0, dspConfig: custom.dspConfig),
                SoundLayer(kind: .binauralBeats, volume: 0.35, pan: 0.0, tone: 0.32, isMuted: false, sortOrder: 1, binauralCarrierHz: 210, binauralBeatHz: 8),
                SoundLayer(kind: .crystalResonancePad, volume: 0.55, pan: 0.2, tone: 0.6, isMuted: false, sortOrder: 2)
            ]
        )

        let ssPayload = SoundscapeDragPayload(soundscape: ss)
        let encoded = try JSONEncoder().encode(ssPayload)
        let decoded = try JSONDecoder().decode(SoundscapeDragPayload.self, from: encoded)
        XCTAssertEqual(decoded.soundscapeID, ss.id)
        XCTAssertEqual(decoded.name, "拖拽组合")
        XCTAssertEqual(decoded.layers.count, 3)
        XCTAssertEqual(decoded.reverbConfig, ss.resolvedReverbConfig)
    }

    func testSoundLayerAndCustomSoundDragPayloadsRoundTrip() throws {
        let custom = SharedTestFixtures.makeCustomSound(index: 3, baseKind: .harmonicSingingBowl)
        let layer = custom.makeSoundLayer(sortOrder: 1)

        let layerPayload = SoundLayerDragPayload(layer: layer)
        let layerDecoded = try JSONDecoder().decode(SoundLayerDragPayload.self, from: try JSONEncoder().encode(layerPayload))
        XCTAssertEqual(layerDecoded.kind, .harmonicSingingBowl)
        XCTAssertEqual(layerDecoded.layerID, layer.id)

        let customPayload = CustomSoundDragPayload(customSound: custom)
        let customDecoded = try JSONDecoder().decode(CustomSoundDragPayload.self, from: try JSONEncoder().encode(customPayload))
        XCTAssertEqual(customDecoded.customSoundID, custom.id)
        XCTAssertEqual(customDecoded.baseKind, .harmonicSingingBowl)
    }

    func testDragDropCodecReorderingMergingAndIdentityNoOpSafety() {
        let layers = SharedTestFixtures.makeDistinctLayers(count: 3)
        let sameResult = HushDragDropCodec.reorderedLayers(layers, movingLayerID: layers[0].id, beforeLayerID: layers[0].id)
        XCTAssertEqual(sameResult.map(\.id), layers.map(\.id))

        let reordered = HushDragDropCodec.reorderedLayers(layers, movingLayerID: layers[2].id, beforeLayerID: layers[0].id)
        XCTAssertEqual(reordered.map(\.kind), [layers[2].kind, layers[0].kind, layers[1].kind])
        XCTAssertEqual(reordered.map(\.sortOrder), [0, 1, 2])

        let custom = SharedTestFixtures.makeCustomSound(index: 1, baseKind: layers[1].kind)
        let applied = HushDragDropCodec.applyingCustomSound(CustomSoundDragPayload(customSound: custom), to: layers)
        XCTAssertEqual(applied[1].customSoundID, custom.id)
    }

    func testBackupDropValidatorAcceptsHushBackupExtensionAndRejectsOthers() {
        XCTAssertTrue(HushBackupDropValidator.isSupportedBackupFileURL(URL(fileURLWithPath: "/tmp/archive.hushbackup")))
        XCTAssertTrue(HushBackupDropValidator.isSupportedBackupFileURL(URL(fileURLWithPath: "/tmp/ARCHIVE.HUSHBACKUP")))
        XCTAssertTrue(HushBackupDropValidator.isSupportedBackupFileURL(URL(fileURLWithPath: "/tmp/archive.json")))
        XCTAssertFalse(HushBackupDropValidator.isSupportedBackupFileURL(URL(fileURLWithPath: "/tmp/notes.txt")))
        XCTAssertFalse(HushBackupDropValidator.isSupportedBackupFileURL(URL(fileURLWithPath: "/tmp/audio.wav")))
        XCTAssertFalse(HushBackupDropValidator.isSupportedBackupFileURL(URL(fileURLWithPath: "/tmp/noextension")))
    }

    // MARK: - 4. 深链 & Universal Link 全路由往返

    func testDeepLinkSchemeRoundTripCoversEveryRoute() {
        let sampleID = UUID()
        let routes: [HushDeepLink] = [
            .soundscape(id: sampleID, autoPlay: true),
            .soundscape(id: sampleID, autoPlay: false),
            .focus, .sleep, .profile,
            .breathing(technique: nil), .breathing(technique: "box4444"),
            .achievements, .themes, .stats,
            .randomSoundscape(autoPlay: true), .randomSoundscape(autoPlay: false),
            .dataManagement, .explore,
            .story(id: nil), .story(id: "story_lighthouse_keeper")
        ]

        for route in routes {
            XCTAssertEqual(HushDeepLink.parse(route.url), route, "hush:// 路由未对齐: \(route)")
        }
    }

    func testUniversalLinkRoundTripAndMalformedURLRejection() {
        let sampleID = UUID()
        let routes: [HushDeepLink] = [
            .soundscape(id: sampleID, autoPlay: true),
            .focus, .sleep, .profile,
            .breathing(technique: "relax478"),
            .achievements, .themes, .stats,
            .dataManagement, .explore,
            .story(id: "story_rain_library")
        ]

        for route in routes {
            XCTAssertEqual(HushDeepLink.parse(route.universalLinkURL), route)
        }

        XCTAssertNil(HushDeepLink.parse(URL(string: "https://evil.example.com/focus")!))
        XCTAssertNil(HushDeepLink.parse(URL(string: "otherapp://focus")!))
        XCTAssertNil(HushDeepLink.parse(URL(string: "hush://unknown-route")!))
    }

    // MARK: - 5. WatchConnectivity 载荷全字段与多窗口状态隔离

    func testWatchConnectivityEnvelopeEncodesDecodesAllFieldsAndClampsVolume() {
        let now = SharedTestFixtures.referenceDate
        let preset = WatchSoundscapePresetDTO(
            id: UUID(),
            zhName: "深林雨夜",
            enName: "Midnight Cedar Rain",
            zhSubtitle: "雨夜",
            enSubtitle: "Rain",
            isFavorite: true,
            layers: [WatchSoundscapeLayerPreset(soundKindKey: "rain", volume: 0.7, isEnabled: true)]
        )
        let sessionState = WatchActiveSessionState(
            kind: .focus,
            phase: .focusing,
            origin: .phone,
            totalSeconds: 1500,
            remainingSeconds: 900,
            targetEndDate: now.addingTimeInterval(900),
            soundscapeID: preset.id,
            soundscapeName: "深林雨夜",
            updatedAt: now
        )
        let stats = WatchTodayStatsSnapshot(
            todayFocusMinutes: 75,
            todaySleepMinutes: 30,
            todayBreathingMinutes: 10,
            currentStreakDays: 9,
            longestStreakDays: 14,
            dailyGoalMinutes: 60,
            topSoundscapeName: "琥珀壁炉",
            weeklyMinutes: [20, 30, 45, 60, 0, 75, 75],
            recentSessions: []
        )

        let envelope = WatchSyncStateEnvelope(
            generatedAt: now,
            origin: .phone,
            activeSoundscapeID: preset.id,
            activeSoundscapeName: "深林雨夜",
            isPhoneAudioPlaying: true,
            phoneMasterVolume: 1.5,
            activeSession: sessionState,
            todayStats: stats,
            featuredSoundscapes: [preset],
            activeThemeID: HushThemeID.tundralMoss.rawValue,
            preferredLanguageCode: "en"
        )

        let decoded = WatchSyncStateEnvelope.decodeFromWireDictionary(envelope.encodeToWireDictionary())
        XCTAssertEqual(decoded?.phoneMasterVolume, 1.0)
        XCTAssertEqual(decoded?.activeThemeID, HushThemeID.tundralMoss.rawValue)
        XCTAssertEqual(decoded?.preferredLanguageCode, "en")
        XCTAssertEqual(decoded?.todayStats.weeklyMinutes, [20, 30, 45, 60, 0, 75, 75])
        XCTAssertEqual(decoded?.activeSession?.phase, .focusing)
        XCTAssertNil(WatchSyncStateEnvelope.decodeFromWireDictionary(["corrupted": Data([0x01, 0x02])]))
    }

    func testMultiWindowRegistryIsolatesConcurrentWindowsAndRestoresUserActivity() {
        let now = SharedTestFixtures.referenceDate
        let winA = UUID()
        let winB = UUID()
        let ssID = UUID()

        let stateA = HushWindowRestorationState(
            windowID: winA,
            selectedTabRawValue: AppTab.explore.rawValue,
            splitDestinationRawValue: IPadWorkspaceDestination.radio.rawValue,
            profileSectionRawValue: IPadProfileSection.allDashboard.rawValue,
            focusedSoundscapeID: ssID,
            focusedSoundscapeName: "Midnight Cedar Rain",
            savedAt: now
        )
        let stateB = HushWindowRestorationState(
            windowID: winB,
            selectedTabRawValue: AppTab.explore.rawValue,
            splitDestinationRawValue: IPadWorkspaceDestination.soundBath.rawValue,
            profileSectionRawValue: IPadProfileSection.trendAnalytics.rawValue,
            focusedSoundscapeID: nil,
            focusedSoundscapeName: nil,
            savedAt: now.addingTimeInterval(5)
        )

        let registry = HushWindowSessionRegistry()
        registry.registerOrUpdate(stateA)
        registry.registerOrUpdate(stateB)
        XCTAssertEqual(registry.activeWindows.count, 2)
        XCTAssertEqual(registry.activeWindowsByID[winA]?.splitDestinationRawValue, IPadWorkspaceDestination.radio.rawValue)
        XCTAssertEqual(registry.activeWindowsByID[winB]?.splitDestinationRawValue, IPadWorkspaceDestination.soundBath.rawValue)

        let activity = NSUserActivity(activityType: HushWindowSceneID.restorationActivityType)
        HushWindowStateCodec.populateUserActivity(activity, from: stateA)
        let restoredA = HushWindowStateCodec.extractState(from: activity)
        XCTAssertEqual(restoredA?.windowID, winA)
        XCTAssertEqual(restoredA?.splitDestinationRawValue, IPadWorkspaceDestination.radio.rawValue)

        registry.unregister(windowID: winA)
        XCTAssertEqual(registry.activeWindows.count, 1)
    }

    // MARK: - 6. 可视化性能调节器全 5 档策略覆盖

    func testVisualizerGovernorPausesInBackgroundAndScreenLock() {
        let bg = VisualizerPerformanceGovernor.evaluate(
            context: VisualizerPerformanceContext(
                isPlaying: true,
                sceneActivity: .background,
                isLowPowerModeEnabled: false,
                thermalState: .nominal,
                activeWindowCount: 1,
                isReduceMotionEnabled: false
            )
        )
        XCTAssertEqual(bg.tier, .pausedBackground)
        XCTAssertEqual(bg.targetFPS, 0)
        XCTAssertFalse(bg.shouldRunFFTAnalysis)
        XCTAssertTrue(bg.shouldPauseTimeline)
    }

    func testVisualizerGovernorRespectsReduceMotionAndStaticSnapshot() {
        let rm = VisualizerPerformanceGovernor.evaluate(
            context: VisualizerPerformanceContext(
                isPlaying: true,
                sceneActivity: .active,
                isLowPowerModeEnabled: false,
                thermalState: .nominal,
                activeWindowCount: 1,
                isReduceMotionEnabled: true
            )
        )
        XCTAssertEqual(rm.tier, .staticReducedMotion)
        XCTAssertTrue(rm.shouldPauseTimeline)
        XCTAssertLessThanOrEqual(rm.maxParticleCount, 16)
    }

    func testVisualizerGovernorDegradesUnderThermalSeriousAndLowPower() {
        let thermal = VisualizerPerformanceGovernor.evaluate(
            context: VisualizerPerformanceContext(
                isPlaying: true,
                sceneActivity: .active,
                isLowPowerModeEnabled: false,
                thermalState: .serious,
                activeWindowCount: 1,
                isReduceMotionEnabled: false
            )
        )
        XCTAssertEqual(thermal.tier, .eco15fps)
        XCTAssertEqual(thermal.targetFPS, 15)

        let lowPower = VisualizerPerformanceGovernor.evaluate(
            context: VisualizerPerformanceContext(
                isPlaying: true,
                sceneActivity: .active,
                isLowPowerModeEnabled: true,
                thermalState: .nominal,
                activeWindowCount: 1,
                isReduceMotionEnabled: false
            )
        )
        XCTAssertEqual(lowPower.tier, .eco15fps)
    }

    func testVisualizerGovernorBalancesMultiWindowAndRunsUltra60FPSOnNominalSingleWindow() {
        let multiWin = VisualizerPerformanceGovernor.evaluate(
            context: VisualizerPerformanceContext(
                isPlaying: true,
                sceneActivity: .active,
                isLowPowerModeEnabled: false,
                thermalState: .nominal,
                activeWindowCount: 2,
                isReduceMotionEnabled: false
            )
        )
        XCTAssertEqual(multiWin.tier, .balanced30fps)
        XCTAssertEqual(multiWin.targetFPS, 30)

        let ultra = VisualizerPerformanceGovernor.evaluate(
            context: VisualizerPerformanceContext(
                isPlaying: true,
                sceneActivity: .active,
                isLowPowerModeEnabled: false,
                thermalState: .nominal,
                activeWindowCount: 1,
                isReduceMotionEnabled: false
            )
        )
        XCTAssertEqual(ultra.tier, .ultra60fps)
        XCTAssertEqual(ultra.targetFPS, 60)
        XCTAssertEqual(ultra.maxParticleCount, 120)
        XCTAssertTrue(ultra.shouldRunFFTAnalysis)
    }
}

@MainActor
private final class Step20StubAppIconService: AppIconSwitching {
    var supportsAlternateIcons: Bool { false }
    var currentAlternateIconName: String? { nil }
    func setAlternateIconName(_ iconName: String?) async -> Bool { false }
}
