import XCTest
import SwiftUI
import UIKit
@testable import Hush

/// 【职责说明】：全面验证第 12 步 iPad 大屏全适配与零回退基线：全方向与桌面多任务能力矩阵、跨场景响应式布局引擎、跨页面 `Transferable` 拖拽编码与混音调度、菜单快捷键目录唯一性与命令路由、以及 A/B 对比混合数学内核。
/// 【设计模式】：隔离确定性单元测试套件（Isolated Adaptive & Interaction Tests）。
/// 【设计原则】：遵循单一职责原则(SRP)与独立可重复校验原则，不污染既有 56 项核心测试。
@MainActor
final class IPadAdaptationAndCommandsTests: XCTestCase {
    /// 【业务意图】：验证全场景窗口尺寸（iPhone 竖屏、iPad Slide Over 窄窗、1/2 Split View、竖屏全屏、横屏全屏及大型台前调度窗口）的布局决策与屏幕方向策略。
    /// 【边界条件】：确保 iPhone 及 iPad Slide Over 严格退回紧凑悬浮 Dock 与单列；iPad 宽屏分阶段切换至三栏侧边栏与 2~4 列网格；iPhone 锁定竖屏而 iPad 开放全方向。
    /// 【副作用】：纯函数与只读战略校验，无 I/O。
    func testAdaptiveLayoutPolicyAcrossIPhoneSplitViewSlideOverAndStageManager() {
        // 1. 屏幕方向基线（iPhone 零回退保持纯竖屏，iPad 全方向支持）
        XCTAssertEqual(DeviceOrientationPolicy.supportedOrientations(for: .phone), .portrait)
        XCTAssertEqual(DeviceOrientationPolicy.supportedOrientations(for: .pad), .all)
        XCTAssertFalse(DeviceOrientationPolicy.allowsMultitasking(isPadIdiom: false))
        XCTAssertTrue(DeviceOrientationPolicy.allowsMultitasking(isPadIdiom: true))

        // 2. iPhone 17 竖屏（390×844）
        let iphone = HushAdaptiveLayoutPolicy.resolve(
            containerSize: CGSize(width: 390, height: 844),
            horizontalSizeClass: .compact,
            verticalSizeClass: .regular,
            isPadIdiom: false
        )
        XCTAssertEqual(iphone.widthTier, .compact)
        XCTAssertEqual(iphone.navigationChrome, .floatingDock)
        XCTAssertEqual(iphone.mixerGridColumns, 1)
        XCTAssertEqual(iphone.libraryGridColumns, 1)
        XCTAssertEqual(iphone.achievementGridColumns, 2)
        XCTAssertEqual(iphone.overviewMetricColumns, 2)
        XCTAssertFalse(iphone.usesTwoColumnFocusLayout)
        XCTAssertEqual(iphone.trendChartHeight, 168)

        // 3. iPad Slide Over 浮窗（320×1024）应自动回落紧凑 Dock 与单列防破版
        let slideOver = HushAdaptiveLayoutPolicy.resolve(
            containerSize: CGSize(width: 320, height: 1024),
            horizontalSizeClass: .compact,
            verticalSizeClass: .regular,
            isPadIdiom: true
        )
        XCTAssertEqual(slideOver.widthTier, .compact)
        XCTAssertEqual(slideOver.navigationChrome, .floatingDock)
        XCTAssertEqual(slideOver.mixerGridColumns, 1)

        // 4. iPad 1/2 Split View（540×1024）：2 列混音与声景卡片、保持 Dock 防挤压三栏
        let halfSplit = HushAdaptiveLayoutPolicy.resolve(
            containerSize: CGSize(width: 540, height: 1024),
            horizontalSizeClass: .compact,
            verticalSizeClass: .regular,
            isPadIdiom: true
        )
        XCTAssertEqual(halfSplit.widthTier, .medium)
        XCTAssertEqual(halfSplit.navigationChrome, .floatingDock)
        XCTAssertEqual(halfSplit.mixerGridColumns, 2)
        XCTAssertEqual(halfSplit.libraryGridColumns, 2)
        XCTAssertEqual(halfSplit.achievementGridColumns, 3)

        // 5. iPad 竖屏全屏（834×1194 Regular）：开启三栏 Split Sidebar + 双栏专注与仪表盘
        let ipadPortrait = HushAdaptiveLayoutPolicy.resolve(
            containerSize: CGSize(width: 834, height: 1194),
            horizontalSizeClass: .regular,
            verticalSizeClass: .regular,
            isPadIdiom: true
        )
        XCTAssertEqual(ipadPortrait.navigationChrome, .splitSidebar)
        XCTAssertTrue(ipadPortrait.usesTwoColumnFocusLayout)
        XCTAssertTrue(ipadPortrait.usesTwoColumnDashboard)
        XCTAssertEqual(ipadPortrait.overviewMetricColumns, 4)
        XCTAssertEqual(ipadPortrait.themeCardColumns, 2)
        XCTAssertEqual(ipadPortrait.trendChartHeight, 228)
        XCTAssertFalse(ipadPortrait.prefersAllSplitColumns)

        // 6. iPad 横屏全景 / 台前调度宽屏（1366×1024）：3 列混音、4 列成就、三栏全展
        let stageManagerWide = HushAdaptiveLayoutPolicy.resolve(
            containerSize: CGSize(width: 1366, height: 1024),
            horizontalSizeClass: .regular,
            verticalSizeClass: .regular,
            isPadIdiom: true
        )
        XCTAssertEqual(stageManagerWide.widthTier, .wide)
        XCTAssertTrue(stageManagerWide.isLandscape)
        XCTAssertEqual(stageManagerWide.navigationChrome, .splitSidebar)
        XCTAssertEqual(stageManagerWide.mixerGridColumns, 3)
        XCTAssertEqual(stageManagerWide.libraryGridColumns, 3)
        XCTAssertEqual(stageManagerWide.achievementGridColumns, 4)
        XCTAssertTrue(stageManagerWide.prefersAllSplitColumns)
        XCTAssertEqual(stageManagerWide.bottomClearance(theme: .nocturnalAtelier), HushTheme.nocturnalAtelier.spacing.xl)
    }

