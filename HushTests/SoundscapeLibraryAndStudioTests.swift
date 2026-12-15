import XCTest
@testable import Hush

/// 【职责说明】：全面验证第 3 步声景库服务（内置预设幂等写入、CRUD 校验）及声景工作室 ViewModel 的切换、冷启动恢复与保存/重命名/删除流程。
/// 【设计模式】：隔离测试夹具（SwiftData 内存容器 + 独立 UserDefaults Suite + Spy 音频引擎与事件总线）。
/// 【设计原则】：遵循单一职责原则(SRP)与可重复确定性测试原则。
final class SoundscapeLibraryAndStudioTests: XCTestCase {
    /// 【业务意图】：验证内置预设首次写入幂等性，且二次启动不会覆盖用户对内置预设设置的收藏标记。
    /// 【边界条件】：重复调用 `seedBuiltInPresetsIfNeeded()` 两次，核对数量不变且收藏保留。
    /// 【副作用】：仅操作内存 `ModelContainer`。
    func testBuiltInPresetSeedingIsIdempotentAndPreservesFavorites() async throws {
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let repository = SwiftDataSoundscapeRepository(modelContainer: container)
        let service = DefaultSoundscapeLibraryService(repository: repository)

        let firstLoad = try await service.seedBuiltInPresetsIfNeeded()
        XCTAssertEqual(firstLoad.count, BuiltInSoundscapeCatalog.presets.count)

        let coastal = try XCTUnwrap(firstLoad.first(where: { $0.name == "海岸日出" }))
        XCTAssertFalse(coastal.isFavorite)

        let toggled = try await service.toggleFavorite(id: coastal.id)
        XCTAssertTrue(toggled.isFavorite)

        // 模拟二次冷启动重复播种内置预设
        let secondLoad = try await service.seedBuiltInPresetsIfNeeded()
        XCTAssertEqual(secondLoad.count, BuiltInSoundscapeCatalog.presets.count)
        let reloadedCoastal = try XCTUnwrap(secondLoad.first(where: { $0.id == coastal.id }))
        XCTAssertTrue(reloadedCoastal.isFavorite, "内置预设的收藏状态在二次初始化时必须保留")
    }

    /// 【业务意图】：验证用户自定义声景的创建、校验（空名/全静音拦截）、重命名、删除以及对内置预设的保护。
    /// 【边界条件】：验证删除与重命名内置预设均抛出 `HushError.invalidParameter`。
    /// 【副作用】：仅操作内存 `ModelContainer`。
    func testCustomSoundscapeCRUDAndBuiltInDeleteProtection() async throws {
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let repository = SwiftDataSoundscapeRepository(modelContainer: container)
        let service = DefaultSoundscapeLibraryService(repository: repository)

        let seeded = try await service.seedBuiltInPresetsIfNeeded()
        let builtIn = try XCTUnwrap(seeded.first)

        // 内置预设不可删除或重命名
        do {
            try await service.deleteSoundscape(id: builtIn.id)
            XCTFail("内置预设应禁止删除")
        } catch let error as HushError {
            XCTAssertEqual(error, .invalidParameter("内置预设声景不可删除"))
        }

        do {
            _ = try await service.renameSoundscape(id: builtIn.id, newName: "新名字", newSubtitle: "")
            XCTFail("内置预设应禁止重命名")
        } catch let error as HushError {
            XCTAssertEqual(error, .invalidParameter("内置预设声景不支持重命名"))
        }

        // 全静音声层禁止保存
        do {
            _ = try await service.saveCustomSoundscape(
                name: "无效声景",
                subtitle: "",
                layers: [SoundLayer(kind: .rain, volume: 0.7, isMuted: true, sortOrder: 0)]
            )
            XCTFail("全静音声层应禁止保存")
        } catch let error as HushError {
            XCTAssertEqual(error, .invalidParameter("请先至少开启一个声层后再保存为声景"))
        }

        // 创建 -> 重命名 -> 删除完整闭环
        let created = try await service.saveCustomSoundscape(
            name: "深夜自习室",
            subtitle: "",
            layers: [
                SoundLayer(kind: .pinkNoise, volume: 0.55, isMuted: false, sortOrder: 0),
                SoundLayer(kind: .rain, volume: 0.45, isMuted: false, sortOrder: 1),
                SoundLayer(kind: .thunder, volume: 0.30, isMuted: true, sortOrder: 2)
            ]
        )
        XCTAssertFalse(created.isBuiltIn)
        XCTAssertEqual(created.layers.count, 2)
        XCTAssertEqual(created.subtitle, "粉红噪音 · 夜雨")

        let renamed = try await service.renameSoundscape(id: created.id, newName: "黎明书桌", newSubtitle: "晨雨轻响")
        XCTAssertEqual(renamed.name, "黎明书桌")
        XCTAssertEqual(renamed.subtitle, "晨雨轻响")

        try await service.deleteSoundscape(id: created.id)
        let fetchedAfterDelete = try await repository.fetch(id: created.id)
        XCTAssertNil(fetchedAfterDelete)
    }

