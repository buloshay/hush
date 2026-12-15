import Foundation

/// 【职责说明】：纯函数成就判定输出报告（包含全量 24 枚徽章进度快照与本次待庆祝的新解锁列表）。
/// 【设计模式】：输出报告值对象（Evaluation Report）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct AchievementEvaluationReport: Equatable, Sendable {
    /// 按目录顺序排列的全部成就进度快照
    public let snapshots: [AchievementProgressSnapshot]
    /// 相对于已持久化解锁字典，本次新触发达标的成就定义
    public let newlyUnlocked: [AchievementDefinition]
    /// 本次新解锁需要写入持久化的记录对象
    public let newlyCreatedRecords: [AchievementUnlockRecord]
    /// 累计已解锁枚数
    public let unlockedCount: Int
    /// 成就目录总枚数
    public let totalCount: Int

    public init(
        snapshots: [AchievementProgressSnapshot],
        newlyUnlocked: [AchievementDefinition],
        newlyCreatedRecords: [AchievementUnlockRecord],
        unlockedCount: Int,
        totalCount: Int
    ) {
        self.snapshots = snapshots
        self.newlyUnlocked = newlyUnlocked
        self.newlyCreatedRecords = newlyCreatedRecords
        self.unlockedCount = unlockedCount
        self.totalCount = totalCount
    }
}