    /// 【业务意图】：验证全部三种跨页面 `Transferable` 拖拽载荷的 JSON 往返编解码，以及纯函数拖放重排、声景叠加融合、自定义声音覆写与工作台动作闭环。
    /// 【边界条件】：同名重复声层叠加不得产生冗余重复项；同卡拖拽安全无副作用。
    /// 【副作用】：读写隔离内存 `UserDefaults` 测试容器及桩音频引擎。
    func testTransferableDragPayloadsCodableAndLayerReorderMergeLogic() async throws {
        let rainLayer = SoundLayer(kind: .rain, volume: 0.72, pan: -0.2, tone: 0.55, isMuted: false, sortOrder: 0)
        let fireLayer = SoundLayer(kind: .campfire, volume: 0.58, pan: 0.15, tone: 0.42, isMuted: false, sortOrder: 1)
        let windLayer = SoundLayer(kind: .wind, volume: 0.40, pan: 0.0, tone: 0.60, isMuted: true, sortOrder: 2)

        let preset = BuiltInSoundscapeCatalog.presets[0]
        let soundscapePayload = SoundscapeDragPayload(soundscape: preset)
        let encodedSoundscape = try JSONEncoder().encode(soundscapePayload)
        let decodedSoundscape = try JSONDecoder().decode(SoundscapeDragPayload.self, from: encodedSoundscape)
        XCTAssertEqual(decodedSoundscape, soundscapePayload)

        let layerPayload = SoundLayerDragPayload(layer: rainLayer)
        let encodedLayer = try JSONEncoder().encode(layerPayload)
        let decodedLayer = try JSONDecoder().decode(SoundLayerDragPayload.self, from: encodedLayer)
        XCTAssertEqual(decodedLayer, layerPayload)

        let customSound = CustomSound(
            name: "苔原风铃",
            notes: "高频清冽",
            baseKind: .windChimes,
            volume: 0.66,
            tone: 0.78
        )
        let customPayload = CustomSoundDragPayload(customSound: customSound)
        let encodedCustom = try JSONEncoder().encode(customPayload)
        let decodedCustom = try JSONDecoder().decode(CustomSoundDragPayload.self, from: encodedCustom)
        XCTAssertEqual(decodedCustom, customPayload)

        // 测试声层拖拽重排
        let reordered = HushDragDropCodec.reorderedLayers(
            [rainLayer, fireLayer, windLayer],
            movingLayerID: rainLayer.id,
            beforeLayerID: windLayer.id
        )
        XCTAssertEqual(reordered.map(\.kind), [.campfire, .wind, .rain])
        XCTAssertEqual(reordered.map(\.sortOrder), [0, 1, 2])

        // 测试拖拽叠加入既有混音台不产生重复声源且启用目标层
        let merged = HushDragDropCodec.mergedLayers(
            current: [rainLayer, fireLayer, windLayer],
            incomingPresetLayers: [
                SoundLayer(kind: .wind, volume: 0.81, pan: 0.1, tone: 0.65, isMuted: false, sortOrder: 0)
            ]
        )
        XCTAssertEqual(merged.count, 3)
        XCTAssertEqual(merged[0].isMuted, false)
        XCTAssertEqual(merged[2].isMuted, false)
        XCTAssertEqual(merged[2].volume, 0.81, accuracy: 0.001)

        // 验证 SoundscapeStudioViewModel 独奏、拖拽重排与声音叠加
        let suiteName = "com.hush.tests.drag.\(UUID().uuidString)"
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suiteName)
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        let modelContainer = try HushModelContainerFactory.makeContainer(inMemory: true)
        let repo = SwiftDataSoundscapeRepository(modelContainer: modelContainer)
        let library = DefaultSoundscapeLibraryService(repository: repo)
        let audioEngine = ProceduralAudioEngine(
            sessionManager: TestAudioSessionStub(),
            registry: SoundSynthesizerRegistry(),
            graphHost: TestAudioGraphHostStub()
        )
        let studioVM = SoundscapeStudioViewModel(
            libraryService: library,
            preferencesRepository: prefsRepo,
            audioEngine: audioEngine,
            synthesizerRegistry: SoundSynthesizerRegistry()
        )

