import SwiftUI
import WidgetKit

/// 【职责说明】：iOS 17+ 锁屏小组件（Lock Screen Accessory Family）的时间线条目模型，携带当日专注、连续天数与常用声景快照。
/// 【设计模式】：WidgetKit TimelineEntry。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct HushLockScreenEntry: TimelineEntry {
    public let date: Date
    public let snapshot: SharedWidgetSnapshot

    public init(date: Date, snapshot: SharedWidgetSnapshot) {
        self.date = date
        self.snapshot = snapshot
    }
}

/// 【职责说明】：锁屏小组件时间线供应器，实时消费主应用同步至 App Groups 的 `SharedWidgetSnapshot`。
/// 【设计模式】：适配器模式（TimelineProvider）。
/// 【设计原则】：遵循单一职责原则(SRP)与零网络即读原则。
public struct HushLockScreenProvider: TimelineProvider {
    private let store: SharedDataStoring

    public init(store: SharedDataStoring = AppGroupSharedStore.shared) {
        self.store = store
    }

    public func placeholder(in context: Context) -> HushLockScreenEntry {
        HushLockScreenEntry(date: Date(), snapshot: .placeholder)
    }

    public func getSnapshot(in context: Context, completion: @escaping (HushLockScreenEntry) -> Void) {
        let snap = context.isPreview ? .placeholder : (store.loadSnapshot() ?? .placeholder)
        completion(HushLockScreenEntry(date: Date(), snapshot: snap))
    }

    public func getTimeline(in context: Context, completion: @escaping (Timeline<HushLockScreenEntry>) -> Void) {
        let now = Date()
        let snap = store.loadSnapshot() ?? .placeholder
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 20, to: now) ?? now.addingTimeInterval(1_200)
        completion(Timeline(entries: [HushLockScreenEntry(date: now, snapshot: snap)], policy: .after(nextRefresh)))
    }
}

/// 【职责说明】：支持 `.accessoryCircular`（专注仪表 + Streak）、`.accessoryRectangular`（今日时长 + Streak + 常用声景速启）与 `.accessoryInline`（锁屏顶栏微摘要）的锁屏视图。
/// 【设计模式】：多家族自适应 Widget 视图（Accessory Family View）。
/// 【设计原则】：遵循单一职责原则(SRP)与四主题/中英双语统一适配原则。
public struct HushLockScreenWidgetView: View {
    @Environment(\.widgetFamily) private var family
    private let entry: HushLockScreenEntry

    public init(entry: HushLockScreenEntry) {
        self.entry = entry
    }

    public var body: some View {
        let snap = entry.snapshot
        let palette = HushWidgetThemePalette.palette(forThemeID: snap.activeThemeID)
        let isEng = snap.isEnglishPreferred
        let favoriteSoundscape = snap.featuredSoundscapes.first
        let targetURL = favoriteSoundscape.map { HushDeepLink.soundscape(id: $0.id, autoPlay: true).url }
            ?? HushDeepLink.focus.url

        Group {
            switch family {
            case .accessoryCircular:
                circularView(snap: snap, palette: palette, isEng: isEng)
                    .widgetURL(HushDeepLink.focus.url)

            case .accessoryRectangular:
                rectangularView(snap: snap, palette: palette, isEng: isEng, favoriteName: favoriteSoundscape?.name ?? snap.activeSoundscapeName)
                    .widgetURL(targetURL)

            case .accessoryInline:
                inlineView(snap: snap, isEng: isEng)
                    .widgetURL(HushDeepLink.stats.url)

            default:
                circularView(snap: snap, palette: palette, isEng: isEng)
                    .widgetURL(HushDeepLink.focus.url)
            }
        }
        .containerBackground(for: .widget) {
            Color.clear
        }
    }

    private func circularView(snap: SharedWidgetSnapshot, palette: HushWidgetThemePalette, isEng: Bool) -> some View {
        Gauge(value: snap.dailyGoalProgress) {
            Image(systemName: snap.focusStats.currentStreakDays > 0 ? "flame.fill" : "timer")
                .widgetAccentable()
        } currentValueLabel: {
            Text("\(snap.focusStats.todayFocusMinutes)m")
                .font(.system(.caption2, design: .monospaced).weight(.bold))
        }
        .gaugeStyle(.accessoryCircular)
        .tint(palette.accentAmber)
        .accessibilityLabel(isEng ? "Today's focus \(snap.focusStats.todayFocusMinutes) minutes" : "今日专注 \(snap.focusStats.todayFocusMinutes) 分钟")
    }

    private func rectangularView(
        snap: SharedWidgetSnapshot,
        palette: HushWidgetThemePalette,
        isEng: Bool,
        favoriteName: String
    ) -> some View {
        let focusText = isEng
            ? "Focus \(snap.focusStats.todayFocusMinutes)m"
            : "今日专注 \(snap.focusStats.todayFocusMinutes) 分"
        let streakText = isEng
            ? "\(snap.focusStats.currentStreakDays)d Streak"
            : "连续 \(snap.focusStats.currentStreakDays) 天"

        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: "flame.fill")
                    .font(.caption2.bold())
                    .widgetAccentable()
                Text("\(focusText) · \(streakText)")
                    .font(.system(.caption, design: .rounded).weight(.semibold))
                    .lineLimit(1)
            }

            HStack(spacing: 5) {
                Image(systemName: snap.isAudioPlaying ? "waveform" : "play.circle.fill")
                    .font(.caption2)
                Text(isEng ? "Quick Start: \(favoriteName)" : "一键声景：\(favoriteName)")
                    .font(.system(.caption2, design: .rounded))
                    .lineLimit(1)
            }
            .foregroundStyle(.secondary)

            ProgressView(value: snap.dailyGoalProgress)
                .tint(palette.accentAmber)
        }
    }

    private func inlineView(snap: SharedWidgetSnapshot, isEng: Bool) -> some View {
        let text = isEng
            ? "Hush · \(snap.focusStats.todayFocusMinutes)m · \(snap.focusStats.currentStreakDays)d"
            : "声屿 · \(snap.focusStats.todayFocusMinutes)分 · 连续\(snap.focusStats.currentStreakDays)天"
        return Label(text, systemImage: "flame.fill")
    }
}

/// 【职责说明】：Hush · 声屿锁屏组件声明体，覆盖圆形、矩形与单行文本三种锁屏展位。
/// 【设计模式】：StaticConfiguration Widget。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct HushLockScreenWidget: Widget {
    public let kind: String = "com.hush.soundscape.widget.lockScreen"

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HushLockScreenProvider()) { entry in
            HushLockScreenWidgetView(entry: entry)
        }
        .configurationDisplayName("Hush · 锁屏专注仪")
        .description("锁屏直览今日专注分钟、连胜天火，轻点一键开启常用声景。")
        .supportedFamilies([
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ])
    }
}
