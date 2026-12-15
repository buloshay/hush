import CoreTransferable
import Foundation
import UniformTypeIdentifiers

public extension UTType {
    /// 拖拽完整声景或预设卡片专用的自定义 UTType
    static let hushSoundscapeDrag = UTType(exportedAs: "com.hush.soundscape-drag", conformingTo: .json)
    /// 混音台内声层卡片拖拽重排专用的自定义 UTType
    static let hushSoundLayerDrag = UTType(exportedAs: "com.hush.soundlayer-drag", conformingTo: .json)
    /// 声音设计工作室保存的自定义声源拖拽专用的自定义 UTType
    static let hushCustomSoundDrag = UTType(exportedAs: "com.hush.customsound-drag", conformingTo: .json)
}

/// 【职责说明】：承载声景库或侧边栏拖入混音台、A/B 对比槽位时跨视图传递的声景数据包。
/// 【设计模式】：数据传输对象（Transferable Drag Payload DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 `Sendable` 并发安全原则。
public struct SoundscapeDragPayload: Codable, Equatable, Hashable, Sendable, Transferable {
    public let soundscapeID: UUID
    public let name: String
    public let subtitle: String
    public let layers: [SoundLayer]
    public let reverbConfig: ReverbBusConfig?

    public static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .hushSoundscapeDrag)
    }

    /// 【业务意图】：直接从 `Soundscape` 领域实体构建可拖拽传输载荷。
    /// 【边界条件】：保留原始激活声层及可选空间混响配置。
    /// 【副作用】：纯值构造，无副作用。
    public init(soundscape: Soundscape) {
        self.soundscapeID = soundscape.id
        self.name = soundscape.name
        self.subtitle = soundscape.subtitle
        self.layers = soundscape.layers
        self.reverbConfig = soundscape.reverbConfig
    }

    /// 【业务意图】：直接按属性构造拖拽载荷（供单元测试或自定义装配场景使用）。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：纯值构造。
    public init(
        soundscapeID: UUID,
        name: String,
        subtitle: String = "",
        layers: [SoundLayer],
        reverbConfig: ReverbBusConfig? = nil
    ) {
        self.soundscapeID = soundscapeID
        self.name = name
        self.subtitle = subtitle
        self.layers = layers
        self.reverbConfig = reverbConfig
    }
}

/// 【职责说明】：承载混音台内声层卡片拖拽排序的轻量化位置标记载荷。
/// 【设计模式】：轻量值传输对象（Transferable Layer Handle DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct SoundLayerDragPayload: Codable, Equatable, Hashable, Sendable, Transferable {
    public let layerID: UUID
    public let kind: SoundKind
    public let sortOrder: Int

    public static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .hushSoundLayerDrag)
    }

    /// 【业务意图】：由 `SoundLayer` 提取稳定的拖拽句柄。
    /// 【边界条件】：无特殊限制。
    /// 【副作用】：纯值构造。
    public init(layer: SoundLayer) {
        self.layerID = layer.id
        self.kind = layer.kind
        self.sortOrder = layer.sortOrder
    }

    /// 【业务意图】：显式构造声层排序载荷。
    /// 【边界条件】：`sortOrder` 自动钳位非负。
    /// 【副作用】：纯值构造。
    public init(layerID: UUID, kind: SoundKind, sortOrder: Int) {
        self.layerID = layerID
        self.kind = kind
        self.sortOrder = max(0, sortOrder)
    }
}

/// 【职责说明】：承载「声音设计工作室」中自建声音配方跨界面拖入主混音台时的完整声学载荷。
/// 【设计模式】：数据传输对象（Transferable Custom Sound DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 并发安全原则。
public struct CustomSoundDragPayload: Codable, Equatable, Hashable, Sendable, Transferable {
    public let customSoundID: UUID
    public let name: String
    public let baseKind: SoundKind
    public let volume: Double
    public let tone: Double
    public let binauralCarrierHz: Double?
    public let binauralBeatHz: Double?
    public let designParams: SoundDesignParameterSet
    public let dspConfig: ChannelDSPConfig

