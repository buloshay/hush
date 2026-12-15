import Foundation
import Observation

/// 【职责说明】：声景工作室全量业务状态与用例协调器，统筹 9 路程序化混音、声景库 CRUD、冷启动状态恢复与平滑场景切换。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 依赖注入（DI）+ 观察者模式（Observer）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与迪米特法则(LoD)，全部业务逻辑与持久化均在 ViewModel 层闭环。
@MainActor
@Observable
public final class SoundscapeStudioViewModel {
    private let libraryService: SoundscapeLibraryManaging
    private let preferencesRepository: PreferencesRepository
    private let audioEngine: AudioEngineControlling
    private let synthesizerRegistry: SoundSynthesizerRegistry
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let eventPublisher: DomainEventPublishing?
    private let customSoundRepository: CustomSoundRepository?
    private let mixExporter: MixExporting?
    private let sessionRepository: FocusSessionRepository?
    /// 全局创作者权益门禁提供方（可选注入；为 `nil` 时保留全解锁行为以兼容已有单测）
    public let entitlementManager: StoreEntitlementManager?

    /// 共享的独立睡眠定时器控制器（可选注入，供页眉快捷抽屉使用）
    public let sleepTimer: SleepTimerController?

    /// 工作室当前选中的子分段（混音台 / 声景库）
    public var selectedSection: StudioSection = .mixer
    /// 声景库当前筛选条件
    public var libraryFilter: SoundscapeLibraryFilter = .all
    /// 声景保存或重命名弹窗驱动模式
    public var editorMode: SoundscapeEditorMode?
    /// 等待二次确认删除的用户自建声景
    public var pendingDeleteSoundscape: Soundscape?
    /// 当前选中生成海报长图分享的声景
    public var sharingSoundscape: Soundscape?
    /// 当前弹出的紧凑 `HUSH1` 分享码导出 Sheet 视图模型
    public var activeShareCodeViewModel: SoundscapeShareSheetViewModel?
    /// 当前弹出的 `HUSH1` 分享码导入冲突解决 Sheet 视图模型
    public var activeImportCodeViewModel: SoundscapeImportSheetViewModel?
    /// 供声景海报可选附带的个人统计概览快照
    public private(set) var sharingOverviewSnapshot: ProfileStatisticsOverview?
    /// 是否弹出睡眠定时器快捷设置抽屉
    public var isSleepTimerSheetPresented: Bool = false
    /// 是否弹出「声音设计工作室」独立工作台
    public var isSoundDesignStudioPresented: Bool = false
    /// 是否弹出「全局空间混响总线」调控抽屉
    public var isReverbSheetPresented: Bool = false
    /// 是否弹出「离线混音导出」模态工作台
    public var isMixExportSheetPresented: Bool = false
    /// 是否弹出创作者版升级付费墙（温和不打扰触发）
    public var isPaywallPresented: Bool = false
    /// 是否弹出全屏高级声波与实时 FFT 可视化工作台（供紧凑端使用）
    public var isVisualizerPresented: Bool = false
    /// 当前活跃的声音设计子工作台视图模型（随弹窗生命周期创建与释放）
    public private(set) var activeSoundDesignViewModel: SoundDesignStudioViewModel?
    /// 当前活跃的离线导出子工作台视图模型（随弹窗生命周期创建与释放）
    public private(set) var activeMixExportViewModel: MixExportViewModel?
    /// 全局 Schroeder 空间混响总线配置
    public var reverbConfig: ReverbBusConfig = .off

    /// 工作室骨架/状态汇总快照
    public private(set) var snapshot: SoundscapeStudioSnapshot = .initial
    /// 当前引擎生命周期状态
    public private(set) var engineState: AudioEngineLifecycleState = .idle
    /// 当前活跃（未静音）声层数
    public private(set) var activeLayerCount: Int = 0
    /// 全局主输出增益（0.0 ~ 1.0）
    public private(set) var masterVolume: Double = 0.85
    /// 混音台 9 路稳定声层状态（保持通道 ID 稳定以实现平滑过渡）
    public private(set) var layers: [SoundLayer]
    /// 全量已加载并按规则排序的声景列表
    public private(set) var soundscapes: [Soundscape] = []
    /// 声音设计工作室保存的自定义声音配方（用于 iPad 侧栏展示及跨页拖入混音台）
    public private(set) var savedCustomSounds: [CustomSound] = []
    /// 当前选中的声景预设 ID
    public private(set) var activeSoundscapeID: UUID?
    /// 声源技术描述映射
    public private(set) var algorithmDescriptions: [SoundKind: String] = [:]
    /// 非致命错误提示横幅
    public private(set) var statusBannerMessage: String?
    /// 操作反馈轻提示文本
    public private(set) var toastMessage: String?

    private var registeredKindsCount: Int = 0
    private var snapshotMonitorTask: Task<Void, Never>?
    private var toastDismissTask: Task<Void, Never>?
    private var hasCompletedInitialLoad: Bool = false
    private var wasPlayingBeforeSoundDesign: Bool = false

    /// 【业务意图】：由组合根注入声景库服务、偏好仓储、音频引擎、策略注册表、触觉服务、领域事件发布器及扩展工具服务。
    /// 【边界条件】：严禁在 ViewModel 中直接触碰 SwiftData 容器或系统通知中心；扩展仓储/导出器允许为空以兼容存量单测。
    /// 【副作用】：初始化 20 路稳定通道 ID 槽位。
    public init(
        libraryService: SoundscapeLibraryManaging,
        preferencesRepository: PreferencesRepository,
        audioEngine: AudioEngineControlling,
        synthesizerRegistry: SoundSynthesizerRegistry,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        eventPublisher: DomainEventPublishing? = nil,
        sleepTimer: SleepTimerController? = nil,
        customSoundRepository: CustomSoundRepository? = nil,
        mixExporter: MixExporting? = nil,
        sessionRepository: FocusSessionRepository? = nil,
        entitlementManager: StoreEntitlementManager? = nil
    ) {
        self.libraryService = libraryService
        self.preferencesRepository = preferencesRepository
        self.audioEngine = audioEngine
        self.synthesizerRegistry = synthesizerRegistry
        self.sensoryFeedback = sensoryFeedback
        self.eventPublisher = eventPublisher
        self.sleepTimer = sleepTimer
        self.customSoundRepository = customSoundRepository
        self.mixExporter = mixExporter
        self.sessionRepository = sessionRepository
        self.entitlementManager = entitlementManager
        self.layers = Self.makeInitialChannelSlots()
    }

    // MARK: - 派生只读展示属性

