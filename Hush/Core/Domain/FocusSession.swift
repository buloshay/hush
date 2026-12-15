import Foundation

/// 【职责说明】：定义计时会话的运行模式（专注计时或睡眠定时）。
/// 【设计模式】：领域枚举（Domain Enum），区分计时的业务语义与淡出策略。
/// 【设计原则】：遵循单一职责原则(SRP)，仅表达模式语义，不包含计时调度逻辑。
public enum SessionMode: String, Codable, CaseIterable, Sendable {
    /// 专注计时模式（完成后触发提示音与记录统计）
    case focus
    /// 睡眠定时模式（结束前平滑淡出音频并停止引擎）
    case sleep
    /// 呼吸引导训练模式（统计单独区分展示训练时长与呼吸轮数）
    case breathing
    /// 节拍器与读谱节奏训练模式（统计单独记录练习时长与精准评分）
    case rhythm
    /// 声浴与调音疗愈会话模式（多阶段调音/沉浸/收束，记录基准频率并计入统计成就与正念）
    case soundBath

    /// 【业务意图】：提供计时模式的中文展示标签。
    /// 【边界条件】：覆盖全部枚举项。
    /// 【副作用】：无副作用。
    public var displayName: String {
        switch self {
        case .focus:
            return "专注计时"
        case .sleep:
            return "睡眠定时"
        case .breathing:
            return "呼吸训练"
        case .rhythm:
            return "节奏训练"
        case .soundBath:
            return "声浴疗愈"
        }
    }
}

/// 【职责说明】：定义专注或睡眠会话的最终结束状态。
/// 【设计模式】：状态值枚举（Status Value），用于记录审计与统计汇总。
/// 【设计原则】：遵循单一职责原则(SRP)与不可变性原则。
public enum SessionCompletionStatus: String, Codable, CaseIterable, Sendable {
    /// 完整走完计划时长
    case completed
    /// 被系统事件或来电中断
    case interrupted
    /// 由用户主动提前取消
    case cancelled
}

/// 【职责说明】：记录一次专注计时或睡眠定时的历史实体，支撑个人统计与复盘。
/// 【设计模式】：领域实体（Domain Entity，值语义表示）。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)，仅包含纯 Swift 类型并支持 `Sendable`。
public struct FocusSession: Identifiable, Codable, Equatable, Sendable {
    /// 会话唯一标识符
    public let id: UUID
    /// 会话模式（专注 / 睡眠）
    public let mode: SessionMode
    /// 关联的声景 ID（允许为空，表示临时混音或未命名声景）
    public let soundscapeID: UUID?
    /// 关联声景当时的快照名称
    public let soundscapeName: String
    /// 计划持续秒数
    public let plannedDurationSeconds: Int
    /// 实际有效秒数
    public let actualDurationSeconds: Int
    /// 会话开始时间戳
    public let startedAt: Date
    /// 会话结束时间戳
    public let endedAt: Date?
    /// 会话结束状态
    public let status: SessionCompletionStatus
    /// 呼吸训练完成的呼吸轮数（仅 `mode == .breathing` 时填充）
    public let breathingCycles: Int?
    /// 关联的疗愈计划标识（若由疗愈计划一键启动）
    public let programID: String?
    /// 关联的疗愈计划第几天（若由疗愈计划一键启动）
    public let programDayIndex: Int?
    /// 节奏训练会话使用的目标速度（BPM，仅 `mode == .rhythm` 时填充）
    public let rhythmBPM: Int?
    /// 节奏跟练精准度评分（0~100，仅 `mode == .rhythm` 时填充）
    public let rhythmAccuracyScore: Int?
    /// 声浴调音基准频率（Hz，例如 432 / 440 / 528，仅 `mode == .soundBath` 时填充）
    public let soundBathTuningHz: Int?

    /// 【业务意图】：构造一条经过非负校验的专注、睡眠、呼吸、节奏或声浴疗愈记录。
    /// 【边界条件】：`plannedDurationSeconds`、`actualDurationSeconds` 与 `breathingCycles` 小于 0 时自动归零；`rhythmAccuracyScore` 钳位 `0...100`；`soundBathTuningHz` 为正数有效；`soundscapeName` 为空时兜底为 `"自由声景"`。
    /// 【副作用】：纯值构造，无外部副作用。
    public init(
        id: UUID = UUID(),
        mode: SessionMode,
        soundscapeID: UUID? = nil,
        soundscapeName: String,
        plannedDurationSeconds: Int,
        actualDurationSeconds: Int,
        startedAt: Date = Date(),
        endedAt: Date? = nil,
        status: SessionCompletionStatus,
        breathingCycles: Int? = nil,
        programID: String? = nil,
        programDayIndex: Int? = nil,
        rhythmBPM: Int? = nil,
        rhythmAccuracyScore: Int? = nil,
        soundBathTuningHz: Int? = nil
    ) {
        let trimmed = soundscapeName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = id
        self.mode = mode
        self.soundscapeID = soundscapeID
        self.soundscapeName = trimmed.isEmpty ? "自由声景" : trimmed
        self.plannedDurationSeconds = max(0, plannedDurationSeconds)
        self.actualDurationSeconds = max(0, actualDurationSeconds)
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.status = status
        self.breathingCycles = breathingCycles.map { max(0, $0) }
        self.programID = programID
        self.programDayIndex = programDayIndex
        self.rhythmBPM = rhythmBPM.map { min(max($0, 30), 308) }
        self.rhythmAccuracyScore = rhythmAccuracyScore.map { min(max($0, 0), 100) }
        self.soundBathTuningHz = soundBathTuningHz.map { max(100, $0) }
    }
}