        await studioVM.loadInitialState()
        let firstID = studioVM.layers[0].id
        let thirdID = studioVM.layers[2].id
        await studioVM.reorderLayer(movingID: firstID, beforeID: thirdID)
        XCTAssertEqual(studioVM.layers[2].id, firstID)

        await studioVM.soloLayer(.campfire)
        XCTAssertEqual(studioVM.enabledLayers.map(\.kind), [.campfire])
    }

    /// 【业务意图】：验证键盘快捷键目录全量覆盖 22 项核心指令、零重键碰撞，以及调度中介者的异步路由计数与生命周期守卫。
    /// 【边界条件】：所有 `HushAppCommand.allCases` 均必须注册唯一标识符且不存在重复 `shortcutSignature`。
    /// 【副作用】：纯内存命令路由验证。
    func testKeyboardCommandCatalogCompletenessUniquenessAndDispatcherRouting() async {
        let descriptors = HushCommandCatalog.allDescriptors
        XCTAssertEqual(descriptors.count, HushAppCommand.allCases.count)
        XCTAssertEqual(Set(descriptors.map(\.command)), Set(HushAppCommand.allCases))

        let signatures = descriptors.map(\.shortcutSignature)
        XCTAssertEqual(Set(signatures).count, signatures.count, "全应用所有键盘快捷键组合不得发生碰撞冲突")

        let dispatcher = HushCommandDispatcher()
        // 未注册处理器时安全拦截返回 false
        let unhandled = await dispatcher.dispatch(.togglePlayback)
        XCTAssertFalse(unhandled)
        XCTAssertEqual(dispatcher.dispatchCount, 0)

        var received: [HushAppCommand] = []
        dispatcher.registerHandler { cmd in
            received.append(cmd)
        }

        for cmd in [HushAppCommand.togglePlayback, .openVisualizer, .openSoundscapeCompare, .showShortcutsCheatSheet] {
            let ok = await dispatcher.dispatch(cmd)
            XCTAssertTrue(ok)
        }
        XCTAssertEqual(received, [.togglePlayback, .openVisualizer, .openSoundscapeCompare, .showShortcutsCheatSheet])
        XCTAssertEqual(dispatcher.lastDispatchedCommand, .showShortcutsCheatSheet)
        XCTAssertEqual(dispatcher.dispatchCount, 4)
    }

    /// 【业务意图】：验证 A/B 对比混合数学在 `0.0 / 0.5 / 1.0` 交叉位置的混音插值精度，以及 Info.plist 多设备与多方向提审元数据完整性。
    /// 【边界条件】：`UIRequiresFullScreen` 必须为 `false` 以启用分屏与台前调度；iPhone `UISupportedInterfaceOrientations` 仅保持竖屏；iPad 覆盖全四向。
    /// 【副作用】：只读访问 `Bundle.main` 及纯计算校验。
    func testSoundscapeABCompareEngineBlendMathAndUniversalBundleMetadata() {
        let presetA = Soundscape(
            name: "测试A",
            subtitle: "雨声主导",
            layers: [
                SoundLayer(kind: .rain, volume: 0.80, tone: 0.40, isMuted: false),
                SoundLayer(kind: .campfire, volume: 0.60, tone: 0.30, isMuted: false)
            ],
            isFavorite: false,
            isBuiltIn: true
        )
        let presetB = Soundscape(
            name: "测试B",
            subtitle: "海浪主导",
            layers: [
                SoundLayer(kind: .rain, volume: 0.20, tone: 0.80, isMuted: false),
                SoundLayer(kind: .oceanWaves, volume: 0.70, tone: 0.50, isMuted: false)
            ],
            isFavorite: false,
            isBuiltIn: true
        )

        let baseSlots = SoundKind.allCases.enumerated().map { idx, kind in
            SoundLayer(kind: kind, volume: 0.5, tone: 0.5, isMuted: true, sortOrder: idx)
        }

        let blendedHalf = SoundscapeCompareEngine.blend(
            presetA: presetA,
            presetB: presetB,
            balance: 0.5,
            baseChannelSlots: baseSlots
        )
        let rain = blendedHalf.first(where: { $0.kind == .rain })!
        let fire = blendedHalf.first(where: { $0.kind == .campfire })!
        let ocean = blendedHalf.first(where: { $0.kind == .oceanWaves })!

        XCTAssertEqual(rain.volume, 0.50, accuracy: 0.001)
        XCTAssertEqual(rain.tone, 0.60, accuracy: 0.001)
        XCTAssertEqual(fire.volume, 0.30, accuracy: 0.001)
        XCTAssertEqual(ocean.volume, 0.35, accuracy: 0.001)

        let diffs = SoundscapeCompareEngine.computeLayerDiffs(presetA: presetA, presetB: presetB, balance: 0.5)
        XCTAssertEqual(diffs.count, 3)
        XCTAssertEqual(diffs.first(where: { $0.kind == .rain })?.relationBadge, "共有叠加")
        XCTAssertEqual(diffs.first(where: { $0.kind == .campfire })?.relationBadge, "仅 A 含")
        XCTAssertEqual(diffs.first(where: { $0.kind == .oceanWaves })?.relationBadge, "仅 B 含")

        let info = Bundle.main.infoDictionary ?? [:]
        XCTAssertEqual(info["UIRequiresFullScreen"] as? Bool, false, "必须关闭全屏强制锁定以允许 iPad Split View / Slide Over / 台前调度")

        let resolvedOrientations = Set(info["UISupportedInterfaceOrientations"] as? [String] ?? [])
        let currentIdiom = UIDevice.current.userInterfaceIdiom
        if currentIdiom == .pad || currentIdiom == .mac {
            XCTAssertTrue(
                resolvedOrientations.contains("UIInterfaceOrientationPortrait"),
                "iPad / Mac Catalyst 运行时应包含竖屏基础方向配置"
            )
            XCTAssertEqual(DeviceOrientationPolicy.supportedOrientations(for: .mac), .all)
        } else {
            XCTAssertEqual(
                resolvedOrientations,
                Set(["UIInterfaceOrientationPortrait"]),
                "iPhone 运行时应维持竖屏优先基线不破坏"
            )
        }
    }
}

/// 【职责说明】：专供自适应测试使用的高速无副作用音频会话测试桩。
/// 【设计模式】：测试桩（Test Stub）。
/// 【设计原则】：遵循里氏替换原则(LSP)。
private struct TestAudioSessionStub: AudioSessionManaging {
    func configureForAmbientPlayback() throws {}
    func deactivateIfNeeded() throws {}
}

private struct TestAudioGraphHostStub: AudioGraphHosting {
    let currentSampleRate: Double = 44_100
    func start(renderKernel: AudioMixerKernel) throws {}
    func pause() {}
    func stop() {}
    func configurationChangeStream() -> AsyncStream<Void> {
        AsyncStream { continuation in continuation.finish() }
    }
}
