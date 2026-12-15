import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// 【职责说明】：专注计时与睡眠陪伴双模式的 ActivityKit 实时活动与灵动岛全形态（Lock Screen / Expanded / Compact / Minimal）布局。
/// 【设计模式】：声明式系统扩展配置（ActivityConfiguration）。
/// 【设计原则】：遵循单一职责原则(SRP)与最小负载原则，交互按钮直接通过 `LiveActivityIntent` 驱动主引擎。
public struct HushSessionLiveActivity: Widget {
    /// 【业务意图】：初始化实时活动小组件配置。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：无副作用。
    public init() {}

    public var body: some WidgetConfiguration {
        ActivityConfiguration(for: HushSessionActivityAttributes.self) { context in
            let palette = activeThemePalette()
            lockScreenBanner(context: context, palette: palette)
                .activityBackgroundTint(palette.canvasDeep)
                .activitySystemActionForegroundColor(palette.accentAmber)
        } dynamicIsland: { context in
            let palette = activeThemePalette()
            let accent = context.attributes.isSleepMode
                ? palette.accentMist
                : palette.accentAmber
            let symbol = context.attributes.isSleepMode ? "moon.stars.fill" : "scope"

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        Image(systemName: symbol)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(context.state.phaseLabel)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(accent)
                            Text(context.state.soundscapeName)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(palette.textPrimary)
                                .lineLimit(1)
                        }
                    }
                }

                DynamicIslandExpandedRegion(.trailing) {
                    countdownLabel(context: context, fontSize: 22, color: palette.textPrimary)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        progressBar(progress: context.state.progress, color: accent, trackColor: palette.surfaceRecessed)

                        HStack(spacing: 8) {
                            if !context.attributes.isSleepMode && !context.state.isCompleted {
                                Button(intent: ToggleHushSessionPauseIntent()) {
                                    HStack(spacing: 5) {
                                        Image(systemName: context.state.isPaused ? "play.fill" : "pause.fill")
                                            .font(.system(size: 11, weight: .bold))
                                        Text(context.state.isPaused ? "继续" : "暂停")
                                            .font(.system(size: 12, weight: .semibold))
                                    }
                                    .foregroundStyle(palette.onAccentText)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(Capsule(style: .continuous).fill(accent))
                                }
                                .buttonStyle(.plain)
                            }

                            if !context.state.isCompleted {
                                Button(intent: StopHushSessionIntent()) {
                                    HStack(spacing: 5) {
                                        Image(systemName: "stop.fill")
                                            .font(.system(size: 11, weight: .bold))
                                        Text("结束")
                                            .font(.system(size: 12, weight: .semibold))
                                    }
                                    .foregroundStyle(palette.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(palette.surfacePrimary)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.top, 4)
                }
            } compactLeading: {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(context.state.isPaused ? palette.textSecondary : accent)
            } compactTrailing: {
                countdownLabel(context: context, fontSize: 12, color: accent)
                    .frame(minWidth: 42)
            } minimal: {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(accent)
            }
            .widgetURL(context.attributes.isSleepMode ? HushDeepLink.sleep.url : HushDeepLink.focus.url)
            .keylineTint(accent)
        }
    }

    private func activeThemePalette() -> HushWidgetThemePalette {
        let themeID = AppGroupSharedStore.shared.loadSnapshot()?.activeThemeID ?? "nocturnal_atelier"
        return HushWidgetThemePalette.palette(forThemeID: themeID)
    }

    /// 【业务意图】：渲染锁屏与待机界面上的实时活动卡片，随主 App 主题呈现深/浅自适应配色及实时控制按钮。
    /// 【边界条件】：伴眠模式使用辅强调色并仅显示停止按钮；专注模式使用主强调色并支持暂停/继续与停止。
    /// 【副作用】：纯声明式渲染，按钮通过 `AppIntent` 回调主进程。
    private func lockScreenBanner(
        context: ActivityViewContext<HushSessionActivityAttributes>,
        palette: HushWidgetThemePalette
    ) -> some View {
        let accent = context.attributes.isSleepMode ? palette.accentMist : palette.accentAmber
        let symbol = context.attributes.isSleepMode ? "moon.stars.fill" : "scope"

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    Circle()
                        .fill(accent.opacity(0.16))
                        .frame(width: 34, height: 34)
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(accent)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.phaseLabel)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(accent)
                    Text(context.state.soundscapeName)
                        .font(.system(size: 15, weight: .semibold, design: .serif))
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(1)
                }

                Spacer()

                countdownLabel(context: context, fontSize: 26, color: palette.textPrimary)
            }

            progressBar(progress: context.state.progress, color: accent, trackColor: palette.surfaceRecessed)

            if !context.state.isCompleted {
                HStack(spacing: 8) {
                    if !context.attributes.isSleepMode {
                        Button(intent: ToggleHushSessionPauseIntent()) {
                            HStack(spacing: 6) {
                                Image(systemName: context.state.isPaused ? "play.fill" : "pause.fill")
                                    .font(.system(size: 11, weight: .bold))
                                Text(context.state.isPaused ? "继续专注" : "暂停")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundStyle(palette.onAccentText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(Capsule(style: .continuous).fill(accent))
                        }
                        .buttonStyle(.plain)
                    }

                    Button(intent: StopHushSessionIntent()) {
                        HStack(spacing: 6) {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 11, weight: .bold))
                            Text(context.attributes.isSleepMode ? "取消助眠定时" : "结束")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(palette.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(
                            Capsule(style: .continuous)
                                .fill(palette.surfacePrimary)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .widgetURL(context.attributes.isSleepMode ? HushDeepLink.sleep.url : HushDeepLink.focus.url)
    }

    /// 【业务意图】：按运行或暂停态输出系统级实时倒计时或静止剩余时间文本。
    /// 【边界条件】：`targetEndDate` 必须晚于 `startedAt`，否则兜底静态显示。
    /// 【副作用】：纯视图渲染。
    @ViewBuilder
    private func countdownLabel(
        context: ActivityViewContext<HushSessionActivityAttributes>,
        fontSize: CGFloat,
        color: Color
    ) -> some View {
        if !context.state.isPaused && !context.state.isCompleted && context.state.targetEndDate > context.attributes.startedAt {
            Text(
                timerInterval: context.attributes.startedAt...context.state.targetEndDate,
                countsDown: true
            )
            .font(.system(size: fontSize, weight: .light, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(color)
        } else {
            Text(context.state.formattedRemainingText)
                .font(.system(size: fontSize, weight: .light, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(color)
        }
    }

    /// 【业务意图】：渲染极简线性进度条。
    /// 【边界条件】：比例自动约束在 `0.0...1.0`。
    /// 【副作用】：纯视图拼装。
    private func progressBar(progress: Double, color: Color, trackColor: Color) -> some View {
        let clamped = min(max(progress, 0.0), 1.0)
        return GeometryReader { proxy in
            let w = max(1.0, proxy.size.width)
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(trackColor)
                Capsule(style: .continuous)
                    .fill(color)
                    .frame(width: max(6.0, w * clamped))
            }
        }
        .frame(height: 5)
    }
}
