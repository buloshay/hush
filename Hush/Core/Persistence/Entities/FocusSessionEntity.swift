import Foundation
import SwiftData

/// 【职责说明】：SwiftData 专注与睡眠会话记录持久化实体。
/// 【设计模式】：持久化实体（Persistence Entity）。
/// 【设计原则】：遵循单一职责原则(SRP)与隔离原则，所有字段采用基础标量类型存储以保障轻量迁移兼容。
@Model
final class FocusSessionEntity {
    /// 会话唯一标识符
    @Attribute(.unique) var id: UUID
    /// 会话模式原始值
    var modeRawValue: String
    /// 关联声景 ID（可选）
    var soundscapeID: UUID?
    /// 声景名称快照
    var soundscapeName: String
    /// 计划时长（秒）
    var plannedDurationSeconds: Int
    /// 实际持续时长（秒）
    var actualDurationSeconds: Int
    /// 开始时间
    var startedAt: Date
    /// 结束时间（可选）
    var endedAt: Date?
    /// 完成状态原始值
    var statusRawValue: String
    /// 呼吸训练完成轮数（可选）
    var breathingCycles: Int?
    /// 关联疗愈计划标识（可选）
    var programID: String?
    /// 关联疗愈计划天数序号（可选）
    var programDayIndex: Int?
    /// 节奏训练目标速度 BPM（可选）
    var rhythmBPM: Int?
    /// 节奏跟练准确度得分（可选）
    var rhythmAccuracyScore: Int?
    /// 声浴调音基准频率 Hz（可选）
    var soundBathTuningHz: Int?

    /// 【业务意图】：根据领域模型 `FocusSession` 构造持久化托管实体。
    /// 【边界条件】：枚举状态均序列化为原始字符串以便版本演进。
    /// 【副作用】：初始化托管对象实例。
    init(from domain: FocusSession) {
        self.id = domain.id
        self.modeRawValue = domain.mode.rawValue
        self.soundscapeID = domain.soundscapeID
        self.soundscapeName = domain.soundscapeName
        self.plannedDurationSeconds = domain.plannedDurationSeconds
        self.actualDurationSeconds = domain.actualDurationSeconds
        self.startedAt = domain.startedAt
        self.endedAt = domain.endedAt
        self.statusRawValue = domain.status.rawValue
        self.breathingCycles = domain.breathingCycles
        self.programID = domain.programID
        self.programDayIndex = domain.programDayIndex
        self.rhythmBPM = domain.rhythmBPM
        self.rhythmAccuracyScore = domain.rhythmAccuracyScore
        self.soundBathTuningHz = domain.soundBathTuningHz
    }

    /// 【业务意图】：将持久化实体映射为领域值对象 `FocusSession`。
    /// 【边界条件】：若遇到无效枚举原始值，自动兜底为 `.focus` 与 `.interrupted`，确保历史数据可读。
    /// 【副作用】：纯只读转换，无副作用。
    func toDomain() -> FocusSession {
        let mode = SessionMode(rawValue: modeRawValue) ?? .focus
        let status = SessionCompletionStatus(rawValue: statusRawValue) ?? .interrupted
        return FocusSession(
            id: id,
            mode: mode,
            soundscapeID: soundscapeID,
            soundscapeName: soundscapeName,
            plannedDurationSeconds: plannedDurationSeconds,
            actualDurationSeconds: actualDurationSeconds,
            startedAt: startedAt,
            endedAt: endedAt,
            status: status,
            breathingCycles: breathingCycles,
            programID: programID,
            programDayIndex: programDayIndex,
            rhythmBPM: rhythmBPM,
            rhythmAccuracyScore: rhythmAccuracyScore,
            soundBathTuningHz: soundBathTuningHz
        )
    }
}
