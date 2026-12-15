import SwiftUI

/// 【职责说明】：独立全屏「呼吸引导教练」工作室视图，提供 3 种科学呼吸法选择、节律光晕画布、声景潮汐联动开关、触觉脉冲与训练汇总闭环。
/// 【设计模式】：纯表现层全屏容器视图（Pure Presentational Full-Screen Coach）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)，全部计时驱动与声景调制逻辑均收口在 `BreathingViewModel`。
public struct BreathingStudioView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let viewModel: BreathingViewModel
    private let showsCloseButton: Bool

    @State private var isExiting: Bool = false

    /// 【业务意图】：构建沉浸式呼吸训练工作室视图。
    /// 【边界条件】：退出页面自动终止训练并复原声景基线音量。
    /// 【副作用】：纯声明式视图拼装。
    public init(viewModel: BreathingViewModel, showsCloseButton: Bool = true) {
        self.viewModel = viewModel
        self.showsCloseButton = showsCloseButton
    }

    public var body: some View {
        ZStack(alignment: .top) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: theme.spacing.lg) {
                    headerBar

                    if let summary = viewModel.completionSummary {
                        completionCard(summary)
                    } else if layoutMetrics.usesTwoColumnFocusLayout {
                        HStack(alignment: .top, spacing: theme.spacing.lg) {
                            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                                haloChamberCard
                                soundscapeSyncCard
                            }
                            .frame(maxWidth: .infinity)

                            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                                transportControls

                                if !viewModel.isSessionActive {
                                    techniqueSelectorSection
                                    cyclesSelectorCard
                                } else {
                                    activeTechniqueNoteCard
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    } else {
                        haloChamberCard
                        soundscapeSyncCard
                        transportControls

                        if !viewModel.isSessionActive {
                            techniqueSelectorSection
                            cyclesSelectorCard
                        } else {
                            activeTechniqueNoteCard
                        }
                    }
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
        .onDisappear {
            Task { await viewModel.cleanupOnExit() }
        }
    }

    private var headerBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text("BREATH · CADENCE LAB")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Text("呼吸引导室")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
            }
            Spacer()
            if showsCloseButton {
                Button {
                    guard !isExiting else { return }
                    isExiting = true
                    Task {
                        await viewModel.cleanupOnExit()
                        dismiss()
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.colors.textSecondary)
                        .frame(width: 44, height: 44)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                .hushPillHoverEffect()
                .accessibilityLabel("退出呼吸训练")
                .accessibilityIdentifier("hush.breathing.close")
            }
        }
    }

    private var haloChamberCard: some View {
        let machine = viewModel.machine
        let cueTitle = machine.state == .idle
            ? "准备就绪"
            : machine.currentStep.kind.cueTitle
        let remainingText = machine.state == .idle
            ? viewModel.plannedDurationText
            : "\(machine.phaseRemainingSecondsInt)s"

        return VStack(spacing: theme.spacing.md) {
            HStack {
                AcousticBadge(
                    text: machine.state == .running
                        ? "第 \(machine.currentCycleIndex) / \(machine.targetCycles) 轮"
                        : "\(viewModel.selectedTechnique.title) · \(viewModel.selectedTechnique.cadenceBadge)",
                    tone: machine.state == .running ? .mist : .neutral,
                    showsIndicatorDot: machine.state == .running
                )
                Spacer()
                Text(viewModel.selectedTechnique.cadenceBadge)
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(theme.colors.textMuted)
            }

            BreathingHaloCanvas(
                state: machine.state,
                phaseKind: machine.currentStep.kind,
                expansionScale: machine.haloExpansion,
                phaseProgress: machine.phaseProgress,
                remainingSecondsText: remainingText,
                cueTitle: cueTitle
            )
            .animation(reduceMotion ? nil : .linear(duration: 0.06), value: machine.haloExpansion)

            Text(
                machine.state == .idle
                    ? viewModel.selectedTechnique.subtitle
                    : machine.currentStep.kind.cueSubtitle
            )
            .font(theme.typography.body)
            .foregroundStyle(theme.colors.textSecondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(theme.spacing.lg)
        .acousticPanel(isHighlighted: machine.state == .running)
    }

    private var soundscapeSyncCard: some View {
        HStack(spacing: theme.spacing.md) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.colors.accentMist)
                    Text("声景呼吸潮汐联动")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                }
                Text("随吸呼相位微幅起伏「\(viewModel.activeSoundscapeName)」音量，暂停或结束时自动归位")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            AcousticToggleSwitch(
                isOn: viewModel.syncSoundscapeVolume,
                accessibilityLabel: "声景呼吸潮汐联动开关",
                onToggle: {
                    Task { await viewModel.setSyncSoundscapeVolume(!viewModel.syncSoundscapeVolume) }
                }
            )
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private var transportControls: some View {
        HStack(spacing: theme.spacing.sm) {
            switch viewModel.machine.state {
            case .idle, .completed:
                Button {
                    Task { await viewModel.startTraining() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "wind")
                        Text("开始呼吸引导（\(viewModel.targetCycles) 轮）")
                    }
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.onAccentText)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 52)
                    .background {
                        RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                            .fill(theme.colors.accentMist)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(HushAccessibilityID.Breathing.startStopButton)

            case .running:
                Button {
                    Task { await viewModel.pauseTraining() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "pause.fill")
                        Text("暂停")
                    }
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 50)
                    .acousticRecessedWell()
                }
                .buttonStyle(.plain)

                Button {
                    Task { await viewModel.stopAndResetTraining() }
                } label: {
                    Text("结束本次")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.accentEmber)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 50)
                        .background {
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .fill(theme.colors.accentEmber.opacity(0.14))
                        }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(HushAccessibilityID.Breathing.startStopButton)

            case .paused:
                Button {
                    Task { await viewModel.resumeTraining() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill")
                        Text("继续引导")
                    }
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.onAccentText)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 50)
                    .background {
                        RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                            .fill(theme.colors.accentMist)
                    }
                }
                .buttonStyle(.plain)

                Button {
                    Task { await viewModel.stopAndResetTraining() }
                } label: {
                    Text("结束")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.accentEmber)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 50)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var techniqueSelectorSection: some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            Text("选择呼吸流派")
                .font(theme.typography.sectionTitle)
                .foregroundStyle(theme.colors.textPrimary)

            ForEach(BreathingTechnique.allCases) { tech in
                let isSelected = viewModel.selectedTechnique == tech
                Button {
                    viewModel.selectTechnique(tech)
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(tech.title)
                                .font(theme.typography.sectionTitle)
                                .foregroundStyle(theme.colors.textPrimary)
                            Spacer()
                            AcousticBadge(
                                text: tech.cadenceBadge,
                                tone: isSelected ? .mist : .neutral,
                                showsIndicatorDot: isSelected
                            )
                        }
                        Text(tech.guidanceDescription)
                            .font(theme.typography.caption)
                            .foregroundStyle(theme.colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.leading)

                        Text(tech.cycleExplanation)
                            .font(theme.typography.caption)
                            .foregroundStyle(isSelected ? theme.colors.accentMist : theme.colors.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(theme.spacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .acousticPanel(isHighlighted: isSelected)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                .accessibilityIdentifier(HushAccessibilityID.Breathing.techniqueButton(tech.rawValue))
            }
        }
    }

    private var cyclesSelectorCard: some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack {
                Text("目标轮数")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                Text("预计 \(viewModel.plannedDurationText)")
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(theme.colors.accentMist)
            }

            HStack(spacing: theme.spacing.xs) {
                ForEach(BreathingViewModel.cyclePresets, id: \.self) { count in
                    let isSelected = viewModel.targetCycles == count
                    Button {
                        viewModel.selectTargetCycles(count)
                    } label: {
                        Text("\(count) 轮")
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 44)
                            .background {
                                RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                    .fill(isSelected ? theme.colors.accentMist : theme.colors.surfaceRecessed)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private var activeTechniqueNoteCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("节律指引")
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.accentMist)
            Text(viewModel.selectedTechnique.guidanceDescription)
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(theme.spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .acousticRecessedWell()
    }

    private func completionCard(_ summary: BreathingSessionSummary) -> some View {
        VStack(spacing: theme.spacing.lg) {
            Image(systemName: "wind.circle.fill")
                .font(.system(size: 52))
                .foregroundStyle(theme.colors.accentMist)

            VStack(spacing: 6) {
                Text("呼吸训练已归档")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Text("已完成 \(summary.technique.title) · 共计 \(summary.completedCycles) 个完整周期")
                    .font(theme.typography.body)
                    .foregroundStyle(theme.colors.textSecondary)
                    .multilineTextAlignment(.center)
            }

            HStack(spacing: theme.spacing.sm) {
                VStack(spacing: 4) {
                    Text("训练时长")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                    Text(SleepTimerController.format(seconds: summary.durationSeconds))
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(theme.colors.accentMist)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .acousticRecessedWell()

                VStack(spacing: 4) {
                    Text("完成轮数")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                    Text("\(summary.completedCycles) 轮")
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(theme.colors.accentAmber)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .acousticRecessedWell()
            }

            HStack(spacing: theme.spacing.sm) {
                Button {
                    viewModel.dismissCompletionSummary()
                } label: {
                    Text("再来一组")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.onAccentText)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 48)
                        .background {
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .fill(theme.colors.accentMist)
                        }
                }
                .buttonStyle(.plain)

                Button {
                    dismiss()
                } label: {
                    Text("返回")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 48)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
            }
        }
        .padding(theme.spacing.lg)
        .acousticPanel(isHighlighted: true)
    }
}
