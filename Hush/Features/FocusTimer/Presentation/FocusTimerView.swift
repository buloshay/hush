import SwiftUI

/// 【职责说明】：专注计时中心主视图（Tab 2），纯粹声明式组合专注番茄仪盘、声景联动、完成庆祝与独立睡眠定时器。
/// 【设计模式】：纯表现层容器视图（Pure Presentation View）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)，全部业务逻辑均由 `FocusTimerViewModel` 承接。
public struct FocusTimerView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var modeIndicatorNamespace

    private let viewModel: FocusTimerViewModel
    private let designFactory: HushDesignFactoryProtocol

    /// 【业务意图】：装配专注计时中心视图。
    /// 【边界条件】：依赖注入 ViewModel 与抽象主题工厂。
    /// 【副作用】：无副作用。
    public init(
        viewModel: FocusTimerViewModel,
        designFactory: HushDesignFactoryProtocol
    ) {
        self.viewModel = viewModel
        self.designFactory = designFactory
    }

    public var body: some View {
        @Bindable var bindableVM = viewModel

        ZStack(alignment: .top) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: theme.spacing.lg) {
                    headerSection
                    modeSwitcher
                    wellnessEntriesStrip

                    switch viewModel.selectedMode {
                    case .focus:
                        focusModeContent
                    case .sleep:
                        SleepTimerPanelView(
                            controller: viewModel.sleepTimer,
                            activeSoundscapeID: viewModel.boundSoundscapeID,
                            activeSoundscapeName: viewModel.boundSoundscapeName,
                            fallbackLayers: viewModel.workingLayers,
                            onDetent: {
                                viewModel.triggerDetentHaptic()
                            }
                        )
                    }
                }
                .padding(.horizontal, theme.spacing.lg)
                .padding(.top, theme.spacing.lg)
                .padding(.bottom, layoutMetrics.bottomClearance(theme: theme))
            }

            if let toast = viewModel.toastMessage {
                AcousticBadge(text: toast, tone: .amber, showsIndicatorDot: true)
                    .padding(.top, theme.spacing.xs)
                    .shadow(color: Color.black.opacity(0.45), radius: 12, y: 6)
                    .allowsHitTesting(false)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82), value: viewModel.toastMessage)
        .task {
            await viewModel.loadInitialState()
        }
        .sheet(isPresented: $bindableVM.isSoundscapePickerPresented) {
            soundscapePickerSheet
                .environment(\.hushTheme, theme)
                .preferredColorScheme(theme.preferredColorScheme)
        }
        .fullScreenCover(
            isPresented: $bindableVM.isBreathingStudioPresented,
            onDismiss: {
                viewModel.handleBreathingStudioDismissed()
            }
        ) {
            if let breathingVM = viewModel.activeBreathingViewModel {
                BreathingStudioView(viewModel: breathingVM)
                    .environment(\.hushTheme, theme)
                    .preferredColorScheme(theme.preferredColorScheme)
            }
        }
        .sheet(
            isPresented: $bindableVM.isHealingProgramsPresented,
            onDismiss: {
                viewModel.handleHealingProgramsDismissed()
            }
        ) {
            if let programsVM = viewModel.activeHealingProgramsViewModel {
                HealingProgramsView(viewModel: programsVM)
                    .environment(\.hushTheme, theme)
                    .preferredColorScheme(theme.preferredColorScheme)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
        .sheet(
            isPresented: $bindableVM.isStoriesPresented,
            onDismiss: {
                viewModel.handleStoriesDismissed()
            }
        ) {
            if let storiesVM = viewModel.activeStoriesViewModel {
                BedtimeStoriesLibraryView(viewModel: storiesVM)
                    .environment(\.hushTheme, theme)
                    .preferredColorScheme(theme.preferredColorScheme)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $bindableVM.isCompletionSharePresented) {
            if let summary = viewModel.completionSummary {
                FocusCompletionShareCardSheet(
                    summary: summary,
                    streakDays: viewModel.currentStreakDaysForShare
                )
                .environment(\.hushTheme, theme)
                .preferredColorScheme(theme.preferredColorScheme)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
        }
        .confirmationDialog(
            "确认提前结束本次专注？",
            isPresented: $bindableVM.isAbandonConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("放弃专注并归档记录", role: .destructive) {
                Task { await viewModel.confirmAbandonFocus() }
            }
            .accessibilityIdentifier(HushAccessibilityID.Focus.confirmAbandonButton)
            Button("继续专注", role: .cancel) {
                viewModel.cancelAbandonFocus()
            }
        } message: {
            Text("当前已专注 \(SleepTimerController.format(seconds: viewModel.elapsedSeconds))，放弃后将停止声景并记为中断会话。")
        }
    }

    /// 【业务意图】：渲染顶部眉标、页面标题、历史归档计数与实时运行态铭牌。
    /// 【边界条件】：睡眠模式与专注模式自动展示各自激活状态。
    /// 【副作用】：纯视图拼装。
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: theme.spacing.xs) {
            HStack(alignment: .center) {
                Text("CHRONO · CHAMBER")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Spacer()
                if viewModel.selectedMode == .sleep || viewModel.sleepTimer.isRunning {
                    AcousticBadge(
                        text: viewModel.sleepTimer.isRunning
                            ? "助眠 \(viewModel.sleepTimer.formattedRemainingTime)"
                            : viewModel.sleepTimer.phase.displayTitle,
                        tone: .mist
                    )
                } else {
                    AcousticBadge(
                        text: viewModel.phase.displayTitle,
                        tone: viewModel.phase == .focusing ? .amber : .neutral
                    )
                }
            }

            HStack(alignment: .firstTextBaseline) {
                Text(viewModel.selectedMode.title)
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                Text("已归档 \(viewModel.recordedSessionsCount) 次")
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(theme.colors.textMuted)
            }
        }
    }

    /// 【业务意图】：渲染自定义胶囊分段切换器（专注计时 / 睡眠定时）。
    /// 【边界条件】：使用共享命名空间高亮胶囊指示器。
    /// 【副作用】：切换 `viewModel.selectedMode`。
    private var modeSwitcher: some View {
        HStack(spacing: 4) {
            ForEach(ChronoMode.allCases) { mode in
                let isSelected = viewModel.selectedMode == mode
                let accent = mode == .focus ? theme.colors.accentAmber : theme.colors.accentMist
                Button {
                    if reduceMotion {
                        viewModel.selectMode(mode)
                    } else {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
                            viewModel.selectMode(mode)
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: mode == .focus ? "scope" : "moon.stars")
                            .font(.system(size: 13, weight: .semibold))
                        Text(mode.title)
                            .font(theme.typography.sectionTitle)
                    }
                    .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 42)
                    .background {
                        if isSelected {
                            Capsule(style: .continuous)
                                .fill(accent)
                                .matchedGeometryEffect(id: "ChronoModePill", in: modeIndicatorNamespace)
                        }
                    }
                    .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                .accessibilityIdentifier("hush.focus.mode.\(mode.rawValue)")
            }
        }
        .padding(4)
        .acousticRecessedWell()
    }

    /// 【业务意图】：渲染轻量双入口条（呼吸引导 / 疗愈计划），保持主 Tab 导航简洁不拥挤。
    /// 【边界条件】：满足 >= 44pt 无障碍触控热区高度。
    /// 【副作用】：触发全屏呼吸工作室或疗愈计划抽屉。
    private var wellnessEntriesStrip: some View {
        HStack(spacing: theme.spacing.xs) {
            Button {
                viewModel.presentBreathingStudio()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "wind")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.colors.accentMist)
                    Text("呼吸引导训练")
                        .font(theme.typography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.textPrimary)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                        .fill(theme.colors.surfacePrimary)
                        .overlay {
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .strokeBorder(theme.colors.borderSubtle, lineWidth: 1)
                        }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("打开呼吸引导训练")
            .accessibilityIdentifier(HushAccessibilityID.Explore.breathingEntry)

            Button {
                viewModel.presentHealingPrograms()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "calendar.badge.checkmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.colors.accentAmber)
                    Text("疗愈计划")
                        .font(theme.typography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.textPrimary)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                        .fill(theme.colors.surfacePrimary)
                        .overlay {
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .strokeBorder(theme.colors.borderSubtle, lineWidth: 1)
                        }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("打开声景疗愈计划")

            Button {
                viewModel.presentBedtimeStories()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "book.closed.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.colors.accentMist)
                    Text("睡前故事")
                        .font(theme.typography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.textPrimary)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                        .fill(theme.colors.surfacePrimary)
                        .overlay {
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .strokeBorder(theme.colors.borderSubtle, lineWidth: 1)
                        }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("打开睡前故事与放松引导")
        }
    }

    /// 【业务意图】：组合专注模式核心内容（完成庆祝卡或仪盘 + 时长选择 + 动作按钮 + 声景联动卡）。
    /// 【边界条件】：根据 `phase` 与 `completionSummary` 自动切换视图结构。
    /// 【副作用】：纯视图拼装。
    @ViewBuilder
    private var focusModeContent: some View {
        if layoutMetrics.usesTwoColumnFocusLayout {
            HStack(alignment: .top, spacing: theme.spacing.lg) {
                VStack(alignment: .leading, spacing: theme.spacing.lg) {
                    if let summary = viewModel.completionSummary, viewModel.phase == .completed {
                        FocusCompletionOverlayCard(
                            summary: summary,
                            onStartAnother: {
                                Task { await viewModel.startAnotherRound() }
                            },
                            onDismiss: {
                                viewModel.dismissCompletionSummary()
                            },
                            onShareSummary: {
                                Task { await viewModel.presentCompletionShareSheet() }
                            }
                        )
                    } else {
                        AcousticChronoDial(
                            formattedTime: viewModel.formattedRemainingTime,
                            statusLabel: viewModel.phase.displayTitle,
                            subtitleLabel: "声景 · \(viewModel.boundSoundscapeName)",
                            progress: viewModel.progress,
                            isAnimating: viewModel.phase == .focusing || viewModel.phase == .fadingOut,
                            accentColor: theme.colors.accentAmber
                        )

                        focusTransportButtons
                    }
                }
                .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: theme.spacing.lg) {
                    if !viewModel.isFocusSessionActive {
                        focusDurationSelectorCard
                    }

                    FocusSoundscapeLinkCard(
                        soundscapeName: viewModel.boundSoundscapeName,
                        activeLayers: viewModel.activeWorkingLayers,
                        masterVolume: viewModel.masterVolume,
                        isSessionActive: viewModel.isFocusSessionActive,
                        isMixerExpanded: viewModel.isLiveMixerExpanded,
                        onOpenSoundscapePicker: {
                            viewModel.isSoundscapePickerPresented = true
                        },
                        onToggleMixerExpanded: {
                            viewModel.isLiveMixerExpanded.toggle()
                        },
                        onMasterVolumeChanged: { next in
                            Task { await viewModel.setLiveMasterVolume(next) }
                        },
                        onLayerVolumeChanged: { kind, next in
                            Task { await viewModel.setLiveLayerVolume(kind, volume: next) }
                        },
                        onSliderDetent: {
                            viewModel.triggerDetentHaptic()
                        },
                        onCommitMix: {
                            viewModel.commitLiveMixChanges()
                        }
                    )
                }
                .frame(maxWidth: .infinity)
            }
        } else {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                if let summary = viewModel.completionSummary, viewModel.phase == .completed {
                    FocusCompletionOverlayCard(
                        summary: summary,
                        onStartAnother: {
                            Task { await viewModel.startAnotherRound() }
                        },
                        onDismiss: {
                            viewModel.dismissCompletionSummary()
                        },
                        onShareSummary: {
                            Task { await viewModel.presentCompletionShareSheet() }
                        }
                    )
                } else {
                    AcousticChronoDial(
                        formattedTime: viewModel.formattedRemainingTime,
                        statusLabel: viewModel.phase.displayTitle,
                        subtitleLabel: "声景 · \(viewModel.boundSoundscapeName)",
                        progress: viewModel.progress,
                        isAnimating: viewModel.phase == .focusing || viewModel.phase == .fadingOut,
                        accentColor: theme.colors.accentAmber
                    )

                    if !viewModel.isFocusSessionActive {
                        focusDurationSelectorCard
                    }

                    focusTransportButtons
                }

                FocusSoundscapeLinkCard(
                    soundscapeName: viewModel.boundSoundscapeName,
                    activeLayers: viewModel.activeWorkingLayers,
                    masterVolume: viewModel.masterVolume,
                    isSessionActive: viewModel.isFocusSessionActive,
                    isMixerExpanded: viewModel.isLiveMixerExpanded,
                    onOpenSoundscapePicker: {
                        viewModel.isSoundscapePickerPresented = true
                    },
                    onToggleMixerExpanded: {
                        viewModel.isLiveMixerExpanded.toggle()
                    },
                    onMasterVolumeChanged: { next in
                        Task { await viewModel.setLiveMasterVolume(next) }
                    },
                    onLayerVolumeChanged: { kind, next in
                        Task { await viewModel.setLiveLayerVolume(kind, volume: next) }
                    },
                    onSliderDetent: {
                        viewModel.triggerDetentHaptic()
                    },
                    onCommitMix: {
                        viewModel.commitLiveMixChanges()
                    }
                )
            }
        }
    }

    /// 【业务意图】：渲染专注时长预设胶囊（15/25/45/60/90 分钟）与自定义 `AcousticFader`。
    /// 【边界条件】：仅在待机态展示。
    /// 【副作用】：更新 `viewModel.selectedFocusMinutes`。
    private var focusDurationSelectorCard: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            Text("专注时长设定")
                .font(theme.typography.sectionTitle)
                .foregroundStyle(theme.colors.textPrimary)

            HStack(spacing: theme.spacing.xs) {
                ForEach(FocusDurationPreset.allCases) { preset in
                    let isSelected = viewModel.selectedFocusMinutes == preset.rawValue
                    Button {
                        viewModel.selectFocusMinutes(preset.rawValue)
                    } label: {
                        Text(preset.label)
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 38)
                            .background {
                                Capsule(style: .continuous)
                                    .fill(isSelected ? theme.colors.accentAmber : theme.colors.surfaceRecessed)
                                    .overlay {
                                        if !isSelected {
                                            Capsule(style: .continuous)
                                                .strokeBorder(theme.colors.borderSubtle, lineWidth: theme.spacing.hairlineWidth)
                                        }
                                    }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                }
            }

            AcousticFader(
                title: "自定义专注时长",
                value: Double(viewModel.selectedFocusMinutes - 1) / 179.0,
                accentColor: theme.colors.accentAmber,
                valueText: "\(viewModel.selectedFocusMinutes) 分钟",
                onChanged: { ratio in
                    let mins = Int((ratio * 179.0).rounded()) + 1
                    viewModel.setCustomFocusMinutes(mins)
                },
                onDetent: {
                    viewModel.triggerDetentHaptic()
                },
                onEditingEnded: {
                    viewModel.commitCustomFocusMinutes()
                }
            )
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    /// 【业务意图】：根据当前状态机展示专注开始、暂停/继续与放弃确认入口按钮。
    /// 【边界条件】：`.fadingOut` 时禁用操作避免冲突。
    /// 【副作用】：触发 `FocusTimerViewModel` 对应状态迁移方法。
    @ViewBuilder
    private var focusTransportButtons: some View {
        switch viewModel.phase {
        case .idle, .completed, .sleeping:
            Button {
                Task { await viewModel.startFocus() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 14, weight: .bold))
                    Text("开始 \(viewModel.selectedFocusMinutes) 分钟专注")
                        .font(theme.typography.sectionTitle)
                }
                .foregroundStyle(theme.colors.onAccentText)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 52)
                .background {
                    RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                        .fill(theme.colors.accentAmber)
                        .shadow(color: theme.colors.accentAmber.opacity(0.30), radius: 12, y: 4)
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(HushAccessibilityID.Focus.startButton)

        case .focusing, .paused:
            let isPaused = viewModel.phase == .paused
            HStack(spacing: theme.spacing.sm) {
                Button {
                    viewModel.requestAbandonFocus()
                } label: {
                    Text("放弃")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.accentEmber)
                        .frame(width: 108, height: 52)
                        .background {
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .fill(theme.colors.accentEmber.opacity(0.12))
                                .overlay {
                                    RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                        .strokeBorder(theme.colors.accentEmber.opacity(0.32), lineWidth: theme.spacing.hairlineWidth)
                                }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(HushAccessibilityID.Focus.stopButton)

                Button {
                    Task {
                        if isPaused {
                            await viewModel.resumeFocus()
                        } else {
                            await viewModel.pauseFocus()
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isPaused ? "play.fill" : "pause.fill")
                            .font(.system(size: 14, weight: .bold))
                        Text(isPaused ? "继续专注" : "暂停专注")
                            .font(theme.typography.sectionTitle)
                    }
                    .foregroundStyle(theme.colors.onAccentText)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 52)
                    .background {
                        RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                            .fill(theme.colors.accentAmber)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(isPaused ? HushAccessibilityID.Focus.resumeButton : HushAccessibilityID.Focus.pauseButton)
            }

        case .fadingOut:
            HStack(spacing: 8) {
                ProgressView()
                    .tint(theme.colors.accentAmber)
                Text("专注达成 · 正在为您收声并归档...")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.accentAmber)
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 52)
            .acousticRecessedWell()
        }
    }

    /// 【业务意图】：构建自定义暗色声景选择抽屉，允许开跑前一键绑定任意预设或自建声景。
    /// 【边界条件】：点击任一卡片即绑定并收起弹窗。
    /// 【副作用】：刷新绑定声景配置。
    private var soundscapePickerSheet: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("LINK SOUNDSCAPE")
                        .font(theme.typography.eyebrow)
                        .foregroundStyle(theme.colors.accentMist)
                        .tracking(1.4)
                    Text("选择伴随声景")
                        .font(theme.typography.displayTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                }
                Spacer()
                Button {
                    viewModel.isSoundscapePickerPresented = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.colors.textSecondary)
                        .frame(width: 36, height: 36)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
            }

            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: theme.spacing.sm) {
                    ForEach(viewModel.availableSoundscapes) { soundscape in
                        let isSelected = soundscape.id == viewModel.boundSoundscapeID
                        Button {
                            Task { await viewModel.selectSoundscapeForFocus(soundscape) }
                        } label: {
                            HStack(spacing: theme.spacing.sm) {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Text(soundscape.name)
                                            .font(theme.typography.sectionTitle)
                                            .foregroundStyle(theme.colors.textPrimary)
                                        AcousticBadge(
                                            text: soundscape.isBuiltIn ? "精选" : "自建",
                                            tone: soundscape.isBuiltIn ? .mist : .amber,
                                            showsIndicatorDot: false
                                        )
                                    }
                                    Text(soundscape.subtitle)
                                        .font(theme.typography.caption)
                                        .foregroundStyle(theme.colors.textSecondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(theme.colors.accentAmber)
                                }
                            }
                            .padding(theme.spacing.md)
                            .acousticPanel(isHighlighted: isSelected)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(theme.spacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .acousticCanvasBackground()
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