    /// 【业务意图】：根据当前筛选条件返回可展示的声景集合。
    /// 【边界条件】：无外部状态修改。
    /// 【副作用】：纯筛选计算。
    public var filteredSoundscapes: [Soundscape] {
        switch libraryFilter {
        case .all:
            return soundscapes
        case .favorites:
            return soundscapes.filter(\.isFavorite)
        case .builtIn:
            return soundscapes.filter(\.isBuiltIn)
        case .custom:
            return soundscapes.filter { !$0.isBuiltIn }
        }
    }

    /// 【业务意图】：查找当前激活的声景实体。
    /// 【边界条件】：未选中或已被删除时返回 `nil`。
    /// 【副作用】：纯查询计算。
    public var activeSoundscape: Soundscape? {
        guard let activeSoundscapeID else { return nil }
        return soundscapes.first { $0.id == activeSoundscapeID }
    }

    /// 【业务意图】：返回顶部页眉当前激活声景标题，未匹配预设时展示「自由声景」。
    /// 【边界条件】：始终返回非空中文标题。
    /// 【副作用】：纯计算。
    public var activeSoundscapeTitle: String {
        activeSoundscape?.name ?? "自由混音"
    }

    /// 【业务意图】：返回当前有效开启（未静音且音量 > 0）的声层集合，供存储或卡片摘要预览。
    /// 【边界条件】：按 `sortOrder` 排序。
    /// 【副作用】：纯计算。
    public var enabledLayers: [SoundLayer] {
        layers.filter { !$0.isMuted && $0.volume > 0.001 }
    }

    /// 【业务意图】：判断工作台当前声层配置是否相对于选中声景预设产生过微调。
    /// 【边界条件】：若存在活跃声层但未关联任何预设，返回 `true`。
    /// 【副作用】：纯对比计算。
    public var hasUnsavedChanges: Bool {
        let currentActive = enabledLayers
        guard let preset = activeSoundscape else {
            return !currentActive.isEmpty
        }

        let presetActive = preset.layers.filter { !$0.isMuted && $0.volume > 0.001 }
        if currentActive.count != presetActive.count {
            return true
        }

        for layer in currentActive {
            guard let matched = presetActive.first(where: { $0.kind == layer.kind }) else {
                return true
            }
            if abs(matched.volume - layer.volume) > 0.015 || abs(matched.tone - layer.tone) > 0.015 {
                return true
            }
            if layer.kind == .binauralBeats {
                let lhsCfg = matched.resolvedBinauralConfig
                let rhsCfg = layer.resolvedBinauralConfig
                if abs(lhsCfg.carrierFrequencyHz - rhsCfg.carrierFrequencyHz) > 0.5 ||
                    abs(lhsCfg.beatFrequencyHz - rhsCfg.beatFrequencyHz) > 0.1 {
                    return true
                }
            }
        }
        return false
    }

    // MARK: - 初始化与冷启动恢复

    /// 【业务意图】：执行冷启动初始化：幂等写入内置预设、恢复上次关闭前的声景/混音状态并启动引擎快照订阅。
    /// 【边界条件】：多次视图重现时仅执行一次冷启动恢复，防止覆盖运行中用户的实时混音调节；保持待机 `.idle` 不强制自动播放。
    /// 【副作用】：可能向 SwiftData 写入初始预设，并预同步混音参数到音频引擎。
    public func loadInitialState() async {
        let strategies = await synthesizerRegistry.allStrategies()
        registeredKindsCount = strategies.count
        for (kind, strategy) in strategies {
            algorithmDescriptions[kind] = strategy.displayAlgorithmName
        }

        if !hasCompletedInitialLoad {
            hasCompletedInitialLoad = true
            do {
                soundscapes = try await libraryService.seedBuiltInPresetsIfNeeded()
                statusBannerMessage = nil
            } catch {
                soundscapes = []
                statusBannerMessage = error.localizedDescription
            }

            restoreColdStartSession()
            await reloadSavedCustomSounds()
            await audioEngine.setMasterVolume(masterVolume)
            await audioEngine.setReverbConfig(reverbConfig)
            await audioEngine.applyLayers(layers)
        } else {
            await refreshSoundscapesList()
            await reloadSavedCustomSounds()
        }

        let initialEngineSnapshot = await audioEngine.currentSnapshot()
        applyEngineSnapshot(initialEngineSnapshot)
        startSnapshotMonitoringIfNeeded()
    }

    // MARK: - 主控与声层混音交互

    /// 【业务意图】：切换工作室顶部子导航分段（混音台 / 声景库）。
    /// 【边界条件】：重复选中当前项不触发多余反馈。
    /// 【副作用】：变更 `selectedSection` 并触发轻微触觉反馈。
    public func selectSection(_ section: StudioSection) {
        guard selectedSection != section else { return }
        selectedSection = section
        sensoryFeedback?.trigger(.dockSwitch)
    }

    /// 【业务意图】：切换声景库筛选维度。
    /// 【边界条件】：重复点击同一筛选项静默忽略。
    /// 【副作用】：更新 `libraryFilter` 并触发触觉反馈。
    public func selectLibraryFilter(_ filter: SoundscapeLibraryFilter) {
        guard libraryFilter != filter else { return }
        libraryFilter = filter
        sensoryFeedback?.trigger(.dockSwitch)
    }

    /// 【业务意图】：主控播放/暂停切换；若全部声层静音时点击启动，自动启用上次预设或「夜雨」保障即刻可听。
    /// 【边界条件】：异常时将报错写入 `statusBannerMessage`。
    /// 【副作用】：驱动音频引擎播放或暂停，并记录冷启动快照。
    public func toggleMasterPlayback() async {
        sensoryFeedback?.trigger(.sessionBoundary)
        if engineState == .playing || engineState == .preparing {
            await audioEngine.pause()
            commitPreferencesSnapshot()
            return
        }

        if enabledLayers.isEmpty {
            if let fallbackPreset = activeSoundscape ?? soundscapes.first {
                applyPresetToChannelSlots(fallbackPreset)
                activeSoundscapeID = fallbackPreset.id
            } else if let rainIdx = layers.firstIndex(where: { $0.kind == .rain }) {
                layers[rainIdx].isMuted = false
            }
        }

        await audioEngine.applyLayers(layers)
        do {
            try await audioEngine.start()
            statusBannerMessage = nil
        } catch {
            statusBannerMessage = error.localizedDescription
        }
        commitPreferencesSnapshot()
    }

    /// 【业务意图】：完全停止音频合成输出并释放硬件会话。
    /// 【边界条件】：任意状态安全调用。
    /// 【副作用】：调用 `audioEngine.stop()` 并落盘工作台快照。
    public func stopPlayback() async {
        sensoryFeedback?.trigger(.sessionBoundary)
        await audioEngine.stop()
        commitPreferencesSnapshot()
    }

