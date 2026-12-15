import Foundation

/// 【职责说明】：定义声景疗愈多日计划的领域主题分类。
/// 【设计模式】：分类枚举（Program Category Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public enum HealingProgramCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    /// 夜间深眠重建
    case sleep
    /// 深度工作专注训练
    case focus
    /// 午后能量恢复与呼吸重构
    case restoration
    /// 心灵降噪与内观冥想
    case mindfulness

    public var id: String { rawValue }

    /// 【业务意图】：提供面向用户的中文分类标签。
    /// 【边界条件】：覆盖全部分支。
    /// 【副作用】：纯只读。
    public var displayName: String {
        switch self {
        case .sleep:
            return "深眠"
        case .focus:
            return "专注"
        case .restoration:
            return "能量"
        case .mindfulness:
            return "正念"
        }
    }

    /// 【业务意图】：提供语义图标符号名。
    /// 【边界条件】：覆盖全部分支。
    /// 【副作用】：纯只读。
    public var symbolName: String {
        switch self {
        case .sleep:
            return "moon.stars.fill"
        case .focus:
            return "scope"
        case .restoration:
            return "bolt.heart.fill"
        case .mindfulness:
            return "sparkles"
        }
    }
}

/// 【职责说明】：描述疗愈课程单日中各合成声源的精细声学编排参数。
/// 【设计模式】：声层规格描述符（Layer Specification DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与可装配映射原则。
public struct HealingLayerSpec: Codable, Equatable, Hashable, Sendable {
    /// 程序化声源类型
    public let kind: SoundKind
    /// 目标音量（0.0 ~ 1.0）
    public let volume: Double
    /// 音色明暗度（0.0 ~ 1.0）
    public let tone: Double
    /// 可选双耳载波频率（Hz）
    public let binauralCarrierHz: Double?
    /// 可选双耳差频（Hz）
    public let binauralBeatHz: Double?

    /// 【业务意图】：构造疗愈课程中的单路声源规格。
    /// 【边界条件】：音量与音色自动钳位到 `0.0...1.0`。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        kind: SoundKind,
        volume: Double,
        tone: Double = 0.50,
        binauralCarrierHz: Double? = nil,
        binauralBeatHz: Double? = nil
    ) {
        self.kind = kind
        self.volume = min(max(volume.isFinite ? volume : 0.5, 0.0), 1.0)
        self.tone = min(max(tone.isFinite ? tone : 0.5, 0.0), 1.0)
        self.binauralCarrierHz = binauralCarrierHz
        self.binauralBeatHz = binauralBeatHz
    }

    /// 【业务意图】：将规格转换为可直接驱动音频引擎混音器的 `SoundLayer` 值对象。
    /// 【边界条件】：默认非静音且保持指定序号。
    /// 【副作用】：纯值转换，无副作用。
    public func makeSoundLayer(sortOrder: Int) -> SoundLayer {
        SoundLayer(
            kind: kind,
            volume: volume,
            pan: 0.0,
            tone: tone,
            isMuted: false,
            sortOrder: sortOrder,
            binauralCarrierHz: binauralCarrierHz,
            binauralBeatHz: binauralBeatHz
        )
    }
}

/// 【职责说明】：定义疗愈计划单日课程结构（声景组合 + 建议时长 + 原创引导文案 + 空间混响 + 启动模式）。
/// 【设计模式】：不可变值对象（Daily Curriculum Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)与 `Sendable` 并发安全规范。
public struct HealingProgramDay: Identifiable, Codable, Equatable, Hashable, Sendable {
    /// 第几天（从 1 开始计数）
    public let dayIndex: Int
    /// 当日主题名称
    public let title: String
    /// 一句话当日定位副标题
    public let subtitle: String
    /// 原创当日引导与声学呼吸说明文案
    public let guidanceCopy: String
    /// 建议单次练习时长（分钟）
    public let suggestedDurationMinutes: Int
    /// 关联或兜底呈现的声景标识符（可选）
    public let recommendedSoundscapeID: UUID?
    /// 当日编排的程序化声层组合
    public let layerSpecs: [HealingLayerSpec]
    /// 配套全局 Schroeder 混响总线参数
    public let reverbConfig: ReverbBusConfig
    /// 是否以睡眠定时淡出模式启动（`false` 为专注计时，`true` 为睡眠陪伴）
    public let isSleepSession: Bool

