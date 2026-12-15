import SwiftUI
import WidgetKit

/// 【职责说明】：「声景随机推荐」小组件的时间线条目模型，承载轮换挑中的建议声景及主题语言设置。
/// 【设计模式】：WidgetKit TimelineEntry。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct RandomSoundscapeEntry: TimelineEntry {
    public let date: Date
    public let recommended: SharedSoundscapeSummary
    public let snapshot: SharedWidgetSnapshot

    public init(date: Date, recommended: SharedSoundscapeSummary, snapshot: SharedWidgetSnapshot) {
        self.date = date
        self.recommended = recommended
        self.snapshot = snapshot
    }
}

/// 【职责说明】：「声景随机」小组件时间线供应器，在多套内置/自建声景间按 30 分钟粒度轮换生成未来 6 帧条目。
/// 【设计模式】：适配器模式（Rotating TimelineProvider）。
/// 【设计原则】：遵循单一职责原则(SRP)与四主题/双语兼容原则。
public struct RandomSoundscapeProvider: TimelineProvider {
    private let store: SharedDataStoring

    public init(store: SharedDataStoring = AppGroupSharedStore.shared) {
        self.store = store
    }

    public func placeholder(in context: Context) -> RandomSoundscapeEntry {
        let snap = SharedWidgetSnapshot.placeholder
        return RandomSoundscapeEntry(
            date: Date(),
            recommended: snap.recommendedSoundscape(forSlotIndex: 0),
            snapshot: snap
        )
    }

    public func getSnapshot(in context: Context, completion: @escaping (RandomSoundscapeEntry) -> Void) {
        let snap = context.isPreview ? .placeholder : (store.loadSnapshot() ?? .placeholder)
        completion(RandomSoundscapeEntry(
            date: Date(),
            recommended: snap.recommendedSoundscape(forSlotIndex: 1),
            snapshot: snap
        ))
    }

    public func getTimeline(in context: Context, completion: @escaping (Timeline<RandomSoundscapeEntry>) -> Void) {
        let now = Date()
        let snap = store.loadSnapshot() ?? .placeholder
        let calendar = Calendar.current
        let hourSeed = calendar.component(.hour, from: now)

        var entries: [RandomSoundscapeEntry] = []
        for slot in 0..<6 {
            let entryDate = calendar.date(byAdding: .minute, value: slot * 30, to: now)
                ?? now.addingTimeInterval(TimeInterval(slot * 1_800))
            let picked = snap.recommendedSoundscape(forSlotIndex: hourSeed + slot)
            entries.append(RandomSoundscapeEntry(date: entryDate, recommended: picked, snapshot: snap))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

/// 【职责说明】：主屏「声景随机」卡片视图（Small 单套推荐直播 / Medium 氛围预览 + 一键再摇随机声景）。
/// 【设计模式】：纯声明式 Widget 视图。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct RandomSoundscapeWidgetView: View {
    @Environment(\.widgetFamily) private var family
    private let entry: RandomSoundscapeEntry

    public init(entry: RandomSoundscapeEntry) {
        self.entry = entry
    }

    public var body: some View {
        let snap = entry.snapshot
        let palette = HushWidgetThemePalette.palette(forThemeID: snap.activeThemeID)
        let isEng = snap.isEnglishPreferred
        let item = entry.recommended

        Group {
            if family == .systemMedium {
                mediumView(item: item, palette: palette, isEng: isEng)
            } else {
                smallView(item: item, palette: palette, isEng: isEng)
            }
        }
        .environment(\.colorScheme, palette.isLight ? .light : .dark)
        .containerBackground(for: .widget) {
            ZStack {
                LinearGradient(
                    colors: [palette.surfacePrimary, palette.canvasDeep],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [palette.accentAmber.opacity(palette.isLight ? 0.14 : 0.22), .clear],
                    center: .bottomTrailing,
                    startRadius: 10,
                    endRadius: 145
                )
            }
        }
        .widgetURL(HushDeepLink.soundscape(id: item.id, autoPlay: true).url)
    }

    private func smallView(item: SharedSoundscapeSummary, palette: HushWidgetThemePalette, isEng: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "shuffle.circle.fill")
                    .font(.title3)
                    .foregroundStyle(palette.accentAmber)
                Spacer()
                if let symbol = item.layerSymbols.first {
                    Image(systemName: symbol)
                        .font(.caption)
                        .foregroundStyle(palette.accentMist)
                }
            }

            Spacer(minLength: 0)

            Text(isEng ? "SOUNDPICK" : "灵感声景")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(palette.accentMist)

            Text(item.name)
                .font(.system(.headline, design: .rounded).weight(.semibold))
                .foregroundStyle(palette.textPrimary)
                .lineLimit(1)

            Text(item.subtitle)
                .font(.system(.caption2, design: .rounded))
                .foregroundStyle(palette.textSecondary)
                .lineLimit(1)
        }
    }

    private func mediumView(item: SharedSoundscapeSummary, palette: HushWidgetThemePalette, isEng: Bool) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Label(isEng ? "TODAY'S SOUNDSCAPE" : "今日随机推荐声景", systemImage: "sparkles")
                    .font(.system(.caption2, design: .rounded).weight(.bold))
                    .foregroundStyle(palette.accentAmber)

                Text(item.name)
                    .font(.system(.title3, design: .rounded).weight(.semibold))
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(1)

                Text(item.subtitle)
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(palette.textSecondary)
                    .lineLimit(2)

                Spacer(minLength: 0)

                HStack(spacing: 6) {
                    ForEach(item.layerSymbols.prefix(3), id: \.self) { symbol in
                        Image(systemName: symbol)
                            .font(.caption2)
                            .foregroundStyle(palette.accentMist)
                            .padding(5)
                            .background(Circle().fill(palette.surfaceRecessed))
                    }
                }
            }

            Spacer(minLength: 4)

            VStack(spacing: 8) {
                Link(destination: HushDeepLink.soundscape(id: item.id, autoPlay: true).url) {
                    VStack(spacing: 4) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(palette.onAccentText)
                        Text(isEng ? "Play" : "一键播放")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(palette.onAccentText)
                    }
                    .frame(width: 72, height: 64)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(palette.accentAmber)
                    )
                }

                Link(destination: HushDeepLink.randomSoundscape(autoPlay: true).url) {
                    HStack(spacing: 4) {
                        Image(systemName: "shuffle")
                            .font(.system(size: 10, weight: .bold))
                        Text(isEng ? "Shuffle" : "换一组")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(palette.accentMist)
                    .frame(width: 72, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(palette.surfaceRecessed)
                    )
                }
            }
        }
    }
}

/// 【职责说明】：主屏「声景随机」推荐小组件声明体，每隔 30 分钟按当前声景库轮转灵感推荐并一键开播。
/// 【设计模式】：StaticConfiguration Widget。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct RandomSoundscapeWidget: Widget {
    public let kind: String = "com.hush.soundscape.widget.randomSoundscape"

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: RandomSoundscapeProvider()) { entry in
            RandomSoundscapeWidgetView(entry: entry)
        }
        .configurationDisplayName("Hush · 声景随机")
        .description("每隔半小时自动轮换推荐一套氛围声景，点击立即开启。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
