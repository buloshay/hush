import Foundation

/// 【职责说明】：单个疗愈计划当前完成度、待打卡日及连续打卡统计快照。
/// 【设计模式】：不可变统计快照（Program Progress Snapshot）。
/// 【设计原则】：遵循单一职责原则(SRP)与纯计算可测试性原则。
public struct HealingProgramStats: Equatable, Sendable {
    public let completedDaysCount: Int
    public let totalDays: Int
    public let completionRatio: Double
    public let nextRecommendedDayIndex: Int
    public let consecutiveCheckInDays: Int
    public let isFinished: Bool

    public static let notEnrolled = HealingProgramStats(
        completedDaysCount: 0,
        totalDays: 1,
        completionRatio: 0.0,
        nextRecommendedDayIndex: 1,
        consecutiveCheckInDays: 0,
        isFinished: false
    )

    public init(
        completedDaysCount: Int,
        totalDays: Int,
        completionRatio: Double,
        nextRecommendedDayIndex: Int,
        consecutiveCheckInDays: Int,
        isFinished: Bool
    ) {
        self.completedDaysCount = max(0, completedDaysCount)
        self.totalDays = max(1, totalDays)
        self.completionRatio = min(max(completionRatio, 0.0), 1.0)
        self.nextRecommendedDayIndex = max(1, nextRecommendedDayIndex)
        self.consecutiveCheckInDays = max(0, consecutiveCheckInDays)
        self.isFinished = isFinished
    }
}

/// 【职责说明】：封装启动疗愈计划当日课程所需的全套声学参数与计时指令载荷。
/// 【设计模式】：命令载荷 DTO（Launch Payload）。
/// 【设计原则】：遵循迪米特法则(LoD)，使 `HealingPrograms` 不直接持有 `FocusTimerViewModel`。
public struct HealingProgramLaunchPayload: Equatable, Sendable {
    public let programID: String
    public let programTitle: String
    public let day: HealingProgramDay
    public let resolvedLayers: [SoundLayer]

    public init(
        programID: String,
        programTitle: String,
        day: HealingProgramDay
    ) {
        self.programID = programID
        self.programTitle = programTitle
        self.day = day
        self.resolvedLayers = day.layerSpecs.enumerated().map { idx, spec in
            spec.makeSoundLayer(sortOrder: idx)
        }
    }
}

/// 【职责说明】：管理多日疗愈计划的加入、打卡、连续天数演算及重置领域服务。
/// 【设计模式】：领域服务（Domain Service）+ 纯静态计算辅助。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与显式时钟注入可测试原则。
public final class HealingProgramProgressService: @unchecked Sendable {
    private let repository: HealingProgramProgressRepository
    private let eventPublisher: DomainEventPublishing?
    private let calendar: Calendar

    /// 【业务意图】：装配疗愈计划进度仓储与领域事件发布器。
    /// 【边界条件】：默认使用 `.current` 日历。
    /// 【副作用】：无初始化数据库写入。
    public init(
        repository: HealingProgramProgressRepository,
        eventPublisher: DomainEventPublishing? = nil,
        calendar: Calendar = .current
    ) {
        self.repository = repository
        self.eventPublisher = eventPublisher
        self.calendar = calendar
    }

    /// 【业务意图】：拉取全部已加入疗愈计划记录，并以 `programID` 为键返回映射。
    /// 【边界条件】：读取失败抛出错误。
    /// 【副作用】：只读查询。
    public func fetchRecordsByProgramID() async throws -> [String: ProgramEnrollmentRecord] {
        let all = try await repository.fetchAll()
        return Dictionary(uniqueKeysWithValues: all.map { ($0.programID, $0) })
    }

    /// 【业务意图】：加入指定多日疗愈计划（幂等操作：已加入则仅置为激活态）。
    /// 【边界条件】：若其它计划处于激活态，可选是否保持各自独立进度。
    /// 【副作用】：写入 SwiftData 仓储。
    @discardableResult
    public func enroll(programID: String, now: Date = Date()) async throws -> ProgramEnrollmentRecord {
        if var existing = try await repository.fetch(programID: programID) {
            if !existing.isActive {
                existing.isActive = true
                try await repository.save(existing)
            }
            return existing
        }
        let created = ProgramEnrollmentRecord(
            programID: programID,
            startedAt: now,
            completedDayIndices: [],
            checkInDates: [],
            lastCheckInAt: nil,
            isActive: true
        )
        try await repository.save(created)
        return created
    }

