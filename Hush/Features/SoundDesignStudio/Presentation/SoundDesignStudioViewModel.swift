import Foundation
import Observation

/// 【职责说明】：声音设计工作室业务状态与交互调度中枢，统筹基础声源切换、4 维合成参数调节、通道 DSP 链编辑、实时 A/B 对比试听及自定义声音 CRUD。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 依赖注入（DI）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与迪米特法则(LoD)。
@MainActor
@Observable
public final class SoundDesignStudioViewModel {
    private let customSoundRepository: CustomSoundRepository
    private let audioEngine: AudioEngineControlling
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let eventPublisher: DomainEventPublishing?
    private let onApplySoundToMix: (CustomSound) -> Void
    private let entitlementProvider: EntitlementProviding?
    /// 当创建自定义声音触发免费额度上限时的升级引导回调
    public var onRequestUpgrade: (() -> Void)?

    /// 当前选中的调试基准声源类型
    public var selectedKind: SoundKind = .rain
    /// 当前活跃的检验器子分页
    public var activeTab: SoundDesignInspectorTab = .synthParams
    /// 实时 A/B 试听槽位
    public private(set) var activeCompareSlot: ABCompareSlot = .tunedB
    /// 是否正在声音设计试听播放中
    public private(set) var isAuditioning: Bool = false

    // MARK: - 对比 B（用户当前编辑状态）
    public var volumeB: Double = 0.68
    public var toneB: Double = 0.56
    public var binauralCarrierHzB: Double = BinauralBeatConfig.default.carrierFrequencyHz
    public var binauralBeatHzB: Double = BinauralBeatConfig.default.beatFrequencyHz
    public var designParamsB: SoundDesignParameterSet = .neutral
    public var dspConfigB: ChannelDSPConfig = .default

    // MARK: - 对比 A（原始基准快照片，用于无痛瞬切对比）
    public private(set) var volumeA: Double = 0.68
    public private(set) var toneA: Double = 0.56
    public private(set) var binauralCarrierHzA: Double = BinauralBeatConfig.default.carrierFrequencyHz
    public private(set) var binauralBeatHzA: Double = BinauralBeatConfig.default.beatFrequencyHz
    public private(set) var designParamsA: SoundDesignParameterSet = .neutral
    public private(set) var dspConfigA: ChannelDSPConfig = .default

    /// 已持久化的用户自定义声音配方集合
    public private(set) var savedSounds: [CustomSound] = []
    /// 若正在编辑已保存自定义声音，则保留其原 ID
    public var editingCustomSoundID: UUID?
    /// 保存表单标题与备注
    public var customSoundNameInput: String = ""
    public var customSoundNotesInput: String = ""
    /// 当前重命名对象（弹出重命名表单时非空）
    public var renamingSound: CustomSound?
    /// 顶部操作提示横幅
    public private(set) var toastMessage: String?

    private var toastTask: Task<Void, Never>?

    /// 【业务意图】：注入自定义声音仓储、音频引擎、触觉服务以及「加入混音」回传动作。
    /// 【边界条件】：默认预加载当前工作室正在调整的声源。
    /// 【副作用】：无初始化数据库 I/O，需调用 `loadInitialData()`。
    public init(
        initialKind: SoundKind = .rain,
        initialLayer: SoundLayer? = nil,
        customSoundRepository: CustomSoundRepository,
        audioEngine: AudioEngineControlling,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        eventPublisher: DomainEventPublishing? = nil,
        entitlementProvider: EntitlementProviding? = nil,
        onApplySoundToMix: @escaping (CustomSound) -> Void = { _ in }
    ) {
        self.customSoundRepository = customSoundRepository
        self.audioEngine = audioEngine
        self.sensoryFeedback = sensoryFeedback
        self.eventPublisher = eventPublisher
        self.entitlementProvider = entitlementProvider
        self.onApplySoundToMix = onApplySoundToMix

        self.selectedKind = initialLayer?.kind ?? initialKind
        if let initialLayer {
            let bin = initialLayer.resolvedBinauralConfig
            self.volumeB = initialLayer.volume
            self.toneB = initialLayer.tone
            self.binauralCarrierHzB = bin.carrierFrequencyHz
            self.binauralBeatHzB = bin.beatFrequencyHz
            self.designParamsB = initialLayer.resolvedDesignParams
            self.dspConfigB = initialLayer.resolvedDSPConfig
        }
        snapshotCurrentBIntoA()
    }

