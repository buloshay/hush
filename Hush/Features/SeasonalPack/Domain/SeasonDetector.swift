import Foundation

/// 【职责说明】：纯无状态节气与四季自动感知引擎，精确结合显式传入 `Calendar`（含时区与公历规范）判别当前季节与距下次季候更替的天数，全面兼容跨年（12/31→1/1）、闰年 2/29 与南北半球对称映射。
/// 【设计模式】：无状态时间边界策略引擎（Stateless Seasonal Detection Engine）。
/// 【设计原则】：遵循单一职责原则(SRP)与纯函数绝对确定性原则。
public enum SeasonDetector: Sendable {
    /// 【业务意图】：根据给定日期、日历时区与半球规则，确定性判定当时所处四季。
    /// 【边界条件】：
    /// - 强制抽取指定 `calendar` 下的 `month`；若跨时区在边界夜（如 UTC 12/31 23:00 vs Asia/Shanghai 1/1 07:00）也能反映真实本地公历月份。
    /// - 气象四季划分：北半球 Spring (3–5)、Summer (6–8)、Autumn (9–11)、Winter (12, 1, 2)；南半球自动对调。
    /// 【副作用】：纯只读时间计算。
    public static func currentSeason(
        for date: Date = Date(),
        calendar: Calendar = .current,
        hemisphere: HushHemisphere = .northern
    ) -> HushSeason {
        let gregCalendar: Calendar = {
            if calendar.identifier == .gregorian {
                return calendar
            }
            var g = Calendar(identifier: .gregorian)
            g.timeZone = calendar.timeZone
            return g
        }()

        let month = gregCalendar.component(.month, from: date)
        let northernSeason: HushSeason
        switch month {
        case 3, 4, 5:
            northernSeason = .spring
        case 6, 7, 8:
            northernSeason = .summer
        case 9, 10, 11:
            northernSeason = .autumn
        default:
            northernSeason = .winter // 12, 1, 2 月无缝横跨元旦与闰日
        }

        guard hemisphere == .southern else {
            return northernSeason
        }
        switch northernSeason {
        case .spring: return .autumn
        case .summer: return .winter
        case .autumn: return .spring
        case .winter: return .summer
        }
    }

    /// 【业务意图】：计算从 `date` 距离下一个季节转换日（次季首月 1 号）的剩余自然天数，用于「应季时令」提示展示。
    /// 【边界条件】：12 月到次年 3 月 1 日正确跨越新年，闰年 2 月计 29 天、平年 28 天。
    /// 【副作用】：纯只读计算。
    public static func daysUntilNextSeason(
        from date: Date = Date(),
        calendar: Calendar = .current,
        hemisphere: HushHemisphere = .northern
    ) -> Int {
        var greg = Calendar(identifier: .gregorian)
        greg.timeZone = calendar.timeZone

        let startOfToday = greg.startOfDay(for: date)
        let year = greg.component(.year, from: startOfToday)
        let month = greg.component(.month, from: startOfToday)

        let nextBoundaryYear: Int
        let nextBoundaryMonth: Int
        switch month {
        case 1, 2:
            nextBoundaryYear = year
            nextBoundaryMonth = 3
        case 3, 4, 5:
            nextBoundaryYear = year
            nextBoundaryMonth = 6
        case 6, 7, 8:
            nextBoundaryYear = year
            nextBoundaryMonth = 9
        case 9, 10, 11:
            nextBoundaryYear = year
            nextBoundaryMonth = 12
        default:
            nextBoundaryYear = year + 1
            nextBoundaryMonth = 3
        }

        var comps = DateComponents()
        comps.year = nextBoundaryYear
        comps.month = nextBoundaryMonth
        comps.day = 1
        guard let nextDate = greg.date(from: comps) else { return 0 }
        let days = greg.dateComponents([.day], from: startOfToday, to: nextDate).day ?? 0
        return max(1, days)
    }

    /// 获取四季按春→夏→秋→冬轮转的下一季节
    public static func nextSeason(after season: HushSeason) -> HushSeason {
        switch season {
        case .spring: return .summer
        case .summer: return .autumn
        case .autumn: return .winter
        case .winter: return .spring
        }
    }
}