    public var id: Int { dayIndex }

    /// 【业务意图】：构造疗愈计划单日单元数据。
    /// 【边界条件】：`dayIndex >= 1`，建议时长钳位在 `5...120` 分钟。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        dayIndex: Int,
        title: String,
        subtitle: String,
        guidanceCopy: String,
        suggestedDurationMinutes: Int,
        recommendedSoundscapeID: UUID? = nil,
        layerSpecs: [HealingLayerSpec],
        reverbConfig: ReverbBusConfig = .off,
        isSleepSession: Bool = false
    ) {
        self.dayIndex = max(1, dayIndex)
        self.title = title
        self.subtitle = subtitle
        self.guidanceCopy = guidanceCopy
        self.suggestedDurationMinutes = min(max(5, suggestedDurationMinutes), 120)
        self.recommendedSoundscapeID = recommendedSoundscapeID
        self.layerSpecs = layerSpecs
        self.reverbConfig = reverbConfig
        self.isSleepSession = isSleepSession
    }
}

/// 【职责说明】：结构化多日声景疗愈课程聚合模型（5~10 天渐进编排）。
/// 【设计模式】：聚合根实体（Program Aggregate Entity）。
/// 【设计原则】：遵循单一职责原则(SRP)与值语义并发安全原则。
public struct HealingProgram: Identifiable, Codable, Equatable, Hashable, Sendable {
    /// 稳定课程标识（如 `"deep_sleep_7"`）
    public let id: String
    /// 课程标题
    public let title: String
    /// 副标题
    public let subtitle: String
    /// 课程分类
    public let category: HealingProgramCategory
    /// 专属视觉主题色（十六进制）
    public let accentHex: UInt32
    /// 课程整体设计理念与适宜人群说明
    public let overviewCopy: String
    /// 按 `dayIndex` 递增编排的多日课程单元
    public let days: [HealingProgramDay]

    /// 【业务意图】：返回总天数。
    /// 【边界条件】：纯计算。
    /// 【副作用】：无副作用。
    public var totalDays: Int { days.count }

    /// 【业务意图】：构造结构化疗愈计划课程。
    /// 【边界条件】：自动按 `dayIndex` 升序稳定排序。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        id: String,
        title: String,
        subtitle: String,
        category: HealingProgramCategory,
        accentHex: UInt32,
        overviewCopy: String,
        days: [HealingProgramDay]
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.category = category
        self.accentHex = accentHex
        self.overviewCopy = overviewCopy
        self.days = days.sorted { $0.dayIndex < $1.dayIndex }
    }
}

/// 【职责说明】：记录用户在特定多日疗愈计划中的加入、打卡完成日与连续打卡轨迹。
/// 【设计模式】：进度状态实体（Enrollment Record Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)与幂等归一化原则。
public struct ProgramEnrollmentRecord: Identifiable, Codable, Equatable, Sendable {
    /// 关联的 `HealingProgram.id`
    public let programID: String
    /// 加入计划时间戳
    public let startedAt: Date
    /// 已打勾完成的课程日序号集合（有序去重）
    public var completedDayIndices: [Int]
    /// 真实发生的打卡自然日期时间戳列表（用于连续打卡核算）
    public var checkInDates: [Date]
    /// 最近一次完成打卡的时间戳
    public var lastCheckInAt: Date?
    /// 是否设为当前主推进计划
    public var isActive: Bool

    public var id: String { programID }

    /// 【业务意图】：构建经归一化去重校验的计划进度档案。
    /// 【边界条件】：`completedDayIndices` 自动过滤正整数、去重并升序排列。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        programID: String,
        startedAt: Date = Date(),
        completedDayIndices: [Int] = [],
        checkInDates: [Date] = [],
        lastCheckInAt: Date? = nil,
        isActive: Bool = true
    ) {
        self.programID = programID
        self.startedAt = startedAt
        self.completedDayIndices = Array(Set(completedDayIndices.filter { $0 >= 1 })).sorted()
        self.checkInDates = checkInDates.sorted()
        self.lastCheckInAt = lastCheckInAt
        self.isActive = isActive
    }
}