    /// 【业务意图】：一键静音并清空工作台全部活跃声层，便于从零构建新混音。
    /// 【边界条件】：若正在播放则同时平滑暂停引擎。
    /// 【副作用】：将全部 9 路设静音、清除关联高亮预设、更新引擎并落盘。
    public func silenceAllLayers() async {
        sensoryFeedback?.trigger(.layerToggle)
        for index in layers.indices {
            layers[index].isMuted = true
        }
        activeSoundscapeID = nil
        await audioEngine.applyLayers(layers)
        if engineState == .playing {
            await audioEngine.pause()
        }
        commitPreferencesSnapshot()
        showToast("已静音全部声层")
    }

    /// 【业务意图】：实时调整主输出音量（0.0 ~ 1.0）。
    /// 【边界条件】：自动钳位到合法范围。
    /// 【副作用】：更新主音量内存状态并同步混音内核。
    public func setMasterVolume(_ volume: Double) async {
        let clamped = min(max(volume.isFinite ? volume : 0.85, 0.0), 1.0)
        masterVolume = clamped
        await audioEngine.setMasterVolume(clamped)
    }

    /// 【业务意图】：开关单个声源通道；打开某一声源时若引擎处于待机或暂停则自动平稳拉起播放。
    /// 【边界条件】：当全部声源均被关闭时自动平滑暂停引擎。
    /// 【副作用】：更新对应通道开关、同步混音内核、触发触觉反馈并持久化当前工作台状态。
    public func toggleLayer(_ kind: SoundKind) async {
        guard let index = layers.firstIndex(where: { $0.kind == kind }) else { return }
        sensoryFeedback?.trigger(.layerToggle)
        layers[index].isMuted.toggle()

        if !layers[index].isMuted && layers[index].volume < 0.05 {
            layers[index].volume = 0.45
        }

        await audioEngine.applyLayers(layers)

        let hasActive = !enabledLayers.isEmpty
        if hasActive && engineState != .playing {
            do {
                try await audioEngine.start()
                statusBannerMessage = nil
            } catch {
                statusBannerMessage = error.localizedDescription
            }
        } else if !hasActive && engineState == .playing {
            await audioEngine.pause()
        }

        commitPreferencesSnapshot()
    }

    /// 【业务意图】：实时调整指定声层的增益推子（0.0 ~ 1.0）。
    /// 【边界条件】：拖动中仅更新音频内核，松手后通过 `commitPreferencesSnapshot()` 落盘。
    /// 【副作用】：同步引擎对应层参数。
    public func setLayerVolume(_ kind: SoundKind, volume: Double) async {
        guard let index = layers.firstIndex(where: { $0.kind == kind }) else { return }
        layers[index].volume = min(max(volume.isFinite ? volume : 0.5, 0.0), 1.0)
        await audioEngine.applyLayers(layers)
    }

    /// 【业务意图】：实时调整指定声层的音色明暗滤波器系数（0.0 ~ 1.0）。
    /// 【边界条件】：拖动中同步混音内核，松手后落盘。
    /// 【副作用】：同步引擎对应层参数。
    public func setLayerTone(_ kind: SoundKind, tone: Double) async {
        guard let index = layers.firstIndex(where: { $0.kind == kind }) else { return }
        layers[index].tone = min(max(tone.isFinite ? tone : 0.5, 0.0), 1.0)
        await audioEngine.applyLayers(layers)
    }

    /// 【业务意图】：一键切换双耳节拍脑波频段预设（Delta / Theta / Alpha / Beta），同步更新推荐载波、差频与触觉反馈。
    /// 【边界条件】：仅影响 `.binauralBeats` 通道；参数按 `BinauralBeatConfig` 安全钳位。
    /// 【副作用】：同步引擎混音参数、触发触觉反馈并落盘工作台快照。
    public func selectBinauralBand(_ band: BinauralBrainwaveBand) async {
        guard let index = layers.firstIndex(where: { $0.kind == .binauralBeats }) else { return }
        sensoryFeedback?.trigger(.layerToggle)
        layers[index].binauralCarrierHz = band.recommendedCarrierHz
        layers[index].binauralBeatHz = band.recommendedBeatHz
        await audioEngine.applyLayers(layers)
        commitPreferencesSnapshot()
    }

    /// 【业务意图】：实时调节双耳节拍的中心载波频率（80 ~ 500 Hz）。
    /// 【边界条件】：超界自动钳位到 `BinauralBeatConfig.carrierRangeHz`。
    /// 【副作用】：实时平滑滑移音频合成器左右耳频点。
    public func setBinauralCarrierHz(_ hz: Double) async {
        guard let index = layers.firstIndex(where: { $0.kind == .binauralBeats }) else { return }
        let safe = hz.isFinite ? hz : BinauralBeatConfig.default.carrierFrequencyHz
        layers[index].binauralCarrierHz = min(
            max(safe, BinauralBeatConfig.carrierRangeHz.lowerBound),
            BinauralBeatConfig.carrierRangeHz.upperBound
        )
        await audioEngine.applyLayers(layers)
    }

    /// 【业务意图】：实时调节双耳节拍左右耳差频（0.5 ~ 30.0 Hz），动态覆盖 Delta 至 Beta 频段。
    /// 【边界条件】：保留一位小数精度并钳位到 `BinauralBeatConfig.beatRangeHz`。
    /// 【副作用】：实时同步左右声道相位累加器频差。
    public func setBinauralBeatHz(_ hz: Double) async {
        guard let index = layers.firstIndex(where: { $0.kind == .binauralBeats }) else { return }
        let safe = hz.isFinite ? hz : BinauralBeatConfig.default.beatFrequencyHz
        let rounded = (safe * 10.0).rounded() / 10.0
        layers[index].binauralBeatHz = min(
            max(rounded, BinauralBeatConfig.beatRangeHz.lowerBound),
            BinauralBeatConfig.beatRangeHz.upperBound
        )
        await audioEngine.applyLayers(layers)
    }

    /// 【业务意图】：触发推子四分位刻度触觉反馈。
    /// 【边界条件】：受用户触觉偏好控制。
    /// 【副作用】：调用 `sensoryFeedback?.trigger(.sliderDetent)`。
    public func triggerSliderDetentHaptic() {
        sensoryFeedback?.trigger(.sliderDetent)
    }

    /// 【业务意图】：将当前主音量、活跃声景 ID、全局混响配置与工作台声层落盘保存，供下次冷启动无缝恢复。
    /// 【边界条件】：仅覆盖冷启动恢复字段，保留用户主题、触觉及计时时长等偏好不变。
    /// 【副作用】：写入 `PreferencesRepository`。
    public func commitPreferencesSnapshot() {
        var prefs = preferencesRepository.load()
        prefs.lastActiveSoundscapeID = activeSoundscapeID
        prefs.lastMasterVolume = masterVolume
        prefs.lastWorkingLayers = layers
        prefs.lastReverbConfig = reverbConfig
        preferencesRepository.save(prefs)
    }

    // MARK: - 全局混响总线、声音设计与离线导出调度

