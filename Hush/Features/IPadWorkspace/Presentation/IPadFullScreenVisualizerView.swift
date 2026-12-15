import SwiftUI

/// 【职责说明】：全端共享的全屏声波频谱与粒子可视化工作台模式枚举（全部 5 大模式均由实时混音内核 FFT 真实音频驱动）。
/// 【设计模式】：视觉渲染模式枚举（Visualizer Canvas Mode）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public enum IPadVisualizerMode: String, CaseIterable, Identifiable, Sendable {
    /// 48 段对数听觉实时 FFT 频谱柱（带峰值保持帽与倒影）
    case spectrumBars
    /// 立体声双通道波形示波器 + Lissajous 相位矢量圈
    case oscilloscope
    /// 360° 极坐标径向 FFT 频谱 + 空间混响波动光环
    case radialField
    /// 低/中/高频能量驱动立体声谐波绸带
    case harmonicRibbons
    /// 三频段能量调制交互声场粒子星云
    case particleField

    public var id: String { rawValue }

    /// 向后兼容既有调用的默认中文标题
    public var title: String {
        displayTitle(isEnglish: false)
    }

    /// 【业务意图】：返回中英双语模式名称。
    /// 【边界条件】：全分支覆盖。
    /// 【副作用】：纯只读。
    public func displayTitle(isEnglish: Bool) -> String {
        switch self {
        case .spectrumBars:
            return isEnglish ? "48-Band FFT Spectrum" : "48 段实时频谱"
        case .oscilloscope:
            return isEnglish ? "Stereo Oscilloscope" : "双路示波与相位"
        case .radialField:
            return isEnglish ? "360° Radial Spectrum" : "声场径向频谱"
        case .harmonicRibbons:
            return isEnglish ? "Harmonic Ribbons" : "三频谐波绸带"
        case .particleField:
            return isEnglish ? "Audio Particle Field" : "声场能量粒子"
        }
    }

    public var symbolName: String {
        switch self {
        case .spectrumBars:
            return "chart.bar.fill"
        case .oscilloscope:
            return "waveform.path.ecg"
        case .radialField:
            return "circle.hexagongrid.fill"
        case .harmonicRibbons:
            return "waveform"
        case .particleField:
            return "sparkles"
        }
    }
}

