import SwiftUI
import WidgetKit

/// 【职责说明】：watchOS 专注统计表盘复杂功能（WidgetKit Complications）的时间线条目模型，承载共享快照数据。
/// 【设计模式】：不可变时间线条目（TimelineEntry DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct HushWatchStatsEntry: TimelineEntry {
    public let date: Date
    public let snapshot: WatchComplicationSnapshot

    public init(date: Date, snapshot: WatchComplicationSnapshot) {
        self.date = date
        self.snapshot = snapshot
    }
}

/// 【职责说明】：watchOS 专注与连胜复杂功能数据提供者，直接从 App Groups 共享存储加载最新 `WatchComplicationSnapshot`。
/// 【设计模式】：TimelineProvider 适配器（Widget Data Provider）。
/// 【设计原则】：遵循单一职责原则(SRP)与零网络冷启动瞬显原则。
public struct HushWatchFocusStatsProvider: TimelineProvider {
    private let store: WatchComplicationSharedStore

    public init(store: WatchComplicationSharedStore = .shared) {
        self.store = store
    }

    public func placeholder(in context: Context) -> HushWatchStatsEntry {
        HushWatchStatsEntry(date: Date(), snapshot: .placeholder)
    }

    public func getSnapshot(in context: Context, completion: @escaping (HushWatchStatsEntry) -> Void) {
        let snap = context.isPreview ? .placeholder : (store.loadSnapshot() ?? .placeholder)
        completion(HushWatchStatsEntry(date: Date(), snapshot: snap))
    }

    public func getTimeline(in context: Context, completion: @escaping (Timeline<HushWatchStatsEntry>) -> Void) {
        let now = Date()
        let snap = store.loadSnapshot() ?? .placeholder
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 15, to: now) ?? now.addingTimeInterval(900)
        completion(Timeline(entries: [HushWatchStatsEntry(date: now, snapshot: snap)], policy: .after(nextRefresh)))
    }
}

/// 【职责说明】：多家族表盘复杂功能渲染视图，全面覆盖圆形（Circular）、矩形七日柱图（Rectangular）、角落弧形表盘（Corner）与单行文字（Inline）。
/// 【设计模式】：复合表盘视图（Complication Family View）。
/// 【设计原则】：遵循单一职责原则(SRP)与 watchOS `widgetAccentable` 着色适配原则。
public struct HushWatchFocusComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: HushWatchStatsEntry

    private var isEnglish: Bool {
        if let code = entry.snapshot.preferredLanguageCode?.lowercased() {
            if code == "en" { return true }
            if code == "zh-hans" { return false }
        }
        return Locale.preferredLanguages.first?.lowercased().hasPrefix("en") ?? false
    }

    public var body: some View {
        let snap = entry.snapshot
        let targetURL = snap.activeTimerPhase.isSessionActive
            ? WatchDeepLinkRoute.focus.url
            : WatchDeepLinkRoute.today.url

        Group {
            switch family {
            case .accessoryCircular:
                circularView(snap)
            case .accessoryRectangular:
                rectangularChartView(snap)
            case .accessoryCorner:
                cornerGaugeView(snap)
            case .accessoryInline:
                inlineView(snap)
            default:
                circularView(snap)
            }
        }
        .widgetURL(targetURL)
        .containerBackground(for: .widget) {
            Color(red: 0.05, green: 0.06, blue: 0.08)
        }
    }

    private func circularView(_ snap: WatchComplicationSnapshot) -> some View {
        Gauge(value: snap.goalProgress) {
            Image(systemName: snap.activeTimerPhase.isSessionActive ? "timer" : "flame.fill")
                .widgetAccentable()
        } currentValueLabel: {
            Text("\(snap.todayFocusMinutes)m")
                .font(.system(.caption2, design: .monospaced).weight(.bold))
        }
        .gaugeStyle(.accessoryCircular)
        .tint(Color(red: 0.945, green: 0.690, blue: 0.380))
    }

    private func rectangularChartView(_ snap: WatchComplicationSnapshot) -> some View {
        let maxBar = max(15, snap.weeklyMinutes.max() ?? 15)
        let streakTitle = isEnglish
            ? "\(snap.currentStreakDays)d Streak · \(snap.todayFocusMinutes)m"
            : "连续 \(snap.currentStreakDays) 天 · 今日 \(snap.todayFocusMinutes)m"

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: "flame.fill")
                    .font(.caption2)
                    .foregroundStyle(Color(red: 0.945, green: 0.690, blue: 0.380))
                    .widgetAccentable()
                Text(streakTitle)
                    .font(.system(.caption2, design: .rounded).weight(.semibold))
                    .lineLimit(1)
            }

            HStack(alignment: .bottom, spacing: 4) {
                ForEach(Array(snap.weeklyMinutes.enumerated()), id: \.offset) { idx, minutes in
                    let ratio = max(0.16, Double(minutes) / Double(maxBar))
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(idx == snap.weeklyMinutes.count - 1
                              ? Color(red: 0.945, green: 0.690, blue: 0.380)
                              : Color(red: 0.42, green: 0.77, blue: 0.74).opacity(0.65))
                        .frame(maxWidth: .infinity)
                        .frame(height: max(4, 24 * ratio))
                }
            }
            .frame(height: 24, alignment: .bottom)
        }
    }

    private func cornerGaugeView(_ snap: WatchComplicationSnapshot) -> some View {
        let cornerLabel = isEnglish
            ? "Focus \(snap.todayFocusMinutes)m"
            : "专注 \(snap.todayFocusMinutes)m"
        return Text("\(snap.currentStreakDays)d")
            .font(.system(.title3, design: .monospaced).weight(.bold))
            .widgetAccentable()
            .widgetLabel {
                Gauge(value: snap.goalProgress) {
                    Text(cornerLabel)
                } currentValueLabel: {
                    Text("\(snap.todayFocusMinutes)")
                } minimumValueLabel: {
                    Text("0")
                } maximumValueLabel: {
                    Text("\(snap.dailyGoalMinutes)")
                }
                .tint(Color(red: 0.945, green: 0.690, blue: 0.380))
            }
    }

    private func inlineView(_ snap: WatchComplicationSnapshot) -> some View {
        let label = isEnglish
            ? "Hush · \(snap.todayFocusMinutes)m · \(snap.currentStreakDays)d"
            : "声屿 · \(snap.todayFocusMinutes)分 · 连续\(snap.currentStreakDays)天"
        return Label(label, systemImage: "flame.fill")
    }
}

/// 【职责说明】：Hush · 声屿手表表盘专注统计与连胜复杂功能组件声明。
/// 【设计模式】：WidgetKit 配置体（StaticConfiguration）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct HushWatchFocusComplicationWidget: Widget {
    public let kind: String = "com.hush.watch.widget.focusStats"

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HushWatchFocusStatsProvider()) { entry in
            HushWatchFocusComplicationView(entry: entry)
        }
        .configurationDisplayName("Hush · 专注节律")
        .description("展示今日专注分钟、连续天数与七日声屿趋势。")
        .supportedFamilies([
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryCorner,
            .accessoryInline
        ])
    }
}