    /// 【业务意图】：实时更新全局 Schroeder 混响总线配置并下发音频引擎，同时记录防丢状态。
    /// 【边界条件】：对超界参数交由引擎核内钳位。
    /// 【副作用】：即时修改混响总线信号并持久化偏好。
    public func updateReverbConfig(_ next: ReverbBusConfig) async {
        reverbConfig = next
        await audioEngine.setReverbConfig(next)
        commitPreferencesSnapshot()
    }

    /// 【业务意图】：统计当前已激活且存在混响发送量的声层数，用于在混响抽屉内直观提示信号路由状态。
    /// 【边界条件】：纯只读派生属性。
    /// 【副作用】：无副作用。
    public var activeReverbSendLayerCount: Int {
        enabledLayers.filter { $0.resolvedDSPConfig.reverbSend > 0.001 }.count
    }

    /// 【业务意图】：打开「声音设计工作室」子工作台，允许针对指定或首个活跃声源调节 4 维物理合成参数与三段通道 DSP。
    /// 【边界条件】：未注入 `customSoundRepository` 时提示不可用并安全退出；记录打开前播放状态以便关闭时无感复原主混音。
    /// 【副作用】：构建 `activeSoundDesignViewModel` 并弹出工作台。
    public func presentSoundDesignStudio(for preferredKind: SoundKind? = nil) {
        guard let customSoundRepository else {
            showToast("声音设计仓储未就绪")
            return
        }
        let targetKind = preferredKind ?? enabledLayers.first?.kind ?? .rain
        let targetLayer = layers.first(where: { $0.kind == targetKind })
        wasPlayingBeforeSoundDesign = (engineState == .playing || engineState == .preparing)

        activeSoundDesignViewModel = SoundDesignStudioViewModel(
            initialKind: targetKind,
            initialLayer: targetLayer,
            customSoundRepository: customSoundRepository,
            audioEngine: audioEngine,
            sensoryFeedback: sensoryFeedback,
            eventPublisher: eventPublisher,
            entitlementProvider: entitlementManager,
            onApplySoundToMix: { [weak self] customSound in
                guard let self else { return }
                Task { @MainActor in
                    await self.applyCustomSound(customSound)
                }
            }
        )
        activeSoundDesignViewModel?.onRequestUpgrade = { [weak self] in
            self?.presentPaywall()
        }
        sensoryFeedback?.trigger(.layerToggle)
        isSoundDesignStudioPresented = true
    }

    /// 【业务意图】：为 iPad 三栏侧边导航的嵌入式面板按需构建 `SoundDesignStudioViewModel`。
    /// 【边界条件】：未注入 `customSoundRepository` 时返回 `nil`；应用自定义声音后会刷新混音台与自定义列表。
    /// 【副作用】：创建新的子工作台视图模型。
    public func makeEmbeddedSoundDesignViewModel() -> SoundDesignStudioViewModel? {
        guard let customSoundRepository else { return nil }
        let targetKind = enabledLayers.first?.kind ?? .rain
        let targetLayer = layers.first(where: { $0.kind == targetKind })
        return SoundDesignStudioViewModel(
            initialKind: targetKind,
            initialLayer: targetLayer,
            customSoundRepository: customSoundRepository,
            audioEngine: audioEngine,
            sensoryFeedback: sensoryFeedback,
            eventPublisher: eventPublisher,
            entitlementProvider: entitlementManager,
            onApplySoundToMix: { [weak self] customSound in
                guard let self else { return }
                Task { @MainActor in
                    await self.applyCustomSound(customSound)
                    await self.reloadSavedCustomSounds()
                }
            }
        )
    }

    /// 【业务意图】：将声音设计工作室保存/调校后的自定义声音直接覆写回混音台对应基准通道并激活发声。
    /// 【边界条件】：保留通道稳定性；若原声源已存在则原地热更新全部 DSP/合成参数。
    /// 【副作用】：刷新混音台、同步音频引擎、持久化偏好并收起弹窗。
    public func applyCustomSound(_ sound: CustomSound) async {
        if let index = layers.firstIndex(where: { $0.kind == sound.baseKind }) {
            layers[index].volume = sound.volume
            layers[index].pan = 0.0
            layers[index].tone = sound.tone
            layers[index].isMuted = false
            layers[index].binauralCarrierHz = sound.binauralCarrierHz
            layers[index].binauralBeatHz = sound.binauralBeatHz
            layers[index].designParams = sound.designParams
            layers[index].dspConfig = sound.dspConfig
            layers[index].customSoundID = sound.id
            layers[index].customSoundName = sound.name
        }
        wasPlayingBeforeSoundDesign = true
        isSoundDesignStudioPresented = false
        await audioEngine.setReverbConfig(reverbConfig)
        await audioEngine.applyLayers(layers)
        if engineState != .playing {
            try? await audioEngine.start()
        }
        commitPreferencesSnapshot()
        showToast("已应用声音「\(sound.name)」至混音台")
    }

    /// 【业务意图】：当声音设计工作室被关闭或手势滑落收起时，清理独立试听状态并将主混音台 20 路真实声层重新同步至音频引擎。
    /// 【边界条件】：退出前若在试听则终止临时试听声源；按打开前主混音播放状态恢复或维持暂停。
    /// 【副作用】：重建引擎全量混音状态并释放临时子 ViewModel。
    public func handleSoundDesignDismissed() async {
        if let designVM = activeSoundDesignViewModel, designVM.isAuditioning {
            await designVM.stopAudition()
        }
        activeSoundDesignViewModel = nil
        await audioEngine.setReverbConfig(reverbConfig)
        await audioEngine.applyLayers(layers)
        if wasPlayingBeforeSoundDesign && !enabledLayers.isEmpty {
            try? await audioEngine.start()
        } else if !wasPlayingBeforeSoundDesign && engineState == .playing {
            await audioEngine.pause()
        }
        wasPlayingBeforeSoundDesign = false
        await reloadSavedCustomSounds()
    }

    // MARK: - iPad 拖拽、通道独奏/重置与键盘命令操作

    /// 【业务意图】：刷新来自声音设计工作室的自定义声音列表，供 iPad 跨栏拖拽与右键快捷调用。
    /// 【边界条件】：未注入 `customSoundRepository` 时安全退回空列表。
    /// 【副作用】：更新 `savedCustomSounds`。
    public func reloadSavedCustomSounds() async {
        guard let customSoundRepository else {
            savedCustomSounds = []
            return
        }
        savedCustomSounds = (try? await customSoundRepository.fetchAll()) ?? []
    }