    /// 【业务意图】：读取本地全部自定义声音配方。
    /// 【边界条件】：仓库读取失败时给出友好提示不崩溃。
    /// 【副作用】：刷新 `savedSounds`。
    public func loadInitialData() async {
        do {
            savedSounds = try await customSoundRepository.fetchAll()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    /// 【业务意图】：获取当前选中声源的四维发声宏参数元数据列表。
    /// 【边界条件】：覆盖全量 `SoundKind`。
    /// 【副作用】：纯只读。
    public var currentDescriptors: [SoundDesignParameterDescriptor] {
        SoundDesignProfileCatalog.descriptors(for: selectedKind)
    }

    /// 【业务意图】：切换测试基声源类型，并重设对比 A/B 为该声源的干净原厂基准值。
    /// 【边界条件】：若正在试听则实时热切换引擎音色。
    /// 【副作用】：重置当前设计参数并可能同步引擎。
    public func selectBaseKind(_ kind: SoundKind) async {
        guard kind != selectedKind else { return }
        selectedKind = kind
        editingCustomSoundID = nil
        customSoundNameInput = ""
        customSoundNotesInput = ""
        designParamsB = .neutral
        dspConfigB = .default
        volumeB = 0.65
        toneB = 0.54
        binauralCarrierHzB = BinauralBeatConfig.default.carrierFrequencyHz
        binauralBeatHzB = BinauralBeatConfig.default.beatFrequencyHz
        snapshotCurrentBIntoA()
        activeCompareSlot = .tunedB
        sensoryFeedback?.trigger(.dockSwitch)

        if isAuditioning {
            await syncAuditionToEngine()
        }
    }

    /// 【业务意图】：在 A（原厂/入室前基准）与 B（调校中状态）之间瞬间切换对比聆听。
    /// 【边界条件】：重复点击同一槽位不重复震动。
    /// 【副作用】：更新 `activeCompareSlot` 并在试听中热更新引擎参数。
    public func selectCompareSlot(_ slot: ABCompareSlot) async {
        guard slot != activeCompareSlot else { return }
        activeCompareSlot = slot
        sensoryFeedback?.trigger(.layerToggle)
        if isAuditioning {
            await syncAuditionToEngine()
        }
    }

    /// 【业务意图】：一键启停当前声音设计试听通道。
    /// 【边界条件】：试听单层直接隔离同步至 `audioEngine`，结束试听后安全停止或暂停。
    /// 【副作用】：启动或暂停 `audioEngine`。
    public func toggleAudition() async {
        sensoryFeedback?.trigger(.sessionBoundary)
        if isAuditioning {
            await stopAudition()
        } else {
            isAuditioning = true
            await syncAuditionToEngine()
            try? await audioEngine.start()
        }
    }

    /// 【业务意图】：退出工作室页面时安全停止临时试听播放。
    /// 【边界条件】：未试听时为空操作。
    /// 【副作用】：暂停 `audioEngine` 并将 `isAuditioning` 置 `false`。
    public func stopAudition() async {
        guard isAuditioning else { return }
        isAuditioning = false
        await audioEngine.pause()
    }

    /// 【业务意图】：将实时编辑槽 B 的全部改动同步回试听音频引擎（用户交互拖动旋钮或滑杆时调用）。
    /// 【边界条件】：自动切回 `.tunedB` 以确保用户所见即所听。
    /// 【副作用】：向音频内核下发更新。
    public func commitLiveEdit() async {
        if activeCompareSlot != .tunedB {
            activeCompareSlot = .tunedB
        }
        if isAuditioning {
            await syncAuditionToEngine()
        }
    }

    /// 【业务意图】：复位全部声音设计与通道 DSP 参数回到出厂中性直通值。
    /// 【边界条件】：保留 `selectedKind` 不变。
    /// 【副作用】：更新 B 槽参数并按需同步引擎。
    public func resetTunedParameters() async {
        designParamsB = .neutral
        dspConfigB = .default
        toneB = 0.54
        volumeB = 0.65
        sensoryFeedback?.trigger(.layerToggle)
        await commitLiveEdit()
        showToast("已恢复当前声源默认基准")
    }

    /// 【业务意图】：触发跨刻度机械触觉反馈。
    /// 【边界条件】：受用户全局触觉开关控制。
    /// 【副作用】：触发 `.sliderDetent`。
    public func triggerDetentHaptic() {
        sensoryFeedback?.trigger(.sliderDetent)
    }

    public var isCreatorExtendedUnlocked: Bool {
        entitlementProvider?.isCreatorUnlocked ?? true
    }

    /// 【业务意图】：将当前 B 槽调校成果持久化保存（或更新已有配方）为一条「自定义声音」。
    /// 【边界条件】：名称为空时安全回退 `"\(selectedKind.displayName) · 自定"`；免费版上限 3 枚新配方，已存在 ID 编辑更新不拦截。
    /// 【副作用】：写入 SwiftData `CustomSoundRepository` 并刷新本地列表。
    @discardableResult
    public func saveCurrentAsCustomSound(name: String? = nil, notes: String? = nil) async -> CustomSound? {
        if editingCustomSoundID == nil,
           let entitlementProvider,
           !entitlementProvider.isCreatorUnlocked,
           savedSounds.count >= 3 {
            showToast(HushL10n.text(.purchasesUpgradePrompt))
            onRequestUpgrade?()
            return nil
        }
        let now = Date()
        let finalName = (name ?? customSoundNameInput).trimmingCharacters(in: .whitespacesAndNewlines)
        let finalNotes = (notes ?? customSoundNotesInput).trimmingCharacters(in: .whitespacesAndNewlines)
        let createdAt = savedSounds.first(where: { $0.id == editingCustomSoundID })?.createdAt ?? now

        let model = CustomSound(
            id: editingCustomSoundID ?? UUID(),
            name: finalName,
            notes: finalNotes,
            baseKind: selectedKind,
            volume: volumeB,
            tone: toneB,
            binauralCarrierHz: selectedKind == .binauralBeats ? binauralCarrierHzB : nil,
            binauralBeatHz: selectedKind == .binauralBeats ? binauralBeatHzB : nil,
            designParams: designParamsB,
            dspConfig: dspConfigB,
            createdAt: createdAt,
            updatedAt: now
        )

        do {
            try await customSoundRepository.save(model)
            editingCustomSoundID = model.id
            customSoundNameInput = model.name
            customSoundNotesInput = model.notes
            snapshotCurrentBIntoA()
            savedSounds = try await customSoundRepository.fetchAll()
            await eventPublisher?.publish(.customSoundSaved(model.id))
            sensoryFeedback?.trigger(.sessionBoundary)
            showToast("已保存自定义声音「\(model.name)」")
            return model
        } catch {
            showToast(error.localizedDescription)
            return nil
        }
    }

    /// 【业务意图】：重命名一条已保存的自定义声音并落库。
    /// 【边界条件】：空名称抛出校验提示而不覆盖。
    /// 【副作用】：更新数据库与列表。
    public func renameCustomSound(_ sound: CustomSound, newName: String, newNotes: String) async {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            showToast("声音名称不能为空")
            return
        }
        var updated = sound
        updated.name = trimmed
        updated.notes = newNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.updatedAt = Date()

        do {
            try await customSoundRepository.save(updated)
            savedSounds = try await customSoundRepository.fetchAll()
            if editingCustomSoundID == updated.id {
                customSoundNameInput = updated.name
                customSoundNotesInput = updated.notes
            }
            renamingSound = nil
            sensoryFeedback?.trigger(.layerToggle)
            showToast("已重命名为「\(updated.name)」")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    /// 【业务意图】：永久删除一条已保存的自定义声音。
    /// 【边界条件】：删除当前正在编辑的声音时清空编辑 ID 引用。
    /// 【副作用】：更新持久化仓储与列表。
    public func deleteCustomSound(_ sound: CustomSound) async {
        do {
            try await customSoundRepository.delete(id: sound.id)
            if editingCustomSoundID == sound.id {
                editingCustomSoundID = nil
            }
            savedSounds = try await customSoundRepository.fetchAll()
            sensoryFeedback?.trigger(.layerToggle)
            showToast("已删除「\(sound.name)」")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    /// 【业务意图】：加载一条历史自定义声音进入工作室对比编辑，并同步为新的基准 A。
    /// 【边界条件】：如正在试听则立即切换过去。
    /// 【副作用】：覆盖 B 与 A 参数并刷新试听音色。
    public func loadCustomSound(_ sound: CustomSound) async {
        editingCustomSoundID = sound.id
        customSoundNameInput = sound.name
        customSoundNotesInput = sound.notes
        selectedKind = sound.baseKind
        volumeB = sound.volume
        toneB = sound.tone
        binauralCarrierHzB = sound.binauralCarrierHz ?? BinauralBeatConfig.default.carrierFrequencyHz
        binauralBeatHzB = sound.binauralBeatHz ?? BinauralBeatConfig.default.beatFrequencyHz
        designParamsB = sound.designParams
        dspConfigB = sound.dspConfig
        snapshotCurrentBIntoA()
        activeCompareSlot = .tunedB
        activeTab = .synthParams
        sensoryFeedback?.trigger(.sessionBoundary)
        if isAuditioning {
            await syncAuditionToEngine()
        }
        showToast("已载入「\(sound.name)」")
    }

    /// 【业务意图】：将指定自定义声音（或先保存当前调校配方再应用）注入主声景混音台对应通道。
    /// 【边界条件】：先触发外部应用闭包，由工作室协调器持久化混音层。
    /// 【副作用】：关闭试听回调主混音台并给予触觉反馈。
    public func applyToStudioMix(_ sound: CustomSound) async {
        await stopAudition()
        sensoryFeedback?.trigger(.sessionBoundary)
        onApplySoundToMix(sound)
    }

    // MARK: - 内部试听同步

    private func snapshotCurrentBIntoA() {
        volumeA = volumeB
        toneA = toneB
        binauralCarrierHzA = binauralCarrierHzB
        binauralBeatHzA = binauralBeatHzB
        designParamsA = designParamsB
        dspConfigA = dspConfigB
    }

    private func syncAuditionToEngine() async {
        let isA = activeCompareSlot == .originalA
        let layer = SoundLayer(
            id: UUID(uuidString: "99999999-0000-4000-8000-000000000001")!,
            kind: selectedKind,
            volume: isA ? volumeA : volumeB,
            pan: 0.0,
            tone: isA ? toneA : toneB,
            isMuted: false,
            sortOrder: 0,
            binauralCarrierHz: selectedKind == .binauralBeats ? (isA ? binauralCarrierHzA : binauralCarrierHzB) : nil,
            binauralBeatHz: selectedKind == .binauralBeats ? (isA ? binauralBeatHzA : binauralBeatHzB) : nil,
            designParams: isA ? designParamsA : designParamsB,
            dspConfig: isA ? dspConfigA : dspConfigB
        )
        await audioEngine.applyLayers([layer])
    }

    private func showToast(_ text: String) {
        toastTask?.cancel()
        toastMessage = text
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }
}
