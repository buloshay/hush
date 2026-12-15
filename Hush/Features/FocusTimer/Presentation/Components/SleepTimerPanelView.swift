import SwiftUI

/// 【职责说明】：独立睡眠陪伴定时器交互面板，同时服务于「专注中心」睡眠模式分页与「声景工作室」快捷弹窗入口。
/// 【设计模式】：可复用受控面板组件（Reusable Controlled Panel）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)，由共享 `SleepTimerController` 驱动保持双入口状态一致。
public struct SleepTimerPanelView: View {
    @Environment(\.hushTheme) private var theme

    private let controller: SleepTimerController
    private let activeSoundscapeID: UUID?
    private let activeSoundscapeName: String
    private let fallbackLayers: [SoundLayer]
    private let onDetent: () -> Void
    private let onCloseSheet: (() -> Void)?

    /// 【业务意图】：装配可嵌入页面或作为模态抽屉弹出的睡眠定时器面板。
    /// 【边界条件】：`onCloseSheet` 为非空时在顶部显示弹窗关闭按钮（供声景工作室抽屉入口使用）。
    /// 【副作用】：纯声明式渲染。
    public init(
        controller: SleepTimerController,
        activeSoundscapeID: UUID?,
        activeSoundscapeName: String,
        fallbackLayers: [SoundLayer],
        onDetent: @escaping () -> Void,
        onCloseSheet: (() -> Void)? = nil
    ) {
        self.controller = controller
        self.activeSoundscapeID = activeSoundscapeID
        self.activeSoundscapeName = activeSoundscapeName
        self.fallbackLayers = fallbackLayers
        self.onDetent = onDetent
        self.onCloseSheet = onCloseSheet
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.lg) {
            if let onCloseSheet {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("SLEEP COMPANION")
                            .font(theme.typography.eyebrow)
                            .foregroundStyle(theme.colors.accentMist)
                            .tracking(1.5)
                        Text("睡眠定时器")
                            .font(theme.typography.displayTitle)
                            .foregroundStyle(theme.colors.textPrimary)
                    }
                    Spacer()
                    Button(action: onCloseSheet) {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(theme.colors.textSecondary)
                            .frame(width: 44, height: 44)
                            .acousticRecessedWell()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("关闭睡眠定时器")
                }
            }

            AcousticChronoDial(
                formattedTime: controller.formattedRemainingTime,
                statusLabel: controller.phase.displayTitle,
                subtitleLabel: controller.isRunning
                    ? "陪伴声景 · \(controller.activeSoundscapeName)"
                    : "到时将用 \(controller.fadeOutSeconds) 秒平滑淡出收声",
                progress: controller.progress,
                isAnimating: controller.isRunning,
                accentColor: theme.colors.accentMist
            )

            if controller.phase == .completed {
                completedBanner
            }

            if !controller.isRunning {
                durationConfigCard
                fadeOutCurveCard
            }

