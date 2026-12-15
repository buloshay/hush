import Foundation
import SwiftData

/// 【职责说明】：SwiftData 多日声景疗愈计划加入与打卡进度持久化实体。
/// 【设计模式】：持久化实体（Persistence Entity）。
/// 【设计原则】：遵循单一职责原则(SRP)与并发边界隔离原则（严禁向领域/视图层泄露 `@Model`）。
@Model
final class ProgramProgressEntity {
    /// 对应 `HealingProgram.id` 唯一标识符
    @Attribute(.unique) var programID: String
    /// 加入计划时间戳
    var startedAt: Date
    /// 已打卡天序号 JSON 序列化数据（`[Int]`）
    var completedDayIndicesData: Data
    /// 真实自然日打卡时间戳 JSON 序列化数据（`[Date]`）
    var checkInDatesData: Data
    /// 最近一次打卡时间
    var lastCheckInAt: Date?
    /// 是否处于激活追踪态
    var isActive: Bool

    /// 【业务意图】：由领域进度记录 `ProgramEnrollmentRecord` 构造托管持久化对象。
    /// 【边界条件】：数组序列化使用 JSON 标量格式保障轻量迁移安全。
    /// 【副作用】：初始化托管实体。
    init(from domain: ProgramEnrollmentRecord) {
        self.programID = domain.programID
        self.startedAt = domain.startedAt
        self.completedDayIndicesData = (try? JSONEncoder().encode(domain.completedDayIndices)) ?? Data()
        self.checkInDatesData = (try? JSONEncoder().encode(domain.checkInDates)) ?? Data()
        self.lastCheckInAt = domain.lastCheckInAt
        self.isActive = domain.isActive
    }

    /// 【业务意图】：将持久化字段无损覆写为最新领域记录状态。
    /// 【边界条件】：相同 `programID` 原地更新。
    /// 【副作用】：更新托管对象字段。
    func update(from domain: ProgramEnrollmentRecord) {
        self.startedAt = domain.startedAt
        self.completedDayIndicesData = (try? JSONEncoder().encode(domain.completedDayIndices)) ?? Data()
        self.checkInDatesData = (try? JSONEncoder().encode(domain.checkInDates)) ?? Data()
        self.lastCheckInAt = domain.lastCheckInAt
        self.isActive = domain.isActive
    }

    /// 【业务意图】：解码并映射为纯 `Sendable` 的 `ProgramEnrollmentRecord`。
    /// 【边界条件】：旧数据或损坏空数据时安全回退为空数组而不崩溃。
    /// 【副作用】：纯只读映射。
    func toDomain() -> ProgramEnrollmentRecord {
        let dayIndices = (try? JSONDecoder().decode([Int].self, from: completedDayIndicesData)) ?? []
        let checkIns = (try? JSONDecoder().decode([Date].self, from: checkInDatesData)) ?? []
        return ProgramEnrollmentRecord(
            programID: programID,
            startedAt: startedAt,
            completedDayIndices: dayIndices,
            checkInDates: checkIns,
            lastCheckInAt: lastCheckInAt,
            isActive: isActive
        )
    }
}