    /// 【业务意图】：响应混音台内拖动卡片重新排布声层展示次序，同步更新 `sortOrder` 并落盘保存。
    /// 【边界条件】：源或目标不存在、或同卡拖拽安全跳过。
    /// 【副作用】：更新 `layers` 顺序，触发轻量触觉并持久化工作台快照。
    public func reorderLayer(movingID: UUID, beforeID targetID: UUID) async {
        let next = HushDragDropCodec.reorderedLayers(
            layers,
            movingLayerID: movingID,
            beforeLayerID: targetID
        )
        guard next != layers else { return }
        sensoryFeedback?.trigger(.dockSwitch)
        layers = next
        await audioEngine.applyLayers(layers)
        commitPreferencesSnapshot()
    }

    /// 【业务意图】：通过拖拽将声景库或侧栏声景卡片的激活声层叠加融合进当前混音台并自动起播。
    /// 【边界条件】：采用同源通道对齐覆盖、不破坏已有未碰撞激活通道；无有效层时温和跳过。
    /// 【副作用】：更新 `layers`、同步音频引擎与持久化快照，弹出轻提示。
    public func mergeSoundscapeLayersFromDrop(_ payload: SoundscapeDragPayload) async {
        let next = HushDragDropCodec.mergedLayers(
            current: layers,
            incomingPresetLayers: payload.layers
        )
        layers = next
        if let incomingReverb = payload.reverbConfig, incomingReverb.isEnabled {
            reverbConfig = incomingReverb
            await audioEngine.setReverbConfig(reverbConfig)
        }
        await audioEngine.applyLayers(layers)
        if !enabledLayers.isEmpty && engineState != .playing {
            try? await audioEngine.start()
        }
        sensoryFeedback?.trigger(.sessionBoundary)
        commitPreferencesSnapshot()
        showToast("已将「\(payload.name)」声层叠加入混音台")
    }

    /// 【业务意图】：通过拖拽把声音设计工作室保存的自定义声音配方直接写入对应通道并点亮播放。
    /// 【边界条件】：安全匹配 `baseKind` 通道并更新全部 DSP/合成参数。
    /// 【副作用】：更新 `layers`、同步音频引擎、触发触觉及提示。
    public func applyCustomSoundFromDrop(_ payload: CustomSoundDragPayload) async {
        layers = HushDragDropCodec.applyingCustomSound(payload, to: layers)
        await audioEngine.applyLayers(layers)
        if engineState != .playing {
            try? await audioEngine.start()
        }
        sensoryFeedback?.trigger(.sessionBoundary)
        commitPreferencesSnapshot()
        showToast("已将自定音色「\(payload.name)」接入混音台")
    }

    /// 【业务意图】：独奏单个声层通道（关闭其余全部声层并激活目标通道发声）。
    /// 【边界条件】：目标通道自动抬升过低音量至至少 `0.45` 确保可听。
    /// 【副作用】：更新全部声层静音态、同步音频内核并持久化。
    public func soloLayer(_ kind: SoundKind) async {
        guard layers.contains(where: { $0.kind == kind }) else { return }
        sensoryFeedback?.trigger(.sessionBoundary)
        for index in layers.indices {
            if layers[index].kind == kind {
                layers[index].isMuted = false
                if layers[index].volume < 0.1 {
                    layers[index].volume = 0.55
                }
            } else {
                layers[index].isMuted = true
            }
        }
        await audioEngine.applyLayers(layers)
        if engineState != .playing {
            try? await audioEngine.start()
        }
        commitPreferencesSnapshot()
        showToast("已独奏「\(kind.displayName)」")
    }

    /// 【业务意图】：将指定声层通道的音量、明暗滤波与空间声像还原至出厂甜点参数。
    /// 【边界条件】：保留其当前开关状态不意外打断。
    /// 【副作用】：更新对应通道参数并写入偏好快照。
    public func resetLayerParameters(_ kind: SoundKind) async {
        guard let index = layers.firstIndex(where: { $0.kind == kind }) else { return }
        sensoryFeedback?.trigger(.layerToggle)
        layers[index].volume = kind == .binauralBeats ? 0.42 : 0.60
        layers[index].tone = kind == .binauralBeats ? 0.35 : 0.52
        layers[index].pan = 0.0
        await audioEngine.applyLayers(layers)
        commitPreferencesSnapshot()
        showToast("已重置「\(kind.displayName)」参数")
    }

    /// 【业务意图】：按偏移步进切换上一套/下一套声景预设（专供 iPad `⌘[` 与 `⌘]` 快捷键调度）。
    /// 【边界条件】：空列表时安全空转，到达首尾时环回循环。
    /// 【副作用】：平稳切换选中声景并维持或启动播放。
    public func selectAdjacentSoundscape(offset: Int) async {
        guard !soundscapes.isEmpty else { return }
        let currentIndex = soundscapes.firstIndex(where: { $0.id == activeSoundscapeID }) ?? 0
        let count = soundscapes.count
        let targetIndex = ((currentIndex + offset) % count + count) % count
        await selectSoundscape(soundscapes[targetIndex], autoPlay: true)
    }

    /// 【业务意图】：步进微调主音量并持久化快照（专供 `⌘+` / `⌘-` 快捷键调用）。
    /// 【边界条件】：自动钳位到 `0.0...1.0`。
    /// 【副作用】：更新主输出音量并弹出当前百分比轻提示。
    public func adjustMasterVolume(delta: Double) async {
        let next = min(max(masterVolume + delta, 0.0), 1.0)
        await setMasterVolume(next)
        commitPreferencesSnapshot()
        showToast("主音量 \(Int((next * 100).rounded()))%")
    }

    /// 【业务意图】：打开「离线混音导出」工作台，装配当前混音快照与全部可用声景预设。
    /// 【边界条件】：未注入 `mixExporter` 时安全提示并忽略。
    /// 【副作用】：创建 `activeMixExportViewModel` 并弹出模态页。
    public func presentMixExportSheet() {
        guard let mixExporter else {
            showToast("离线导出引擎未就绪")
            return
        }
        activeMixExportViewModel = MixExportViewModel(
            exporter: mixExporter,
            sensoryFeedback: sensoryFeedback,
            defaultTitle: activeSoundscapeTitle,
            studioLayers: layers,
            studioReverbConfig: reverbConfig,
            studioMasterVolume: masterVolume,
            availableSoundscapes: soundscapes,
            entitlementProvider: entitlementManager
        )
        activeMixExportViewModel?.onRequestUpgrade = { [weak self] in
            self?.isMixExportSheetPresented = false
            self?.presentPaywall()
        }
        sensoryFeedback?.trigger(.layerToggle)
        isMixExportSheetPresented = true
    }

    /// 【业务意图】：判断当前是否已拥有创作者独占权益（未注入门禁时默认解锁以兼容单测）。
    /// 【边界条件】：纯只读。
    /// 【副作用】：无。
    public var isCreatorUnlocked: Bool {
        entitlementManager?.isCreatorUnlocked ?? true
    }