    public static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .hushCustomSoundDrag)
    }

    /// 【业务意图】：从 `CustomSound` 实体转换为可跨窗格拖拽的数据包。
    /// 【边界条件】：保留完整的四维宏参数、三段 DSP 链及双耳配置。
    /// 【副作用】：纯值构造。
    public init(customSound: CustomSound) {
        self.customSoundID = customSound.id
        self.name = customSound.name
        self.baseKind = customSound.baseKind
        self.volume = customSound.volume
        self.tone = customSound.tone
        self.binauralCarrierHz = customSound.binauralCarrierHz
        self.binauralBeatHz = customSound.binauralBeatHz
        self.designParams = customSound.designParams
        self.dspConfig = customSound.dspConfig
    }
}

/// 【职责说明】：纯函数化拖放编解码与混音层重组内核，统一处理声层拖拽重排、声景叠加注入及自定义声音覆写。
/// 【设计模式】：无状态纯函数领域服务（Pure Drag-and-Drop Codec）。
/// 【设计原则】：遵循单一职责原则(SRP)与 100% 确定性可测试原则，彻底脱离 SwiftUI 拖放生命周期。
public enum HushDragDropCodec: Sendable {
    /// 【业务意图】：在混音台通道配列内把 `movingLayerID` 移动到 `targetLayerID` 所处位置，并重写连续 `sortOrder`。
    /// 【边界条件】：若源或目标 ID 不存在，或二者相同，安全原样返回数组且不改变任意元素。
    /// 【副作用】：纯值返回，无外部副作用。
    public static func reorderedLayers(
        _ layers: [SoundLayer],
        movingLayerID: UUID,
        beforeLayerID targetLayerID: UUID
    ) -> [SoundLayer] {
        guard movingLayerID != targetLayerID,
              let fromIndex = layers.firstIndex(where: { $0.id == movingLayerID }),
              let toIndex = layers.firstIndex(where: { $0.id == targetLayerID }) else {
            return layers
        }

        var working = layers
        let movedItem = working.remove(at: fromIndex)
        let adjustedDestination = fromIndex < toIndex ? toIndex : toIndex
        let safeIndex = min(max(adjustedDestination, 0), working.count)
        working.insert(movedItem, at: safeIndex)

        for idx in working.indices {
            working[idx].sortOrder = idx
        }
        return working
    }

    /// 【业务意图】：将拖入的声景激活声层叠加融合进现有工作台通道（仅开启与注入目标声景包含的非静音层，保留已有未冲突层的发声状态）。
    /// 【边界条件】：按 `SoundKind` 对齐唯一槽位，杜绝重复产生同类声层；至少同步声音设计、DSP 与双耳频差参数。
    /// 【副作用】：纯值返回。
    public static func mergedLayers(
        current: [SoundLayer],
        incomingPresetLayers: [SoundLayer]
    ) -> [SoundLayer] {
        var result = current
        let activeIncoming = incomingPresetLayers.filter { !$0.isMuted }
        let candidates = activeIncoming.isEmpty ? incomingPresetLayers : activeIncoming

        for incoming in candidates {
            if let idx = result.firstIndex(where: { $0.kind == incoming.kind }) {
                result[idx].isMuted = false
                result[idx].volume = incoming.volume
                result[idx].pan = incoming.pan
                result[idx].tone = incoming.tone
                result[idx].binauralCarrierHz = incoming.binauralCarrierHz
                result[idx].binauralBeatHz = incoming.binauralBeatHz
                result[idx].designParams = incoming.designParams
                result[idx].dspConfig = incoming.dspConfig
                result[idx].customSoundID = incoming.customSoundID
                result[idx].customSoundName = incoming.customSoundName
            }
        }
        return result
    }

    /// 【业务意图】：将声音设计工作室拖入的 `CustomSoundDragPayload` 写入对应基准声源槽位并激活。
    /// 【边界条件】：找不到对应 `baseKind` 时保持安全幂等。
    /// 【副作用】：纯值返回。
    public static func applyingCustomSound(
        _ payload: CustomSoundDragPayload,
        to layers: [SoundLayer]
    ) -> [SoundLayer] {
        var result = layers
        if let idx = result.firstIndex(where: { $0.kind == payload.baseKind }) {
            result[idx].isMuted = false
            result[idx].volume = payload.volume
            result[idx].tone = payload.tone
            result[idx].binauralCarrierHz = payload.binauralCarrierHz
            result[idx].binauralBeatHz = payload.binauralBeatHz
            result[idx].designParams = payload.designParams
            result[idx].dspConfig = payload.dspConfig
            result[idx].customSoundID = payload.customSoundID
            result[idx].customSoundName = payload.name
        }
        return result
    }
}
