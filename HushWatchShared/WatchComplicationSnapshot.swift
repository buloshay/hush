import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// 【职责说明】：定义 watchOS 表盘复杂功能、桌面 Widget 与 HushWatch 主应用之间的强类型 Deep Link 路由协议。
/// 【设计模式】：路由值枚举（Watch Deep Link Route ADT）。
/// 【设计原则】：遵循单一职责原则(SRP)与纯函数双向编解码可测性原则。
public enum WatchDeepLinkRoute: String, CaseIterable, Codable, Equatable, Sendable {
    /// 声景速播页
    case soundscapes
    /// 专注计时页
    case focus
    /// 伴眠定时页
    case sleep
    /// 呼吸引导教练页
    case breathing
    /// 今日概览与统计页
    case today

    /// 手表应用专属 URL Scheme
    public static let urlScheme = "hushwatch"

    /// 【业务意图】：生成 `hushwatch://<route>` 链接供 Widget `widgetURL` 绑定点击跳转。
    /// 【边界条件】：确保全部枚举分支生成非空合法 URL。
    /// 【副作用】：纯计算，无副作用。
    public var url: URL {
        URL(string: "\(Self.urlScheme)://\(rawValue)")!
    }

    /// 【业务意图】：解析外部复杂功能传入的 `hushwatch://` Deep Link，精确还原目标页面路由。
    /// 【边界条件】：非本应用 Scheme 或未知路由名安全返回 `nil`。
    /// 【副作用】：纯解析函数，无副作用。
    public static func parse(_ url: URL) -> WatchDeepLinkRoute? {
        guard url.scheme?.lowercased() == urlScheme,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let host = components.host?.lowercased() else {
            return nil
        }
        return WatchDeepLinkRoute(rawValue: host)
    }
}

/// 【职责说明】：供 watchOS 表盘复杂功能（Circular / Rectangular / Corner / Inline）与 Widget 读取的轻量化只读快照。
/// 【设计模式】：数据传输值对象（Watch Complication Snapshot DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与最小依赖原则（不引入音频引擎或持久化实体）。
public struct WatchComplicationSnapshot: Codable, Equatable, Sendable {
    /// 快照最后刷新时间
    public let updatedAt: Date
    /// 今日专注累计分钟数
    public let todayFocusMinutes: Int
    /// 每日专注目标分钟数
    public let dailyGoalMinutes: Int
    /// 当前连续专注天数（Streak）
    public let currentStreakDays: Int
    /// 当前活跃或默认声景中文名称
    public let activeSoundscapeName: String
    /// 当前是否正在播放声音（腕上本机或远端联动）
    public let isAudioPlaying: Bool
    /// 当前计时状态
    public let activeTimerPhase: WatchTimerPhase
    /// 若倒计时正在进行，预计结束时刻（供 WidgetKit `Text(timerInterval:)` 零刷新走表）
    public let activeTimerEndDate: Date?
    /// 最近 7 天每日专注分钟柱状数组（左旧右新）
    public let weeklyMinutes: [Int]
    /// 当前主题 ID
    public let activeThemeID: String
    /// 当前偏好英文环境标记（控制复杂功能极简双语适配）
    public let preferredLanguageCode: String?

    /// WidgetKit 画廊预览及冷启动尚未写入时的占位快照
    public static let placeholder = WatchComplicationSnapshot(
        updatedAt: Date(timeIntervalSince1970: 1_730_000_000),
        todayFocusMinutes: 35,
        dailyGoalMinutes: 60,
        currentStreakDays: 7,
        activeSoundscapeName: "深林雨夜",
        isAudioPlaying: false,
        activeTimerPhase: .idle,
        activeTimerEndDate: nil,
        weeklyMinutes: [20, 45, 30, 50, 25, 60, 35],
        activeThemeID: "nocturnal_atelier",
        preferredLanguageCode: nil
    )

