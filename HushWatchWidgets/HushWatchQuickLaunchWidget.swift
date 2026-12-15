import SwiftUI
import WidgetKit

/// 【职责说明】：watchOS 端「声景速启 / 呼吸引导」快捷组件条目模型，共享 `WatchComplicationSnapshot`。
/// 【设计模式】：TimelineEntry DTO。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct HushWatchQuickLaunchEntry: TimelineEntry {
    public let date: Date
    public let snapshot: WatchComplicationSnapshot

    public init(date: Date, snapshot: WatchComplicationSnapshot) {
        self.date = date
        self.snapshot = snapshot
    }
}

/// 【职责说明】：读取当前声景名及播控态，为表盘提供即点即入「声景速播」或「呼吸教练」的快捷入口。
/// 【设计模式】：TimelineProvider 适配器。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct HushWatchQuickLaunchProvider: TimelineProvider {
    private let store: WatchComplicationSharedStore

    public init(store: WatchComplicationSharedStore = .shared) {
        self.store = store
    }

    public func placeholder(in context: Context) -> HushWatchQuickLaunchEntry {
        HushWatchQuickLaunchEntry(date: Date(), snapshot: .placeholder)
    }

    public func getSnapshot(in context: Context, completion: @escaping (HushWatchQuickLaunchEntry) -> Void) {
        let snap = context.isPreview ? .placeholder : (store.loadSnapshot() ?? .placeholder)
        completion(HushWatchQuickLaunchEntry(date: Date(), snapshot: snap))
    }

    public func getTimeline(in context: Context, completion: @escaping (Timeline<HushWatchQuickLaunchEntry>) -> Void) {
        let now = Date()
        let snap = store.loadSnapshot() ?? .placeholder
        let next = Calendar.current.date(byAdding: .minute, value: 20, to: now) ?? now.addingTimeInterval(1200)
        completion(Timeline(entries: [HushWatchQuickLaunchEntry(date: now, snapshot: snap)], policy: .after(next)))
    }
}

/// 【职责说明】：支持 Circular / Rectangular / Corner 三种表盘家族的声景与呼吸双快捷入口渲染视图。
/// 【设计模式】：声明式多家族小组件视图。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct HushWatchQuickLaunchView: View {
    @Environment(\.widgetFamily) private var family
    let entry: HushWatchQuickLaunchEntry

    private var isEnglish: Bool {
        if let code = entry.snapshot.preferredLanguageCode?.lowercased() {
            if code == "en" { return true }
            if code == "zh-hans" { return false }
        }
        return Locale.preferredLanguages.first?.lowercased().hasPrefix("en") ?? false
    }

    public var body: some View {
        let snap = entry.snapshot

        Group {
            switch family {
            case .accessoryCircular:
                VStack(spacing: 2) {
                    Image(systemName: snap.isAudioPlaying ? "waveform" : "headphones")
                        .font(.title3)
                        .foregroundStyle(Color(red: 0.945, green: 0.690, blue: 0.380))
                        .widgetAccentable()
                    Text(isEnglish ? "Sound" : "声景")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                }
                .widgetURL(WatchDeepLinkRoute.soundscapes.url)

            case .accessoryCorner:
                Image(systemName: "wind")
                    .font(.title3)
                    .foregroundStyle(Color(red: 0.42, green: 0.77, blue: 0.74))
                    .widgetAccentable()
                    .widgetLabel {
                        Text(isEnglish ? "Breathe · Hush" : "呼吸调息 · Hush")
                    }
                    .widgetURL(WatchDeepLinkRoute.breathing.url)

            default:
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 4) {
                        Image(systemName: snap.isAudioPlaying ? "waveform.circle.fill" : "headphones.circle.fill")
                            .foregroundStyle(Color(red: 0.945, green: 0.690, blue: 0.380))
                            .widgetAccentable()
                        Text(snap.activeSoundscapeName)
                            .font(.system(.caption2, design: .rounded).weight(.semibold))
                            .lineLimit(1)
                    }
                    HStack(spacing: 6) {
                        Link(destination: WatchDeepLinkRoute.soundscapes.url) {
                            Label(isEnglish ? "Sounds" : "速播", systemImage: "play.fill")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Color.white.opacity(0.16)))
                        }
                        Link(destination: WatchDeepLinkRoute.breathing.url) {
                            Label(isEnglish ? "Breathe" : "呼吸", systemImage: "wind")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Color(red: 0.42, green: 0.77, blue: 0.74).opacity(0.28)))
                        }
                    }
                }
                .widgetURL(WatchDeepLinkRoute.soundscapes.url)
            }
        }
        .containerBackground(for: .widget) {
            Color(red: 0.05, green: 0.06, blue: 0.08)
        }
    }
}

/// 【职责说明】：Hush · 声屿第二款 watchOS 小组件，聚焦声景速播与腕上离线呼吸引导直达。
/// 【设计模式】：WidgetKit 配置体（StaticConfiguration）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct HushWatchQuickLaunchWidget: Widget {
    public let kind: String = "com.hush.watch.widget.quickLaunch"

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HushWatchQuickLaunchProvider()) { entry in
            HushWatchQuickLaunchView(entry: entry)
        }
        .configurationDisplayName("Hush · 声景与呼吸速启")
        .description("轻点一键进入腕上声景速播或离线呼吸引导。")
        .supportedFamilies([
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryCorner
        ])
    }
}