    /// 【业务意图】：验证声景切换时 ViewModel 保持 9 路稳定通道 ID 不变（确保内核平滑过渡）并发布领域事件。
    /// 【边界条件】：验证目标预设声层精确映射开启，其余声源平滑静音。
    /// 【副作用】：操作内存仓储与测试 Spy 引擎。
    @MainActor
    func testStudioViewModelPresetSwitchingAppliesMixAndPublishesEvent() async throws {
        let suiteName = "com.hush.tests.\(UUID().uuidString)"
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suiteName)
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let libraryService = DefaultSoundscapeLibraryService(repository: SwiftDataSoundscapeRepository(modelContainer: container))
        let spyEngine = SpyAudioEngine()
        let spyEvents = SpyEventPublisher()
        let registry = SoundSynthesizerRegistry()

        let vm = SoundscapeStudioViewModel(
            libraryService: libraryService,
            preferencesRepository: prefsRepo,
            audioEngine: spyEngine,
            synthesizerRegistry: registry,
            sensoryFeedback: nil,
            eventPublisher: spyEvents
        )

        await vm.loadInitialState()
        let initialChannelIDs = vm.layers.map(\.id)
        XCTAssertEqual(initialChannelIDs.count, SoundKind.allCases.count)

        let stormPreset = try XCTUnwrap(vm.soundscapes.first(where: { $0.name == "风暴孤岛" }))
        await vm.selectSoundscape(stormPreset, autoPlay: true)

        XCTAssertEqual(vm.activeSoundscapeID, stormPreset.id)
        XCTAssertEqual(vm.layers.map(\.id), initialChannelIDs, "切换预设时通道 UUID 必须保持稳定以复用音频内核平滑过渡")
        XCTAssertFalse(vm.hasUnsavedChanges)

        let enabledKinds = Set(vm.enabledLayers.map(\.kind))
        XCTAssertEqual(enabledKinds, [.rain, .thunder, .oceanWaves])

        let startCalls = await spyEngine.startCallCount
        XCTAssertEqual(startCalls, 1)