    /// 【业务意图】：计算今日目标完成度（0.0 ~ 1.0），供表盘环形与角落 Gauge 绘制。
    /// 【边界条件】：上限钳位为 1.0。
    /// 【副作用】：纯计算。
    public var goalProgress: Double {
        guard dailyGoalMinutes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(todayFocusMinutes) / Double(dailyGoalMinutes)))
    }

    /// 【业务意图】：构造表盘复杂功能快照并执行防错数值钳位。
    /// 【边界条件】：所有数值非负，七日数组自动对齐为 7 项。
    /// 【副作用】：纯值构造。
    public init(
        updatedAt: Date = Date(),
        todayFocusMinutes: Int,
        dailyGoalMinutes: Int = 60,
        currentStreakDays: Int,
        activeSoundscapeName: String,
        isAudioPlaying: Bool,
        activeTimerPhase: WatchTimerPhase = .idle,
        activeTimerEndDate: Date? = nil,
        weeklyMinutes: [Int] = Array(repeating: 0, count: 7),
        activeThemeID: String = "nocturnal_atelier",
        preferredLanguageCode: String? = nil
    ) {
        self.updatedAt = updatedAt
        self.todayFocusMinutes = max(0, todayFocusMinutes)
        self.dailyGoalMinutes = max(15, dailyGoalMinutes)
        self.currentStreakDays = max(0, currentStreakDays)
        let trimmed = activeSoundscapeName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.activeSoundscapeName = trimmed.isEmpty ? "深林雨夜" : trimmed
        self.isAudioPlaying = isAudioPlaying
        self.activeTimerPhase = activeTimerPhase
        self.activeTimerEndDate = activeTimerEndDate
        let tail = Array(weeklyMinutes.suffix(7)).map { max(0, $0) }
        if tail.count < 7 {
            self.weeklyMinutes = Array(repeating: 0, count: 7 - tail.count) + tail
        } else {
            self.weeklyMinutes = tail
        }
        self.activeThemeID = activeThemeID
        self.preferredLanguageCode = preferredLanguageCode
    }
}

/// 【职责说明】：watchOS 主应用与表盘小组件扩展之间基于 App Groups 共享容器的读写存储封装。
/// 【设计模式】：仓储适配器（Shared Group Snapshot Store）。
/// 【设计原则】：遵循单一职责原则(SRP)与可测试性原则（支持注入隔离 `UserDefaults`）。
public final class WatchComplicationSharedStore: @unchecked Sendable {
    /// watch 侧生产环境共享实例
    public static let shared = WatchComplicationSharedStore()

    /// 跨设备及扩展统一的 App Group 容器标识符
    public static let appGroupIdentifier = "group.com.hush.soundscape"

    private let userDefaults: UserDefaults
    private let snapshotKey: String
    private let lock = NSLock()

    /// 【业务意图】：初始化表盘复杂功能快照读写仓储；优先挂载 App Groups 容器并在沙盒测试时平滑回落。
    /// 【边界条件】：允许显式传入隔离 `UserDefaults` 进行单测。
    /// 【副作用】：关联共享 `UserDefaults` 域。
    public init(
        userDefaults: UserDefaults? = nil,
        snapshotKey: String = "com.hush.watch.complicationSnapshot.v1"
    ) {
        if let userDefaults {
            self.userDefaults = userDefaults
        } else {
            self.userDefaults = UserDefaults(suiteName: Self.appGroupIdentifier) ?? .standard
        }
        self.snapshotKey = snapshotKey
    }

    /// 【业务意图】：保存最新表盘快照，并可选择立即向 WidgetKit 请求刷新全部 watchOS 复杂功能时间线。
    /// 【边界条件】：线程安全覆盖写入。
    /// 【副作用】：写入 `UserDefaults` 并在 `reloadTimelines == true` 时刷新 WidgetKit。
    public func saveSnapshot(_ snapshot: WatchComplicationSnapshot, reloadTimelines: Bool = true) {
        lock.lock()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(snapshot) {
            userDefaults.set(data, forKey: snapshotKey)
        }
        lock.unlock()

        if reloadTimelines {
            #if canImport(WidgetKit)
            WidgetCenter.shared.reloadAllTimelines()
            #endif
        }
    }

    /// 【业务意图】：读取最近一次写入的表盘快照，用于渲染小组件或单测断言。
    /// 【边界条件】：尚未写入或反序列化失败时返回 `nil`。
    /// 【副作用】：纯读操作。
    public func loadSnapshot() -> WatchComplicationSnapshot? {
        lock.lock()
        let data = userDefaults.data(forKey: snapshotKey)
        lock.unlock()
        guard let data else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(WatchComplicationSnapshot.self, from: data)
    }
}
