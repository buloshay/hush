import Foundation

/// 【职责说明】：纯确定性本地智能通知排程规划器，根据用户偏好、当前连胜、当日专注状态与活跃疗愈计划生成精确可测的通知指令列表。
/// 【设计模式】：无状态纯函数策略规划器（Stateless Notification Planner）。
/// 【设计原则】：遵循单一职责原则(SRP)与零隐式日期依赖原则（显式传入 `now` / `calendar`）。
public enum SmartNotificationPlanner: Sendable {
    /// 【业务意图】：基于用户全量提醒开关与实时行为态势计算应向系统提交的所有通知排程计划。
    /// 【边界条件】：
    /// - 当总开关 `isMasterEnabled == false` 时无条件返回空数组；
    /// - 连胜保护仅在 `currentStreakDays >= minimumStreakDays`、`hasFocusedToday == false` 且当日设定提醒时刻尚未过去时安排今日精准提醒（避免当日已完成专注或已过点仍骚扰）；
    /// - 就寝提示强制标记 `.passive` 打断级别以保护睡前感官；
    /// - 疗愈计划打卡提醒仅在存在至少 1 个激活且未全部圆满完结的疗愈计划时调度。
    /// 【副作用】：纯计算，无任何系统 API 或持久化副作用。
    public static func buildPlans(
        config: NotificationReminderConfig,
        sessions: [FocusSession],
        programRecords: [ProgramEnrollmentRecord],
        programs: [HealingProgram] = BuiltInHealingProgramCatalog.programs,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [ScheduledNotificationPlan] {
        guard config.isMasterEnabled else {
            return []
        }

        var plans: [ScheduledNotificationPlan] = []

        // 1. 周期专注节律提醒（按用户选定的星期重复）
        if config.focusReminder.isEnabled {
            for weekday in config.focusReminder.weekdays {
                var comps = DateComponents()
                comps.weekday = weekday
                comps.hour = config.focusReminder.time.hour
                comps.minute = config.focusReminder.time.minute

                plans.append(
                    ScheduledNotificationPlan(
                        id: "\(ScheduledNotificationPlan.identifierPrefix)focus.wd\(weekday)",
                        category: .focusReminder,
                        title: "专注时间 · Hush 声屿",
                        body: config.focusReminder.customMessage,
                        triggerComponents: comps,
                        repeats: true,
                        interruptionTier: .active
                    )
                )
            }
        }

        // 2. 连胜保护兜底提醒（时效敏感，且严格检查连胜门槛与今日完成状态）
        if config.streakProtection.isEnabled {
            let overview = ProfileAnalyticsService.computeOverview(
                sessions: sessions,
                now: now,
                calendar: calendar
            )
            let hasFocusedToday = sessions.contains { session in
                session.mode == .focus
                    && session.status == .completed
                    && calendar.isDate(session.startedAt, inSameDayAs: now)
            }

            if overview.currentStreakDays >= config.streakProtection.minimumStreakDays && !hasFocusedToday {
                var candidateComps = calendar.dateComponents([.year, .month, .day], from: now)
                candidateComps.hour = config.streakProtection.time.hour
                candidateComps.minute = config.streakProtection.time.minute
                candidateComps.second = 0

                if let scheduledDate = calendar.date(from: candidateComps), scheduledDate > now {
                    plans.append(
                        ScheduledNotificationPlan(
                            id: "\(ScheduledNotificationPlan.identifierPrefix)streak.today",
                            category: .streakProtection,
                            title: "守住你的 \(overview.currentStreakDays) 天连续专注",
                            body: "今天还差一轮专注即可续写连胜纪录，打开熟悉的声景静坐几分钟吧。",
                            triggerComponents: candidateComps,
                            repeats: false,
                            interruptionTier: .timeSensitive
                        )
                    )
                }
            }
        }

        // 3. 就寝柔光声景引导（每天固定时刻，强约束 .passive 不强打扰）
        if config.bedtimeCue.isEnabled {
            var comps = DateComponents()
            comps.hour = config.bedtimeCue.time.hour
            comps.minute = config.bedtimeCue.time.minute

            plans.append(
                ScheduledNotificationPlan(
                    id: "\(ScheduledNotificationPlan.identifierPrefix)bedtime.daily",
                    category: .bedtimeCue,
                    title: "夜幕降临 · 准备调暗感官",
                    body: "睡前放一会「\(config.bedtimeCue.suggestedSoundscapeName)」，设置柔和淡出陪伴入眠。",
                    triggerComponents: comps,
                    repeats: true,
                    interruptionTier: .passive
                )
            )
        }

        // 4. 疗愈计划每日打卡提醒（存在至少一个未完成激活计划时触发）
        if config.programReminder.isEnabled {
            let activeUnfinishedProgram: HealingProgram? = programRecords
                .filter(\.isActive)
                .compactMap { record -> HealingProgram? in
                    guard let program = programs.first(where: { $0.id == record.programID }) else { return nil }
                    let stats = HealingProgramProgressService.computeStats(
                        for: program,
                        record: record,
                        now: now,
                        calendar: calendar
                    )
                    return stats.isFinished ? nil : program
                }
                .first

            if let program = activeUnfinishedProgram {
                var comps = DateComponents()
                comps.hour = config.programReminder.time.hour
                comps.minute = config.programReminder.time.minute

                plans.append(
                    ScheduledNotificationPlan(
                        id: "\(ScheduledNotificationPlan.identifierPrefix)program.daily",
                        category: .programCheckIn,
                        title: "今日疗愈待打卡 · \(program.title)",
                        body: "只需预留十几分钟声音静修，今天这一步就会点亮打卡进度。",
                        triggerComponents: comps,
                        repeats: true,
                        interruptionTier: .active
                    )
                )
            }
        }

        return plans
    }
}
