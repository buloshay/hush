import Foundation

/// 【职责说明】：定义专注中心两大互不冲突的计时子模式（专注番茄钟与入睡陪伴定时）。
/// 【设计模式】：导航路由枚举（Mode Route Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum ChronoMode: String, CaseIterable, Identifiable, Sendable {
    /// 专注计时模式
    case focus
    /// 睡眠陪伴定时模式
    case sleep

    /// 唯一标识
    public var id: String { rawValue }

    /// 【业务意图】：提供分段切换器展示标题。
    /// 【边界条件】：覆盖全部枚举分支。
    /// 【副作用】：无副作用。
    public var title: String {
        switch self {
        case .focus:
            return "专注计时"
        case .sleep:
            return "睡眠定时"
        }
    }
}

/// 【职责说明】：定义专注计时常用时长预设（15 / 25 / 45 / 60 / 90 分钟）。
/// 【设计模式】：预设值目录（Preset Enumeration）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum FocusDurationPreset: Int, CaseIterable, Identifiable, Sendable {
    case min15 = 15
    case min25 = 25
    case min45 = 45
    case min60 = 60
    case min90 = 90

    /// 唯一标识
    public var id: Int { rawValue }

    /// 【业务意图】：提供时长胶囊展示文本。
    /// 【边界条件】：全部为正整数分钟。
    /// 【副作用】：无副作用。
    public var label: String { "\(rawValue)m" }
}

/// 【职责说明】：定义睡眠定时器常用入睡陪伴时长预设（15 / 30 / 45 / 60 / 90 分钟）。
/// 【设计模式】：预设值目录（Preset Enumeration）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum SleepDurationPreset: Int, CaseIterable, Identifiable, Sendable {
    case min15 = 15
    case min30 = 30
    case min45 = 45
    case min60 = 60
    case min90 = 90

    /// 唯一标识
    public var id: Int { rawValue }

    /// 【业务意图】：提供时长胶囊展示文本。
    /// 【边界条件】：全部为正整数分钟。
    /// 【副作用】：无副作用。
    public var label: String { "\(rawValue)m" }
}

/// 【职责说明】：定义独立睡眠定时器的生命周期状态机阶段。
/// 【设计模式】：状态模式（State Pattern）。
/// 【设计原则】：遵循单一职责原则(SRP)与值语义并发安全原则(`Sendable`)。
public enum SleepTimerPhase: String, Sendable, Equatable, CaseIterable {
    /// 空闲未开启
    case idle
    /// 助眠陪伴倒计时进行中
    case counting
    /// 已进入结束前平滑淡出曲线期
    case fadingOut
    /// 定时结束，音频已淡出停机
    case completed

    /// 【业务意图】：提供用于状态铭牌显示的中文标题。
    /// 【边界条件】：覆盖全量枚举项。
    /// 【副作用】：无副作用。
    public var displayTitle: String {
        switch self {
        case .idle:
            return "未定时"
        case .counting:
            return "助眠倒计时"
        case .fadingOut:
            return "渐弱收声中"
        case .completed:
            return "已安眠停机"
        }
    }
}

/// 【职责说明】：封装一次专注计时完成后的庆祝展示摘要数据。
/// 【设计模式】：不可变结果值对象（Result Summary Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct FocusCompletionSummary: Sendable, Equatable, Identifiable {
    /// 会话记录 ID
    public let id: UUID
    /// 关联声景名称
    public let soundscapeName: String
    /// 计划时长（秒）
    public let plannedSeconds: Int
    /// 实际完成时长（秒）
    public let actualSeconds: Int
    /// 完成时刻
    public let completedAt: Date

    /// 【业务意图】：构建完成庆祝摘要。
    /// 【边界条件】：保证时长非负。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        id: UUID,
        soundscapeName: String,
        plannedSeconds: Int,
        actualSeconds: Int,
        completedAt: Date = Date()
    ) {
        self.id = id
        self.soundscapeName = soundscapeName
        self.plannedSeconds = max(1, plannedSeconds)
        self.actualSeconds = max(0, actualSeconds)
        self.completedAt = completedAt
    }

    /// 【业务意图】：计算完成度百分比（0 ~ 100）。
    /// 【边界条件】：上限截断至 100%。
    /// 【副作用】：纯计算。
    public var completionPercentage: Int {
        let ratio = min(1.0, Double(actualSeconds) / Double(max(1, plannedSeconds)))
        return Int((ratio * 100.0).rounded())
    }

    /// 【业务意图】：格式化实际专注时长可读中文描述。
    /// 【边界条件】：不足 1 分钟时按秒展示，否则按分钟展示。
    /// 【副作用】：纯字符串格式化。
    public var formattedDurationText: String {
        if actualSeconds < 60 {
            return "\(actualSeconds) 秒"
        }
        let mins = actualSeconds / 60
        let secs = actualSeconds % 60
        return secs == 0 ? "\(mins) 分钟" : "\(mins) 分 \(secs) 秒"
    }
}