    /// 创作者包独占解锁的 4 套高阶空间声景预设
    public var creatorExclusiveSoundscapes: [Soundscape] {
        BuiltInSoundscapeCatalog.creatorExclusivePresets
    }

    /// 【业务意图】：选择并播放创作者专属声景；未解锁用户点按时温和弹出创作者付费墙，不破坏免费核心流程。
    /// 【边界条件】：已解锁则直接载入对应独占声景并混入混响与声音配方。
    /// 【副作用】：切换活跃声景或打开付费墙。
    public func selectCreatorExclusiveSoundscape(_ soundscape: Soundscape) async {
        guard isCreatorUnlocked else {
            sensoryFeedback?.trigger(.layerToggle)
            showToast(HushL10n.text(.studioCreatorLockedToast))
            presentPaywall()
            return
        }
        await selectSoundscape(soundscape, autoPlay: true)
    }

    /// 【业务意图】：弹出创作者包升级引导页。
    /// 【边界条件】：未注入 `entitlementManager` 时安全忽略。
    /// 【副作用】：置 `isPaywallPresented = true`。
    public func presentPaywall() {
        guard entitlementManager != nil else { return }
        sensoryFeedback?.trigger(.layerToggle)
        isPaywallPresented = true
    }

    /// 【业务意图】：打开「生成声景海报」分享工作台，并预取最新个人统计快照。
    /// 【边界条件】：无统计仓储时也能以纯声景海报模式打开。
    /// 【副作用】：刷新 `sharingOverviewSnapshot` 并置位 `sharingSoundscape`。
    public func presentShareCard(for soundscape: Soundscape) async {
        sensoryFeedback?.trigger(.layerToggle)
        if let sessionRepository, let sessions = try? await sessionRepository.fetchAll() {
            sharingOverviewSnapshot = ProfileAnalyticsService.computeOverview(sessions: sessions)
        } else {
            sharingOverviewSnapshot = nil
        }
        sharingSoundscape = soundscape
    }

    /// 【业务意图】：打开「生成 HUSH1 声景分享码」弹窗，支持剪贴板复制、系统分享与一键派生 Remix。
    /// 【边界条件】：无任何网络请求。
    /// 【副作用】：构建并赋值 `activeShareCodeViewModel`。
    public func presentShareCodeSheet(for soundscape: Soundscape) {
        sensoryFeedback?.trigger(.layerToggle)
        activeShareCodeViewModel = SoundscapeShareSheetViewModel(
            soundscape: soundscape,
            sensoryFeedback: sensoryFeedback,
            onRequestRemix: { [weak self] source in
                await self?.remixSoundscape(source)
            }
        )
    }

    /// 【业务意图】：打开「粘贴 HUSH1 分享码导入声景」抽屉。
    /// 【边界条件】：可预填入从深链或外部入口带来的口令字符串。
    /// 【副作用】：构建并赋值 `activeImportCodeViewModel`。
    public func presentImportShareCodeSheet(isEnglish: Bool = false, initialText: String = "") {
        sensoryFeedback?.trigger(.layerToggle)
        activeImportCodeViewModel = SoundscapeImportSheetViewModel(
            libraryService: libraryService,
            preferencesRepository: preferencesRepository,
            sensoryFeedback: sensoryFeedback,
            isEnglish: isEnglish,
            initialText: initialText,
            onImported: { [weak self] soundscape, autoPlay in
                guard let self else { return }
                await self.refreshSoundscapesList()
                await self.selectSoundscape(soundscape, autoPlay: autoPlay)
            }
        )
    }