    /// 【业务意图】：对某疗愈计划的指定天数执行完成打卡（幂等去重天序号，并记录自然日打卡日期计算连胜）。
    /// 【边界条件】：若尚未加入计划则先自动加入；同一天或同一课程日重复打卡不会重复递增进度百分比。
    /// 【副作用】：更新持久化仓储并广播 `.programDayCompleted` 领域事件。
    @discardableResult
    public func checkInDay(
        programID: String,
        dayIndex: Int,
        now: Date = Date()
    ) async throws -> ProgramEnrollmentRecord {
        let clampedDay = max(1, dayIndex)
        var record = try await enroll(programID: programID, now: now)

        if !record.completedDayIndices.contains(clampedDay) {
            record.completedDayIndices.append(clampedDay)
            record.completedDayIndices.sort()
        }

        let todayStart = calendar.startOfDay(for: now)
        let alreadyCheckedToday = record.checkInDates.contains { calendar.isDate($0, inSameDayAs: todayStart) }
        if !alreadyCheckedToday {
            record.checkInDates.append(todayStart)
            record.checkInDates.sort()
        }
        record.lastCheckInAt = now
        record.isActive = true

        try await repository.save(record)
        await eventPublisher?.publish(.programDayCompleted(programID: programID, dayIndex: clampedDay))
        return record
    }

    /// 【业务意图】：撤销某日手动打卡（便于误点修正），保留最早入驻时间戳。
    /// 【边界条件】：未加入或未打卡日安全忽略。
    /// 【副作用】：更新持久化记录。
    @discardableResult
    public func undoCheckInDay(programID: String, dayIndex: Int) async throws -> ProgramEnrollmentRecord? {
        guard var record = try await repository.fetch(programID: programID) else { return nil }
        record.completedDayIndices.removeAll { $0 == dayIndex }
        try await repository.save(record)
        return record
    }

    /// 【业务意图】：清空指定计划全部打卡进度，允许从第 1 天重新开始。
    /// 【边界条件】：未加入时安全返回。
    /// 【副作用】：移除 SwiftData 记录。
    public func resetProgram(programID: String) async throws {
        try await repository.delete(programID: programID)
    }

    // MARK: - 纯静态计算

    /// 【业务意图】：根据课程定义与用户进度档案核算完成度、下一个待学日索引与连续打卡天数。
    /// 【边界条件】：若昨日完成打卡而今日尚未完成，连胜暂时保持；超过一整天断档则连胜归零。
    /// 【副作用】：纯计算，无副作用。
    public static func computeStats(
        for program: HealingProgram,
        record: ProgramEnrollmentRecord?,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> HealingProgramStats {
        let total = max(1, program.totalDays)
        guard let record else {
            return HealingProgramStats(
                completedDaysCount: 0,
                totalDays: total,
                completionRatio: 0.0,
                nextRecommendedDayIndex: 1,
                consecutiveCheckInDays: 0,
                isFinished: false
            )
        }

        let validDaySet = Set(program.days.map(\.dayIndex))
        let completedValid = record.completedDayIndices.filter { validDaySet.contains($0) }
        let completedSet = Set(completedValid)
        let ratio = Double(completedSet.count) / Double(total)
        let isFinished = completedSet.count >= total

        let nextDay = program.days.first(where: { !completedSet.contains($0.dayIndex) })?.dayIndex ?? program.days.last?.dayIndex ?? 1

        let streak = computeConsecutiveCheckInDays(
            dates: record.checkInDates,
            now: now,
            calendar: calendar
        )

        return HealingProgramStats(
            completedDaysCount: completedSet.count,
            totalDays: total,
            completionRatio: ratio,
            nextRecommendedDayIndex: nextDay,
            consecutiveCheckInDays: streak,
            isFinished: isFinished
        )
    }

    /// 【业务意图】：纯函数计算某计划累计连续自然日打卡天数。
    /// 【边界条件】：同日多次打卡合并为 1 天。
    /// 【副作用】：纯计算。
    public static func computeConsecutiveCheckInDays(
        dates: [Date],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Int {
        let daySet = Set(dates.map { calendar.startOfDay(for: $0) })
        guard !daySet.isEmpty else { return 0 }

        let today = calendar.startOfDay(for: now)
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: today) else {
            return daySet.contains(today) ? 1 : 0
        }

        var cursor: Date?
        if daySet.contains(today) {
            cursor = today
        } else if daySet.contains(yesterday) {
            cursor = yesterday
        } else {
            return 0
        }

        var count = 0
        while let current = cursor, daySet.contains(current) {
            count += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: current)
        }
        return count
    }
}
