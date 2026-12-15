import Foundation

/// 【职责说明】：严格遵循 `Locale` 语义的跨语言格式化器，统筹时长表达、相对日期标题、整数千分位及百分比读数，杜绝硬编码拼接。
/// 【设计模式】：无状态本地化格式化工具（Locale-Aware Formatter）。
/// 【设计原则】：遵循单一职责原则(SRP)与英文长短句自然语法一致原则。
public enum HushLocaleFormatter: Sendable {
    /// 【业务意图】：按目标 `Locale` 格式化总秒数为人类自然语言时长（例如 `"2 小时 15 分"` vs `"2h 15m"`，`"45 分钟"` vs `"45 min"`）。
    /// 【边界条件】：输入负值自动钳位为 `0`；严格处理英/中单复数及紧凑可读性。
    /// 【副作用】：纯字符串格式化，无副作用。
    public static func formatDuration(seconds: Int, locale: Locale) -> String {
        let clamped = max(0, seconds)
        let isEnglish = isEnglishLocale(locale)

        if clamped == 0 {
            return isEnglish ? "0 min" : "0 分钟"
        }
        if clamped < 60 {
            return isEnglish ? "\(clamped)s" : "\(clamped) 秒"
        }
        let totalMinutes = clamped / 60
        let hours = totalMinutes / 60
        let mins = totalMinutes % 60
        if hours > 0 {
            if mins == 0 {
                return isEnglish ? "\(hours) hr" : "\(hours) 小时"
            }
            return isEnglish ? "\(hours)h \(mins)m" : "\(hours) 小时 \(mins) 分"
        }
        return isEnglish ? "\(totalMinutes) min" : "\(totalMinutes) 分钟"
    }

    /// 【业务意图】：格式化正念或专注分钟数整读标签（含千分位本地化数值）。
    /// 【边界条件】：非负钳位；英文正确处理复数格式。
    /// 【副作用】：纯格式化。
    public static func formatMinutes(_ minutes: Int, locale: Locale) -> String {
        let safe = max(0, minutes)
        let num = formatInteger(safe, locale: locale)
        if isEnglishLocale(locale) {
            return safe == 1 ? "\(num) min" : "\(num) mins"
        }
        return "\(num) 分钟"
    }

    /// 【业务意图】：生成会话历史列表中的本地化日期分组抬头（今天 / 昨天 / 完整本地月日年）。
    /// 【边界条件】：通过显式注入 `now` 与 `calendar` 消除系统时区耦合。
    /// 【副作用】：纯日期格式计算。
    public static func formatDayGroupTitle(
        dayStart: Date,
        now: Date = Date(),
        calendar: Calendar = .current,
        locale: Locale
    ) -> String {
        let todayStart = calendar.startOfDay(for: now)
        let isEnglish = isEnglishLocale(locale)

        if dayStart == todayStart {
            return isEnglish ? "Today" : "今天"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: todayStart),
           dayStart == yesterday {
            return isEnglish ? "Yesterday" : "昨天"
        }

        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.setLocalizedDateFormatFromTemplate(isEnglish ? "yMMMd" : "yMMMd")
        return formatter.string(from: dayStart)
    }

    /// 【业务意图】：按 `Locale` 输出带千分位分隔符的数字读数（例如 `"1,280"`）。
    /// 【边界条件】：回退标准数字字符串防为空。
    /// 【副作用】：纯格式化。
    public static func formatInteger(_ value: Int, locale: Locale) -> String {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    /// 【业务意图】：按 `Locale` 规范输出归一化 `0.0...1.0` 比例对应的百分比字符串（例如 `"85%"`）。
    /// 【边界条件】：自动钳位到 `0% ~ 100%`。
    /// 【副作用】：纯格式化。
    public static func formatPercent(_ normalized: Double, locale: Locale) -> String {
        let clamped = min(max(normalized.isFinite ? normalized : 0.0, 0.0), 1.0)
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .percent
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: clamped)) ?? "\(Int((clamped * 100).rounded()))%"
    }

    private static func isEnglishLocale(_ locale: Locale) -> Bool {
        locale.identifier.lowercased().hasPrefix("en")
    }
}