    /// 【业务意图】：将任意来源声景「复制为我的」个人 Remix 配方，保留原作与派生署名链并立即激活加载。
    /// 【边界条件】：自动读取本地创作者署名昵称。
    /// 【副作用】：写入本地自定义声景仓库、刷新列表并激活新声景。
    public func remixSoundscape(_ source: Soundscape) async {
        sensoryFeedback?.trigger(.sessionBoundary)
        let prefs = preferencesRepository.load()
        let remixerAlias = prefs.creatorAlias ?? UserDefaultsSoundscapeMarketFavoritesStore().loadCreatorAlias()
        let originCreator = source.remixAttribution?.originalCreatorName ?? (source.isBuiltIn ? "Hush Studio" : "Hush Creator")
        let remixed = SoundscapeImportConflictResolver.makeRemix(
            from: source,
            sourceCreatorAlias: originCreator,
            remixerAlias: remixerAlias
        )
        do {
            let saved = try await libraryService.saveImportedSoundscape(remixed)
            await refreshSoundscapesList()
            await selectSoundscape(saved, autoPlay: true)
            showToast("已生成并切换我的 Remix「\(saved.name)」")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    /// 【业务意图】：释放关闭后的导出子 ViewModel（防止后台残留渲染任务继续占用 CPU）。
    /// 【边界条件】：若正在导出则会顺带取消。
    /// 【副作用】：置空 `activeMixExportViewModel`。
    public func handleMixExportDismissed() {
        activeMixExportViewModel?.cancelExport()
        activeMixExportViewModel = nil
    }

    // MARK: - 声景库选择与 CRUD 业务

    /// 【业务意图】：一键切换指定声景：复用稳定通道原地平滑过渡各声层音量/音色，并可自动开始播放。
    /// 【边界条件】：未包含在目标声景内的通道将被平滑淡出静音，不触发硬切爆音。
    /// 【副作用】：同步音频引擎、落盘冷启动偏好、广播领域事件并提示切换完成。
    public func selectSoundscape(_ soundscape: Soundscape, autoPlay: Bool = true) async {
        sensoryFeedback?.trigger(.sessionBoundary)
        applyPresetToChannelSlots(soundscape)
        activeSoundscapeID = soundscape.id
        reverbConfig = soundscape.resolvedReverbConfig

        await audioEngine.setReverbConfig(reverbConfig)
        await audioEngine.applyLayers(layers)

        if autoPlay && !enabledLayers.isEmpty && engineState != .playing {
            do {
                try await audioEngine.start()
                statusBannerMessage = nil
            } catch {
                statusBannerMessage = error.localizedDescription
            }
        }

        commitPreferencesSnapshot()
        await eventPublisher?.publish(.soundscapeSelected(soundscape.id))
        showToast("已切换声景「\(soundscape.name)」")
    }

    /// 【业务意图】：根据 Deep Link 传入的声景 ID 查找并切换声景（冷启动时自动补全内置预设列表）。
    /// 【边界条件】：若目标 ID 不存在（例如曾被删除的自定义声景），优雅忽略不崩溃。
    /// 【副作用】：可能触发冷启动加载与播放切换。
    public func selectSoundscape(byID id: UUID, autoPlay: Bool = true) async {
        if soundscapes.isEmpty {
            await loadInitialState()
        }
        guard let target = soundscapes.first(where: { $0.id == id }) else {
            showToast("未找到对应声景档案")
            return
        }
        await selectSoundscape(target, autoPlay: autoPlay)
    }

    /// 【业务意图】：根据 Siri / 快捷指令传入的模糊声景名称匹配并切换声景。
    /// 【边界条件】：先精确匹配，再包含匹配（忽略大小写）；未命中时返回 `false`。
    /// 【副作用】：命中时切换声景并持久化。
    @discardableResult
    public func selectSoundscape(matchingName query: String, autoPlay: Bool = false) async -> Bool {
        if soundscapes.isEmpty {
            await loadInitialState()
        }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        let target = soundscapes.first(where: { $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame })
            ?? soundscapes.first(where: { $0.name.localizedCaseInsensitiveContains(trimmed) })

        guard let target else { return false }
        await selectSoundscape(target, autoPlay: autoPlay)
        return true
    }

    /// 【业务意图】：打开「将当前混音保存为自定义声景」编辑弹窗。
    /// 【边界条件】：若当前没有任何开启的声层，弹出提示而不打开无效表单。
    /// 【副作用】：设置 `editorMode = .create`。
    public func presentSaveCurrentMixSheet() {
        guard !enabledLayers.isEmpty else {
            showToast("请先在混音台开启至少一个声层")
            return
        }
        sensoryFeedback?.trigger(.layerToggle)
        editorMode = .create
    }

    /// 【业务意图】：打开指定用户自建声景的重命名弹窗。
    /// 【边界条件】：内置预设拒绝进入重命名弹窗。
    /// 【副作用】：设置 `editorMode = .rename(soundscape)`。
    public func presentRenameSheet(for soundscape: Soundscape) {
        guard !soundscape.isBuiltIn else {
            showToast("内置精选声景不支持重命名")
            return
        }
        sensoryFeedback?.trigger(.layerToggle)
        editorMode = .rename(soundscape)
    }

    /// 【业务意图】：提交保存新声景或重命名既有用户声景的表单。
    /// 【边界条件】：校验失败或持久化失败时通过 `toastMessage` 反馈中文原因。
    /// 【副作用】：写入 SwiftData 仓储、刷新声景列表并关闭弹窗。
    public func submitEditor(name: String, subtitle: String) async {
        guard let mode = editorMode else { return }

        do {
            switch mode {
            case .create:
                let created = try await libraryService.saveCustomSoundscape(
                    name: name,
                    subtitle: subtitle,
                    layers: layers,
                    reverbConfig: reverbConfig
                )
                await refreshSoundscapesList()
                activeSoundscapeID = created.id
                commitPreferencesSnapshot()
                await eventPublisher?.publish(.soundscapeSelected(created.id))
                editorMode = nil
                sensoryFeedback?.trigger(.sessionBoundary)
                showToast("已收藏为新声景「\(created.name)」")

            case .rename(let target):
                let updated = try await libraryService.renameSoundscape(
                    id: target.id,
                    newName: name,
                    newSubtitle: subtitle
                )
                await refreshSoundscapesList()
                editorMode = nil
                sensoryFeedback?.trigger(.sessionBoundary)
                showToast("已重命名为「\(updated.name)」")
            }
        } catch {
            showToast(error.localizedDescription)
        }
    }

    /// 【业务意图】：切换任意声景（含内置与自建）的收藏星标并更新持久化排序。
    /// 【边界条件】：异常时输出提示而不崩溃。
    /// 【副作用】：写入仓储并刷新排序列表。
    public func toggleFavorite(for soundscape: Soundscape) async {
        sensoryFeedback?.trigger(.layerToggle)
        do {
            let updated = try await libraryService.toggleFavorite(id: soundscape.id)
            await refreshSoundscapesList()
            showToast(updated.isFavorite ? "已收藏「\(updated.name)」" : "已取消收藏")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    /// 【业务意图】：发起删除用户自建声景的二次确认请求。
    /// 【边界条件】：内置预设直接拦截提示不可删除。
    /// 【副作用】：记录 `pendingDeleteSoundscape`。
    public func requestDelete(_ soundscape: Soundscape) {
        guard !soundscape.isBuiltIn else {
            showToast("内置精选声景不可删除")
            return
        }
        pendingDeleteSoundscape = soundscape
    }

    /// 【业务意图】：执行确认删除操作，若删除的恰好是当前激活声景则同步置空 `activeSoundscapeID` 并保持工作台继续平稳发声。
    /// 【边界条件】：无待删除目标时安全返回。
    /// 【副作用】：从 SwiftData 移除记录、更新偏好与刷新列表。
    public func confirmDelete() async {
        guard let target = pendingDeleteSoundscape else { return }
        pendingDeleteSoundscape = nil

        do {
            try await libraryService.deleteSoundscape(id: target.id)
            if activeSoundscapeID == target.id {
                activeSoundscapeID = nil
                commitPreferencesSnapshot()
            }
            await refreshSoundscapesList()
            sensoryFeedback?.trigger(.sessionBoundary)
            showToast("已删除「\(target.name)」")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    /// 【业务意图】：取消删除确认流程。
    /// 【边界条件】：无限制。
    /// 【副作用】：清空 `pendingDeleteSoundscape`。
    public func cancelDelete() {
        pendingDeleteSoundscape = nil
    }

    // MARK: - 私有协调逻辑

    /// 【业务意图】：从偏好仓库恢复上次冷启动保存的主音量、关联声景 ID 及工作台声层；若首次运行则应用默认预设「深林雨夜」。
    /// 【边界条件】：已删除的 `lastActiveSoundscapeID` 自动置空；未知或缺失通道沿用默认静音槽位。
    /// 【副作用】：修改 `masterVolume`、`activeSoundscapeID` 与 `layers`。
    private func restoreColdStartSession() {
        let prefs = preferencesRepository.load()
        masterVolume = prefs.lastMasterVolume

        if let savedLayers = prefs.lastWorkingLayers, !savedLayers.isEmpty {
            applyRawLayersToChannelSlots(savedLayers)
            if let savedID = prefs.lastActiveSoundscapeID,
               let matchedSoundscape = soundscapes.first(where: { $0.id == savedID }) {
                activeSoundscapeID = savedID
                reverbConfig = prefs.lastReverbConfig ?? matchedSoundscape.resolvedReverbConfig
            } else {
                activeSoundscapeID = nil
                reverbConfig = prefs.lastReverbConfig ?? .off
            }
        } else if let defaultPreset = soundscapes.first(where: { $0.id == BuiltInSoundscapeCatalog.defaultPresetID }) ?? soundscapes.first {
            applyPresetToChannelSlots(defaultPreset)
            activeSoundscapeID = defaultPreset.id
            reverbConfig = defaultPreset.resolvedReverbConfig
            commitPreferencesSnapshot()
        }
    }

    /// 【业务意图】：将指定声景预设映射覆盖到稳定通道槽位，保留现有 `UUID` 以确保实时音频交叉平滑过渡。
    /// 【边界条件】：预设中未提及的声源通道会被置为 `isMuted = true` 从而平滑淡出，并重置其关联的自定义声音与通道 DSP。
    /// 【副作用】：更新 `layers` 数组参数。
    private func applyPresetToChannelSlots(_ soundscape: Soundscape) {
        let byKind = Dictionary(uniqueKeysWithValues: soundscape.layers.map { ($0.kind, $0) })
        for idx in layers.indices {
            let kind = layers[idx].kind
            if let target = byKind[kind] {
                layers[idx].volume = target.volume
                layers[idx].pan = target.pan
                layers[idx].tone = target.tone
                layers[idx].isMuted = target.isMuted
                layers[idx].binauralCarrierHz = target.binauralCarrierHz
                layers[idx].binauralBeatHz = target.binauralBeatHz
                layers[idx].designParams = target.designParams
                layers[idx].dspConfig = target.dspConfig
                layers[idx].customSoundID = target.customSoundID
                layers[idx].customSoundName = target.customSoundName
            } else {
                layers[idx].isMuted = true
                layers[idx].designParams = nil
                layers[idx].dspConfig = nil
                layers[idx].customSoundID = nil
                layers[idx].customSoundName = nil
            }
        }
    }

    /// 【业务意图】：将持久化保存的工作台声层草稿逐通道映射回稳定槽位。
    /// 【边界条件】：兼容后续版本新增 `SoundKind` 时保留默认值。
    /// 【副作用】：更新 `layers`。
    private func applyRawLayersToChannelSlots(_ savedLayers: [SoundLayer]) {
        let byKind = Dictionary(uniqueKeysWithValues: savedLayers.map { ($0.kind, $0) })
        for idx in layers.indices {
            let kind = layers[idx].kind
            if let restored = byKind[kind] {
                layers[idx].volume = restored.volume
                layers[idx].pan = restored.pan
                layers[idx].tone = restored.tone
                layers[idx].isMuted = restored.isMuted
                layers[idx].binauralCarrierHz = restored.binauralCarrierHz
                layers[idx].binauralBeatHz = restored.binauralBeatHz
                layers[idx].designParams = restored.designParams
                layers[idx].dspConfig = restored.dspConfig
                layers[idx].customSoundID = restored.customSoundID
                layers[idx].customSoundName = restored.customSoundName
            }
        }
    }

    /// 【业务意图】：按需启停混音内核实时 PCM FFT 采样抽头（可视化页面退出或切后台时立即关闭省电）。
    /// 【边界条件】：异步转发至 `AudioEngineControlling`。
    /// 【副作用】：切换底层环形缓冲开关。
    public func setSpectrumAnalysisEnabled(_ enabled: Bool) async {
        await audioEngine.setSpectrumAnalysisEnabled(enabled)
    }

    /// 【业务意图】：同步捕获最新一帧由手写 Radix-2 FFT 计算的立体声频谱与示波波形快照。
    /// 【边界条件】：抽头未开启时安全返回 `.silent`。
    /// 【副作用】：更新消费端平滑包络。
    public func captureSpectrumFrame(bandCount: Int = 48) -> AudioSpectrumFrame {
        audioEngine.captureSpectrumFrame(bandCount: bandCount)
    }

    /// 【业务意图】：重新拉取排序后的全量声景列表并刷新快照计数。
    /// 【边界条件】：仓储异常时写入横幅提示，保留现有列表。
    /// 【副作用】：更新 `soundscapes` 与 `snapshot`。
    public func refreshSoundscapesList() async {
        do {
            soundscapes = try await libraryService.fetchAllSoundscapes()
            statusBannerMessage = nil
        } catch {
            statusBannerMessage = error.localizedDescription
        }
        snapshot = SoundscapeStudioSnapshot(
            registeredSoundKindsCount: registeredKindsCount,
            savedSoundscapesCount: soundscapes.count,
            engineStateTitle: engineState.displayTitle,
            sampleRateText: snapshot.sampleRateText
        )
    }

    /// 【业务意图】：启动并维持对音频引擎运行快照的单一监听协程。
    /// 【边界条件】：幂等保证仅激活一个订阅任务。
    /// 【副作用】：启动异步流消费任务。
    private func startSnapshotMonitoringIfNeeded() {
        guard snapshotMonitorTask == nil else { return }
        snapshotMonitorTask = Task { [weak self] in
            guard let self else { return }
            let stream = await self.audioEngine.snapshotStream()
            for await next in stream {
                guard !Task.isCancelled else { break }
                self.applyEngineSnapshot(next)
            }
        }
    }

    /// 【业务意图】：将引擎推送的最新运行快照同步到工作室 UI 状态。
    /// 【边界条件】：主线程安全更新。
    /// 【副作用】：刷新 `engineState`、`activeLayerCount`、`masterVolume` 与 `snapshot`。
    private func applyEngineSnapshot(_ engineSnapshot: AudioEngineSnapshot) {
        engineState = engineSnapshot.state
        activeLayerCount = engineSnapshot.activeLayerCount
        masterVolume = engineSnapshot.masterVolume
        snapshot = SoundscapeStudioSnapshot(
            registeredSoundKindsCount: registeredKindsCount,
            savedSoundscapesCount: soundscapes.count,
            engineStateTitle: engineSnapshot.state.displayTitle,
            sampleRateText: "\(Int(engineSnapshot.sampleRate)) Hz"
        )
    }

    /// 【业务意图】：展示短时操作轻提示并在 2.2 秒后自动淡出收起。
    /// 【边界条件】：连续提示时取消前序定时任务。
    /// 【副作用】：设置 `toastMessage` 并调度延时清理任务。
    private func showToast(_ message: String) {
        toastDismissTask?.cancel()
        toastMessage = message
        toastDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }

    /// 【业务意图】：构造全套 20 路默认静音且具备各自推荐初始声学参数的稳定通道槽位。
    /// 【边界条件】：覆盖 `SoundKind.allCases` 全部分支；双耳节拍默认预配 Alpha 10Hz 参数。
    /// 【副作用】：纯值数组构造。
    private static func makeInitialChannelSlots() -> [SoundLayer] {
        SoundKind.allCases.enumerated().map { index, kind in
            SoundLayer(
                kind: kind,
                volume: kind == .binauralBeats ? 0.42 : 0.60,
                pan: 0.0,
                tone: kind == .binauralBeats ? 0.35 : 0.52,
                isMuted: true,
                sortOrder: index,
                binauralCarrierHz: kind == .binauralBeats ? BinauralBeatConfig.default.carrierFrequencyHz : nil,
                binauralBeatHz: kind == .binauralBeats ? BinauralBeatConfig.default.beatFrequencyHz : nil
            )
        }
    }
}
