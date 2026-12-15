import SwiftUI
import WidgetKit

/// 【职责说明】：「呼吸快捷」桌面主屏小组件条目模型。
/// 【设计模式】：WidgetKit TimelineEntry。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct BreathingQuickEntry: TimelineEntry {
    public let date: Date
    public let snapshot: SharedWidgetSnapshot

    public init(date: Date, snapshot: SharedWidgetSnapshot) {
        self.date = date
        self.snapshot = snapshot
    }
}

/// 【职责说明】：「呼吸快捷」时间线供应器，遵循主应用四主题与中英双语设置。
/// 【设计模式】：适配器模式（TimelineProvider）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct BreathingQuickProvider: TimelineProvider {
    private let store: SharedDataStoring

    public init(store: SharedDataStoring = AppGroupSharedStore.shared) {
        self.store = store
    }

    public func placeholder(in context: Context) -> BreathingQuickEntry {
        BreathingQuickEntry(date: Date(), snapshot: .placeholder)
    }

    public func getSnapshot(in context: Context, completion: @escaping (BreathingQuickEntry) -> Void) {
        let snap = context.isPreview ? .placeholder : (store.loadSnapshot() ?? .placeholder)
        completion(BreathingQuickEntry(date: Date(), snapshot: snap))
    }

    public func getTimeline(in context: Context, completion: @escaping (Timeline<BreathingQuickEntry>) -> Void) {
        let now = Date()
        let snap = store.loadSnapshot() ?? .placeholder
        let next = Calendar.current.date(byAdding: .hour, value: 1, to: now) ?? now.addingTimeInterval(3_600)
        completion(Timeline(entries: [BreathingQuickEntry(date: now, snapshot: snap)], policy: .after(next)))
    }
}

/// 【职责说明】：主屏「呼吸快捷」小组件视图（Small 单击直达 / Medium 三呼吸法按钮矩阵），延续四套主题呼吸光环语言。
/// 【设计模式】：纯声明式 Widget 视图。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct BreathingQuickWidgetView: View {
    @Environment(\.widgetFamily) private var family
    private let entry: BreathingQuickEntry

    public init(entry: BreathingQuickEntry) {
        self.entry = entry
    }

    public var body: some View {
        let snap = entry.snapshot
        let palette = HushWidgetThemePalette.palette(forThemeID: snap.activeThemeID)
        let isEng = snap.isEnglishPreferred

        Group {
            if family == .systemMedium {
                mediumView(palette: palette, isEng: isEng)
            } else {
                smallView(palette: palette, isEng: isEng)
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
                    colors: [palette.accentMist.opacity(palette.isLight ? 0.14 : 0.22), .clear],
                    center: .topTrailing,
                    startRadius: 8,
                    endRadius: 150
                )
            }
        }
        .widgetURL(HushDeepLink.breathing(technique: snap.preferredBreathingTechniqueRaw).url)
    }

    private func smallView(palette: HushWidgetThemePalette, isEng: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                ZStack {
                    Circle()
                        .stroke(palette.accentMist.opacity(0.32), lineWidth: 5)
                        .frame(width: 34, height: 34)
                    Circle()
                        .fill(palette.accentMist.opacity(0.24))
                        .frame(width: 20, height: 20)
                    Image(systemName: "wind")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(palette.accentMist)
                }
                Spacer()
                Text("4·4·4·4")
                    .font(.system(.caption2, design: .monospaced).weight(.semibold))
                    .foregroundStyle(palette.accentAmber)
            }

            Spacer(minLength: 0)

            Text(isEng ? "Breathe Now" : "即刻呼吸调息")
                .font(.system(.headline, design: .rounded).weight(.semibold))
                .foregroundStyle(palette.textPrimary)
                .lineLimit(1)

            Text(isEng ? "Box · 4-7-8 · Coherent" : "箱式 · 4-7-8 · 相干律动")
                .font(.system(.caption2, design: .rounded))
                .foregroundStyle(palette.textSecondary)
                .lineLimit(1)
        }
    }

    private func mediumView(palette: HushWidgetThemePalette, isEng: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(isEng ? "BREATHE · GUIDED" : "呼吸引导 · 直达入口", systemImage: "wind")
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .foregroundStyle(palette.accentMist)
                Spacer()
                Text(isEng ? "Tap to start" : "轻点即启")
                    .font(.system(.caption2, design: .rounded))
                    .foregroundStyle(palette.textMuted)
            }

            HStack(spacing: 8) {
                techniquePill(
                    title: isEng ? "Box" : "箱式稳心",
                    cadence: "4·4·4·4",
                    route: .breathing(technique: "box4444"),
                    palette: palette,
                    accent: palette.accentMist
                )
                techniquePill(
                    title: isEng ? "Relax" : "深松弛",
                    cadence: "4·7·8",
                    route: .breathing(technique: "relax478"),
                    palette: palette,
                    accent: palette.accentAmber
                )
                techniquePill(
                    title: isEng ? "Coherent" : "心率相干",
                    cadence: "5·5",
                    route: .breathing(technique: "coherent55"),
                    palette: palette,
                    accent: palette.accentMist
                )
            }
        }
    }

    private func techniquePill(
        title: String,
        cadence: String,
        route: HushDeepLink,
        palette: HushWidgetThemePalette,
        accent: Color
    ) -> some View {
        Link(destination: route.url) {
            VStack(alignment: .leading, spacing: 4) {
                Text(cadence)
                    .font(.system(.caption2, design: .monospaced).weight(.bold))
                    .foregroundStyle(accent)
                Spacer(minLength: 0)
                Text(title)
                    .font(.system(.caption, design: .rounded).weight(.semibold))
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(palette.surfaceRecessed)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
            )
        }
    }
}

/// 【职责说明】：主屏「呼吸快捷」小组件声明体，轻触可直达 Hush 呼吸引导页面。
/// 【设计模式】：StaticConfiguration Widget。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct BreathingQuickWidget: Widget {
    public let kind: String = "com.hush.soundscape.widget.breathingQuick"

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: BreathingQuickProvider()) { entry in
            BreathingQuickWidgetView(entry: entry)
        }
        .configurationDisplayName("Hush · 呼吸快捷")
        .description("轻点主屏直达箱式、4-7-8 或心率相干呼吸引导。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
