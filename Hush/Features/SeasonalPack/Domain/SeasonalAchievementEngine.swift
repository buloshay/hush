import Foundation

/// 【职责说明】：无状态应季限定成就评估引擎，基于用户已播放季节集合与已读完的四季故事脚本判定「时令初遇」「寒暑双栖」「四季旅人」「四时夜读人」等全部应季荣誉。
/// 【设计模式】：纯函数规则评估引擎（Stateless Rule Evaluation Engine）。
/// 【设计原则】：遵循单一职责原则(SRP)、开闭原则(OCP)与并发安全原则。
public enum SeasonalAchievementEngine: Sendable {
    /// 与四季内容深度绑定的故事与脚本标识符集合
    public static let seasonalStoryIDs: Set<String> = [
        "story_spring_grain_rain_tea",
        "story_summer_firefly_ferry",
        "story_autumn_maple_bell",
        "story_winter_first_snow_hearth",
        "script_seasonal_equinox_breath",
        "script_winter_hearth_warmth_scan"
    ]

    /// 【业务意图】：计算所有应季成就的当前解锁态与进展数值。
    /// 【边界条件】：集合去重后计算；`completedStoryIDs` 与季节列表均可为空。
    /// 【副作用】：纯只读函数。
    public static func evaluateAll(
        definitions: [SeasonalAchievementDefinition],
        playedSeasons: Set<HushSeason>,
        completedStoryIDs: Set<String>
    ) -> [SeasonalAchievementProgress] {
        let seasonCount = playedSeasons.count
        let completedSeasonalStoriesCount = completedStoryIDs.intersection(seasonalStoryIDs).count

        return definitions.map { def in
            let current: Int
            switch def.id {
            case .seasonalFirstEncounter:
                current = min(def.targetValue, seasonCount)
            case .seasonalSolsticeDuo:
                current = min(def.targetValue, seasonCount)
            case .seasonalFourTraveler:
                current = min(def.targetValue, seasonCount)
            case .seasonalStoryKeeper:
                current = min(def.targetValue, completedSeasonalStoriesCount)
            }
            return SeasonalAchievementProgress(
                definition: def,
                currentValue: current,
                isUnlocked: current >= max(1, def.targetValue)
            )
        }
    }

    /// 【业务意图】：比对播放前后的快照差异，提取本次操作新解锁的应季成就列表以弹出微光祝贺条。
    /// 【边界条件】：相同状态对比返回空数组。
    /// 【副作用】：纯函数差分。
    public static func newlyUnlockedDefinitions(
        before: [SeasonalAchievementProgress],
        after: [SeasonalAchievementProgress]
    ) -> [SeasonalAchievementDefinition] {
        let previouslyUnlocked = Set(before.filter(\.isUnlocked).map(\.id))
        return after
            .filter { $0.isUnlocked && !previouslyUnlocked.contains($0.id) }
            .map(\.definition)
    }
}