        let publishedEvents = await spyEvents.events
        XCTAssertTrue(publishedEvents.contains(.soundscapeSelected(stormPreset.id)))
    }

    /// 【业务意图】：验证冷启动自动恢复上一次选中的声景、未保存微调及主音量，同时不擅自强行出声。
    /// 【边界条件】：模拟第一次运行修改参数落盘后，重建全新 `SoundscapeStudioViewModel` 实例冷启动恢复。
    /// 【副作用】：操作独立测试 Suite `UserDefaults` 与内存 `ModelContainer`。
    @MainActor
    func testStudioViewModelColdStartRestoresLastMixAndActiveSoundscape() async throws {
        let suiteName = "com.hush.tests.\(UUID().uuidString)"
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suiteName)
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let libraryService = DefaultSoundscapeLibraryService(repository: SwiftDataSoundscapeRepository(modelContainer: container))
        let registry = SoundSynthesizerRegistry()

        // 第一次会话：选择「壁炉书房」，微调主音量并额外点亮风铃
        let firstEngine = SpyAudioEngine()
        let firstVM = SoundscapeStudioViewModel(
            libraryService: libraryService,
            preferencesRepository: prefsRepo,
            audioEngine: firstEngine,
            synthesizerRegistry: registry
        )
        await firstVM.loadInitialState()
        let hearth = try XCTUnwrap(firstVM.soundscapes.first(where: { $0.name == "壁炉书房" }))
        await firstVM.selectSoundscape(hearth, autoPlay: false)
        await firstVM.setMasterVolume(0.42)
        await firstVM.toggleLayer(.windChimes)
        await firstVM.setLayerVolume(.campfire, volume: 0.91)
        firstVM.commitPreferencesSnapshot()
        XCTAssertTrue(firstVM.hasUnsavedChanges)

        // 第二次冷启动：全新 ViewModel 实例应完整恢复上述状态，且冷启动不自动 start()
        let secondEngine = SpyAudioEngine()
        let secondVM = SoundscapeStudioViewModel(
            libraryService: libraryService,
            preferencesRepository: prefsRepo,
            audioEngine: secondEngine,
            synthesizerRegistry: registry
        )
        await secondVM.loadInitialState()

        XCTAssertEqual(secondVM.activeSoundscapeID, hearth.id)
        XCTAssertEqual(secondVM.masterVolume, 0.42, accuracy: 0.001)
        XCTAssertTrue(secondVM.hasUnsavedChanges)
        let campfireLayer = try XCTUnwrap(secondVM.layers.first(where: { $0.kind == .campfire }))
        let chimesLayer = try XCTUnwrap(secondVM.layers.first(where: { $0.kind == .windChimes }))
        XCTAssertEqual(campfireLayer.volume, 0.91, accuracy: 0.001)
        XCTAssertFalse(chimesLayer.isMuted)

        let secondEngineStarts = await secondEngine.startCallCount
        XCTAssertEqual(secondEngineStarts, 0, "冷启动恢复应预装载拓扑而非未经用户点击擅自出声")
    }

    /// 【业务意图】：验证 ViewModel 层的保存当前混音、重命名、收藏排序与删除自定义声景完整用户流程。
    /// 【边界条件】：删除当前激活自定义声景后，`activeSoundscapeID` 安全置空且不中断现有工作台声层。
    /// 【副作用】：操作内存仓储与测试 Suite。
    @MainActor
    func testStudioViewModelSaveRenameDeleteCustomSoundscapeFlow() async throws {
        let suiteName = "com.hush.tests.\(UUID().uuidString)"
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suiteName)
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let libraryService = DefaultSoundscapeLibraryService(repository: SwiftDataSoundscapeRepository(modelContainer: container))
        let spyEngine = SpyAudioEngine()
        let registry = SoundSynthesizerRegistry()

        let vm = SoundscapeStudioViewModel(
            libraryService: libraryService,
            preferencesRepository: prefsRepo,
            audioEngine: spyEngine,
            synthesizerRegistry: registry
        )
        await vm.loadInitialState()

        await vm.silenceAllLayers()
        await vm.toggleLayer(.oceanWaves)
        await vm.setLayerVolume(.oceanWaves, volume: 0.77)

        vm.presentSaveCurrentMixSheet()
        XCTAssertNotNil(vm.editorMode)

        await vm.submitEditor(name: "夜航船舱", subtitle: "轻柔海涌陪伴")
        XCTAssertNil(vm.editorMode)

        let savedCustom = try XCTUnwrap(vm.soundscapes.first(where: { $0.name == "夜航船舱" }))
        XCTAssertEqual(vm.activeSoundscapeID, savedCustom.id)
        XCTAssertFalse(vm.hasUnsavedChanges)

        vm.presentRenameSheet(for: savedCustom)
        await vm.submitEditor(name: "静海独行", subtitle: "深海孤帆")
        let renamed = try XCTUnwrap(vm.soundscapes.first(where: { $0.id == savedCustom.id }))
        XCTAssertEqual(renamed.name, "静海独行")

        vm.requestDelete(renamed)
        await vm.confirmDelete()
        XCTAssertNil(vm.soundscapes.first(where: { $0.id == savedCustom.id }))
        XCTAssertNil(vm.activeSoundscapeID)
        XCTAssertEqual(vm.enabledLayers.map(\.kind), [.oceanWaves], "删除档案不应清空工作台当前混音")
    }
}

