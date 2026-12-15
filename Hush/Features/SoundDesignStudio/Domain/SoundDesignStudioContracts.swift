import Foundation

/// 【职责说明】：声音设计工作室实时试听 A/B 对比槽位枚举（原始基准参数 A 与当前调校参数 B）。
/// 【设计模式】：对比状态枚举（A/B Slot Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum ABCompareSlot: String, CaseIterable, Sendable, Identifiable {
    /// 原始基准声音参数（A）
    case originalA
    /// 用户实时调校参数（B）
    case tunedB

    public var id: String { rawValue }

    /// 【业务意图】：提供简明中文对比标识。
    /// 【边界条件】：覆盖全部枚举项。
    /// 【副作用】：纯只读。
    public var title: String {
        switch self {
        case .originalA:
            return "对比 A（原声）"
        case .tunedB:
            return "对比 B（调校）"
        }
    }
}

/// 【职责说明】：声音设计工作室工作区子面板分页（合成参数 / 参量均衡 / 动态处理 / 空间与混响 / 自定义声音库）。
/// 【设计模式】：分段枚举（Tab Segment Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum SoundDesignInspectorTab: String, CaseIterable, Sendable, Identifiable {
    case synthParams
    case channelEQ
    case dynamics
    case spatialAndSend
    case savedLibrary

    public var id: String { rawValue }

    /// 【业务意图】：提供中文分栏标题。
    /// 【边界条件】：覆盖全部 5 个分页。
    /// 【副作用】：纯只读。
    public var title: String {
        switch self {
        case .synthParams:
            return "合成参数"
        case .channelEQ:
            return "参量均衡"
        case .dynamics:
            return "动态压缩"
        case .spatialAndSend:
            return "双耳空间"
        case .savedLibrary:
            return "自定声音库"
        }
    }
}
