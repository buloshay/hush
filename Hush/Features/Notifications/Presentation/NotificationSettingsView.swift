import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 【职责说明】：智能本地通知与提醒配置页视图，涵盖权限引导流程、总开关、四大场景（专注/连胜/就寝/疗愈计划）开关与触发时间编辑。
/// 【设计模式】：纯表现层设置容器视图（Pure Presentational Settings View）。
/// 【设计原则】：遵循单一职责原则(SRP)、迪米特法则(LoD)与夜幕声屿自定义控件一致性原则。
public struct NotificationSettingsView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private let viewModel: NotificationSettingsViewModel
    private let showsCloseButton: Bool

    private static let weekdayLabels: [(Int, String)] = [
        (2, "一"), (3, "二"), (4, "三"), (5, "四"), (6, "五"), (7, "六"), (1, "日")
    ]

    /// 【业务意图】：构建智能通知设置界面，支持从「我的」直接弹出或嵌入「设置」内页栈。
    /// 【边界条件】：关闭按钮支持按上下文控制显示。
    /// 【副作用】：进入时异步刷新当前授权及队列数量。
    public init(
        viewModel: NotificationSettingsViewModel,
        showsCloseButton: Bool = true
    ) {
        self.viewModel = viewModel
        self.showsCloseButton = showsCloseButton
    }

    public var body: some View {
        ZStack(alignment: .top) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: theme.spacing.lg) {
                    headerBar
                    permissionOnboardingCard
                    masterSwitchCard
                    focusReminderCard
                    streakProtectionCard
                    bedtimeCueCard
                    programReminderCard
                    quickMuteButton
                }
                .padding(theme.spacing.lg)
            }

            if let toast = viewModel.toastMessage {
                AcousticBadge(text: toast, tone: .amber, showsIndicatorDot: true)
                    .padding(.top, theme.spacing.xs)
                    .shadow(color: Color.black.opacity(0.45), radius: 12, y: 6)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
        .task {
            await viewModel.loadState()
        }
    }

    private var headerBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text("GENTLE · CADENCE CUES")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Text("智能通知与提醒")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
            }
            Spacer()
            if showsCloseButton {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.colors.textSecondary)
                        .frame(width: 44, height: 44)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("关闭智能通知设置")
            }
        }
    }

    @ViewBuilder
    private var permissionOnboardingCard: some View {
        switch viewModel.permissionStatus {
        case .notDetermined:
            VStack(alignment: .leading, spacing: theme.spacing.sm) {
                HStack(spacing: 8) {
                    Image(systemName: "bell.badge.waveform.fill")
                        .foregroundStyle(theme.colors.accentAmber)
                    Text("按你的节奏轻声提醒")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                }
                Text("仅在你明确开启的场景发送本地通知——从不推送广告，睡前提示强制使用静默被动级别（不响铃不亮屏）。")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    Task { await viewModel.requestSystemPermission() }
                } label: {
                    Text("允许柔和本地通知")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.onAccentText)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 46)
                        .background {
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .fill(theme.colors.accentAmber)
                        }
                }
                .buttonStyle(.plain)
            }
            .padding(theme.spacing.md)
            .acousticPanel(isHighlighted: true)

        case .denied:
            VStack(alignment: .leading, spacing: theme.spacing.sm) {
                HStack(spacing: 8) {
                    Image(systemName: "bell.slash.fill")
                        .foregroundStyle(theme.colors.accentEmber)
                    Text("系统通知权限已关闭")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                }
                Text("请在系统「设置 > Hush > 通知」开启允许通知，随后返回即可同步专注与连胜护航排程。")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                #if canImport(UIKit)
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } label: {
                    Text("前往系统设置开启")
                        .font(theme.typography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.accentAmber)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 42)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                #endif
            }
            .padding(theme.spacing.md)
            .acousticPanel(isHighlighted: false)

        case .authorized:
            HStack(spacing: theme.spacing.sm) {
                Image(systemName: "checkmark.shield.fill")
                    .foregroundStyle(theme.colors.accentMist)
                Text("系统通知已授权")
                    .font(theme.typography.body)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                AcousticBadge(
                    text: viewModel.config.isMasterEnabled
                        ? "队列中 \(viewModel.pendingScheduledCount) 条"
                        : "已暂停",
                    tone: viewModel.config.isMasterEnabled ? .mist : .neutral,
                    showsIndicatorDot: viewModel.config.isMasterEnabled
                )
            }
            .padding(theme.spacing.md)
            .acousticPanel(isHighlighted: false)
        }
    }

    private var masterSwitchCard: some View {
        HStack(spacing: theme.spacing.md) {
            VStack(alignment: .leading, spacing: 4) {
                Text("本地提醒总开关")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Text("关闭后将即刻撤回所有待发定时提醒，全应用零消息打扰")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
            }
            Spacer()
            AcousticToggleSwitch(
                isOn: viewModel.config.isMasterEnabled,
                accessibilityLabel: "本地提醒总开关",
                onToggle: {
                    Task { await viewModel.toggleMasterEnabled() }
                }
            )
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: viewModel.config.isMasterEnabled)
    }

    private var focusReminderCard: some View {
        let focus = viewModel.config.focusReminder
        return VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("专注节律提醒")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text("级别：标准提示 · 按选定工作日重复")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                }
                Spacer()
                AcousticToggleSwitch(
                    isOn: focus.isEnabled,
                    accessibilityLabel: "专注节律提醒开关",
                    onToggle: {
                        var next = focus
                        next.isEnabled.toggle()
                        Task { await viewModel.updateFocusReminder(next) }
                    }
                )
            }

            timePickerRow(title: "提醒时刻", time: focus.time) { nextTime in
                var next = focus
                next.time = nextTime
                Task { await viewModel.updateFocusReminder(next) }
            }

            HStack(spacing: 6) {
                ForEach(Self.weekdayLabels, id: \.0) { weekday, label in
                    let active = focus.weekdays.contains(weekday)
                    Button {
                        Task { await viewModel.toggleFocusWeekday(weekday) }
                    } label: {
                        Text(label)
                            .font(theme.typography.caption.weight(.semibold))
                            .foregroundStyle(active ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 36)
                            .background {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(active ? theme.colors.accentAmber : theme.colors.surfaceRecessed)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("周\(label)\(active ? "已选" : "未选")")
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
        .opacity(viewModel.config.isMasterEnabled ? 1.0 : 0.55)
    }

    private var streakProtectionCard: some View {
        let streak = viewModel.config.streakProtection
        return VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("连胜防断保护")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text("级别：时效敏感 · 仅当日尚无完成专注且已有连胜时触发")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                }
                Spacer()
                AcousticToggleSwitch(
                    isOn: streak.isEnabled,
                    accessibilityLabel: "连胜防断保护开关",
                    onToggle: {
                        var next = streak
                        next.isEnabled.toggle()
                        Task { await viewModel.updateStreakProtection(next) }
                    }
                )
            }

            timePickerRow(title: "晚间查漏时刻", time: streak.time) { nextTime in
                var next = streak
                next.time = nextTime
                Task { await viewModel.updateStreakProtection(next) }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
        .opacity(viewModel.config.isMasterEnabled ? 1.0 : 0.55)
    }

    private var bedtimeCueCard: some View {
        let bedtime = viewModel.config.bedtimeCue
        return VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("就寝温柔降噪提示")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text("级别：静默被动（Passive）· 不响铃、不亮屏惊醒休息")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.accentMist)
                }
                Spacer()
                AcousticToggleSwitch(
                    isOn: bedtime.isEnabled,
                    accessibilityLabel: "就寝温柔降噪提示开关",
                    onToggle: {
                        var next = bedtime
                        next.isEnabled.toggle()
                        Task { await viewModel.updateBedtimeCue(next) }
                    }
                )
            }

            timePickerRow(title: "睡前提醒时刻", time: bedtime.time) { nextTime in
                var next = bedtime
                next.time = nextTime
                Task { await viewModel.updateBedtimeCue(next) }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
        .opacity(viewModel.config.isMasterEnabled ? 1.0 : 0.55)
    }

    private var programReminderCard: some View {
        let prog = viewModel.config.programReminder
        return VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("疗愈计划每日打卡")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text("级别：标准提示 · 存在进行中未圆满疗愈计划时激活")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                }
                Spacer()
                AcousticToggleSwitch(
                    isOn: prog.isEnabled,
                    accessibilityLabel: "疗愈计划每日打卡提醒开关",
                    onToggle: {
                        var next = prog
                        next.isEnabled.toggle()
                        Task { await viewModel.updateProgramReminder(next) }
                    }
                )
            }

            timePickerRow(title: "每日打卡时刻", time: prog.time) { nextTime in
                var next = prog
                next.time = nextTime
                Task { await viewModel.updateProgramReminder(next) }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
        .opacity(viewModel.config.isMasterEnabled ? 1.0 : 0.55)
    }

    private var quickMuteButton: some View {
        Button {
            Task { await viewModel.disableAllReminders() }
        } label: {
            Text("一键静默并关闭所有提醒")
                .font(theme.typography.caption.weight(.semibold))
                .foregroundStyle(theme.colors.textMuted)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 44)
                .acousticRecessedWell()
        }
        .buttonStyle(.plain)
    }

    private func timePickerRow(
        title: String,
        time: ReminderTimeOfDay,
        onChange: @escaping (ReminderTimeOfDay) -> Void
    ) -> some View {
        let binding = Binding<Date>(
            get: {
                var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
                comps.hour = time.hour
                comps.minute = time.minute
                return Calendar.current.date(from: comps) ?? Date()
            },
            set: { nextDate in
                let comps = Calendar.current.dateComponents([.hour, .minute], from: nextDate)
                onChange(ReminderTimeOfDay(hour: comps.hour ?? 9, minute: comps.minute ?? 0))
            }
        )

        return HStack {
            Text(title)
                .font(theme.typography.body)
                .foregroundStyle(theme.colors.textSecondary)
            Spacer()
            DatePicker("", selection: binding, displayedComponents: .hourAndMinute)
                .labelsHidden()
                .tint(theme.colors.accentAmber)
        }
        .padding(.horizontal, theme.spacing.sm)
        .padding(.vertical, 6)
        .acousticRecessedWell()
    }
}