/// 【职责说明】：定义专注计时与睡眠定时模块的状态机阶段，清晰区分待机、运行、淡出与结束态。
/// 【设计模式】：状态模式（State Pattern）的强类型阶段枚举。
/// 【设计原则】：遵循单一职责原则(SRP)与值语义并发安全原则(`Sendable`)。
public enum FocusTimerPhase: String, Sendable, Equatable, CaseIterable {
    /// 待机准备态
    case idle
    /// 专注计时运行中
    case focusing
    /// 睡眠定时运行中
    case sleeping
    /// 已暂停
    case paused
    /// 定时结束前平滑淡出音频中
    case fadingOut
    /// 计时完成
    case completed

    /// 【业务意图】：提供适合仪器面板展示的中文阶段名称。
    /// 【边界条件】：覆盖所有枚举分支。
    /// 【副作用】：无副作用。
    public var displayTitle: String {
        switch self {
        case .idle:
            return "就绪待机"
        case .focusing:
            return "专注中"
        case .sleeping:
            return "助眠倒计时"
        case .paused:
            return "已暂停"
        case .fadingOut:
            return "渐弱淡出"
        case .completed:
            return "已完成"
        }
    }
}

/// 【职责说明】：专注计时模块对外输出的状态快照，供测试及跨组件遥测读取。
/// 【设计模式】：视图状态快照（View Snapshot Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)与不可变性原则。
public struct FocusTimerSnapshot: Sendable, Equatable {
    /// 当前计时状态阶段
    public let phase: FocusTimerPhase
    /// 默认专注分钟数
    public let defaultFocusMinutes: Int
    /// 默认睡眠定时分钟数
    public let defaultSleepMinutes: Int
    /// 默认淡出时长（秒）
    public let defaultFadeOutSeconds: Int
    /// 本地已记录的历史会话数量
    public let recordedSessionsCount: Int

    /// 【业务意图】：提供初始加载前安全快照。
    /// 【边界条件】：默认数值与 `AppPreferences.default` 对齐。
    /// 【副作用】：静态只读常量，无副作用。
    public static let initial = FocusTimerSnapshot(
        phase: .idle,
        defaultFocusMinutes: AppPreferences.default.defaultFocusMinutes,
        defaultSleepMinutes: AppPreferences.default.defaultSleepMinutes,
        defaultFadeOutSeconds: AppPreferences.default.defaultFadeOutSeconds,
        recordedSessionsCount: 0
    )

    /// 【业务意图】：构建专注计时遥测快照。
    /// 【边界条件】：时长参数自动约束为合法正整数或非负整数。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        phase: FocusTimerPhase,
        defaultFocusMinutes: Int,
        defaultSleepMinutes: Int,
        defaultFadeOutSeconds: Int,
        recordedSessionsCount: Int
    ) {
        self.phase = phase
        self.defaultFocusMinutes = max(1, defaultFocusMinutes)
        self.defaultSleepMinutes = max(1, defaultSleepMinutes)
        self.defaultFadeOutSeconds = max(0, defaultFadeOutSeconds)
        self.recordedSessionsCount = max(0, recordedSessionsCount)
    }
}
