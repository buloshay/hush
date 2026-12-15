import SwiftUI
import WidgetKit

/// 【职责说明】：桌面声景快捷启动小组件的时间线条目模型。
/// 【设计模式】：WidgetKit TimelineEntry。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct SoundscapeQuickEntry: TimelineEntry {
    /// 条目展示时间戳
    public let date: Date
    /// 来自 App Groups 共享容器的快照
    public let snapshot: SharedWidgetSnapshot

    /// 【业务意图】：构建声景快捷小组件时间线条目。
    /// 【边界条件】：支持任意日期与快照。
    /// 【副作用】：纯值构造。
    public init(date: Date, snapshot: SharedWidgetSnapshot) {
        self.date = date
        self.snapshot = snapshot
    }
}

/// 【职责说明】：声景快捷小组件的时间线供应器，直接从 App Group 容器读取主应用最新同步的预设与收藏声景。
/// 【设计模式】：适配器模式（TimelineProvider）。
/// 【设计原则】：遵循单一职责原则(SRP)与静态兜底容错原则。
public struct SoundscapeQuickProvider: TimelineProvider {
    /// 【业务意图】：初始化声景时间线供应器。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：无副作用。
    public init() {}

    public func placeholder(in context: Context) -> SoundscapeQuickEntry {
        SoundscapeQuickEntry(date: Date(), snapshot: .placeholder)
    }

    public func getSnapshot(in context: Context, completion: @escaping (SoundscapeQuickEntry) -> Void) {
        let snapshot = AppGroupSharedStore.shared.loadSnapshot() ?? .placeholder
        completion(SoundscapeQuickEntry(date: Date(), snapshot: snapshot))
    }

    public func getTimeline(in context: Context, completion: @escaping (Timeline<SoundscapeQuickEntry>) -> Void) {
        let now = Date()
        let snapshot = AppGroupSharedStore.shared.loadSnapshot() ?? .placeholder
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1_800)
        let entry = SoundscapeQuickEntry(date: now, snapshot: snapshot)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }
}

/// 【职责说明】：延续「夜幕声屿」设计语言的声景快捷小组件视图，支持 Small 单景直达与 Medium 多景一键切换。
/// 【设计模式】：纯声明式 Widget 视图（Widget Presentation View）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct SoundscapeQuickWidgetView: View {
    @Environment(\.widgetFamily) private var family

    private let entry: SoundscapeQuickEntry

    /// 【业务意图】：构建声景快捷小组件渲染视图。
    /// 【边界条件】：无数据时安全回退至占位精选预设。
    /// 【副作用】：纯声明式渲染。
    public init(entry: SoundscapeQuickEntry) {
        self.entry = entry
    }

    public var body: some View {
        let featured = entry.snapshot.featuredSoundscapes.isEmpty
            ? SharedWidgetSnapshot.placeholder.featuredSoundscapes
            : entry.snapshot.featuredSoundscapes
        let palette = HushWidgetThemePalette.palette(forThemeID: entry.snapshot.activeThemeID)

        Group {
            switch family {
            case .systemMedium:
                mediumView(featured: featured, palette: palette)
            default:
                smallView(primary: featured.first, palette: palette)
            }
        }
        .environment(\.colorScheme, palette.isLight ? .light : .dark)
        .containerBackground(for: .widget) {
            ZStack(alignment: .topLeading) {
                LinearGradient(
                    colors: [
                        palette.surfacePrimary,
                        palette.canvasDeep
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [
                        palette.accentAmber.opacity(palette.isLight ? 0.14 : 0.16),
                        Color.clear
                    ],
                    center: .topLeading,
                    startRadius: 4,
                    endRadius: 150
                )
            }
        }
    }

    /// 【业务意图】：渲染 Small 尺寸单景快速启动卡，点击整卡直达主应用对应声景播放。
    /// 【边界条件】：缺失首选声景时引导进入专注工作室。
    /// 【副作用】：绑定 `.widgetURL`。
    private func smallView(primary: SharedSoundscapeSummary?, palette: HushWidgetThemePalette) -> some View {
        let targetURL = primary.map { HushDeepLink.soundscape(id: $0.id, autoPlay: true).url }
            ?? HushDeepLink.focus.url

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("ATELIER")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.accentMist)
                    .tracking(1.4)
                Spacer()
                Circle()
                    .fill(entry.snapshot.isAudioPlaying ? palette.accentAmber : palette.textMuted)
                    .frame(width: 7, height: 7)
            }

            Spacer()

            if let primary {
                HStack(spacing: 6) {
                    ForEach(primary.layerSymbols, id: \.self) { symbol in
                        Image(systemName: symbol)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.accentAmber)
                    }
                }
                Text(primary.name)
                    .font(.system(size: 18, weight: .semibold, design: .serif))
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(1)
                Text("点按即刻聆听")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(targetURL)
    }

    /// 【业务意图】：渲染 Medium 尺寸 2~3 张收藏/精选声景快捷卡片，各自绑定独立 `Link` 直达对应声景。
    /// 【边界条件】：最多横排展示 3 个卡片防止文字截断。
    /// 【副作用】：无副作用。
    private func mediumView(featured: [SharedSoundscapeSummary], palette: HushWidgetThemePalette) -> some View {
        let displayItems = Array(featured.prefix(3))
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("HUSH · 声景捷径")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.accentMist)
                    .tracking(1.4)
                Spacer()
                Text(entry.snapshot.isAudioPlaying ? "正在合成 · \(entry.snapshot.activeSoundscapeName)" : "轻触一键开启")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(entry.snapshot.isAudioPlaying ? palette.accentAmber : palette.textSecondary)
                    .lineLimit(1)
            }

            HStack(spacing: 8) {
                ForEach(displayItems) { item in
                    let isActive = entry.snapshot.activeSoundscapeID == item.id && entry.snapshot.isAudioPlaying
                    Link(destination: HushDeepLink.soundscape(id: item.id, autoPlay: true).url) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Image(systemName: item.layerSymbols.first ?? "waveform")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(isActive ? palette.onAccentText : palette.accentAmber)
                                Spacer()
                                if item.isFavorite {
                                    Image(systemName: "star.fill")
                                        .font(.system(size: 9))
                                        .foregroundStyle(isActive ? palette.onAccentText : palette.accentAmber)
                                }
                            }

                            Spacer()

                            Text(item.name)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(isActive ? palette.onAccentText : palette.textPrimary)
                                .lineLimit(1)

                            Text("\(item.layerCount) 轨声层")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(isActive ? palette.onAccentText.opacity(0.82) : palette.textMuted)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .background {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(isActive ? palette.accentAmber : palette.surfaceRecessed)
                                .overlay {
                                    if !isActive {
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                                    }
                                }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// 【职责说明】：注册到桌面小组件画廊的「声景快捷」Widget 入口定义。
/// 【设计模式】：WidgetKit 配置描述器（Widget Configuration）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct SoundscapeQuickWidget: Widget {
    public let kind: String = "com.hush.soundscape.widget.quick"

    /// 【业务意图】：初始化声景快捷小组件配置。
    /// 【边界条件】：支持 Small 与 Medium 尺寸。
    /// 【副作用】：无副作用。
    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SoundscapeQuickProvider()) { entry in
            SoundscapeQuickWidgetView(entry: entry)
        }
        .configurationDisplayName("声景工作室捷径")
        .description("在主屏幕一眼查看精选与收藏声景，点按直达播放。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
