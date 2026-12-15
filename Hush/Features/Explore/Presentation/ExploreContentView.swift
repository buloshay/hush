import SwiftUI

/// 【职责说明】：统一内容发现 hub「探索」主视图，聚合全部 26 套声景预设、18 篇原创故事与引导脚本及 9 套多日疗愈课程，提供按情境、时长及全部 20 路程序化声源的多维筛选体验。
/// 【设计模式】：纯表现层发现中心容器视图（Pure Presentational Discovery Hub）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题一致性、中英双语自适应与悬浮导航坞底部安全留白。
public struct ExploreContentView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let viewModel: ExploreContentViewModel

    /// 【业务意图】：初始化统一内容发现中心视图。
    /// 【边界条件】：纯依赖注入视图模型，无直接仓储访问。
    /// 【副作用】：纯视图声明式构建。
    public init(viewModel: ExploreContentViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        @Bindable var bindableVM = viewModel
        let isEn = language.effectiveLanguage() == .en

        ZStack(alignment: .top) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: theme.spacing.lg) {
                    headerSection(isEn: isEn)
                    todaySeasonalRecommendationCard(isEn: isEn)
                    soundscapeMarketEntryCard(isEn: isEn)
                    dailyRadioEntryCard(isEn: isEn)
                    soundBathEntryCard(isEn: isEn)
                    metronomeStudioEntryCard(isEn: isEn)
                    packMetricsRibbon(isEn: isEn)
                    searchBar(isEn: isEn)
                    segmentSelector(isEn: isEn)
                    scenarioFilterStrip(isEn: isEn)
                    durationAndSourceFilters(isEn: isEn)

                    if viewModel.totalMatchCount == 0 {
                        emptyStateCard(isEn: isEn)
                    } else {
                        if !viewModel.filteredSoundscapes.isEmpty {
                            soundscapesSection(isEn: isEn)
                        }
                        if !viewModel.filteredStories.isEmpty {
                            storiesSection(isEn: isEn)
                        }
                        if !viewModel.filteredPrograms.isEmpty {
                            programsSection(isEn: isEn)
                        }
                    }
                }
                .padding(.horizontal, theme.spacing.lg)
                .padding(.top, theme.spacing.lg)
                .padding(.bottom, layoutMetrics.bottomClearance(theme: theme))
            }

            if let toast = viewModel.toastMessage {
                AcousticBadge(text: toast, tone: .amber, showsIndicatorDot: true)
                    .padding(.top, theme.spacing.xs)
                    .shadow(color: theme.colors.shadowColor, radius: 12, y: 6)
                    .allowsHitTesting(false)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82), value: viewModel.toastMessage)
        .fullScreenCover(
            item: Binding(
                get: { viewModel.activeReaderViewModel.map(ExploreReaderBox.init(viewModel:)) },
                set: { next in
                    if next == nil {
                        viewModel.activeReaderViewModel = nil
                    }
                }
            )
        ) { box in
            StoryReaderView(viewModel: box.viewModel)
                .environment(\.hushTheme, theme)
                .environment(\.hushLanguage, language)
                .preferredColorScheme(theme.preferredColorScheme)
        }
        .sheet(
            item: Binding(
                get: { viewModel.activeProgramsViewModel.map(ExploreProgramsBox.init(viewModel:)) },
                set: { next in
                    if next == nil {
                        viewModel.activeProgramsViewModel = nil
                    }
                }
            )
        ) { box in
            HealingProgramsView(viewModel: box.viewModel)
                .environment(\.hushTheme, theme)
                .environment(\.hushLanguage, language)
                .preferredColorScheme(theme.preferredColorScheme)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .fullScreenCover(
            item: Binding(
                get: { viewModel.activeMetronomeViewModel.map(ExploreMetronomeBox.init(viewModel:)) },
                set: { next in
                    if next == nil {
                        viewModel.activeMetronomeViewModel = nil
                    }
                }
            )
        ) { box in
            MetronomeStudioView(viewModel: box.viewModel, showsDismissButton: true)
                .environment(\.hushTheme, theme)
                .environment(\.hushLanguage, language)
                .preferredColorScheme(theme.preferredColorScheme)
        }
        .fullScreenCover(
            item: Binding(
                get: { viewModel.activeDailyRadioViewModel.map(ExploreRadioBox.init(viewModel:)) },
                set: { next in
                    if next == nil {
                        viewModel.activeDailyRadioViewModel = nil
                    }
                }
            )
        ) { box in
            DailyRadioView(viewModel: box.viewModel, showsDismissButton: true)
                .environment(\.hushTheme, theme)
                .environment(\.hushLanguage, language)
                .preferredColorScheme(theme.preferredColorScheme)
        }
        .fullScreenCover(
            item: Binding(
                get: { viewModel.activeMarketViewModel.map(ExploreMarketBox.init(viewModel:)) },
                set: { next in
                    if next == nil {
                        viewModel.activeMarketViewModel = nil
                    }
                }
            )
        ) { box in
            SoundscapeMarketView(viewModel: box.viewModel, showsDismissButton: true)
                .environment(\.hushTheme, theme)
                .environment(\.hushLanguage, language)
                .preferredColorScheme(theme.preferredColorScheme)
        }
        .sheet(item: $bindableVM.activeImportViewModel) { importVM in
            SoundscapeImportSheetView(viewModel: importVM)
                .environment(\.hushTheme, theme)
                .environment(\.hushLanguage, language)
                .preferredColorScheme(theme.preferredColorScheme)
        }
        .fullScreenCover(
            item: Binding(
                get: { viewModel.activeSeasonalViewModel.map(ExploreSeasonalBox.init(viewModel:)) },
                set: { next in
                    if next == nil {
                        viewModel.activeSeasonalViewModel = nil
                    }
                }
            )
        ) { box in
            SeasonalShowcaseView(
                viewModel: box.viewModel,
                showsDismissButton: true,
                onOpenHelp: {
                    viewModel.activeSeasonalViewModel = nil
                    NotificationCenter.default.post(
                        name: .hushOpenContextualHelpTopic,
                        object: HelpTopicAnchor.seasonalShowcase.rawValue
                    )
                }
            )
            .environment(\.hushTheme, theme)
            .environment(\.hushLanguage, language)
            .preferredColorScheme(theme.preferredColorScheme)
        }
        .fullScreenCover(
            item: Binding(
                get: { viewModel.activeSoundBathViewModel.map(ExploreSoundBathBox.init(viewModel:)) },
                set: { next in
                    if next == nil {
                        viewModel.activeSoundBathViewModel = nil
                    }
                }
            )
        ) { box in
            SoundBathStudioView(viewModel: box.viewModel, showsDismissButton: true)
                .environment(\.hushTheme, theme)
                .environment(\.hushLanguage, language)
                .preferredColorScheme(theme.preferredColorScheme)
        }
    }

    // MARK: - 顶部与内容包概览

    private func headerSection(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(HushL10n.text(.exploreEyebrow, language: language))
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Spacer()
                if viewModel.hasActiveFilters {
                    Button {
                        viewModel.resetAllFilters()
                    } label: {
                        Text(isEn ? "Reset Filters" : "清空筛选")
                            .font(theme.typography.caption.weight(.semibold))
                            .foregroundStyle(theme.colors.accentAmber)
                    }
                    .buttonStyle(.plain)
                }
            }

            Text(HushL10n.text(.exploreTitle, language: language))
                .font(theme.typography.displayTitle)
                .foregroundStyle(theme.colors.textPrimary)
        }
    }

    private func todaySeasonalRecommendationCard(isEn: Bool) -> some View {
        let collection = viewModel.currentSeasonalCollection
        let season = collection?.season ?? SeasonDetector.currentSeason()

        return VStack(alignment: .leading, spacing: theme.spacing.sm) {
            Button {
                viewModel.openSeasonalShowcase(prefersSplitColumn: layoutMetrics.navigationChrome == .splitSidebar)
            } label: {
                HStack(spacing: theme.spacing.md) {
                    SeasonalEmblemCanvas(season: season, isActive: true, size: 52)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(HushL10n.text(.seasonalTodayCardLabel, language: language))
                                .font(theme.typography.eyebrow)
                                .foregroundStyle(theme.colors.accentBotanical)
                            AcousticBadge(
                                text: season.displayName(isEnglish: isEn),
                                tone: .amber,
                                showsIndicatorDot: true
                            )
                        }
                        Text(collection?.title.localized(for: language) ?? HushL10n.text(.seasonalShowcaseTitle, language: language))
                            .font(theme.typography.sectionTitle)
                            .foregroundStyle(theme.colors.textPrimary)
                        Text(collection?.motto.localized(for: language) ?? "")
                            .font(theme.typography.caption)
                            .foregroundStyle(theme.colors.textSecondary)
                            .lineLimit(2)
                    }

                    Spacer(minLength: 4)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.colors.textMuted)
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("hush.explore.seasonalRecommendationCard")

            HStack {
                Spacer()
                Button {
                    Task { await viewModel.playCurrentSeasonSignatureMix(isEnglish: isEn) }
                } label: {
                    Label(
                        isEn ? "Quick Play Seasonal Mix" : "一键奏响今日应季混音",
                        systemImage: "play.fill"
                    )
                    .font(theme.typography.caption.weight(.semibold))
                    .foregroundStyle(theme.colors.onAccentText)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 34)
                    .background(Capsule().fill(theme.colors.accentBotanical))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("hush.explore.playSeasonalQuick")
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: true)
        .hushPointerHoverEffect(cornerRadius: theme.spacing.panelRadius)
    }

    private func soundscapeMarketEntryCard(isEn: Bool) -> some View {
        Button {
            viewModel.openSoundscapeMarket(prefersSplitColumn: layoutMetrics.navigationChrome == .splitSidebar)
        } label: {
            HStack(spacing: theme.spacing.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                        .fill(theme.colors.accentMist.opacity(0.16))
                        .frame(width: 48, height: 48)
                    Image(systemName: "sparkles.rectangle.stack.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(theme.colors.accentMist)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(HushL10n.text(.marketTitle, language: language))
                            .font(theme.typography.sectionTitle)
                            .foregroundStyle(theme.colors.textPrimary)
                        AcousticBadge(
                            text: isEn ? "16 CURATED" : "16 精选共创",
                            tone: .mist,
                            showsIndicatorDot: false
                        )
                    }
                    Text(HushL10n.text(.marketSubtitle, language: language))
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.colors.textMuted)
            }
            .padding(theme.spacing.md)
            .acousticPanel(isHighlighted: false)
            .hushPointerHoverEffect(cornerRadius: theme.spacing.panelRadius)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("hush.explore.soundscapeMarketEntry")
    }

    private func dailyRadioEntryCard(isEn: Bool) -> some View {
        Button {
            viewModel.openDailyRadio(prefersSplitColumn: layoutMetrics.navigationChrome == .splitSidebar)
        } label: {
            HStack(spacing: theme.spacing.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                        .fill(theme.colors.accentMist.opacity(0.16))
                        .frame(width: 48, height: 48)
                    Image(systemName: "radio.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(theme.colors.accentMist)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(isEn ? "Daily Mix Radio" : "每日混音电台 · Hush FM")
                            .font(theme.typography.sectionTitle)
                            .foregroundStyle(theme.colors.textPrimary)
                        AcousticBadge(
                            text: isEn ? "24H LIVE" : "今日台标",
                            tone: .neutral,
                            showsIndicatorDot: true
                        )
                    }
                    Text(isEn
                        ? "Deterministic 24h broadcast, DJ liner notes & custom mood playlists with crossfade"
                        : "按日确定性 24h 节目表 · 文学 DJ 开场白 · 手动心情调台与丝滑交叉切歌")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.colors.textMuted)
            }
            .padding(theme.spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .acousticPanel(isHighlighted: false)
        }
        .buttonStyle(.plain)
        .hushPointerHoverEffect()
        .accessibilityIdentifier(HushAccessibilityID.Explore.radioEntry)
    }

    private func soundBathEntryCard(isEn: Bool) -> some View {
        Button {
            viewModel.openSoundBath(prefersSplitColumn: layoutMetrics.navigationChrome == .splitSidebar)
        } label: {
            HStack(spacing: theme.spacing.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                        .fill(theme.colors.accentBotanical.opacity(0.16))
                        .frame(width: 48, height: 48)
                    Image(systemName: "tuningfork")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(theme.colors.accentBotanical)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(isEn ? "Sound Bath & Tuning Healing" : "声浴与调音疗愈")
                            .font(theme.typography.sectionTitle)
                            .foregroundStyle(theme.colors.textPrimary)
                        AcousticBadge(
                            text: "432 / 528Hz",
                            tone: .amber,
                            showsIndicatorDot: false
                        )
                    }
                    Text(isEn
                        ? "Tuning forks, beating singing bowls & quartz pads in guided multi-stage flows"
                        : "调音叉 · 颂钵谐波干涉 · 水晶共振垫 · 三阶段沉浸疗愈")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.colors.textMuted)
            }
            .padding(theme.spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .acousticPanel(isHighlighted: false)
        }
        .buttonStyle(.plain)
        .hushPointerHoverEffect()
        .accessibilityIdentifier(HushAccessibilityID.Explore.soundBathEntry)
    }

    private func metronomeStudioEntryCard(isEn: Bool) -> some View {
        Button {
            viewModel.openMetronomeStudio(prefersSplitColumn: layoutMetrics.navigationChrome == .splitSidebar)
        } label: {
            HStack(spacing: theme.spacing.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                        .fill(theme.colors.accentAmber.opacity(0.16))
                        .frame(width: 48, height: 48)
                    Image(systemName: "metronome.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(theme.colors.accentAmber)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(isEn ? "Metronome & Rhythm Lab" : "节拍器与节奏训练工作室")
                            .font(theme.typography.sectionTitle)
                            .foregroundStyle(theme.colors.textPrimary)
                        AcousticBadge(
                            text: isEn ? "NEW" : "30–308 BPM",
                            tone: .amber,
                            showsIndicatorDot: false
                        )
                    }
                    Text(isEn
                        ? "4 synthesized timbres · odd meters · Tap Tempo · sight-reading scoring over soundscapes"
                        : "四音色合成 · 奇拍与细分 · Tap Tempo · 读谱与麦克风跟练评分 · 可叠听声景")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.colors.textMuted)
            }
            .padding(theme.spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .acousticPanel(isHighlighted: false)
        }
        .buttonStyle(.plain)
        .hushPointerHoverEffect()
        .accessibilityIdentifier(HushAccessibilityID.Explore.metronomeEntry)
    }

    private func packMetricsRibbon(isEn: Bool) -> some View {
        HStack(spacing: theme.spacing.md) {
            metricCell(
                count: "\(viewModel.totalSoundscapesCount)",
                title: isEn ? "Soundscapes" : "声景配方",
                accent: theme.colors.accentAmber
            )
            dividerBar
            metricCell(
                count: "\(viewModel.totalStoriesCount)",
                title: isEn ? "Stories & Scans" : "故事与引导",
                accent: theme.colors.accentMist
            )
            dividerBar
            metricCell(
                count: "\(viewModel.totalProgramsCount)",
                title: isEn ? "Programs" : "多日课程",
                accent: theme.colors.accentBotanical
            )
        }
        .padding(theme.spacing.md)
        .frame(maxWidth: .infinity)
        .acousticPanel(isHighlighted: false)
    }

    private func metricCell(count: String, title: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(count)
                .font(theme.typography.telemetryMono.weight(.bold))
                .foregroundStyle(accent)
            Text(title)
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var dividerBar: some View {
        Rectangle()
            .fill(theme.colors.borderSubtle)
            .frame(width: 1, height: 30)
    }

    // MARK: - 搜索与多维筛选项

    private func searchBar(isEn: Bool) -> some View {
        @Bindable var bindableVM = viewModel
        return HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.colors.textMuted)

            TextField(
                isEn ? "Search 26 soundscapes, 18 stories, 9 programs..." : "搜索 26 套声景、18 篇故事引导、9 套课程…",
                text: $bindableVM.searchQuery
            )
            .font(theme.typography.body)
            .foregroundStyle(theme.colors.textPrimary)
            .accessibilityIdentifier(HushAccessibilityID.Explore.searchField)

            if !viewModel.searchQuery.isEmpty {
                Button {
                    viewModel.searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(theme.colors.textMuted)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("hush.explore.clearSearch")
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .acousticRecessedWell()
    }

    private func segmentSelector(isEn: Bool) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: theme.spacing.xs) {
                ForEach(ExploreContentSegment.allCases) { seg in
                    let isSelected = viewModel.selectedSegment == seg
                    Button {
                        viewModel.selectSegment(seg)
                    } label: {
                        Text(seg.displayName(language: language))
                            .font(theme.typography.caption.weight(isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 36)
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
                    .accessibilityIdentifier("hush.explore.segment.\(seg.rawValue)")
                }
            }
        }
    }

    private func scenarioFilterStrip(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(isEn ? "BY SCENARIO" : "按情境探索")
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.textMuted)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: theme.spacing.xs) {
                    ForEach(ContentScenarioTag.allCases) { tag in
                        let selected = viewModel.selectedScenario == tag
                        Button {
                            viewModel.toggleScenario(tag)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: tag.symbolName)
                                    .font(.system(size: 11, weight: .semibold))
                                Text(tag.displayName(language: language))
                                    .font(theme.typography.caption)
                            }
                            .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 34)
                            .background {
                                Capsule(style: .continuous)
                                    .fill(selected ? theme.colors.accentMist : theme.colors.surfacePrimary)
                                    .overlay {
                                        if !selected {
                                            Capsule(style: .continuous)
                                                .strokeBorder(theme.colors.borderSubtle, lineWidth: 1)
                                        }
                                    }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func durationAndSourceFilters(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: theme.spacing.xs) {
                    ForEach(ContentDurationFilter.allCases) { dur in
                        let selected = viewModel.selectedDuration == dur
                        Button {
                            viewModel.selectDuration(dur)
                        } label: {
                            Text(dur.displayName(language: language))
                                .font(theme.typography.caption)
                                .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.textSecondary)
                                .padding(.horizontal, 11)
                                .frame(minHeight: 30)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(selected ? theme.colors.accentAmber : theme.colors.surfaceRecessed)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(isEn ? "BY SOUND SOURCE (20 SYNTHESIZERS)" : "按声源过滤（20 路程序化合成器）")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.textMuted)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(SoundKind.allCases) { kind in
                            let selected = viewModel.selectedSoundKind == kind
                            Button {
                                viewModel.toggleSoundKind(kind)
                            } label: {
                                Text(HushBilingualContentCatalog.soundDisplayName(for: kind, language: language))
                                    .font(theme.typography.caption)
                                    .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.textSecondary)
                                    .padding(.horizontal, 10)
                                    .frame(minHeight: 30)
                                    .background {
                                        Capsule(style: .continuous)
                                            .fill(selected ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                                            .overlay {
                                                if !selected {
                                                    Capsule(style: .continuous)
                                                        .strokeBorder(theme.colors.borderSubtle, lineWidth: 1)
                                                }
                                            }
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    // MARK: - 声景 / 故事 / 疗愈课程分组呈现

    private func soundscapesSection(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            sectionHeader(
                title: isEn ? "Soundscapes (\(viewModel.filteredSoundscapes.count))" : "声景预设 (\(viewModel.filteredSoundscapes.count))",
                subtitle: isEn ? "Tap any card to play immediately" : "点击卡片即刻装入音频引擎起播"
            )

            LazyVStack(spacing: theme.spacing.sm) {
                ForEach(viewModel.filteredSoundscapes) { item in
                    let isActive = viewModel.lastPlayedSoundscapeID == item.id
                    Button {
                        Task { await viewModel.playSoundscape(item, language: language) }
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: isActive ? "speaker.wave.3.fill" : "waveform")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(isActive ? theme.colors.onAccentText : theme.colors.accentAmber)
                                .frame(width: 38, height: 38)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(isActive ? theme.colors.accentAmber : theme.colors.surfaceRecessed)
                                )

                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(item.name.localized(for: language))
                                        .font(theme.typography.sectionTitle)
                                        .foregroundStyle(theme.colors.textPrimary)
                                    Spacer()
                                    AcousticBadge(
                                        text: isEn ? "\(item.recommendedMinutes)m" : "\(item.recommendedMinutes)分",
                                        tone: isActive ? .amber : .neutral,
                                        showsIndicatorDot: isActive
                                    )
                                }

                                Text(item.subtitle.localized(for: language))
                                    .font(theme.typography.caption)
                                    .foregroundStyle(theme.colors.textSecondary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)

                                HStack(spacing: 6) {
                                    ForEach(item.layers.prefix(3), id: \.kind) { layerDTO in
                                        if let kind = SoundKind(rawValue: layerDTO.kind) {
                                            Text(HushBilingualContentCatalog.soundDisplayName(for: kind, language: language))
                                                .font(theme.typography.caption)
                                                .foregroundStyle(theme.colors.accentMist)
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 2)
                                                .background(Capsule(style: .continuous).fill(theme.colors.surfaceRecessed))
                                        }
                                    }
                                    if item.reverbConfig.isEnabled {
                                        Text(isEn ? "Reverb" : "混响")
                                            .font(theme.typography.caption)
                                            .foregroundStyle(theme.colors.accentAmber)
                                    }
                                }
                            }
                        }
                        .padding(theme.spacing.md)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .acousticPanel(isHighlighted: isActive)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func storiesSection(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            sectionHeader(
                title: isEn ? "Bedtime Stories & Guides (\(viewModel.filteredStories.count))" : "睡前故事与放松引导 (\(viewModel.filteredStories.count))",
                subtitle: isEn ? "Original literature paired with ambient audio" : "原创夜间阅读与渐进肌肉松弛引导"
            )

            LazyVStack(spacing: theme.spacing.sm) {
                ForEach(viewModel.filteredStories) { story in
                    let isDone = viewModel.isStoryCompleted(story)
                    Button {
                        viewModel.openStory(story)
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: story.category.symbolName)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Color(hex: story.accentHex))
                                .frame(width: 38, height: 38)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(Color(hex: story.accentHex).opacity(0.16))
                                )

                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(story.title.localized(for: language))
                                        .font(theme.typography.sectionTitle)
                                        .foregroundStyle(theme.colors.textPrimary)
                                    Spacer()
                                    AcousticBadge(
                                        text: isDone
                                            ? (isEn ? "Done" : "已听读")
                                            : (isEn ? "\(story.estimatedMinutes)m" : "\(story.estimatedMinutes)分"),
                                        tone: isDone ? .mist : .amber,
                                        showsIndicatorDot: isDone
                                    )
                                }

                                Text(story.subtitle.localized(for: language))
                                    .font(theme.typography.caption)
                                    .foregroundStyle(theme.colors.textSecondary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)

                                Text(story.category.displayName(language: language))
                                    .font(theme.typography.caption)
                                    .foregroundStyle(theme.colors.textMuted)
                            }
                        }
                        .padding(theme.spacing.md)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .acousticPanel(isHighlighted: isDone)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(HushAccessibilityID.Explore.storyCard(story.id))
                }
            }
        }
    }

    private func programsSection(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            sectionHeader(
                title: isEn ? "Healing Programs (\(viewModel.filteredPrograms.count))" : "多日疗愈计划 (\(viewModel.filteredPrograms.count))",
                subtitle: isEn ? "Structured multi-day routines with progressive sound mixes" : "结构化多日声景进阶课程，支持每日打卡"
            )

            LazyVStack(spacing: theme.spacing.sm) {
                ForEach(viewModel.filteredPrograms) { program in
                    Button {
                        viewModel.openProgram(program, language: language)
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: program.category.symbolName)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Color(hex: program.accentHex))
                                .frame(width: 38, height: 38)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(Color(hex: program.accentHex).opacity(0.16))
                                )

                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(program.title.localized(for: language))
                                        .font(theme.typography.sectionTitle)
                                        .foregroundStyle(theme.colors.textPrimary)
                                    Spacer()
                                    AcousticBadge(
                                        text: isEn ? "\(program.days.count) Days" : "\(program.days.count) 日",
                                        tone: .neutral,
                                        showsIndicatorDot: false
                                    )
                                }

                                Text(program.subtitle.localized(for: language))
                                    .font(theme.typography.caption)
                                    .foregroundStyle(theme.colors.textSecondary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)

                                Text(program.overviewCopy.localized(for: language))
                                    .font(theme.typography.caption)
                                    .foregroundStyle(theme.colors.textMuted)
                                    .lineLimit(1)
                            }
                        }
                        .padding(theme.spacing.md)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .acousticPanel(isHighlighted: false)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func sectionHeader(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(theme.typography.sectionTitle)
                .foregroundStyle(theme.colors.textPrimary)
            Text(subtitle)
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)
        }
    }

    private func emptyStateCard(isEn: Bool) -> some View {
        VStack(spacing: theme.spacing.sm) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 28))
                .foregroundStyle(theme.colors.textMuted)
            Text(isEn ? "No matching items" : "当前筛选条件暂无匹配内容")
                .font(theme.typography.sectionTitle)
                .foregroundStyle(theme.colors.textPrimary)
            Button {
                viewModel.resetAllFilters()
            } label: {
                Text(isEn ? "Reset All Filters" : "恢复全量浏览")
                    .font(theme.typography.caption.weight(.semibold))
                    .foregroundStyle(theme.colors.onAccentText)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 38)
                    .background(Capsule(style: .continuous).fill(theme.colors.accentAmber))
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, theme.spacing.xl)
        .padding(.horizontal, theme.spacing.md)
        .frame(maxWidth: .infinity)
        .acousticPanel(isHighlighted: false)
    }
}

private struct ExploreReaderBox: Identifiable {
    let viewModel: StoryReaderViewModel
    var id: String { viewModel.story.id }
}

private struct ExploreProgramsBox: Identifiable {
    let id = UUID()
    let viewModel: HealingProgramsViewModel
}

private struct ExploreMetronomeBox: Identifiable {
    let id = UUID()
    let viewModel: MetronomeViewModel
}

private struct ExploreRadioBox: Identifiable {
    let id = UUID()
    let viewModel: DailyRadioViewModel
}

private struct ExploreSoundBathBox: Identifiable {
    let id = UUID()
    let viewModel: SoundBathViewModel
}

private struct ExploreMarketBox: Identifiable {
    let id = UUID()
    let viewModel: SoundscapeMarketViewModel
}

private struct ExploreSeasonalBox: Identifiable {
    let id = UUID()
    let viewModel: SeasonalShowcaseViewModel
}
