import SwiftUI

/// 【职责说明】：iPad 宽屏工作区三栏 `NavigationSplitView` 根外壳：左栏全局模块与快捷声景、中栏上下文学内容列表、右栏多列主控台与详情工作区。
/// 【设计模式】：三栏拆分容器协调器（Three-Column Split Shell）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题一致性与 Split View / 台前调度渐进适配原则。
public struct IPadSplitRootView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLayoutMetrics) private var layoutMetrics

    @Binding private var selection: IPadWorkspaceDestination
    @Binding private var profileSection: IPadProfileSection

    private let container: AppContainer
    private let studioViewModel: SoundscapeStudioViewModel
    private let exploreViewModel: ExploreContentViewModel
    private let storiesViewModel: BedtimeStoriesViewModel
    private let focusTimerViewModel: FocusTimerViewModel
    private let profileViewModel: ProfileViewModel
    private let compareViewModel: SoundscapeCompareViewModel
    private let metronomeViewModel: MetronomeViewModel
    private let dailyRadioViewModel: DailyRadioViewModel
    private let soundBathViewModel: SoundBathViewModel
    private let soundscapeMarketViewModel: SoundscapeMarketViewModel
    private let focusGrowthViewModel: FocusGrowthViewModel
    private let seasonalShowcaseViewModel: SeasonalShowcaseViewModel
    private let yearInReviewViewModel: YearInReviewViewModel
    private let helpCenterViewModel: HelpCenterViewModel
    private let onOpenShortcuts: () -> Void

    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var embeddedSoundDesignVM: SoundDesignStudioViewModel?
    @State private var embeddedAchievementVM: AchievementGalleryViewModel?
    @State private var embeddedThemeSelectionVM: ThemeSelectionViewModel?

    /// 【业务意图】：装配 iPad 三栏工作台根视图。
    /// 【边界条件】：根据窗口当前实时可用宽度自动调整三栏展开/双栏折叠，适配台前调度与任意 Split View 比例。
    /// 【副作用】：维护轻量本地子面板 ViewModel 缓存与分栏可见性状态。
    public init(
        selection: Binding<IPadWorkspaceDestination>,
        profileSection: Binding<IPadProfileSection>,
        container: AppContainer,
        studioViewModel: SoundscapeStudioViewModel,
        exploreViewModel: ExploreContentViewModel,
        storiesViewModel: BedtimeStoriesViewModel,
        focusTimerViewModel: FocusTimerViewModel,
        profileViewModel: ProfileViewModel,
        compareViewModel: SoundscapeCompareViewModel,
        metronomeViewModel: MetronomeViewModel,
        dailyRadioViewModel: DailyRadioViewModel,
        soundBathViewModel: SoundBathViewModel,
        soundscapeMarketViewModel: SoundscapeMarketViewModel,
        focusGrowthViewModel: FocusGrowthViewModel,
        seasonalShowcaseViewModel: SeasonalShowcaseViewModel,
        yearInReviewViewModel: YearInReviewViewModel,
        helpCenterViewModel: HelpCenterViewModel,
        onOpenShortcuts: @escaping () -> Void
    ) {
        self._selection = selection
        self._profileSection = profileSection
        self.container = container
        self.studioViewModel = studioViewModel
        self.exploreViewModel = exploreViewModel
        self.storiesViewModel = storiesViewModel
        self.focusTimerViewModel = focusTimerViewModel
        self.profileViewModel = profileViewModel
        self.compareViewModel = compareViewModel
        self.metronomeViewModel = metronomeViewModel
        self.dailyRadioViewModel = dailyRadioViewModel
        self.soundBathViewModel = soundBathViewModel
        self.soundscapeMarketViewModel = soundscapeMarketViewModel
        self.focusGrowthViewModel = focusGrowthViewModel
        self.seasonalShowcaseViewModel = seasonalShowcaseViewModel
        self.yearInReviewViewModel = yearInReviewViewModel
        self.helpCenterViewModel = helpCenterViewModel
        self.onOpenShortcuts = onOpenShortcuts
    }

    public var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            IPadSidebarView(
                selection: $selection,
                studioViewModel: studioViewModel,
                focusTimerViewModel: focusTimerViewModel,
                onOpenShortcuts: onOpenShortcuts
            )
            .navigationSplitViewColumnWidth(min: 220, ideal: 256, max: 296)
        } content: {
            middleContentColumn
                .navigationSplitViewColumnWidth(min: 250, ideal: 310, max: 370)
        } detail: {
            detailConsoleColumn
        }
        .navigationSplitViewStyle(.balanced)
        .onAppear {
            syncColumnVisibility(prefersAll: layoutMetrics.prefersAllSplitColumns)
        }
        .onChange(of: layoutMetrics.prefersAllSplitColumns) { _, prefersAll in
            syncColumnVisibility(prefersAll: prefersAll)
        }
        .onChange(of: selection) { _, next in
            prepareEmbeddedResourcesIfNeeded(for: next)
            if !layoutMetrics.prefersAllSplitColumns {
                columnVisibility = .doubleColumn
            }
        }
        .task {
            await studioViewModel.loadInitialState()
            prepareEmbeddedResourcesIfNeeded(for: selection)
        }
    }

    // MARK: - 中栏内容（随工作区目的地动态切换）

    @ViewBuilder
    private var middleContentColumn: some View {
        switch selection {
        case .studio, .soundDesign:
            studioLibraryAndCustomSoundsColumn
        case .explore:
            exploreFilterRailColumn
        case .stories:
            storiesQuickPickColumn
        case .focus:
            focusModeQuickRailColumn
        case .profile:
            profileSectionsColumn
        case .visualizer:
            visualizerTelemetryColumn
        case .compareAB:
            comparePresetSourceColumn
        case .metronome:
            metronomePresetsColumn
        case .radio:
            radioMoodQuickColumn
        case .soundBath:
            soundBathProgramsColumn
        case .soundscapeMarket, .focusGrowth, .seasonal, .yearInReview, .helpCenter, .achievements, .themeCenter, .settings, .shortcuts:
            workspaceQuickControlColumn
        }
    }

    private var studioLibraryAndCustomSoundsColumn: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("LIBRARY · DRAG & DROP")
                        .font(theme.typography.eyebrow)
                        .foregroundStyle(theme.colors.accentMist)
                        .tracking(1.4)
                    Text("声景库与音色")
                        .font(theme.typography.displayTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text("点击即时切换；拖拽任意卡片到右侧混音台即可叠加声层。")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                }

                SoundscapeLibraryView(
                    soundscapes: studioViewModel.filteredSoundscapes,
                    creatorExclusiveSoundscapes: studioViewModel.creatorExclusiveSoundscapes,
                    isCreatorUnlocked: studioViewModel.isCreatorUnlocked,
                    activeSoundscapeID: studioViewModel.activeSoundscapeID,
                    selectedFilter: studioViewModel.libraryFilter,
                    canSaveCurrentMix: !studioViewModel.enabledLayers.isEmpty,
                    onSelectFilter: { filter in
                        studioViewModel.selectLibraryFilter(filter)
                    },
                    onSelectSoundscape: { soundscape in
                        Task { await studioViewModel.selectSoundscape(soundscape, autoPlay: true) }
                    },
                    onSelectCreatorSoundscape: { soundscape in
                        Task { await studioViewModel.selectCreatorExclusiveSoundscape(soundscape) }
                    },
                    onToggleFavorite: { soundscape in
                        Task { await studioViewModel.toggleFavorite(for: soundscape) }
                    },
                    onRenameSoundscape: { soundscape in
                        studioViewModel.presentRenameSheet(for: soundscape)
                    },
                    onDeleteSoundscape: { soundscape in
                        studioViewModel.requestDelete(soundscape)
                    },
                    onCreateFromCurrentMix: {
                        studioViewModel.presentSaveCurrentMixSheet()
                    },
                    onShareSoundscape: { soundscape in
                        Task { await studioViewModel.presentShareCard(for: soundscape) }
                    },
                    onShareCode: { soundscape in
                        studioViewModel.presentShareCodeSheet(for: soundscape)
                    },
                    onRemixSoundscape: { soundscape in
                        Task { await studioViewModel.remixSoundscape(soundscape) }
                    },
                    onOpenImportCode: {
                        studioViewModel.presentImportShareCodeSheet(
                            isEnglish: container.languageManager.selectedLanguage.effectiveLanguage() == .en
                        )
                    },
                    forceSingleColumn: true
                )

                if !studioViewModel.savedCustomSounds.isEmpty {
                    VStack(alignment: .leading, spacing: theme.spacing.xs) {
                        Text("自定声音配方（可拖入混音台）")
                            .font(theme.typography.sectionTitle)
                            .foregroundStyle(theme.colors.textPrimary)

                        ForEach(studioViewModel.savedCustomSounds) { customSound in
                            Button {
                                Task { await studioViewModel.applyCustomSound(customSound) }
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "waveform.and.magnifyingglass")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(theme.colors.accentAmber)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(customSound.name)
                                            .font(theme.typography.caption.weight(.semibold))
                                            .foregroundStyle(theme.colors.textPrimary)
                                        Text(customSound.baseKind.displayName)
                                            .font(theme.typography.telemetryMono)
                                            .foregroundStyle(theme.colors.textMuted)
                                    }
                                    Spacer()
                                }
                                .padding(theme.spacing.sm)
                                .acousticRecessedWell()
                            }
                            .buttonStyle(.plain)
                            .hushPointerHoverEffect(hoverScale: 1.01, cornerRadius: 14)
                            .draggable(CustomSoundDragPayload(customSound: customSound))
                            .contextMenu {
                                Button {
                                    Task { await studioViewModel.applyCustomSound(customSound) }
                                } label: {
                                    Label("接入主混音台", systemImage: "plus.circle")
                                }
                                Button {
                                    selection = .soundDesign
                                    Task {
                                        await embeddedSoundDesignVM?.loadCustomSound(customSound)
                                    }
                                } label: {
                                    Label("在声音设计中编辑", systemImage: "tuningfork")
                                }
                            }
                        }
                    }
                }
            }
            .padding(theme.spacing.md)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
    }

    private var exploreFilterRailColumn: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                Text("DISCOVERY · SCENARIOS")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.4)
                Text("内容筛选捷径")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)

                ForEach(ExploreContentSegment.allCases) { seg in
                    let active = exploreViewModel.selectedSegment == seg
                    Button {
                        exploreViewModel.selectSegment(seg)
                    } label: {
                        HStack {
                            Text(seg.displayName(language: container.languageManager.selectedLanguage))
                                .font(theme.typography.sectionTitle)
                                .foregroundStyle(active ? theme.colors.onAccentText : theme.colors.textPrimary)
                            Spacer()
                        }
                        .padding(theme.spacing.sm)
                        .background {
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .fill(active ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                        }
                    }
                    .buttonStyle(.plain)
                    .hushPillHoverEffect()
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("情境快选")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                    ForEach(ContentScenarioTag.allCases) { tag in
                        let selected = exploreViewModel.selectedScenario == tag
                        Button {
                            exploreViewModel.toggleScenario(tag)
                        } label: {
                            HStack {
                                Image(systemName: tag.symbolName)
                                    .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.accentMist)
                                Text(tag.displayName(language: container.languageManager.selectedLanguage))
                                    .font(theme.typography.body)
                                    .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.textPrimary)
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .frame(minHeight: 38)
                            .background {
                                RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                    .fill(selected ? theme.colors.accentMist : theme.colors.surfaceRecessed)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(theme.spacing.md)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
    }

    private var storiesQuickPickColumn: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                Text("NIGHT READER · SHELF")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.4)
                Text("夜读体裁分类")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)

                Button {
                    if storiesViewModel.showsFavoritesOnly { storiesViewModel.toggleFavoritesFilter() }
                    storiesViewModel.selectKind(nil)
                } label: {
                    HStack {
                        Text("全部藏书（\(storiesViewModel.allStories.count)）")
                            .font(theme.typography.sectionTitle)
                        Spacer()
                    }
                    .foregroundStyle(storiesViewModel.selectedKind == nil ? theme.colors.onAccentText : theme.colors.textPrimary)
                    .padding(theme.spacing.sm)
                    .background(
                        RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                            .fill(storiesViewModel.selectedKind == nil ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                    )
                }
                .buttonStyle(.plain)

                ForEach(StoryKind.allCases) { kind in
                    let active = storiesViewModel.selectedKind == kind
                    Button {
                        storiesViewModel.selectKind(kind)
                    } label: {
                        HStack {
                            Text(kind.displayName(language: container.languageManager.selectedLanguage))
                                .font(theme.typography.sectionTitle)
                            Spacer()
                        }
                        .foregroundStyle(active ? theme.colors.onAccentText : theme.colors.textPrimary)
                        .padding(theme.spacing.sm)
                        .background(
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .fill(active ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(theme.spacing.md)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
    }

    private var focusModeQuickRailColumn: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                Text("CHRONO · PRESETS")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.4)
                Text("模式与快速时长")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)

                ForEach(ChronoMode.allCases) { mode in
                    let isSelected = focusTimerViewModel.selectedMode == mode
                    Button {
                        focusTimerViewModel.selectMode(mode)
                    } label: {
                        HStack {
                            Image(systemName: mode == .focus ? "scope" : "moon.zzz.fill")
                                .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.accentAmber)
                            Text(mode.title)
                                .font(theme.typography.sectionTitle)
                                .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textPrimary)
                            Spacer()
                        }
                        .padding(theme.spacing.md)
                        .background {
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .fill(isSelected ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                        }
                    }
                    .buttonStyle(.plain)
                    .hushPillHoverEffect()
                }

                VStack(alignment: .leading, spacing: theme.spacing.xs) {
                    Text("快速专注预设")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)

                    ForEach(FocusDurationPreset.allCases) { preset in
                        let isSelected = focusTimerViewModel.selectedFocusMinutes == preset.rawValue
                        Button {
                            focusTimerViewModel.selectMode(.focus)
                            focusTimerViewModel.selectFocusMinutes(preset.rawValue)
                        } label: {
                            HStack {
                                Text(preset.label)
                                    .font(theme.typography.telemetryMono)
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                }
                            }
                            .foregroundStyle(isSelected ? theme.colors.accentAmber : theme.colors.textSecondary)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 40)
                            .acousticRecessedWell()
                        }
                        .buttonStyle(.plain)
                        .hushPillHoverEffect()
                    }
                }
                .padding(theme.spacing.md)
                .acousticPanel(isHighlighted: false)

                Button {
                    focusTimerViewModel.presentBreathingStudio()
                } label: {
                    HStack {
                        Image(systemName: "wind")
                            .foregroundStyle(theme.colors.accentMist)
                        Text("启动呼吸引导室")
                            .font(theme.typography.sectionTitle)
                            .foregroundStyle(theme.colors.textPrimary)
                        Spacer()
                        Text("⌘⇧B")
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(theme.colors.textMuted)
                    }
                    .padding(theme.spacing.md)
                    .acousticPanel(isHighlighted: false)
                }
                .buttonStyle(.plain)
                .hushPointerHoverEffect()

                Button {
                    focusTimerViewModel.presentHealingPrograms()
                } label: {
                    HStack {
                        Image(systemName: "leaf.fill")
                            .foregroundStyle(theme.colors.accentBotanical)
                        Text("打开声景疗愈计划")
                            .font(theme.typography.sectionTitle)
                            .foregroundStyle(theme.colors.textPrimary)
                        Spacer()
                        Text("⌘⇧P")
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(theme.colors.textMuted)
                    }
                    .padding(theme.spacing.md)
                    .acousticPanel(isHighlighted: false)
                }
                .buttonStyle(.plain)
                .hushPointerHoverEffect()
            }
            .padding(theme.spacing.md)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
    }

    private var profileSectionsColumn: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                Text("ANALYTICS · SECTIONS")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.4)
                Text("数据视图分区")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)

                ForEach(IPadProfileSection.allCases) { sec in
                    let isSelected = profileSection == sec
                    Button {
                        profileSection = sec
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: sec.symbolName)
                                .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.accentAmber)
                            Text(sec.title)
                                .font(theme.typography.sectionTitle)
                                .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textPrimary)
                            Spacer()
                        }
                        .padding(theme.spacing.md)
                        .background {
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .fill(isSelected ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                        }
                    }
                    .buttonStyle(.plain)
                    .hushPillHoverEffect()
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("连续专注连胜")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                    Text("\(profileViewModel.overview.currentStreakDays) 天")
                        .font(theme.typography.displayTitle)
                        .foregroundStyle(theme.colors.accentAmber)
                    Text("已解锁成就 \(profileViewModel.unlockedAchievementsCount) / \(profileViewModel.totalAchievementsCount)")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                }
                .padding(theme.spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .acousticPanel(isHighlighted: false)
            }
            .padding(theme.spacing.md)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
    }

    private var visualizerTelemetryColumn: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.sm) {
                Text("LIVE CHANNELS")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.4)
                Text("快速开关声层")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)

                ForEach(studioViewModel.layers) { layer in
                    let isActive = !layer.isMuted
                    Button {
                        Task { await studioViewModel.toggleLayer(layer.kind) }
                    } label: {
                        HStack {
                            Circle()
                                .fill(isActive ? theme.colors.accentAmber : theme.colors.textMuted.opacity(0.35))
                                .frame(width: 8, height: 8)
                            Text(layer.kind.displayName)
                                .font(theme.typography.body.weight(isActive ? .semibold : .regular))
                                .foregroundStyle(isActive ? theme.colors.textPrimary : theme.colors.textSecondary)
                            Spacer()
                            Text("\(Int((layer.volume * 100).rounded()))%")
                                .font(theme.typography.telemetryMono)
                                .foregroundStyle(isActive ? theme.colors.accentAmber : theme.colors.textMuted)
                        }
                        .padding(theme.spacing.sm)
                        .acousticRecessedWell()
                    }
                    .buttonStyle(.plain)
                    .hushPillHoverEffect()
                }
            }
            .padding(theme.spacing.md)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
    }

    private var radioMoodQuickColumn: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                Text("HUSH FM · QUICK MOODS")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.4)
                Text("电台心情捷径")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)

                ForEach(RadioMoodPreset.allCases) { mood in
                    Button {
                        Task { await dailyRadioViewModel.selectMoodPreset(mood) }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: mood.symbolName)
                                .foregroundStyle(theme.colors.accentAmber)
                            Text(mood.displayTitle(isEnglish: container.languageManager.selectedLanguage.effectiveLanguage() == .en))
                                .font(theme.typography.body.weight(.semibold))
                                .foregroundStyle(theme.colors.textPrimary)
                            Spacer()
                        }
                        .padding(theme.spacing.sm)
                        .acousticRecessedWell()
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(theme.spacing.md)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
    }

    private var soundBathProgramsColumn: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                Text("SOUND BATH · PROGRAMS")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.4)
                Text("声浴处方捷径")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)

                ForEach(BuiltInSoundBathCatalog.allPrograms) { prog in
                    let active = prog.id == soundBathViewModel.selectedProgram.id
                    Button {
                        Task { await soundBathViewModel.selectProgram(prog) }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(prog.titleZh)
                                    .font(theme.typography.caption.weight(.semibold))
                                    .foregroundStyle(active ? theme.colors.accentAmber : theme.colors.textPrimary)
                                Text("\(prog.defaultTuning.badgeLabel) · \(prog.totalDurationMinutes) 分钟")
                                    .font(theme.typography.telemetryMono)
                                    .foregroundStyle(theme.colors.textMuted)
                            }
                            Spacer()
                        }
                        .padding(theme.spacing.sm)
                        .acousticRecessedWell()
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(theme.spacing.md)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
    }

    private var metronomePresetsColumn: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                Text("RHYTHM · QUICK PRESETS")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.4)
                Text("快捷拍号与课程")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)

                VStack(alignment: .leading, spacing: 6) {
                    Text("常用拍号")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                        ForEach(TimeSignature.presets) { sig in
                            let active = sig == metronomeViewModel.timeSignature
                            Button {
                                Task { await metronomeViewModel.selectTimeSignature(sig) }
                            } label: {
                                Text(sig.label)
                                    .font(theme.typography.telemetryMono.weight(.bold))
                                    .foregroundStyle(active ? theme.colors.onAccentText : theme.colors.textPrimary)
                                    .frame(maxWidth: .infinity, minHeight: 38)
                                    .background {
                                        RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                            .fill(active ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("读谱课程直达")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                    ForEach(BuiltInRhythmLessonCatalog.allLessons) { lesson in
                        let selected = lesson.id == metronomeViewModel.selectedLesson.id
                        Button {
                            Task { await metronomeViewModel.selectLesson(lesson) }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(lesson.titleZh)
                                        .font(theme.typography.caption.weight(.semibold))
                                        .foregroundStyle(selected ? theme.colors.accentAmber : theme.colors.textPrimary)
                                        .lineLimit(1)
                                    Text("\(lesson.timeSignature.label) · \(Int(lesson.recommendedBPM)) BPM")
                                        .font(theme.typography.telemetryMono)
                                        .foregroundStyle(theme.colors.textMuted)
                                }
                                Spacer()
                            }
                            .padding(theme.spacing.sm)
                            .acousticRecessedWell()
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(theme.spacing.md)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
    }

    private var comparePresetSourceColumn: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.sm) {
                Text("PRESET POOL · DRAG TO A/B")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.4)
                Text("对比预设候选池")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Text("将任意卡片拖入右侧 Slot A 或 Slot B，或轻触快速指派。")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)

                ForEach(compareViewModel.availableSoundscapes) { preset in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(preset.name)
                            .font(theme.typography.sectionTitle)
                            .foregroundStyle(theme.colors.textPrimary)
                        Text(preset.subtitle)
                            .font(theme.typography.caption)
                            .foregroundStyle(theme.colors.textSecondary)
                            .lineLimit(1)

                        HStack(spacing: 8) {
                            Button("载入 A") {
                                Task { await compareViewModel.assignPreset(preset, toSlotA: true) }
                            }
                            .font(theme.typography.caption.weight(.semibold))
                            .foregroundStyle(theme.colors.accentAmber)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .acousticRecessedWell()

                            Button("载入 B") {
                                Task { await compareViewModel.assignPreset(preset, toSlotA: false) }
                            }
                            .font(theme.typography.caption.weight(.semibold))
                            .foregroundStyle(theme.colors.accentMist)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .acousticRecessedWell()
                        }
                    }
                    .padding(theme.spacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .acousticPanel(
                        isHighlighted: preset.id == compareViewModel.slotASoundscape.id ||
                            preset.id == compareViewModel.slotBSoundscape.id
                    )
                    .hushPointerHoverEffect()
                    .draggable(SoundscapeDragPayload(soundscape: preset))
                }
            }
            .padding(theme.spacing.md)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
    }

    private var workspaceQuickControlColumn: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                Text("QUICK OVERVIEW")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.4)
                Text("快捷声景与外观")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)

                VStack(alignment: .leading, spacing: 8) {
                    Text("当前视觉主题：\(theme.name)")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)

                    ForEach(container.themeManager.availableThemes) { candidate in
                        let active = candidate.id == theme.id
                        Button {
                            Task {
                                _ = await container.themeManager.selectTheme(id: candidate.id, syncAppIcon: false)
                            }
                        } label: {
                            HStack {
                                Circle()
                                    .fill(candidate.colors.accentAmber)
                                    .frame(width: 12, height: 12)
                                Text(candidate.name)
                                    .font(theme.typography.body.weight(active ? .semibold : .regular))
                                    .foregroundStyle(theme.colors.textPrimary)
                                Spacer()
                                if active {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(theme.colors.accentAmber)
                                }
                            }
                            .padding(theme.spacing.sm)
                            .acousticRecessedWell()
                        }
                        .buttonStyle(.plain)
                        .hushPillHoverEffect()
                    }
                }
                .padding(theme.spacing.md)
                .acousticPanel(isHighlighted: false)
            }
            .padding(theme.spacing.md)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
    }

    // MARK: - 右栏主详情与控制面板

    @ViewBuilder
    private var detailConsoleColumn: some View {
        let factory = container.themeManager.currentFactory
        switch selection {
        case .studio:
            SoundscapeStudioView(
                viewModel: studioViewModel,
                designFactory: factory,
                embeddedInSplitView: true
            )
        case .explore:
            ExploreContentView(viewModel: exploreViewModel)
        case .stories:
            BedtimeStoriesLibraryView(viewModel: storiesViewModel, showsCloseButton: false)
        case .focus:
            FocusTimerView(
                viewModel: focusTimerViewModel,
                designFactory: factory
            )
        case .profile:
            ProfileView(
                viewModel: profileViewModel,
                designFactory: factory,
                embeddedSection: profileSection
            )
        case .visualizer:
            IPadFullScreenVisualizerView(
                viewModel: studioViewModel,
                activeWindowCount: max(1, container.windowRegistry.activeWindowsByID.count),
                onOpenShortcuts: onOpenShortcuts
            )
        case .compareAB:
            IPadSoundscapeCompareView(viewModel: compareViewModel)
        case .metronome:
            MetronomeStudioView(viewModel: metronomeViewModel, showsDismissButton: false)
        case .radio:
            DailyRadioView(viewModel: dailyRadioViewModel, showsDismissButton: false)
        case .soundBath:
            SoundBathStudioView(viewModel: soundBathViewModel, showsDismissButton: false)
        case .soundscapeMarket:
            SoundscapeMarketView(viewModel: soundscapeMarketViewModel, showsDismissButton: false)
        case .focusGrowth:
            FocusGrowthHubView(viewModel: focusGrowthViewModel, showsDismissButton: false)
        case .seasonal:
            SeasonalShowcaseView(viewModel: seasonalShowcaseViewModel, showsDismissButton: false)
        case .yearInReview:
            YearInReviewView(viewModel: yearInReviewViewModel, showsDismissButton: false)
        case .helpCenter:
            HelpCenterView(viewModel: helpCenterViewModel, showsDismissButton: false)
        case .soundDesign:
            if let designVM = embeddedSoundDesignVM {
                SoundDesignStudioView(viewModel: designVM, showsCloseButton: false)
            } else {
                SoundscapeStudioView(
                    viewModel: studioViewModel,
                    designFactory: factory,
                    embeddedInSplitView: true
                )
            }
        case .achievements:
            if let galleryVM = embeddedAchievementVM {
                AchievementGalleryView(viewModel: galleryVM, showsCloseButton: false)
            } else {
                ProfileView(viewModel: profileViewModel, designFactory: factory, embeddedSection: .allDashboard)
            }
        case .themeCenter:
            if let themeVM = embeddedThemeSelectionVM {
                ThemeSelectionView(viewModel: themeVM, showsCloseButton: false)
            }
        case .settings:
            SettingsView(viewModel: profileViewModel, showsCloseButton: false)
        case .shortcuts:
            KeyboardShortcutsSheetView(dispatcher: container.commandDispatcher, showsCloseButton: false)
        }
    }

    private func syncColumnVisibility(prefersAll: Bool) {
        columnVisibility = prefersAll ? .all : .doubleColumn
    }

    private func prepareEmbeddedResourcesIfNeeded(for destination: IPadWorkspaceDestination) {
        switch destination {
        case .soundDesign:
            if embeddedSoundDesignVM == nil {
                embeddedSoundDesignVM = studioViewModel.makeEmbeddedSoundDesignViewModel()
            }
        case .achievements:
            if embeddedAchievementVM == nil {
                embeddedAchievementVM = container.makeAchievementGalleryViewModel()
            }
        case .themeCenter:
            if embeddedThemeSelectionVM == nil {
                embeddedThemeSelectionVM = container.makeThemeSelectionViewModel()
            }
        default:
            break
        }
    }
}
