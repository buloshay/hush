import Foundation

/// 【职责说明】：描述 A/B 两套声景预设在单一路声源通道上的音量、音色差异，供大屏双栏对比试听卡片实时渲染对比矩阵。
/// 【设计模式】：不可变值对象（Comparison Diff Item DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 `Sendable` 并发安全规范。
public struct SoundscapeLayerDiffItem: Identifiable, Equatable, Sendable {
    public var id: SoundKind { kind }
    public let kind: SoundKind
    public let volumeA: Double
    public let volumeB: Double
    public let toneA: Double
    public let toneB: Double
    public let blendedVolume: Double
    public let activeInA: Bool
    public let activeInB: Bool

    /// 【业务意图】：计算两套声景在当前声层上的对比状态标签。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：纯只读。
    public var relationBadge: String {
        switch (activeInA, activeInB) {
        case (true, true):
            return "共有叠加"
        case (true, false):
            return "仅 A 含"
        case (false, true):
            return "仅 B 含"
        case (false, false):
            return "均静音"
        }
    }
}

/// 【职责说明】：无状态纯函数声景 A/B 交叉渐变混合与通道差分计算内核。
/// 【设计模式】：纯函数领域计算引擎（Pure Blend & Diff Engine）。
/// 【设计原则】：遵循单一职责原则(SRP)与确定性数学可测试原则。
public enum SoundscapeCompareEngine: Sendable {
    /// 【业务意图】：根据归一化交叉滑块 `balance`（0.0 = 纯 A，1.0 = 纯 B）对两套声景的所有激活通道执行线性混音插值。
    /// 【边界条件】：仅开启 A 或 B 至少一侧实际发声的声源；两套都没开启的通道严格保留静音状态；插值体积低于 `0.008` 自动视为静音防底噪泄漏。
    /// 【副作用】：纯值计算，无副作用。
    public static func blend(
        presetA: Soundscape,
        presetB: Soundscape,
        balance: Double,
        baseChannelSlots: [SoundLayer]
    ) -> [SoundLayer] {
        let t = min(max(balance.isFinite ? balance : 0.5, 0.0), 1.0)
        var result = baseChannelSlots

        let activeA = Dictionary(
            uniqueKeysWithValues: presetA.layers.filter { !$0.isMuted }.map { ($0.kind, $0) }
        )
        let activeB = Dictionary(
            uniqueKeysWithValues: presetB.layers.filter { !$0.isMuted }.map { ($0.kind, $0) }
        )

        for idx in result.indices {
            let kind = result[idx].kind
            let layerA = activeA[kind]
            let layerB = activeB[kind]

            if layerA == nil && layerB == nil {
                result[idx].isMuted = true
                continue
            }

            let volA = layerA?.volume ?? 0.0
            let volB = layerB?.volume ?? 0.0
            let toneA = layerA?.tone ?? layerB?.tone ?? result[idx].tone
            let toneB = layerB?.tone ?? layerA?.tone ?? result[idx].tone
            let panA = layerA?.pan ?? layerB?.pan ?? 0.0
            let panB = layerB?.pan ?? layerA?.pan ?? 0.0

            let blendedVolume = volA * (1.0 - t) + volB * t
            let blendedTone = toneA * (1.0 - t) + toneB * t
            let blendedPan = panA * (1.0 - t) + panB * t

            result[idx].volume = blendedVolume
            result[idx].tone = blendedTone
            result[idx].pan = blendedPan
            result[idx].isMuted = blendedVolume < 0.008
            result[idx].designParams = t >= 0.5
                ? (layerB?.designParams ?? layerA?.designParams)
                : (layerA?.designParams ?? layerB?.designParams)
            result[idx].dspConfig = t >= 0.5
                ? (layerB?.dspConfig ?? layerA?.dspConfig)
                : (layerA?.dspConfig ?? layerB?.dspConfig)
            result[idx].binauralCarrierHz = t >= 0.5
                ? (layerB?.binauralCarrierHz ?? layerA?.binauralCarrierHz)
                : (layerA?.binauralCarrierHz ?? layerB?.binauralCarrierHz)
            result[idx].binauralBeatHz = t >= 0.5
                ? (layerB?.binauralBeatHz ?? layerA?.binauralBeatHz)
                : (layerA?.binauralBeatHz ?? layerB?.binauralBeatHz)
        }

        return result
    }

    /// 【业务意图】：对两套声景的可选空间混响总线执行线性干湿比与空间尺度平滑插值。
    /// 【边界条件】：任一侧开启混响即保留混响链路，避免干声突变。
    /// 【副作用】：纯值计算。
    public static func blendReverb(
        presetA: Soundscape,
        presetB: Soundscape,
        balance: Double
    ) -> ReverbBusConfig {
        let t = min(max(balance.isFinite ? balance : 0.5, 0.0), 1.0)
        let revA = presetA.resolvedReverbConfig
        let revB = presetB.resolvedReverbConfig
        let anyEnabled = revA.isEnabled || revB.isEnabled
        let wet = (revA.isEnabled ? revA.wetMix : 0.0) * (1.0 - t) + (revB.isEnabled ? revB.wetMix : 0.0) * t
        let room = revA.roomSize * (1.0 - t) + revB.roomSize * t
        let damp = revA.damping * (1.0 - t) + revB.damping * t
        let preDelay = revA.preDelayMs * (1.0 - t) + revB.preDelayMs * t
        return ReverbBusConfig(
            isEnabled: anyEnabled && wet > 0.01,
            wetMix: wet,
            roomSize: room,
            preDelayMs: preDelay,
            damping: damp
        )
    }

    /// 【业务意图】：提取两套声景全并集活跃通道的对比差异行，供对比表格展示。
    /// 【边界条件】：至少在一侧活跃的通道才会列入表格；按差异最大与 `SoundKind` 次序排列。
    /// 【副作用】：纯只读映射。
    public static func computeLayerDiffs(
        presetA: Soundscape,
        presetB: Soundscape,
        balance: Double = 0.5
    ) -> [SoundscapeLayerDiffItem] {
        let t = min(max(balance.isFinite ? balance : 0.5, 0.0), 1.0)
        let mapA = Dictionary(uniqueKeysWithValues: presetA.layers.filter { !$0.isMuted }.map { ($0.kind, $0) })
        let mapB = Dictionary(uniqueKeysWithValues: presetB.layers.filter { !$0.isMuted }.map { ($0.kind, $0) })

        var diffs: [SoundscapeLayerDiffItem] = []
        for kind in SoundKind.allCases {
            let a = mapA[kind]
            let b = mapB[kind]
            guard a != nil || b != nil else { continue }
            let va = a?.volume ?? 0.0
            let vb = b?.volume ?? 0.0
            let ta = a?.tone ?? b?.tone ?? 0.5
            let tb = b?.tone ?? a?.tone ?? 0.5
            diffs.append(
                SoundscapeLayerDiffItem(
                    kind: kind,
                    volumeA: va,
                    volumeB: vb,
                    toneA: ta,
                    toneB: tb,
                    blendedVolume: va * (1.0 - t) + vb * t,
                    activeInA: a != nil,
                    activeInB: b != nil
                )
            )
        }
        return diffs
    }
}
