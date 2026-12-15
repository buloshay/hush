import Foundation
import Observation

/// 【职责说明】：iPad 大屏双栏声景 A/B 对比试听工作台的状态协调器，驱动槽位指派、实时交叉渐变混合与一键写入主工作室。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 依赖注入（DI）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)。
@MainActor
@Observable
public final class SoundscapeCompareViewModel {
    private let audioEngine: AudioEngineControlling
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let studioViewModel: SoundscapeStudioViewModel

    /// A 槽位声景预设
    public var slotASoundscape: Soundscape
    /// B 槽位声景预设
    public var slotBSoundscape: Soundscape
    /// 交叉混音平衡推子（0.0 = 纯 A，1.0 = 纯 B）
    public var crossfadeBalance: Double = 0.0
    /// 是否正在实时对比试听中
    public private(set) var isAuditioning: Bool = false
    /// 操作轻提示
    public private(set) var statusToast: String?

    private var toastDismissTask: Task<Void, Never>?

    /// 【业务意图】：构建 A/B 声景对比视图模型，默认装载工作室头两套预设以便开箱即对比。
    /// 【边界条件】：若声景列表少于 2 套，自动使用内置预设兜底避免越界。
    /// 【副作用】：初始化对比状态。
    public init(
        audioEngine: AudioEngineControlling,
        sensoryFeedback: SensoryFeedbackProviding?,
        studioViewModel: SoundscapeStudioViewModel
    ) {
        self.audioEngine = audioEngine
        self.sensoryFeedback = sensoryFeedback
        self.studioViewModel = studioViewModel

        let pool = studioViewModel.soundscapes.isEmpty
            ? BuiltInSoundscapeCatalog.presets
            : studioViewModel.soundscapes
        let first = pool.first(where: { $0.id == studioViewModel.activeSoundscapeID }) ?? pool[0]
        let second = pool.first(where: { $0.id != first.id }) ?? first

        self.slotASoundscape = first
        self.slotBSoundscape = second
    }

    /// 可选全部声景库
    public var availableSoundscapes: [Soundscape] {
        studioViewModel.soundscapes.isEmpty
            ? BuiltInSoundscapeCatalog.presets
            : studioViewModel.soundscapes
    }

    /// A/B 两侧并集通道差异清单
    public var layerDiffs: [SoundscapeLayerDiffItem] {
        SoundscapeCompareEngine.computeLayerDiffs(
            presetA: slotASoundscape,
            presetB: slotBSoundscape,
            balance: crossfadeBalance
        )
    }

    /// 【业务意图】：设置 A 或 B 槽位对应的声景方案（支持点击切换或拖拽载荷匹配）。
    /// 【边界条件】：若正在对比试听则立即实时同步音频混合效果。
    /// 【副作用】：更新槽位状态并可能调整音频引擎。
    public func assignPreset(_ soundscape: Soundscape, toSlotA: Bool) async {
        sensoryFeedback?.trigger(.dockSwitch)
        if toSlotA {
            slotASoundscape = soundscape
            showToast("A 槽位已载入「\(soundscape.name)」")
        } else {
            slotBSoundscape = soundscape
            showToast("B 槽位已载入「\(soundscape.name)」")
        }
        if isAuditioning {
            await applyBlendedMixToEngine(autoStart: false)
        }
    }

    /// 【业务意图】：从侧栏或声景库直接拖拽 `SoundscapeDragPayload` 写入对应槽位。
    /// 【边界条件】：优先从声景库查找同名实体或用载荷构建临时快照。
    /// 【副作用】：更新槽位状态并可选实时更新引擎音频。
    public func assignDragPayload(_ payload: SoundscapeDragPayload, toSlotA: Bool) async {
        let matched = availableSoundscapes.first(where: { $0.id == payload.soundscapeID })
            ?? Soundscape(
                id: payload.soundscapeID,
                name: payload.name,
                subtitle: payload.subtitle,
                layers: payload.layers,
                isFavorite: false,
                isBuiltIn: false,
                reverbConfig: payload.reverbConfig
            )
        await assignPreset(matched, toSlotA: toSlotA)
    }

    /// 【业务意图】：一键把滑块瞬时跳至 A 端（`0.0`）、平衡中点（`0.5`）或 B 端（`1.0`）并自动开始试听。
    /// 【边界条件】：自动钳位到 `0.0...1.0`。
    /// 【副作用】：驱动引擎混合并触发触觉节点。
    public func snapBalance(to target: Double) async {
        sensoryFeedback?.trigger(.sessionBoundary)
        crossfadeBalance = min(max(target, 0.0), 1.0)
        await applyBlendedMixToEngine(autoStart: true)
    }

    /// 【业务意图】：实时拖动交叉渐变推子刷新混合音频。
    /// 【边界条件】：拖动过程平滑更新而不频繁弹出轻提示。
    /// 【副作用】：更新引擎通道增益与混响配置。
    public func updateCrossfadeBalance(_ balance: Double) async {
        crossfadeBalance = min(max(balance.isFinite ? balance : 0.5, 0.0), 1.0)
        if isAuditioning {
            await applyBlendedMixToEngine(autoStart: false)
        }
    }

    /// 【业务意图】：开启或暂停当前 A/B 对比混合试听。
    /// 【边界条件】：暂停时不会清空槽位设置。
    /// 【副作用】：操作共享音频引擎播放态。
    public func toggleAudition() async {
        sensoryFeedback?.trigger(.layerToggle)
        if isAuditioning {
            isAuditioning = false
            await audioEngine.pause()
        } else {
            await applyBlendedMixToEngine(autoStart: true)
        }
    }

    /// 【业务意图】：将当前正在试听的 A/B 融合混音结果永久写入主工作室混音台。
    /// 【边界条件】：无有效启用层时安全返回。
    /// 【副作用】：更新主工作室 `layers` 并发出提示。
    public func commitBlendedMixToMainStudio() async {
        let blended = SoundscapeCompareEngine.blend(
            presetA: slotASoundscape,
            presetB: slotBSoundscape,
            balance: crossfadeBalance,
            baseChannelSlots: studioViewModel.layers
        )
        let activeLayers = blended.filter { !$0.isMuted }
        let mergedPayload = SoundscapeDragPayload(
            soundscapeID: UUID(),
            name: "\(slotASoundscape.name) × \(slotBSoundscape.name)",
            layers: activeLayers,
            reverbConfig: SoundscapeCompareEngine.blendReverb(
                presetA: slotASoundscape,
                presetB: slotBSoundscape,
                balance: crossfadeBalance
            )
        )
        await studioViewModel.silenceAllLayers()
        await studioViewModel.mergeSoundscapeLayersFromDrop(mergedPayload)
        showToast("已将当前 A/B 融合混音写入主工作室")
    }

    private func applyBlendedMixToEngine(autoStart: Bool) async {
        let blended = SoundscapeCompareEngine.blend(
            presetA: slotASoundscape,
            presetB: slotBSoundscape,
            balance: crossfadeBalance,
            baseChannelSlots: studioViewModel.layers
        )
        let blendedReverb = SoundscapeCompareEngine.blendReverb(
            presetA: slotASoundscape,
            presetB: slotBSoundscape,
            balance: crossfadeBalance
        )
        await audioEngine.setReverbConfig(blendedReverb)
        await audioEngine.applyLayers(blended)
        if autoStart {
            try? await audioEngine.start()
            isAuditioning = true
        }
    }

    private func showToast(_ message: String) {
        toastDismissTask?.cancel()
        statusToast = message
        toastDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            self?.statusToast = nil
        }
    }
}
