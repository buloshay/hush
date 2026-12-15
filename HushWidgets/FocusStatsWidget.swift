import SwiftUI
import WidgetKit

/// 【职责说明】：专注统计桌面小组件的时间线条目模型。
/// 【设计模式】：WidgetKit TimelineEntry。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct FocusStatsEntry: TimelineEntry {
    /// 条目展示时间戳
    public let date: Date
    /// 共享专注统计汇总数据
    public let stats: SharedFocusStatsSummary
    /// 主 App 当前激活的主题标识
    public let activeThemeID: String

    /// 【业务意图】：构建专注统计小组件条目。
    /// 【边界条件】：支持任意非负统计快照。
    /// 【副作用】：纯值构造。
    public init(
        date: Date,
        stats: SharedFocusStatsSummary,
        activeThemeID: String = "nocturnal_atelier"
    ) {
        self.date = date
        self.stats = stats
        self.activeThemeID = activeThemeID
    }
}

/// 【职责说明】：专注统计小组件时间线供应器，读取 App Group 中主应用同步的今日专注、Streak 与常用声景。
/// 【设计模式】：适配器模式（TimelineProvider）。
/// 【设计原则】：遵循单一职责原则(SRP)与安全默认值原则。
public struct FocusStatsProvider: TimelineProvider {
    /// 【业务意图】：初始化专注统计时间线供应器。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：无副作用。
    public init() {}

    public func placeholder(in context: Context) -> FocusStatsEntry {
        FocusStatsEntry(
            date: Date(),
            stats: SharedWidgetSnapshot.placeholder.focusStats,
            activeThemeID: SharedWidgetSnapshot.placeholder.activeThemeID
        )
    }

    public func getSnapshot(in context: Context, completion: @escaping (FocusStatsEntry) -> Void) {
        let snap = AppGroupSharedStore.shared.loadSnapshot()
        let stats = snap?.focusStats ?? SharedWidgetSnapshot.placeholder.focusStats
        let themeID = snap?.activeThemeID ?? "nocturnal_atelier"
        completion(FocusStatsEntry(date: Date(), stats: stats, activeThemeID: themeID))
    }

    public func getTimeline(in context: Context, completion: @escaping (Timeline<FocusStatsEntry>) -> Void) {
        let now = Date()
        let snap = AppGroupSharedStore.shared.loadSnapshot()
        let stats = snap?.focusStats ?? .empty
        let themeID = snap?.activeThemeID ?? "nocturnal_atelier"
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1_800)
        completion(Timeline(entries: [FocusStatsEntry(date: now, stats: stats, activeThemeID: themeID)], policy: .after(nextRefresh)))
    }
}

/// 【职责说明】：延续四套多主题设计语言的专注统计小组件视图，支持 Small（今日专注 + Streak）与 Medium（全维指标 + 快捷开跑）。
/// 【设计模式】：纯声明式 Widget 视图（Widget Presentation View）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct FocusStatsWidgetView: View {
    @Environment(\.widgetFamily) private var family

    private let entry: FocusStatsEntry

    /// 【业务意图】：装配专注统计小组件视图。
    /// 【边界条件】：无数据时整洁显示 0 分钟与引导文案。
    /// 【副作用】：纯声明式渲染。
    public init(entry: FocusStatsEntry) {
        self.entry = entry
    }

    public var body: some View {
        let palette = HushWidgetThemePalette.palette(forThemeID: entry.activeThemeID)

        Group {
            switch family {
            case .systemMedium:
                mediumView(palette: palette)
            default:
                smallView(palette: palette)
            }
        }
        .environment(\.colorScheme, palette.isLight ? .light : .dark)
        .containerBackground(for: .widget) {
            ZStack(alignment: .bottomTrailing) {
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
                        palette.accentMist.opacity(palette.isLight ? 0.12 : 0.14),
                        Color.clear
                    ],
                    center: .bottomTrailing,
                    startRadius: 4,
                    endRadius: 150
                )
            }
        }
    }

    /// 【业务意图】：渲染 Small 尺寸今日专注时长与连续天数徽章，点击跳转「我的」统计中心。
    /// 【边界条件】：固定绑定 `hush://profile`。
    /// 【副作用】：绑定 `.widgetURL`。
    private func smallView(palette: HushWidgetThemePalette) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("FOCUS")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.accentMist)
                    .tracking(1.4)
                Spacer()
                HStack(spacing: 3) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 10))
                    Text("\(entry.stats.currentStreakDays)d")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                }
                .foregroundStyle(palette.accentAmber)
            }

            Spacer()

            Text("\(entry.stats.todayFocusMinutes)m")
                .font(.system(size: 32, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.textPrimary)

            Text("今日专注 · 常听「\(entry.stats.topSoundscapeName)」")
                .font(.system(size: 10))
                .foregroundStyle(palette.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(HushDeepLink.profile.url)
    }

    /// 【业务意图】：渲染 Medium 尺寸专注统计全景面板，左展示今日/连胜/常用声景，右提供直达「专注计时」入口按钮。
    /// 【边界条件】：主卡跳转统计中心，右侧 CTA 按钮跳转专注模式。
    /// 【副作用】：使用 `Link` 进行局部深度跳转。
    private func mediumView(palette: HushWidgetThemePalette) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text("HUSH · 专注档案")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.accentMist)
                    .tracking(1.4)

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(entry.stats.todayFocusMinutes)")
                        .font(.system(size: 34, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.textPrimary)
                    Text("分钟 · 今日")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.textSecondary)
                }

                Spacer()

                HStack(spacing: 10) {
                    statPill(label: "连胜", value: "\(entry.stats.currentStreakDays) 天", color: palette.accentAmber, palette: palette)
                    statPill(label: "完成", value: "\(entry.stats.totalCompletedFocusCount) 次", color: palette.accentMist, palette: palette)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("常用声景")
                        .font(.system(size: 10))
                        .foregroundStyle(palette.textMuted)
                    Text(entry.stats.topSoundscapeName)
                        .font(.system(size: 13, weight: .semibold, design: .serif))
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(1)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(palette.surfaceRecessed)
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        }
                }

                Link(destination: HushDeepLink.focus.url) {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text("开启专注")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(palette.onAccentText)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 36)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(palette.accentAmber)
                    )
                }
            }
            .frame(width: 124)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(HushDeepLink.profile.url)
    }

    /// 【业务意图】：构建微型凹槽统计药丸标签。
    /// 【边界条件】：短文本单行截断。
    /// 【副作用】：纯视图拼装。
    private func statPill(label: String, value: String, color: Color, palette: HushWidgetThemePalette) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(palette.textMuted)
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(color)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background {
            Capsule(style: .continuous)
                .fill(palette.surfaceRecessed)
        }
    }
}

/// 【职责说明】：注册到桌面小组件画廊的「专注统计」Widget 入口定义。
/// 【设计模式】：WidgetKit 配置描述器（Widget Configuration）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct FocusStatsWidget: Widget {
    public let kind: String = "com.hush.soundscape.widget.stats"

    /// 【业务意图】：初始化专注统计小组件配置。
    /// 【边界条件】：支持 Small 与 Medium 尺寸。
    /// 【副作用】：无副作用。
    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: FocusStatsProvider()) { entry in
            FocusStatsWidgetView(entry: entry)
        }
        .configurationDisplayName("专注统计")
        .description("实时掌握今日专注时长、连续专注天数与最常陪伴声景。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
