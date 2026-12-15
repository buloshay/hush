import Foundation

/// 【职责说明】：声景工作室内部双子视图切换分段（混音台与声景库）。
/// 【设计模式】：视图状态枚举（Sub-navigation Route Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum StudioSection: String, CaseIterable, Identifiable, Sendable {
    /// 9 路程序化实时混音台
    case mixer
    /// 内置精选与自定义声景库
    case library

    /// 唯一标识
    public var id: String { rawValue }

    /// 【业务意图】：返回分段控件中文展示标签。
    /// 【边界条件】：覆盖全部枚举分支。
    /// 【副作用】：无副作用。
    public var title: String {
        switch self {
        case .mixer:
            return "混音台"
        case .library:
            return "声景库"
        }
    }
}

/// 【职责说明】：声景库列表的分类筛选维度。
/// 【设计模式】：筛选策略枚举（Filter Key Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum SoundscapeLibraryFilter: String, CaseIterable, Identifiable, Sendable {
    /// 全部声景
    case all
    /// 已收藏声景
    case favorites
    /// 官方内置精选预设
    case builtIn
    /// 用户个人保存创作
    case custom

    /// 唯一标识
    public var id: String { rawValue }

    /// 【业务意图】：提供筛选胶囊中文名称。
    /// 【边界条件】：覆盖全部枚举分支。
    /// 【副作用】：无副作用。
    public var title: String {
        switch self {
        case .all:
            return "全部"
        case .favorites:
            return "收藏"
        case .builtIn:
            return "内置精选"
        case .custom:
            return "我的创作"
        }
    }
}

/// 【职责说明】：声景编辑弹窗的运行模式（保存当前混音或重命名既有用户声景）。
/// 【设计模式】：代数数据类型（Modal Mode ADT）。
/// 【设计原则】：遵循单一职责原则(SRP)与清晰模态驱动原则。
public enum SoundscapeEditorMode: Identifiable, Sendable, Equatable {
    /// 将当前工作台混音保存为新声景
    case create
    /// 重命名指定用户自定义声景
    case rename(Soundscape)

    /// 弹窗唯一标识
    public var id: String {
        switch self {
        case .create:
            return "create"
        case .rename(let soundscape):
            return "rename-\(soundscape.id.uuidString)"
        }
    }
}

/// 【职责说明】：声景工作室对外输出的只读汇总快照，包含声景库数量与当前引擎状态。
/// 【设计模式】：视图状态快照（View Snapshot Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)与不可变性原则。
public struct SoundscapeStudioSnapshot: Sendable, Equatable {
    /// 已在注册表中挂载的程序化声源类型数量
    public let registeredSoundKindsCount: Int
    /// 当前本地持久化的声景预设数量
    public let savedSoundscapesCount: Int
    /// 音频引擎当前生命周期状态描述
    public let engineStateTitle: String
    /// 引擎目标采样率文本
    public let sampleRateText: String

    /// 【业务意图】：提供初始加载前的安全空快照。
    /// 【边界条件】：默认计数均为 0，状态为初始化态。
    /// 【副作用】：静态只读常量，无副作用。
    public static let initial = SoundscapeStudioSnapshot(
        registeredSoundKindsCount: 0,
        savedSoundscapesCount: 0,
        engineStateTitle: AudioEngineLifecycleState.idle.displayTitle,
        sampleRateText: "48,000 Hz"
    )

    /// 【业务意图】：构造声景工作室状态快照。
    /// 【边界条件】：计数参数保证非负。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        registeredSoundKindsCount: Int,
        savedSoundscapesCount: Int,
        engineStateTitle: String,
        sampleRateText: String
    ) {
        self.registeredSoundKindsCount = max(0, registeredSoundKindsCount)
        self.savedSoundscapesCount = max(0, savedSoundscapesCount)
        self.engineStateTitle = engineStateTitle
        self.sampleRateText = sampleRateText
    }
}