/// 【职责说明】：四端共享高级声波与频谱可视化工作台，直接从底层混音内核提取立体声 PCM 经手写 Radix-2 FFT 驱动 5 大渲染模式，并受性能治理状态机动态控制帧率与后台零功耗暂停。
/// 【设计模式】：观察者 + 策略治理视图（Audio-Reactive Immersive Visualizer View）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题色彩映射统一、双语自适应与全场景能耗/Reduce Motion 合规原则。
public struct IPadFullScreenVisualizerView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.dismiss) private var dismiss

    private let viewModel: SoundscapeStudioViewModel
    private let activeWindowCount: Int
    private let showsCloseButton: Bool
    private let onOpenShortcuts: () -> Void

    @State private var selectedMode: IPadVisualizerMode = .spectrumBars
    @State private var isImmersiveHUDHidden: Bool = false
    @State private var isLowPowerModeEnabled: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var thermalState: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState
    @State private var currentFrame: AudioSpectrumFrame = .silent
    @State private var peakHolds: [Float] = Array(repeating: 0, count: 48)
    @State private var particleState = AudioReactiveParticleFieldState(maxCapacity: 120)
    @State private var lastStepTimestamp: TimeInterval = 0

    /// 【业务意图】：构建绑定工作室真实音频输出的高级可视化工作台。
    /// 【边界条件】：自动响应低电量、系统热状态、多窗口并行数、前后台及 Reduce Motion 调整帧率并精确启停内核 FFT 抽头。
    /// 【副作用】：开启或退出视图时开关 `audioEngine` 的 `pcmAnalysisTap`。
    public init(
        viewModel: SoundscapeStudioViewModel,
        activeWindowCount: Int = 1,
        showsCloseButton: Bool = false,
        onOpenShortcuts: @escaping () -> Void = {}
    ) {
        self.viewModel = viewModel
        self.activeWindowCount = max(1, activeWindowCount)
        self.showsCloseButton = showsCloseButton
        self.onOpenShortcuts = onOpenShortcuts
    }

    public var body: some View {
        let isPlaying = viewModel.engineState == .playing
        let isEn = language.effectiveLanguage() == .en
        let activeLayers = viewModel.enabledLayers
        let policy = VisualizerPerformanceGovernor.evaluate(
            context: VisualizerPerformanceContext(
                isPlaying: isPlaying,
                sceneActivity: VisualizerSceneActivity(scenePhase: scenePhase),
                isLowPowerModeEnabled: isLowPowerModeEnabled,
                thermalState: thermalState,
                activeWindowCount: activeWindowCount,
                isReduceMotionEnabled: reduceMotion
            )
        )

        ZStack {
            TimelineView(.animation(minimumInterval: max(1.0 / 60.0, policy.minimumInterval), paused: policy.shouldPauseTimeline)) { timeline in
                let t = policy.shouldPauseTimeline ? 0.45 : timeline.date.timeIntervalSinceReferenceDate
                AudioReactiveVisualizerCanvas(
                    mode: selectedMode,
                    frame: currentFrame,
                    fallbackLayers: activeLayers,
                    reverbWetMix: viewModel.reverbConfig.isEnabled ? viewModel.reverbConfig.wetMix : 0.14,
                    masterVolume: viewModel.masterVolume,
                    isPlaying: isPlaying,
                    policy: policy,
                    time: t,
                    particleState: particleState,
                    peakHolds: peakHolds
                )
                .onChange(of: timeline.date) { _, nextDate in
                    advanceAudioFrameAndPhysics(at: nextDate.timeIntervalSinceReferenceDate, policy: policy)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if reduceMotion {
                    isImmersiveHUDHidden.toggle()
                } else {
                    withAnimation(theme.motion.interactiveSpring) {
                        isImmersiveHUDHidden.toggle()
                    }
                }
            }

            if !isImmersiveHUDHidden {
                VStack(spacing: theme.spacing.lg) {
                    topBar(activeCount: activeLayers.count, isPlaying: isPlaying, policy: policy, isEn: isEn)
                    Spacer()
                    bottomTransportConsole(activeLayers: activeLayers, isPlaying: isPlaying, isEn: isEn)
                }
                .padding(theme.spacing.lg)
                .padding(.bottom, (!showsCloseButton && layoutMetrics.bottomClearance(theme: theme) > 40) ? theme.spacing.dockClearanceHeight : 0)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .task {
            await viewModel.setSpectrumAnalysisEnabled(policy.shouldRunFFTAnalysis)
            if policy.shouldRunFFTAnalysis {
                currentFrame = viewModel.captureSpectrumFrame(bandCount: 48)
            }
        }
        .onChange(of: policy.shouldRunFFTAnalysis) { _, shouldRun in
            Task {
                await viewModel.setSpectrumAnalysisEnabled(shouldRun)
                if !shouldRun {
                    currentFrame = .silent
                }
            }
        }
        .onDisappear {
            Task {
                await viewModel.setSpectrumAnalysisEnabled(false)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name.NSProcessInfoPowerStateDidChange)) { _ in
            isLowPowerModeEnabled = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .onReceive(NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)) { _ in
            thermalState = ProcessInfo.processInfo.thermalState
        }
    }

    private func advanceAudioFrameAndPhysics(at now: TimeInterval, policy: VisualizerPerformancePolicy) {
        guard policy.shouldRunFFTAnalysis else { return }
        let frame = viewModel.captureSpectrumFrame(bandCount: 48)
        currentFrame = frame

        // 更新峰值下落帽
        if peakHolds.count != frame.spectrumBands.count {
            peakHolds = frame.spectrumBands
        } else {
            for idx in 0..<frame.spectrumBands.count {
                let target = frame.spectrumBands[idx]
                if target >= peakHolds[idx] {
                    peakHolds[idx] = target
                } else {
                    peakHolds[idx] = max(0, peakHolds[idx] - 0.016)
                }
            }
        }

        let dt = lastStepTimestamp > 0 ? (now - lastStepTimestamp) : policy.minimumInterval
        lastStepTimestamp = now
        particleState.step(
            dt: dt,
            lowEnergy: frame.lowBandEnergy,
            midEnergy: frame.midBandEnergy,
            highEnergy: frame.highBandEnergy,
            activeCount: policy.maxParticleCount
        )
    }

    private func topBar(
        activeCount: Int,
        isPlaying: Bool,
        policy: VisualizerPerformancePolicy,
        isEn: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack(alignment: .top, spacing: theme.spacing.md) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text("SPECTRUM · REALTIME FFT")
                            .font(theme.typography.eyebrow)
                            .foregroundStyle(theme.colors.accentMist)
                            .tracking(1.6)
                        AcousticBadge(
                            text: policy.badgeTitle(isEnglish: isEn),
                            tone: policy.tier == .ultra60fps ? .amber : .neutral,
                            showsIndicatorDot: policy.shouldRunFFTAnalysis
                        )
                    }
                    Text(viewModel.activeSoundscapeTitle)
                        .font(theme.typography.displayTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text(isPlaying
                        ? (isEn
                            ? "Live PCM FFT (\(activeCount) layers) · Tap canvas to toggle controls"
                            : "正在实时分析 \(activeCount) 路混音内核 PCM 频谱 · 轻触空白处隐藏控件")
                        : (isEn
                            ? "Standby · Tap play below to awaken real audio spectrum"
                            : "待机状态 · 轻触下方播放键唤醒真实混音频谱"))
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                }

                Spacer(minLength: 8)

                HStack(spacing: theme.spacing.xs) {
                    if !showsCloseButton {
                        Button(action: onOpenShortcuts) {
                            Image(systemName: "keyboard")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(theme.colors.textSecondary)
                                .frame(width: 38, height: 38)
                                .acousticRecessedWell()
                        }
                        .buttonStyle(.plain)
                        .hushPillHoverEffect()
                        .accessibilityLabel(isEn ? "Keyboard Shortcuts" : "键盘快捷键")
                    } else {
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
                    }
                }
            }

            // 模式选择器（支持横滑自适应 5 大真实音频可视化模式）
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: theme.spacing.xs) {
                    ForEach(IPadVisualizerMode.allCases) { mode in
                        let isSelected = mode == selectedMode
                        Button {
                            selectedMode = mode
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: mode.symbolName)
                                    .font(.system(size: 12, weight: .semibold))
                                Text(mode.displayTitle(isEnglish: isEn))
                                    .font(theme.typography.caption.weight(.semibold))
                            }
                            .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 38)
                            .background {
                                Capsule(style: .continuous)
                                    .fill(isSelected ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                                    .overlay {
                                        if !isSelected {
                                            Capsule(style: .continuous)
                                                .strokeBorder(theme.colors.borderSubtle, lineWidth: 1)
                                        }
                                    }
                            }
                        }
                        .buttonStyle(.plain)
                        .hushPillHoverEffect()
                    }
                }
            }
        }
    }

    private func bottomTransportConsole(activeLayers: [SoundLayer], isPlaying: Bool, isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            // 实时低 / 中 / 高三频能量遥测条
            HStack(spacing: theme.spacing.md) {
                bandEnergyPill(label: "LOW", value: currentFrame.lowBandEnergy, color: theme.colors.accentAmber)
                bandEnergyPill(label: "MID", value: currentFrame.midBandEnergy, color: theme.colors.accentMist)
                bandEnergyPill(label: "HIGH", value: currentFrame.highBandEnergy, color: theme.colors.accentBotanical)
                Spacer()
                if !activeLayers.isEmpty {
                    Text("\(activeLayers.count) \(isEn ? "tracks" : "声轨")")
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(theme.colors.textMuted)
                }
            }

            HStack(spacing: theme.spacing.md) {
                Button {
                    Task { await viewModel.toggleMasterPlayback() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        Text(isPlaying
                            ? (isEn ? "Pause" : "暂停声景")
                            : (isEn ? "Play" : "播放声景"))
                            .font(theme.typography.sectionTitle)
                    }
                    .foregroundStyle(theme.colors.onAccentText)
                    .padding(.horizontal, 22)
                    .frame(minHeight: 46)
                    .background(Capsule(style: .continuous).fill(theme.colors.accentAmber))
                }
                .buttonStyle(.plain)
                .hushPillHoverEffect()

                AcousticFader(
                    title: isEn ? "Master Gain" : "主控输出增益",
                    value: viewModel.masterVolume,
                    accentColor: theme.colors.accentMist,
                    valueText: "\(Int((viewModel.masterVolume * 100).rounded()))%"
                ) { next in
                    Task { await viewModel.setMasterVolume(next) }
                } onDetent: {
                    viewModel.triggerSliderDetentHaptic()
                } onEditingEnded: {
                    viewModel.commitPreferencesSnapshot()
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: isPlaying)
    }

    private func bandEnergyPill(label: String, value: Float, color: Color) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(color)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(theme.colors.surfacePrimary)
                    Capsule()
                        .fill(color)
                        .frame(width: max(3, geo.size.width * CGFloat(min(max(value, 0), 1))))
                }
            }
            .frame(width: 48, height: 6)
        }
    }
}
