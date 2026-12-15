import SwiftUI

/// 【职责说明】：声景工作室主页面（Tab 1），采用纯声明式渲染组合「混音台」与「声景库」双视图及自定义弹窗。
/// 【设计模式】：纯表现层容器视图（Pure Presentation View）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)，全部业务逻辑与持久化调度严格收口在 `SoundscapeStudioViewModel`。
public struct SoundscapeStudioView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var sectionIndicatorNamespace

    private let viewModel: SoundscapeStudioViewModel
    private let designFactory: HushDesignFactoryProtocol
    private let embeddedInSplitView: Bool

    @State private var isMixerDropTargeted: Bool = false

    /// 【业务意图】：装配声景工作室完整视图。
    /// 【边界条件】：依赖注入 ViewModel 与抽象设计系统工厂；在 iPad 三栏模式下自动隐藏冗余子分段栏。
    /// 【副作用】：无副作用。
    public init(
        viewModel: SoundscapeStudioViewModel,
        designFactory: HushDesignFactoryProtocol,
        embeddedInSplitView: Bool = false
    ) {
        self.viewModel = viewModel
        self.designFactory = designFactory
        self.embeddedInSplitView = embeddedInSplitView
    }

    public var body: some View {
        @Bindable var bindableVM = viewModel

        ZStack(alignment: .top) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: theme.spacing.lg) {
                    headerSection
                    if !embeddedInSplitView {
                        sectionSwitcher
                    }

                    if let banner = viewModel.statusBannerMessage {
                        errorBanner(banner)
                    }

                    if embeddedInSplitView {
                        mixerContent
                    } else {
                        switch viewModel.selectedSection {
                        case .mixer:
                            mixerContent
                        case .library:
                            SoundscapeLibraryView(
                                soundscapes: viewModel.filteredSoundscapes,
                                creatorExclusiveSoundscapes: viewModel.creatorExclusiveSoundscapes,
                                isCreatorUnlocked: viewModel.isCreatorUnlocked,
                                activeSoundscapeID: viewModel.activeSoundscapeID,
                                selectedFilter: viewModel.libraryFilter,
                                canSaveCurrentMix: !viewModel.enabledLayers.isEmpty,
                                onSelectFilter: { filter in
                                    viewModel.selectLibraryFilter(filter)
                                },
                                onSelectSoundscape: { soundscape in
                                    Task { await viewModel.selectSoundscape(soundscape, autoPlay: true) }
                                },
                                onSelectCreatorSoundscape: { soundscape in
                                    Task { await viewModel.selectCreatorExclusiveSoundscape(soundscape) }
                                },
                                onToggleFavorite: { soundscape in
                                    Task { await viewModel.toggleFavorite(for: soundscape) }
                                },
                                onRenameSoundscape: { soundscape in
                                    viewModel.presentRenameSheet(for: soundscape)
                                },
                                onDeleteSoundscape: { soundscape in
                                    viewModel.requestDelete(soundscape)
                                },
                                onCreateFromCurrentMix: {
                                    viewModel.presentSaveCurrentMixSheet()
                                },
                                onShareSoundscape: { soundscape in
                                    Task { await viewModel.presentShareCard(for: soundscape) }
                                },
                                onShareCode: { soundscape in
                                    viewModel.presentShareCodeSheet(for: soundscape)
                                },
                                onRemixSoundscape: { soundscape in
                                    Task { await viewModel.remixSoundscape(soundscape) }
                                },
                                onOpenImportCode: {
                                    viewModel.presentImportShareCodeSheet(isEnglish: language.effectiveLanguage() == .en)
                                },
                                onMergeIntoMixer: { soundscape in
                                    Task {
                                        await viewModel.mergeSoundscapeLayersFromDrop(
                                            SoundscapeDragPayload(soundscape: soundscape)
                                        )
                                    }
                                }
                            )
                        }
                    }
                }
                .padding(.horizontal, theme.spacing.lg)
                .padding(.top, theme.spacing.lg)
                .padding(.bottom, layoutMetrics.bottomClearance(theme: theme))
            }

            if let toast = viewModel.toastMessage {
                toastBanner(toast)
                    .padding(.top, theme.spacing.xs)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(HushAccessibilityID.Studio.root)
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82), value: viewModel.toastMessage)
        .task {
            await viewModel.loadInitialState()
        }
        .sheet(isPresented: $bindableVM.isSleepTimerSheetPresented) {
            if let sleepTimer = viewModel.sleepTimer {
                ScrollView(.vertical, showsIndicators: false) {
                    SleepTimerPanelView(
                        controller: sleepTimer,
                        activeSoundscapeID: viewModel.activeSoundscapeID,
                        activeSoundscapeName: viewModel.activeSoundscapeTitle,
                        fallbackLayers: viewModel.layers,
                        onDetent: {
                            viewModel.triggerSliderDetentHaptic()
                        },
                        onCloseSheet: {
                            viewModel.isSleepTimerSheetPresented = false
                        }
                    )
                    .padding(theme.spacing.lg)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .acousticCanvasBackground()
                .environment(\.hushTheme, theme)
                .preferredColorScheme(theme.preferredColorScheme)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
        }
        .sheet(
            isPresented: $bindableVM.isSoundDesignStudioPresented,
            onDismiss: {
                Task { await viewModel.handleSoundDesignDismissed() }
            }
        ) {
            if let designVM = viewModel.activeSoundDesignViewModel {
                SoundDesignStudioView(viewModel: designVM)
                    .environment(\.hushTheme, theme)
                    .preferredColorScheme(theme.preferredColorScheme)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $bindableVM.isReverbSheetPresented) {
            ReverbBusPanelView(
                config: Binding(
                    get: { viewModel.reverbConfig },
                    set: { next in
                        Task { await viewModel.updateReverbConfig(next) }
                    }
                ),
                activeSendLayerCount: viewModel.activeReverbSendLayerCount,
                onChanged: { next in
                    Task { await viewModel.updateReverbConfig(next) }
                },
                onDetent: {
                    viewModel.triggerSliderDetentHaptic()
                }
            )
            .environment(\.hushTheme, theme)
            .preferredColorScheme(theme.preferredColorScheme)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(
            isPresented: $bindableVM.isMixExportSheetPresented,
            onDismiss: {
                viewModel.handleMixExportDismissed()
            }
        ) {
            if let exportVM = viewModel.activeMixExportViewModel {
                MixExportSheetView(
                    viewModel: exportVM,
                    studioFallbackTitle: viewModel.activeSoundscapeTitle
                )
                .environment(\.hushTheme, theme)
                .preferredColorScheme(theme.preferredColorScheme)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
        }
        .sheet(item: $bindableVM.editorMode) { mode in
            let previewLayers: [SoundLayer] = {
                switch mode {
                case .create:
                    return viewModel.enabledLayers
                case .rename(let soundscape):
                    return soundscape.layers.filter { !$0.isMuted }
                }
            }()

            SoundscapeEditorSheet(
                mode: mode,
                previewLayers: previewLayers,
                onSubmit: { name, subtitle in
                    Task { await viewModel.submitEditor(name: name, subtitle: subtitle) }
                }
            )
            .environment(\.hushTheme, theme)
            .preferredColorScheme(theme.preferredColorScheme)
        }
        .sheet(item: $bindableVM.sharingSoundscape) { soundscape in
            SoundscapeShareCardSheet(
                soundscape: soundscape,
                overview: viewModel.sharingOverviewSnapshot
            )
            .environment(\.hushTheme, theme)
            .preferredColorScheme(theme.preferredColorScheme)
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(item: $bindableVM.activeShareCodeViewModel) { shareVM in
            SoundscapeShareSheetView(viewModel: shareVM)
                .environment(\.hushTheme, theme)
                .environment(\.hushLanguage, language)
                .preferredColorScheme(theme.preferredColorScheme)
        }
        .sheet(item: $bindableVM.activeImportCodeViewModel) { importVM in
            SoundscapeImportSheetView(viewModel: importVM)
                .environment(\.hushTheme, theme)
                .environment(\.hushLanguage, language)
                .preferredColorScheme(theme.preferredColorScheme)
        }
        .sheet(isPresented: $bindableVM.isPaywallPresented) {
            if let entitlementManager = viewModel.entitlementManager {
                HushPaywallView(entitlementManager: entitlementManager)
                    .environment(\.hushTheme, theme)
                    .environment(\.hushLanguage, language)
                    .preferredColorScheme(theme.preferredColorScheme)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
        .fullScreenCover(isPresented: $bindableVM.isVisualizerPresented) {
            IPadFullScreenVisualizerView(
                viewModel: viewModel,
                showsCloseButton: true
            )
            .environment(\.hushTheme, theme)
            .environment(\.hushLanguage, language)
            .preferredColorScheme(theme.preferredColorScheme)
        }
        .confirmationDialog(
            "确认删除自定义声景？",
            isPresented: Binding(
                get: { viewModel.pendingDeleteSoundscape != nil },
                set: { isPresented in
                    if !isPresented { viewModel.cancelDelete() }
                }
            ),
            titleVisibility: .visible
        ) {
            Button("删除「\(viewModel.pendingDeleteSoundscape?.name ?? "")」", role: .destructive) {
                Task { await viewModel.confirmDelete() }
            }
            Button("取消", role: .cancel) {
                viewModel.cancelDelete()
            }
        } message: {
            Text("删除后将从本地声景库中永久移除，当前工作台正在播放的声音不受影响。")
        }
    }

    /// 【业务意图】：渲染工作室顶部眉标、当前激活声景大标题、微调状态提示及引擎铭牌。
    /// 【边界条件】：无外部状态修改。
    /// 【副作用】：纯视图拼装。
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: theme.spacing.xs) {
            HStack(alignment: .center) {
                Text("HUSH · ATELIER")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Spacer()
                if let sleepTimer = viewModel.sleepTimer {
                    Button {
                        viewModel.isSleepTimerSheetPresented = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: sleepTimer.isRunning ? "moon.stars.fill" : "moon.stars")
                                .font(.system(size: 11, weight: .semibold))
                            Text(sleepTimer.isRunning ? sleepTimer.formattedRemainingTime : "睡眠定时")
                                .font(theme.typography.eyebrow)
                        }
                        .foregroundStyle(sleepTimer.isRunning ? theme.colors.accentMist : theme.colors.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background {
                            Capsule(style: .continuous)
                                .fill(sleepTimer.isRunning ? theme.colors.accentMist.opacity(0.14) : theme.colors.surfacePrimary)
                                .overlay {
                                    Capsule(style: .continuous)
                                        .strokeBorder(
                                            sleepTimer.isRunning ? theme.colors.accentMist.opacity(0.35) : theme.colors.borderSubtle,
                                            lineWidth: theme.spacing.hairlineWidth
                                        )
                                }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("睡眠定时器")
                }

                Button {
                    viewModel.isVisualizerPresented = true
                } label: {
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.colors.accentAmber)
                        .frame(width: 30, height: 30)
                        .background {
                            Circle()
                                .fill(theme.colors.accentAmber.opacity(0.14))
                                .overlay {
                                    Circle().strokeBorder(theme.colors.borderSubtle, lineWidth: theme.spacing.hairlineWidth)
                                }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(language.effectiveLanguage() == .en ? "Spectrum Visualizer" : "声波可视化")

                AcousticBadge(
                    text: viewModel.engineState == .playing
                        ? "合成中 · \(viewModel.activeLayerCount) 轨"
                        : "引擎 \(viewModel.engineState.displayTitle)",
                    tone: viewModel.engineState == .playing ? .amber : .neutral
                )
            }

            HStack(alignment: .firstTextBaseline, spacing: theme.spacing.sm) {
                Text(viewModel.activeSoundscapeTitle)
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                    .lineLimit(1)

                if viewModel.hasUnsavedChanges {
                    Text("已微调")
                        .font(theme.typography.eyebrow)
                        .foregroundStyle(theme.colors.accentAmber)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule(style: .continuous)
                                .fill(theme.colors.accentAmber.opacity(0.14))
                        )
                }
            }
        }
    }

    /// 【业务意图】：渲染自定义弹性胶囊分段切换器（混音台 / 声景库）。
    /// 【边界条件】：使用 `matchedGeometryEffect` 实现丝滑过渡指示滑块。
    /// 【副作用】：切换工作室内部视图分页。
    private var sectionSwitcher: some View {
        HStack(spacing: 4) {
            ForEach(StudioSection.allCases) { section in
                let isSelected = viewModel.selectedSection == section
                Button {
                    if reduceMotion {
                        viewModel.selectSection(section)
                    } else {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
                            viewModel.selectSection(section)
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(section.title)
                            .font(theme.typography.sectionTitle)
                        if section == .library {
                            Text("\(viewModel.soundscapes.count)")
                                .font(theme.typography.telemetryMono)
                                .foregroundStyle(isSelected ? theme.colors.onAccentText.opacity(0.82) : theme.colors.textMuted)
                        }
                    }
                    .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 42)
                    .background {
                        if isSelected {
                            Capsule(style: .continuous)
                                .fill(theme.colors.accentAmber)
                                .matchedGeometryEffect(id: "StudioSectionPill", in: sectionIndicatorNamespace)
                        }
                    }
                    .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                .accessibilityIdentifier("hush.studio.section.\(section.rawValue)")
            }
        }
        .padding(4)
        .acousticRecessedWell()
    }

    /// 【业务意图】：组合工作室拓展功能胶囊条、主混音控制台卡片与全部独立声源交互卡片。
    /// 【边界条件】：各声源独立控制互不阻塞；拓展功能条保持紧凑高对比，不破坏原主控信息层级。
    /// 【副作用】：纯视图拼装。
    private var mixerContent: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            studioExtensionToolbar

            MasterConsoleCard(
                engineState: viewModel.engineState,
                activeLayerCount: viewModel.activeLayerCount,
                masterVolume: viewModel.masterVolume,
                canSaveMix: !viewModel.enabledLayers.isEmpty,
                onTogglePlay: {
                    Task { await viewModel.toggleMasterPlayback() }
                },
                onStop: {
                    Task { await viewModel.stopPlayback() }
                },
                onSaveMix: {
                    viewModel.presentSaveCurrentMixSheet()
                },
                onSilenceAll: {
                    Task { await viewModel.silenceAllLayers() }
                },
                onMasterVolumeChanged: { next in
                    Task { await viewModel.setMasterVolume(next) }
                },
                onSliderDetent: {
                    viewModel.triggerSliderDetentHaptic()
                },
                onMasterVolumeCommitted: {
                    viewModel.commitPreferencesSnapshot()
                }
            )

            let gridColumns = Array(
                repeating: GridItem(.flexible(), spacing: theme.spacing.sm),
                count: layoutMetrics.mixerGridColumns
            )

            LazyVGrid(columns: gridColumns, alignment: .leading, spacing: theme.spacing.sm) {
                ForEach(viewModel.layers) { layer in
                    SoundLayerCard(
                        layer: layer,
                        algorithmDescription: viewModel.algorithmDescriptions[layer.kind] ?? layer.kind.acousticCategory,
                        isEnginePlaying: viewModel.engineState == .playing,
                        onToggle: {
                            Task { await viewModel.toggleLayer(layer.kind) }
                        },
                        onVolumeChanged: { next in
                            Task { await viewModel.setLayerVolume(layer.kind, volume: next) }
                        },
                        onToneChanged: { next in
                            Task { await viewModel.setLayerTone(layer.kind, tone: next) }
                        },
                        onDetent: {
                            viewModel.triggerSliderDetentHaptic()
                        },
                        onEditingEnded: {
                            viewModel.commitPreferencesSnapshot()
                        },
                        onBinauralBandSelected: { band in
                            Task { await viewModel.selectBinauralBand(band) }
                        },
                        onBinauralCarrierChanged: { hz in
                            Task { await viewModel.setBinauralCarrierHz(hz) }
                        },
                        onBinauralBeatChanged: { hz in
                            Task { await viewModel.setBinauralBeatHz(hz) }
                        },
                        onSolo: {
                            Task { await viewModel.soloLayer(layer.kind) }
                        },
                        onResetParameters: {
                            Task { await viewModel.resetLayerParameters(layer.kind) }
                        },
                        onOpenInDesignLab: {
                            viewModel.presentSoundDesignStudio(for: layer.kind)
                        }
                    )
                    .draggable(SoundLayerDragPayload(layer: layer))
                    .dropDestination(for: SoundLayerDragPayload.self) { payloads, _ in
                        guard let incoming = payloads.first else { return false }
                        Task {
                            await viewModel.reorderLayer(movingID: incoming.layerID, beforeID: layer.id)
                        }
                        return true
                    }
                }
            }
            .padding(isMixerDropTargeted ? 6 : 0)
            .overlay {
                if isMixerDropTargeted {
                    RoundedRectangle(cornerRadius: theme.spacing.panelRadius, style: .continuous)
                        .strokeBorder(theme.colors.accentAmber, style: StrokeStyle(lineWidth: 2, dash: [8, 5]))
                        .allowsHitTesting(false)
                }
            }
            .dropDestination(for: SoundscapeDragPayload.self) { payloads, _ in
                guard let preset = payloads.first else { return false }
                Task { await viewModel.mergeSoundscapeLayersFromDrop(preset) }
                return true
            } isTargeted: { hovering in
                isMixerDropTargeted = hovering
            }
            .dropDestination(for: CustomSoundDragPayload.self) { payloads, _ in
                guard let custom = payloads.first else { return false }
                Task { await viewModel.applyCustomSoundFromDrop(custom) }
                return true
            }
        }
    }

    /// 【业务意图】：渲染位于主混音台上方的轻量扩展入口条，一键进入「声音设计」「空间混响」与「离线导出」。
    /// 【边界条件】：混响开启时动态点亮琥珀湿地百分比提示；支持动态字体与最小 44pt 触控高度。
    /// 【副作用】：触发子模态入口打开。
    private var studioExtensionToolbar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: theme.spacing.xs) {
                studioToolPill(
                    title: "声音设计",
                    icon: "waveform.and.magnifyingglass",
                    isActive: false
                ) {
                    viewModel.presentSoundDesignStudio()
                }

                let reverbWetPct = Int((viewModel.reverbConfig.wetMix * 100).rounded())
                studioToolPill(
                    title: viewModel.reverbConfig.isEnabled ? "混响 \(reverbWetPct)%" : "空间混响",
                    icon: "dot.radiowaves.left.and.right",
                    isActive: viewModel.reverbConfig.isEnabled
                ) {
                    viewModel.triggerSliderDetentHaptic()
                    viewModel.isReverbSheetPresented = true
                }

                studioToolPill(
                    title: "导出混音",
                    icon: "square.and.arrow.up",
                    isActive: false
                ) {
                    viewModel.presentMixExportSheet()
                }

                studioToolPill(
                    title: HushL10n.text(.shareCodeImportShort, language: language),
                    icon: "barcode.viewfinder",
                    isActive: false
                ) {
                    viewModel.presentImportShareCodeSheet(isEnglish: language.effectiveLanguage() == .en)
                }

                HelpContextualButton(
                    action: {
                        NotificationCenter.default.post(
                            name: .hushOpenContextualHelpTopic,
                            object: HelpTopicAnchor.studioMixing.rawValue
                        )
                    },
                    isEnglish: language.effectiveLanguage() == .en,
                    accessibilityIdentifier: "hush.studio.helpButton"
                )
            }
        }
    }

    private func studioToolPill(
        title: String,
        icon: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                Text(title)
                    .font(theme.typography.caption.weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isActive ? theme.colors.accentAmber : theme.colors.textSecondary)
            .padding(.horizontal, theme.spacing.sm)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                    .fill(isActive ? theme.colors.accentAmber.opacity(0.14) : theme.colors.surfacePrimary)
                    .overlay(
                        RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                            .strokeBorder(
                                isActive ? theme.colors.accentAmber.opacity(0.55) : theme.colors.borderSubtle,
                                lineWidth: 1
                            )
                    )
            )
        }
        .buttonStyle(.plain)
        .hushPillHoverEffect()
        .accessibilityLabel(title)
    }

    /// 【业务意图】：展示非致命状态报错横幅。
    /// 【边界条件】：仅在 `statusBannerMessage != nil` 时呈现。
    /// 【副作用】：纯视图拼装。
    private func errorBanner(_ message: String) -> some View {
        Text(message)
            .font(theme.typography.caption)
            .foregroundStyle(theme.colors.accentEmber)
            .padding(theme.spacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .acousticRecessedWell()
    }

    /// 【业务意图】：展示顶部悬浮操作反馈胶囊轻提示。
    /// 【边界条件】：不阻塞下方触摸滚动手势。
    /// 【副作用】：纯视图拼装。
    private func toastBanner(_ message: String) -> some View {
        AcousticBadge(text: message, tone: .amber, showsIndicatorDot: true)
            .padding(.horizontal, theme.spacing.md)
            .shadow(color: Color.black.opacity(0.45), radius: 12, x: 0, y: 6)
            .allowsHitTesting(false)
    }
}