// MARK: - 测试专用 Spy 替身

/// 【职责说明】：用于验证 ViewModel 与音频引擎交互次数与参数同步的轻量 Spy 引擎实现。
/// 【设计模式】：测试替身（Spy）。
/// 【设计原则】：遵循里氏替换原则(LSP)，完整实现 `AudioEngineControlling` 协议。
private actor SpyAudioEngine: AudioEngineControlling {
    private(set) var startCallCount: Int = 0
    private(set) var pauseCallCount: Int = 0
    private(set) var stopCallCount: Int = 0
    private(set) var appliedLayersHistory: [[SoundLayer]] = []

    private var state: AudioEngineLifecycleState = .idle
    private var masterVolume: Double = 0.85
    private var activeLayers: [SoundLayer] = []
    private var continuations: [UUID: AsyncStream<AudioEngineSnapshot>.Continuation] = [:]

    func start() async throws {
        startCallCount += 1
        state = .playing
        emit()
    }

    func pause() async {
        pauseCallCount += 1
        state = .paused
        emit()
    }

    func stop() async {
        stopCallCount += 1
        state = .idle
        emit()
    }

    func applyLayers(_ layers: [SoundLayer]) async {
        activeLayers = layers
        appliedLayersHistory.append(layers)
        emit()
    }

    func setMasterVolume(_ volume: Double) async {
        masterVolume = min(max(volume, 0.0), 1.0)
        emit()
    }

    func fadeOutAndStop(durationSeconds: Int) async {
        state = .idle
        emit()
    }

    func currentSnapshot() async -> AudioEngineSnapshot {
        AudioEngineSnapshot(
            state: state,
            masterVolume: masterVolume,
            activeLayerCount: activeLayers.filter { !$0.isMuted }.count,
            sampleRate: 48_000
        )
    }

    func snapshotStream() async -> AsyncStream<AudioEngineSnapshot> {
        let token = UUID()
        let initial = await currentSnapshot()
        return AsyncStream { continuation in
            continuations[token] = continuation
            continuation.yield(initial)
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeContinuation(token) }
            }
        }
    }

    private func removeContinuation(_ token: UUID) {
        continuations.removeValue(forKey: token)
    }

    private func emit() {
        let snap = AudioEngineSnapshot(
            state: state,
            masterVolume: masterVolume,
            activeLayerCount: activeLayers.filter { !$0.isMuted }.count,
            sampleRate: 48_000
        )
        for continuation in continuations.values {
            continuation.yield(snap)
        }
    }
}

/// 【职责说明】：记录 ViewModel 发出的跨模块领域事件的测试 Spy。
/// 【设计模式】：测试替身（Spy）。
/// 【设计原则】：遵循接口隔离原则(ISP)，仅实现 `DomainEventPublishing`。
private actor SpyEventPublisher: DomainEventPublishing {
    private(set) var events: [HushDomainEvent] = []

    func publish(_ event: HushDomainEvent) async {
        events.append(event)
    }
}
