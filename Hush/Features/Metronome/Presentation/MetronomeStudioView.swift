import SwiftUI

/// 【职责说明】：节拍器与节奏训练完整工作室主视图，提供程序化多音色节拍控制台、Tap Tempo、变速爬坡日程、声景联动 Ducking、读谱跟练评分以及大屏双栏布局与全键盘快捷键支持。
/// 【设计模式】：纯表现层工作室视图（Pure Presentational Studio View）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题多态化与跨 iPhone / iPad / Mac 响应式自适应原则。
public struct MetronomeStudioView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.dismiss) private var dismiss

    private let viewModel: MetronomeViewModel
    private let showsDismissButton: Bool

    @FocusState private var isKeyboardFocused: Bool

    /// 【业务意图】：构建节拍器与节奏训练主界面。
    /// 【边界条件】：在独立弹窗模式下展示关闭按钮，在 iPad/Mac 嵌入式侧栏中无缝铺满工作区。
    /// 【副作用】：全部业务控制均单向转发给 `MetronomeViewModel`。
    public init(viewModel: MetronomeViewModel, showsDismissButton: Bool = false) {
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
                                transportAndSpeedCard(isEn: isEn, bindableVM: $bindableVM)
                                meterAndSubdivisionCard(isEn: isEn, bindableVM: $bindableVM)
                            }
                            .frame(maxWidth: .infinity)

                            VStack(spacing: theme.spacing.lg) {
                                timbreAndDuckingCard(isEn: isEn, bindableVM: $bindableVM)
                                tempoRampCard(isEn: isEn, bindableVM: $bindableVM)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    } else {
                        transportAndSpeedCard(isEn: isEn, bindableVM: $bindableVM)
                        meterAndSubdivisionCard(isEn: isEn, bindableVM: $bindableVM)
                        timbreAndDuckingCard(isEn: isEn, bindableVM: $bindableVM)
                        tempoRampCard(isEn: isEn, bindableVM: $bindableVM)
                    }

                    // 下部：读谱节奏训练与跟练评分中心
                    RhythmNotationGridView(
                        selectedLesson: viewModel.selectedLesson,
                        isTrainingActive: viewModel.isTrainingActive,
                        activeStepInBar: viewModel.trainingStepIndexInBar,
                        completedBars: viewModel.trainingCompletedBars,
                        stepJudgments: viewModel.liveStepJudgments,
                        inputSourceMode: viewModel.inputSourceMode,
                        micPermissionStatus: viewModel.micPermissionStatus,
                        micInputLevel: viewModel.micInputLevel,
                        liveLastJudgment: viewModel.liveLastJudgment,
                        liveLastOffsetMs: viewModel.liveLastOffsetMs,
                        liveCombo: viewModel.liveCombo,
                        scoreSummary: viewModel.completedScoreSummary,
                        onSelectLesson: { lesson in
                            Task { await viewModel.selectLesson(lesson) }
                        },
                        onSwitchInputMode: { mode in
                            Task { _ = await viewModel.switchInputMode(to: mode) }
                        },
                        onStartTraining: {
                            Task { await viewModel.startTrainingSession() }
                        },
                        onStopTraining: {
                            Task { await viewModel.finishTrainingEarly() }
                        },
                        onTapPadHit: {
                            viewModel.registerUserRhythmHit()
                        }
                    )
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
        .focusable()
        .focused($isKeyboardFocused)
        .onAppear {
            isKeyboardFocused = true
        }
        .onKeyPress(.space) {
            Task { await viewModel.togglePlayback() }
            return .handled
        }
        .onKeyPress(keys: [.upArrow, .rightArrow, .downArrow, .leftArrow], phases: .down) { press in
            let step = press.modifiers.contains(.shift) ? 5.0 : 1.0
            let delta: Double = (press.key == .upArrow || press.key == .rightArrow) ? step : -step
            Task { await viewModel.adjustBPM(delta: delta) }
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "tT")) { _ in
            Task { await viewModel.registerTapTempo() }
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "jJ")) { _ in
            guard viewModel.isTrainingActive else { return .ignored }
            viewModel.registerUserRhythmHit()
            return .handled
        }
        .onKeyPress(.return) {
            guard viewModel.isTrainingActive else { return .ignored }
            viewModel.registerUserRhythmHit()
            return .handled
        }
    }

    // MARK: - 子模块卡片

    private func headerBar(isEn: Bool) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("METRONOME · RHYTHM ATELIER")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Text(isEn ? "Metronome & Rhythm Lab" : "节拍器与节奏训练")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Text(isEn
                    ? "Zero-sample synthesis layered cleanly over any ambient soundscape · Space / Arrows supported"
                    : "纯程序化声学合成 · 可直接叠加于任意声景之上 · 支持空格启停与方向键微调 BPM")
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
                .accessibilityLabel(isEn ? "Close" : "关闭")
                .accessibilityIdentifier("hush.metronome.close")
            }
        }
    }

    private func transportAndSpeedCard(isEn: Bool, bindableVM: Bindable<MetronomeViewModel>) -> some View {
        VStack(spacing: theme.spacing.md) {
            MetronomePendulumAndGridCanvas(
                isRunning: viewModel.isRunning,
                currentBeatIndex: viewModel.currentBeatIndex,
                currentSubdivisionIndex: viewModel.currentSubdivisionIndex,
                subdivisionSteps: viewModel.subdivision.stepsPerBeat,
                barIndex: viewModel.currentBarIndex,
                effectiveBPM: viewModel.currentEffectiveBPM,
                beatAccents: viewModel.beatAccents,
                beatPulseToken: viewModel.beatPulseToken,
                onTapBeatAccent: { idx in
                    Task { await viewModel.cycleAccent(at: idx) }
                }
            )

            // 粗微调步进推子 + 方向步进键 + Tap Tempo
            VStack(spacing: theme.spacing.sm) {
                HStack(spacing: theme.spacing.xs) {
                    bpmStepButton(title: "-5", delta: -5)
                    bpmStepButton(title: "-1", delta: -1)
                    Spacer()
                    Button {
                        Task { await viewModel.registerTapTempo() }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "hand.point.up.left.fill")
                                .font(.system(size: 12, weight: .semibold))
                            Text(isEn
                                ? (viewModel.tapTempoCount > 1 ? "TAP (\(viewModel.tapTempoCount))" : "TAP TEMPO")
                                : (viewModel.tapTempoCount > 1 ? "测速 (\(viewModel.tapTempoCount))" : "手点测速 TAP"))
                                .font(theme.typography.caption.weight(.bold))
                        }
                        .foregroundStyle(theme.colors.accentMist)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 40)
                        .acousticRecessedWell()
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    bpmStepButton(title: "+1", delta: 1)
                    bpmStepButton(title: "+5", delta: 5)
                        .accessibilityIdentifier(HushAccessibilityID.Metronome.increaseBPMButton)
                }

                AcousticFader(
                    title: isEn ? "Tempo (30 – 308 BPM)" : "速度微调（30 ~ 308 BPM）",
                    value: (viewModel.bpm - MetronomeKernelConfig.minBPM) / (MetronomeKernelConfig.maxBPM - MetronomeKernelConfig.minBPM),
                    accentColor: theme.colors.accentAmber,
                    valueText: "\(Int(viewModel.bpm.rounded()))"
                ) { normalized in
                    let next = MetronomeKernelConfig.minBPM + normalized * (MetronomeKernelConfig.maxBPM - MetronomeKernelConfig.minBPM)
                    Task { await viewModel.setBPM(next.rounded()) }
                }
            }

            HStack(spacing: theme.spacing.md) {
                Button {
                    Task { await viewModel.togglePlayback() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: viewModel.isRunning ? "stop.fill" : "play.fill")
                        Text(viewModel.isRunning
                            ? (isEn ? "Stop Metronome" : "停止节拍")
                            : (isEn ? "Start Metronome" : "启动节拍"))
                            .font(theme.typography.sectionTitle)
                    }
                    .foregroundStyle(theme.colors.onAccentText)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(
                        Capsule(style: .continuous)
                            .fill(viewModel.isRunning ? theme.colors.accentEmber : theme.colors.accentAmber)
                    )
                }
                .buttonStyle(.plain)
                .hushKeyboardFocusRing()
                .accessibilityIdentifier(HushAccessibilityID.Metronome.toggleButton)
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: viewModel.isRunning)
    }

    private func bpmStepButton(title: String, delta: Double) -> some View {
        Button {
            Task { await viewModel.adjustBPM(delta: delta) }
        } label: {
            Text(title)
                .font(theme.typography.telemetryMono.weight(.semibold))
                .foregroundStyle(theme.colors.textPrimary)
                .frame(minWidth: 44, minHeight: 40)
                .acousticRecessedWell()
        }
        .buttonStyle(.plain)
    }

    private func meterAndSubdivisionCard(isEn: Bool, bindableVM: Bindable<MetronomeViewModel>) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            Text(isEn ? "TIME SIGNATURE & SUBDIVISIONS" : "拍号预设与细分律动")
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.accentMist)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: theme.spacing.xs) {
                    ForEach(TimeSignature.presets) { sig in
                        let selected = sig == viewModel.timeSignature
                        Button {
                            Task { await viewModel.selectTimeSignature(sig) }
                        } label: {
                            Text(sig.label)
                                .font(theme.typography.telemetryMono.weight(.bold))
                                .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.textSecondary)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 38)
                                .background {
                                    Capsule(style: .continuous)
                                        .fill(selected ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: theme.spacing.xs) {
                ForEach(BeatSubdivision.allCases) { sub in
                    let selected = sub == viewModel.subdivision
                    Button {
                        Task { await viewModel.selectSubdivision(sub) }
                    } label: {
                        VStack(spacing: 2) {
                            Text(sub.symbolGlyph)
                                .font(.system(size: 16, weight: .bold))
                            Text(sub.displayName(isEnglish: isEn))
                                .font(.system(size: 10, weight: .semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background {
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .fill(selected ? theme.colors.accentMist : theme.colors.surfacePrimary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            AcousticFader(
                title: isEn ? "Subdivision Click Level" : "细分音符音量",
                value: viewModel.subdivisionVolume,
                accentColor: theme.colors.accentMist,
                valueText: "\(Int((viewModel.subdivisionVolume * 100).rounded()))%"
            ) { next in
                bindableVM.wrappedValue.subdivisionVolume = next
                Task { await viewModel.syncRunningConfigIfActive() }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private func timbreAndDuckingCard(isEn: Bool, bindableVM: Bindable<MetronomeViewModel>) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            Text(isEn ? "SYNTHETIC TIMBRE & SOUNDSCAPE LINK" : "程序化音色与声景协同闪避")
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.accentMist)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: theme.spacing.xs) {
                ForEach(MetronomeTimbre.allCases) { timbre in
                    let selected = timbre == viewModel.timbre
                    Button {
                        Task { await viewModel.selectTimbre(timbre) }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: timbre.symbolName)
                                .font(.system(size: 13, weight: .semibold))
                            Text(timbre.displayName(isEnglish: isEn))
                                .font(theme.typography.caption.weight(.semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background {
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .fill(selected ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            AcousticFader(
                title: isEn ? "Metronome Bus Level" : "节拍器独立总线音量",
                value: viewModel.metronomeVolume,
                accentColor: theme.colors.accentAmber,
                valueText: "\(Int((viewModel.metronomeVolume * 100).rounded()))%"
            ) { next in
                bindableVM.wrappedValue.metronomeVolume = next
                Task { await viewModel.syncRunningConfigIfActive() }
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(isEn ? "Ambient Soundscape Ducking" : "叠听声景自动闪避避让 (Ducking)")
                        .font(theme.typography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.textPrimary)
                    Text(isEn ? "Briefly dips ambient layers so clicks stay crisp" : "击拍瞬时轻压背景环境声，保持节拍通透清晰")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.colors.textMuted)
                }
                Spacer()
                AcousticToggleSwitch(
                    isOn: viewModel.soundscapeDuckingEnabled,
                    accessibilityLabel: isEn ? "Ambient Soundscape Ducking" : "叠听声景自动闪避"
                ) {
                    bindableVM.wrappedValue.soundscapeDuckingEnabled.toggle()
                    Task { await viewModel.syncRunningConfigIfActive() }
                }
            }

            if viewModel.soundscapeDuckingEnabled {
                AcousticFader(
                    title: isEn ? "Ducking Attenuation Depth" : "背景闪避压低深度",
                    value: viewModel.soundscapeDuckingDepth / 0.75,
                    accentColor: theme.colors.accentBotanical,
                    valueText: "\(Int((viewModel.soundscapeDuckingDepth * 100).rounded()))%"
                ) { nextNorm in
                    bindableVM.wrappedValue.soundscapeDuckingDepth = nextNorm * 0.75
                    Task { await viewModel.syncRunningConfigIfActive() }
                }
            }

            HStack {
                Text(isEn ? "Haptic Pulse Sync" : "逐拍线性触觉震动同步")
                    .font(theme.typography.caption.weight(.semibold))
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                AcousticToggleSwitch(
                    isOn: viewModel.hapticsEnabled,
                    accessibilityLabel: isEn ? "Haptic Pulse Sync" : "逐拍触觉同步"
                ) {
                    bindableVM.wrappedValue.hapticsEnabled.toggle()
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private func tempoRampCard(isEn: Bool, bindableVM: Bindable<MetronomeViewModel>) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack {
                Text(isEn ? "TEMPO RAMP TRAINER" : "阶梯变速渐进训练日程")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                Spacer()
                if viewModel.rampSchedule.mode != .off {
                    Text(viewModel.isRampCompleted
                        ? (isEn ? "TARGET REACHED" : "已抵达目标速")
                        : "\(Int((viewModel.rampProgress * 100).rounded()))%")
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(theme.colors.accentAmber)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: theme.spacing.xs) {
                    ForEach(TempoRampMode.allCases) { mode in
                        let selected = mode == viewModel.rampSchedule.mode
                        Button {
                            Task {
                                await viewModel.configureRampMode(
                                    mode,
                                    startBPM: viewModel.bpm,
                                    targetBPM: mode == .ritardando
                                        ? max(MetronomeKernelConfig.minBPM, viewModel.bpm - 24)
                                        : min(MetronomeKernelConfig.maxBPM, viewModel.bpm + 24),
                                    stepBPM: viewModel.rampSchedule.stepBPM,
                                    barsPerStep: viewModel.rampSchedule.barsPerStep
                                )
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: mode.symbolName)
                                    .font(.system(size: 12, weight: .semibold))
                                Text(mode.displayName(isEnglish: isEn))
                                    .font(theme.typography.caption.weight(.semibold))
                            }
                            .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .padding(.horizontal, 11)
                            .frame(minHeight: 36)
                            .background {
                                Capsule(style: .continuous)
                                    .fill(selected ? theme.colors.accentBotanical : theme.colors.surfacePrimary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if viewModel.rampSchedule.mode != .off {
                let s = viewModel.rampSchedule
                HStack(spacing: theme.spacing.sm) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isEn ? "Range" : "速度区间")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.colors.textMuted)
                        Text("\(Int(s.startBPM)) → \(Int(s.targetBPM)) BPM")
                            .font(theme.typography.telemetryMono.weight(.semibold))
                            .foregroundStyle(theme.colors.textPrimary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(isEn ? "Step Cadence" : "爬坡步进")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.colors.textMuted)
                        Text("±\(Int(s.stepBPM)) BPM / \(s.barsPerStep) \(isEn ? "bars" : "小节")")
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(theme.colors.accentAmber)
                    }
                }
                .padding(theme.spacing.sm)
                .acousticRecessedWell()
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: viewModel.rampSchedule.mode != .off)
    }
}