/// 【职责说明】：纯粹、确定性的成就达成判定引擎，依据既有会话记录、声景、自定义声音与疗愈计划计算全量 24 项规则及新解锁差分。
/// 【设计模式】：无状态纯函数规则引擎（Stateless Rule Engine）。
/// 【设计原则】：遵循单一职责原则(SRP)、开闭原则(OCP)与零系统时钟隐式耦合原则（显式传入 `now` / `calendar`）。
public enum AchievementEvaluationEngine: Sendable {
    /// 【业务意图】：执行全量 24 项成就规则评测，输出即时进度条与增量解锁列表。
    /// 【边界条件】：既有 `existingUnlocks` 中已存在的成就保持原始 `unlockedAt` 并标记为已达成，即使历史记录后来被部分删除也不破坏既得荣誉。
    /// 【副作用】：纯计算，无任何数据库或音频副作用。
    public static func evaluate(
        input: AchievementEvaluationInput,
        existingUnlocks: [AchievementUnlockRecord],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> AchievementEvaluationReport {
        let overview = ProfileAnalyticsService.computeOverview(
            sessions: input.sessions,
            now: now,
            calendar: calendar
        )

        let completedSessions = input.sessions.filter { $0.status == .completed }
        let completedFocusCount = overview.completedFocusCount
        let totalFocusMinutes = overview.totalFocusSeconds / 60
        let bestStreak = max(overview.currentStreakDays, overview.longestStreakDays)

        let favoritesCount = input.soundscapes.filter(\.isFavorite).count
        let customSoundscapesCount = input.soundscapes.filter { !$0.isBuiltIn }.count
        let customSoundsCount = input.customSounds.count

        let completedBreathingSessionsCount = overview.completedBreathingCount
        let totalBreathingCycles = overview.totalBreathingCycles

        // 疗愈计划统计
        let totalProgramDaysCompleted = input.programRecords.reduce(0) { acc, rec in
            acc + Set(rec.completedDayIndices).count
        }
        let completedProgramsCount = input.programRecords.filter { rec in
            guard let program = input.programs.first(where: { $0.id == rec.programID }) else {
                return false
            }
            let stats = HealingProgramProgressService.computeStats(
                for: program,
                record: rec,
                now: now,
                calendar: calendar
            )
            return stats.isFinished
        }.count

        // 晨曦（05:00~08:30）与深夜（22:30~03:30）会话检测
        let hasEarlyBird = completedSessions.contains { session in
            let comps = calendar.dateComponents([.hour, .minute], from: session.startedAt)
            let mins = (comps.hour ?? 12) * 60 + (comps.minute ?? 0)
            return mins >= 300 && mins <= 510
        }
        let hasNightOwl = completedSessions.contains { session in
            let comps = calendar.dateComponents([.hour, .minute], from: session.startedAt)
            let mins = (comps.hour ?? 12) * 60 + (comps.minute ?? 0)
            return mins >= 1350 || mins <= 210
        }
        let completedSleepCount = overview.completedSleepCount

        let unlocksByID = Dictionary(
            existingUnlocks.map { ($0.achievementID, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var snapshots: [AchievementProgressSnapshot] = []
        var newlyUnlocked: [AchievementDefinition] = []
        var newlyCreatedRecords: [AchievementUnlockRecord] = []

        for definition in AchievementCatalog.all {
            let metricValue: Int
            let conditionMet: Bool

            switch definition.id {
            case .firstFocus, .focus5, .focus25, .focus100:
                metricValue = completedFocusCount
                conditionMet = completedFocusCount >= definition.targetValue
            case .focus100Min, .focus1000Min:
                metricValue = totalFocusMinutes
                conditionMet = totalFocusMinutes >= definition.targetValue
            case .streak3, .streak7, .streak21, .streak30:
                metricValue = bestStreak
                conditionMet = bestStreak >= definition.targetValue
            case .favorite3:
                metricValue = favoritesCount
                conditionMet = favoritesCount >= definition.targetValue
            case .customSoundscape1, .customSoundscape5:
                metricValue = customSoundscapesCount
                conditionMet = customSoundscapesCount >= definition.targetValue
            case .customSound1, .customSound5:
                metricValue = customSoundsCount
                conditionMet = customSoundsCount >= definition.targetValue
            case .firstBreathing:
                metricValue = completedBreathingSessionsCount
                conditionMet = completedBreathingSessionsCount >= 1
            case .breathingCycles30:
                metricValue = totalBreathingCycles
                conditionMet = totalBreathingCycles >= 30
            case .breathingMaster:
                let scaledSessionValue = completedBreathingSessionsCount * 8
                metricValue = max(totalBreathingCycles, scaledSessionValue)
                conditionMet = totalBreathingCycles >= 120 || completedBreathingSessionsCount >= 15
            case .programDay1, .programDays5:
                metricValue = totalProgramDaysCompleted
                conditionMet = totalProgramDaysCompleted >= definition.targetValue
            case .programCompleted1, .programGraduate2, .programGraduate4, .programGraduateAll:
                metricValue = completedProgramsCount
                conditionMet = completedProgramsCount >= definition.targetValue
            case .earlyBird:
                metricValue = hasEarlyBird ? 1 : 0
                conditionMet = hasEarlyBird
            case .nightOwl:
                metricValue = hasNightOwl ? 1 : 0
                conditionMet = hasNightOwl
            case .sleepVoyager5:
                metricValue = completedSleepCount
                conditionMet = completedSleepCount >= definition.targetValue
            case .storyListener1, .storyListener5:
                let totalGuidesCompleted = input.completedStoriesCount + input.completedRelaxationScriptsCount
                metricValue = totalGuidesCompleted
                conditionMet = totalGuidesCompleted >= definition.targetValue
            case .relaxationGuide3:
                metricValue = input.completedRelaxationScriptsCount
                conditionMet = input.completedRelaxationScriptsCount >= definition.targetValue
            case .firstSoundBath:
                metricValue = overview.completedSoundBathCount
                conditionMet = overview.completedSoundBathCount >= definition.targetValue
            case .soundBathResonator5:
                metricValue = overview.completedSoundBathCount
                conditionMet = overview.completedSoundBathCount >= definition.targetValue
            case .harmonicAlchemist:
                let sbMinutes = overview.totalSoundBathSeconds / 60
                metricValue = sbMinutes
                conditionMet = sbMinutes >= definition.targetValue
            }

            if let existing = unlocksByID[definition.id] {
                snapshots.append(
                    AchievementProgressSnapshot(
                        definition: definition,
                        currentValue: definition.targetValue,
                        unlockedAt: existing.unlockedAt
                    )
                )
            } else if conditionMet {
                let record = AchievementUnlockRecord(
                    achievementID: definition.id,
                    unlockedAt: now,
                    hasBeenCelebrated: false
                )
                newlyUnlocked.append(definition)
                newlyCreatedRecords.append(record)
                snapshots.append(
                    AchievementProgressSnapshot(
                        definition: definition,
                        currentValue: definition.targetValue,
                        unlockedAt: now
                    )
                )
            } else {
                snapshots.append(
                    AchievementProgressSnapshot(
                        definition: definition,
                        currentValue: metricValue,
                        unlockedAt: nil
                    )
                )
            }
        }

        let unlockedCount = snapshots.filter(\.isUnlocked).count
        return AchievementEvaluationReport(
            snapshots: snapshots,
            newlyUnlocked: newlyUnlocked,
            newlyCreatedRecords: newlyCreatedRecords,
            unlockedCount: unlockedCount,
            totalCount: snapshots.count
        )
    }
}
