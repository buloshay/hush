import SwiftUI

/// 【职责说明】：声浴与调音疗愈工作室完整视图，绘制动态共鸣干涉波纹画布，集成 432Hz/440Hz/528Hz 基准切换、5 套三阶段疗愈处方、双语引导文本及呼吸引导/睡眠定时串联。
/// 【设计模式】：纯表现层工作室视图（Pure Presentational Sound Bath View）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题适配、Reduce Motion 合规与跨端响应式布局原则。
public struct SoundBathStudioView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss

    private let viewModel: SoundBathViewModel
    private let showsDismissButton: Bool

    public init(viewModel: SoundBathViewModel, showsDismissButton: Bool = false) {
        self.viewModel = viewModel
        self.showsDismissButton = showsDismissButton
    }

    public var body: some View {
        @Bindable var bindableVM = viewModel
        let isEn = language.effectiveLanguage() == .en

        ZStack(alignment: .top) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: theme.spacing.lg) {
                    headerBar(isEn: isEn)

                    if layoutMetrics.usesTwoColumnSoundDesign {
                        HStack(alignment: .top, spacing: theme.spacing.lg) {
                            VStack(spacing: theme.spacing.lg) {
                                resonanceCanvasCard(isEn: isEn)
                                tuningAndComboCard(isEn: isEn, bindableVM: $bindableVM)
                            }
                            .frame(maxWidth: .infinity)

                            VStack(spacing: theme.spacing.lg) {
                                programSelectorCard(isEn: isEn)
                                stageGuidanceCard(isEn: isEn)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    } else {
                        resonanceCanvasCard(isEn: isEn)
                        tuningAndComboCard(isEn: isEn, bindableVM: $bindableVM)
                        programSelectorCard(isEn: isEn)
                        stageGuidanceCard(isEn: isEn)
                    }
                }
                .padding(.horizontal, theme.spacing.lg)
                .padding(.top, theme.spacing.lg)
                .padding(.bottom, showsDismissButton ? theme.spacing.xl : layoutMetrics.bottomClearance(theme: theme))
            }

            if let toast = viewModel.toastMessage {
                AcousticBadge(text: toast, tone: .amber, showsIndicatorDot: true)
                    .padding(.top, theme.spacing.xs)
                    .allowsHitTesting(false)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .fullScreenCover(
            item: Binding(
                get: { viewModel.activeBreathingViewModel.map(SoundBathBreathingBox.init(viewModel:)) },
                set: { next in
                    if next == nil {
                        viewModel.activeBreathingViewModel = nil
                    }
                }
            )
        ) { box in
            BreathingStudioView(viewModel: box.viewModel)
                .environment(\.hushTheme, theme)
                .environment(\.hushLanguage, language)
                .preferredColorScheme(theme.preferredColorScheme)
        }
    }

    // MARK: - 顶部标题 & 共振波纹画布

    private func headerBar(isEn: Bool) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("HARMONIC RESONANCE · SOUND BATH")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Text(isEn ? "Sound Bath & Tuning Lab" : "声浴与调音疗愈")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Text(isEn
                    ? "Tuning forks · Beating bronze bowls · Quartz pads · Multi-stage restorative journey"
                    : "调音叉套组 · 非谐泛音颂钵 · 水晶共振垫 · 三阶段沉浸引导序列")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
            }
            Spacer()
            if showsDismissButton {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.colors.textSecondary)
                        .frame(width: 40, height: 40)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func resonanceCanvasCard(isEn: Bool) -> some View {
        let machine = viewModel.stateMachine
        let isRunning = machine.status == .active
        let shouldAnimate = isRunning && !reduceMotion && scenePhase == .active

        return VStack(spacing: theme.spacing.md) {
            ZStack {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !shouldAnimate)) { timeline in
                    let t = shouldAnimate ? timeline.date.timeIntervalSinceReferenceDate : 0.4
                    Canvas(rendersAsynchronously: true) { context, size in
                        drawSoundBathRipples(context: &context, size: size, time: t, active: isRunning)
                    }
                }
                .frame(height: 176)

                VStack(spacing: 4) {
                    Text(viewModel.tuningReference.badgeLabel)
                        .font(.system(size: 28, weight: .bold, design: .monospaced))
                        .foregroundStyle(isRunning ? theme.colors.accentAmber : theme.colors.textPrimary)

                    if let stage = machine.currentStage {
                        Text(stage.phaseKind.displayTitle(isEnglish: isEn))
                            .font(theme.typography.caption.weight(.semibold))
                            .foregroundStyle(theme.colors.accentMist)
                    }

                    Text(formatMMSS(machine.totalRemainingSeconds))
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(theme.colors.textMuted)
                }
            }
            .acousticRecessedWell()

            // 三阶段总进度条
            ProgressView(value: machine.overallProgress)
                .tint(theme.colors.accentAmber)

            // 主控按钮排
            HStack(spacing: theme.spacing.sm) {
                if machine.status == .idle || machine.status == .completed {
                    Button {
                        Task { await viewModel.startSession() }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "play.fill")
                            Text(machine.status == .completed
                                ? (isEn ? "Begin Again" : "再次开启声浴")
                                : (isEn ? "Start Sound Bath" : "启动声浴流程"))
                                .font(theme.typography.sectionTitle)
                        }
                        .foregroundStyle(theme.colors.onAccentText)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Capsule(style: .continuous).fill(theme.colors.accentAmber))
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        Task { await viewModel.togglePauseResume() }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: machine.status == .active ? "pause.fill" : "play.fill")
                            Text(machine.status == .active
                                ? (isEn ? "Pause" : "暂停")
                                : (isEn ? "Resume" : "继续"))
                                .font(theme.typography.sectionTitle)
                        }
                        .foregroundStyle(theme.colors.onAccentText)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Capsule(style: .continuous).fill(theme.colors.accentAmber))
                    }
                    .buttonStyle(.plain)

                    Button {
                        Task { await viewModel.skipToNextStage() }
                    } label: {
                        Image(systemName: "forward.frame.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(theme.colors.textPrimary)
                            .frame(width: 48, height: 48)
                            .acousticRecessedWell()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isEn ? "Next Stage" : "切入下一阶段")

                    Button {
                        Task { await viewModel.stopSession() }
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(theme.colors.accentEmber)
                            .frame(width: 48, height: 48)
                            .acousticRecessedWell()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isEn ? "Stop" : "结束声浴")
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: isRunning)
    }

    // MARK: - 调音基准切换 & 呼吸 / 睡眠组合卡片

    private func tuningAndComboCard(isEn: Bool, bindableVM: Bindable<SoundBathViewModel>) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            Text(isEn ? "TUNING REFERENCE PITCH" : "调音叉与泛音基准音高切换")
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.accentMist)

            HStack(spacing: theme.spacing.xs) {
                ForEach(SoundBathTuningReference.allCases) { ref in
                    let selected = ref == viewModel.tuningReference
                    Button {
                        Task { await viewModel.selectTuningReference(ref) }
                    } label: {
                        Text(ref.badgeLabel)
                            .font(theme.typography.telemetryMono.weight(.bold))
                            .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.textPrimary)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background {
                                RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                    .fill(selected ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                            }
                    }
                    .buttonStyle(.plain)
                }
            }

            Text(viewModel.tuningReference.displaySubtitle(isEnglish: isEn))
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)

            Divider().overlay(theme.colors.borderSubtle)

            Text(isEn ? "INTEGRATED HEALING WORKFLOW" : "协同疗愈流组合")
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.accentMist)

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(isEn ? "Chain Sleep Timer Auto-Fade" : "联动睡眠定时器柔化熄声")
                        .font(theme.typography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.textPrimary)
                    Text(isEn ? "Gently dissolve audio into silence after stage III" : "收束阶段结束时平滑衔接定时伴眠渐隐")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.colors.textMuted)
                }
                Spacer()
                AcousticToggleSwitch(
                    isOn: viewModel.sleepFadeAfterIntegration,
                    accessibilityLabel: isEn ? "Chain Sleep Timer" : "联动睡眠定时器"
                ) {
                    bindableVM.wrappedValue.sleepFadeAfterIntegration.toggle()
                }
            }

            Button {
                viewModel.launchCompanionBreathingCoach()
            } label: {
                HStack {
                    Image(systemName: "wind")
                        .foregroundStyle(theme.colors.accentBotanical)
                    Text(isEn ? "Open Companion Breathing Coach" : "叠加开启呼吸引导节律")
                        .font(theme.typography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.textPrimary)
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.colors.textMuted)
                }
                .padding(theme.spacing.sm)
                .acousticRecessedWell()
            }
            .buttonStyle(.plain)
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    // MARK: - 处方目录 & 三阶段文字引导

    private func programSelectorCard(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            Text(isEn ? "CURATED SOUND BATH SEQUENCES" : "声浴与调音疗愈处方目录")
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.accentMist)

            ForEach(BuiltInSoundBathCatalog.allPrograms) { program in
                let selected = program.id == viewModel.selectedProgram.id
                Button {
                    Task { await viewModel.selectProgram(program) }
                } label: {
                    HStack(alignment: .top, spacing: theme.spacing.sm) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(program.title(isEnglish: isEn))
                                    .font(theme.typography.sectionTitle)
                                    .foregroundStyle(selected ? theme.colors.accentAmber : theme.colors.textPrimary)
                                AcousticBadge(text: program.defaultTuning.badgeLabel, tone: .neutral, showsIndicatorDot: false)
                            }
                            Text(program.subtitle(isEnglish: isEn))
                                .font(theme.typography.caption)
                                .foregroundStyle(theme.colors.textSecondary)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer()
                        Text("\(program.totalDurationMinutes)m")
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(theme.colors.textMuted)
                    }
                    .padding(theme.spacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background {
                        RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                            .fill(selected ? theme.colors.accentAmber.opacity(0.12) : theme.colors.surfacePrimary)
                            .overlay {
                                if selected {
                                    RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                        .strokeBorder(theme.colors.accentAmber, lineWidth: 1.5)
                                }
                            }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private func stageGuidanceCard(isEn: Bool) -> some View {
        let machine = viewModel.stateMachine
        return VStack(alignment: .leading, spacing: theme.spacing.md) {
            Text(isEn ? "THREE-STAGE GUIDED FLOW" : "三阶段调音与沉浸引导文案")
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.accentMist)

            ForEach(Array(viewModel.selectedProgram.stages.enumerated()), id: \.element.id) { idx, stage in
                let isCurrent = machine.currentStageIndex == idx && machine.status != .completed
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(stage.phaseKind.displayTitle(isEnglish: isEn), systemImage: stage.phaseKind.symbolName)
                            .font(theme.typography.caption.weight(.bold))
                            .foregroundStyle(isCurrent ? theme.colors.accentAmber : theme.colors.textPrimary)
                        Spacer()
                        Text(formatMMSS(stage.durationSeconds))
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(theme.colors.textMuted)
                    }

                    Text(stage.guidance(isEnglish: isEn))
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(theme.spacing.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
                .acousticRecessedWell()
                .overlay {
                    if isCurrent {
                        RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                            .strokeBorder(theme.colors.accentAmber.opacity(0.7), lineWidth: 1.5)
                    }
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    // MARK: - 矢量声浴波纹画布

    private func drawSoundBathRipples(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        active: Bool
    ) {
        let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
        let maxR = min(size.width, size.height) * 0.44
        let freqRatio = viewModel.tuningReference.frequencyHz / 440.0
        let ringCount = 5
        for i in 0..<ringCount {
            let phase = (Double(i) / Double(ringCount)) + (active ? time * 0.14 * freqRatio : 0.0)
            let frac = phase.truncatingRemainder(dividingBy: 1.0)
            let r = maxR * CGFloat(0.22 + frac * 0.78)
            let alpha = (1.0 - frac) * (active ? 0.55 : 0.20)
            let color = i.isMultiple(of: 2) ? theme.colors.accentAmber : theme.colors.accentMist
            context.stroke(
                Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                with: .color(color.opacity(alpha)),
                style: StrokeStyle(lineWidth: 2.0)
            )
        }
    }

    private func formatMMSS(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}

private struct SoundBathBreathingBox: Identifiable {
    let id = UUID()
    let viewModel: BreathingViewModel
}