            actionButton
        }
    }

    /// 【业务意图】：展示入睡完成停机后的温柔安眠回执卡。
    /// 【边界条件】：仅在 `.completed` 状态显示。
    /// 【副作用】：点击确认回到 `.idle`。
    private var completedBanner: some View {
        HStack(spacing: theme.spacing.sm) {
            Image(systemName: "moon.stars.fill")
                .foregroundStyle(theme.colors.accentMist)
            VStack(alignment: .leading, spacing: 2) {
                Text("伴眠时间已结束")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Text("声景已按柔和曲线淡出并安全停机，祝好梦。")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
            }
            Spacer()
            Button("完成") {
                controller.dismissCompletion()
            }
            .font(theme.typography.caption)
            .fontWeight(.semibold)
            .foregroundStyle(theme.colors.accentMist)
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    /// 【业务意图】：渲染睡眠时长预设胶囊与 `1...180` 分钟自定义阻尼推子。
    /// 【边界条件】：仅待机态展示。
    /// 【副作用】：修改 `controller.selectedMinutes`。
    private var durationConfigCard: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            Text("入睡陪伴时长")
                .font(theme.typography.sectionTitle)
                .foregroundStyle(theme.colors.textPrimary)

            HStack(spacing: theme.spacing.xs) {
                ForEach(SleepDurationPreset.allCases) { preset in
                    let isSelected = controller.selectedMinutes == preset.rawValue
                    Button {
                        controller.selectDurationMinutes(preset.rawValue)
                    } label: {
                        Text(preset.label)
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 38)
                            .background {
                                Capsule(style: .continuous)
                                    .fill(isSelected ? theme.colors.accentMist : theme.colors.surfaceRecessed)
                                    .overlay {
                                        if !isSelected {
                                            Capsule(style: .continuous)
                                                .strokeBorder(theme.colors.borderSubtle, lineWidth: theme.spacing.hairlineWidth)
                                        }
                                    }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }

            AcousticFader(
                title: "自定义入睡时长",
                value: Double(controller.selectedMinutes - 1) / 179.0,
                accentColor: theme.colors.accentMist,
                valueText: "\(controller.selectedMinutes) 分钟",
                onChanged: { ratio in
                    let mins = Int((ratio * 179.0).rounded()) + 1
                    controller.selectDurationMinutes(mins)
                },
                onDetent: onDetent,
                onEditingEnded: nil
            )
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    /// 【业务意图】：选择到时后音频渐弱收声淡出斜率时长。
    /// 【边界条件】：提供 `5 / 15 / 30 / 60` 秒四档。
    /// 【副作用】：保存至用户偏好。
    private var fadeOutCurveCard: some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack {
                Text("结束淡出曲线")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                Text("平滑收声")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textMuted)
            }

            HStack(spacing: theme.spacing.xs) {
                ForEach(SleepTimerController.fadeOutOptions, id: \.self) { sec in
                    let isSelected = controller.fadeOutSeconds == sec
                    Button {
                        controller.selectFadeOutSeconds(sec)
                    } label: {
                        Text("\(sec) 秒")
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 36)
                            .background {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(isSelected ? theme.colors.accentMist : theme.colors.surfaceRecessed)
                                    .overlay {
                                        if !isSelected {
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .strokeBorder(theme.colors.borderSubtle, lineWidth: theme.spacing.hairlineWidth)
                                        }
                                    }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    /// 【业务意图】：渲染启动或取消睡眠定时的主行动按钮。
    /// 【边界条件】：保证至少 52pt 舒适点击热区。
    /// 【副作用】：启动或取消 `SleepTimerController`。
    private var actionButton: some View {
        Button {
            Task {
                if controller.isRunning {
                    await controller.cancel()
                } else {
                    await controller.start(
                        minutes: controller.selectedMinutes,
                        soundscapeID: activeSoundscapeID,
                        soundscapeName: activeSoundscapeName,
                        fallbackLayers: fallbackLayers
                    )
                }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: controller.isRunning ? "xmark.circle" : "moon.fill")
                    .font(.system(size: 15, weight: .semibold))
                Text(controller.isRunning ? "取消睡眠定时" : "开启 \(controller.selectedMinutes) 分钟睡眠定时")
                    .font(theme.typography.sectionTitle)
            }
            .foregroundStyle(controller.isRunning ? theme.colors.textPrimary : theme.colors.onAccentText)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 52)
            .background {
                RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                    .fill(controller.isRunning ? theme.colors.surfacePrimary : theme.colors.accentMist)
                    .overlay {
                        if controller.isRunning {
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .strokeBorder(theme.colors.borderSubtle, lineWidth: theme.spacing.hairlineWidth)
                        }
                    }
                    .shadow(
                        color: controller.isRunning ? Color.clear : theme.colors.accentMist.opacity(0.28),
                        radius: 12,
                        y: 4
                    )
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(controller.isRunning ? HushAccessibilityID.Focus.sleepCancelButton : HushAccessibilityID.Focus.sleepStartButton)
    }
}
