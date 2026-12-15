import SwiftUI

/// 【职责说明】：四季内容包探索馆主视图，展示当季自动感知提示、春/夏/秋/冬切换器、限定签名混音、精选关联声景与应季故事入口，以及 4 枚四季限定成就进度。
/// 【设计模式】：声明式表现层视图（Seasonal Showcase View）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题适配原则与 iPhone/iPad/Mac 全响应原则。
public struct SeasonalShowcaseView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.dismiss) private var dismiss

    @Bindable private var viewModel: SeasonalShowcaseViewModel
    private let showsDismissButton: Bool
    private let onOpenHelp: (() -> Void)?

    /// 【业务意图】：装配四季内容展示页。
    /// 【边界条件】：支持外层模态关闭钮与嵌入 iPad 分栏无关闭钮形态。
    /// 【副作用】：纯视图声明。
    public init(
        viewModel: SeasonalShowcaseViewModel,
        showsDismissButton: Bool = true,
        onOpenHelp: (() -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.showsDismissButton = showsDismissButton
        self.onOpenHelp = onOpenHelp
    }

    public var body: some View {
        let isEn = language.effectiveLanguage() == .en

        ZStack(alignment: .top) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: theme.spacing.lg) {
                    headerBar(isEn: isEn)
                    seasonSwitcher(isEn: isEn)

                    if let collection = viewModel.selectedCollection {
                        heroSeasonCard(collection, isEn: isEn)
                    }

                    if !viewModel.featuredSoundscapes.isEmpty {
                        featuredSoundscapesSection(isEn: isEn)
                    }

                    if !viewModel.featuredStories.isEmpty {
                        featuredStoriesSection(isEn: isEn)
                    }

                    seasonalAchievementsSection(isEn: isEn)
                }
                .padding(.horizontal, theme.spacing.lg)
                .padding(.top, theme.spacing.lg)
                .padding(.bottom, showsDismissButton ? theme.spacing.xl : layoutMetrics.bottomClearance(theme: theme))
            }

            if let toast = viewModel.toastMessage {
                AcousticBadge(text: toast, tone: .amber, showsIndicatorDot: true)
                    .padding(.top, theme.spacing.xs)
                    .shadow(color: theme.colors.shadowColor, radius: 10, y: 4)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
        .task {
            viewModel.refresh()
        }
        .fullScreenCover(
            item: Binding(
                get: { viewModel.activeReaderViewModel.map(SeasonalReaderBox.init(viewModel:)) },
                set: { next in
                    if next == nil {
                        viewModel.activeReaderViewModel = nil
                    }
                }
            ),
            onDismiss: {
                viewModel.refresh()
            }
        ) { box in
            StoryReaderView(viewModel: box.viewModel)
                .environment(\.hushTheme, theme)
                .environment(\.hushLanguage, language)
                .preferredColorScheme(theme.preferredColorScheme)
        }
    }

    private func headerBar(isEn: Bool) -> some View {
        HStack(alignment: .top, spacing: theme.spacing.sm) {
            VStack(alignment: .leading, spacing: 4) {
                Text(HushL10n.text(.seasonalShowcaseEyebrow, language: language))
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.4)

                Text(HushL10n.text(.seasonalShowcaseTitle, language: language))
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)

                Text(
                    isEn
                    ? "Detected Season: \(viewModel.detectedCurrentSeason.displayName(isEnglish: true)) · \(viewModel.daysUntilNextSeason)d until next turn"
                    : "当前时令感应：\(viewModel.detectedCurrentSeason.displayName(isEnglish: false))季 · 距下一次换季 \(viewModel.daysUntilNextSeason) 天"
                )
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)
            }

            Spacer()

            if let onOpenHelp {
                HelpContextualButton(action: onOpenHelp, isEnglish: isEn)
            }

            if showsDismissButton {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(theme.colors.textPrimary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(theme.colors.surfacePrimary))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(HushL10n.text(.commonClose, language: language))
            }
        }
    }

    private func seasonSwitcher(isEn: Bool) -> some View {
        HStack(spacing: theme.spacing.xs) {
            ForEach(HushSeason.allCases) { season in
                let selected = viewModel.selectedSeason == season
                let isCurrentDetected = viewModel.detectedCurrentSeason == season
                let played = viewModel.playedSeasons.contains(season)

                Button {
                    viewModel.selectSeason(season)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: season.symbolName)
                            .font(.system(size: 12, weight: .semibold))
                        Text(season.displayName(isEnglish: isEn))
                            .font(theme.typography.caption.weight(selected ? .bold : .medium))
                        if played {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 10))
                        } else if isCurrentDetected {
                            Circle()
                                .fill(selected ? theme.colors.onAccentText : theme.colors.accentAmber)
                                .frame(width: 5, height: 5)
                        }
                    }
                    .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(
                        RoundedRectangle(cornerRadius: theme.spacing.pillRadius, style: .continuous)
                            .fill(selected ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                            .overlay {
                                if !selected {
                                    RoundedRectangle(cornerRadius: theme.spacing.pillRadius, style: .continuous)
                                        .strokeBorder(theme.colors.borderSubtle, lineWidth: 1)
                                }
                            }
                    )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
                .accessibilityIdentifier("hush.seasonal.tab.\(season.rawValue)")
            }
        }
    }

    private func heroSeasonCard(_ collection: SeasonalCollectionItem, isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack(spacing: theme.spacing.md) {
                SeasonalEmblemCanvas(season: collection.season, isActive: true, size: 78)

                VStack(alignment: .leading, spacing: 4) {
                    AcousticBadge(
                        text: collection.season.poeticTag(isEnglish: isEn),
                        tone: collection.season == viewModel.detectedCurrentSeason ? .amber : .mist,
                        showsIndicatorDot: true
                    )

                    Text(collection.title.localized(for: language))
                        .font(theme.typography.displayTitle)
                        .foregroundStyle(theme.colors.textPrimary)

                    Text(collection.subtitle.localized(for: language))
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Text(collection.curatorIntro.localized(for: language))
                .font(theme.typography.body)
                .foregroundStyle(theme.colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Text("“\(collection.motto.localized(for: language))”")
                .font(theme.typography.caption.italic())
                .foregroundStyle(theme.colors.accentMist)

            Button {
                Task { await viewModel.playSignatureSoundscape(for: collection, isEnglish: isEn) }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 13, weight: .bold))
                    Text(
                        isEn
                        ? "Play \(collection.title.en) Signature Mix"
                        : "播放「\(collection.title.zhHans)」限定声景"
                    )
                    .font(theme.typography.sectionTitle)
                }
                .foregroundStyle(theme.colors.onAccentText)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(
                    RoundedRectangle(cornerRadius: theme.spacing.panelRadius, style: .continuous)
                        .fill(theme.colors.accentAmber)
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("hush.seasonal.playSignatureButton")
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: true)
    }

    private func featuredSoundscapesSection(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            Text(isEn ? "CURATED SEASONAL SOUNDSCAPES" : "本季策展声景配方")
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.accentMist)

            ForEach(viewModel.featuredSoundscapes) { item in
                HStack(spacing: theme.spacing.md) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.name.localized(for: language))
                            .font(theme.typography.sectionTitle)
                            .foregroundStyle(theme.colors.textPrimary)
                        Text(item.subtitle.localized(for: language))
                            .font(theme.typography.caption)
                            .foregroundStyle(theme.colors.textSecondary)
                            .lineLimit(2)
                    }
                    Spacer()
                    Button {
                        Task {
                            await viewModel.playFeaturedSoundscape(
                                item,
                                season: viewModel.selectedSeason,
                                isEnglish: isEn
                            )
                        }
                    } label: {
                        Label(isEn ? "Play" : "起播", systemImage: "waveform")
                            .font(theme.typography.caption.weight(.semibold))
                            .foregroundStyle(theme.colors.onAccentText)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 36)
                            .background(Capsule().fill(theme.colors.accentMist))
                    }
                    .buttonStyle(.plain)
                }
                .padding(theme.spacing.md)
                .acousticPanel(isHighlighted: false)
            }
        }
    }

    private func featuredStoriesSection(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            Text(isEn ? "SEASONAL STORIES & SCRIPTS" : "应季睡前故事与引导脚本")
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.accentBotanical)

            ForEach(viewModel.featuredStories) { story in
                Button {
                    viewModel.openStory(story)
                } label: {
                    HStack(spacing: theme.spacing.md) {
                        Image(systemName: story.kind == .bedtimeStory ? "book.closed.fill" : "figure.mind.and.body")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(theme.colors.accentAmber)
                            .frame(width: 40, height: 40)
                            .acousticRecessedWell()

                        VStack(alignment: .leading, spacing: 3) {
                            Text(story.title.localized(for: language))
                                .font(theme.typography.sectionTitle)
                                .foregroundStyle(theme.colors.textPrimary)
                            Text(story.subtitle.localized(for: language))
                                .font(theme.typography.caption)
                                .foregroundStyle(theme.colors.textSecondary)
                                .lineLimit(2)
                        }

                        Spacer()

                        Text("\(story.estimatedMinutes)m")
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(theme.colors.textMuted)
                    }
                    .padding(theme.spacing.md)
                    .acousticPanel(isHighlighted: false)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func seasonalAchievementsSection(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack {
                Text(isEn ? "SEASONAL BADGES" : "四季限定成就印记")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentAmber)
                Spacer()
                Text("\(viewModel.achievementProgresses.filter(\.isUnlocked).count) / \(viewModel.achievementProgresses.count)")
                    .font(theme.typography.telemetryMono.weight(.bold))
                    .foregroundStyle(theme.colors.accentAmber)
            }

            ForEach(viewModel.achievementProgresses) { prog in
                HStack(spacing: theme.spacing.md) {
                    ZStack {
                        Circle()
                            .fill(prog.isUnlocked ? theme.colors.accentAmber.opacity(0.18) : theme.colors.surfaceRecessed)
                            .frame(width: 44, height: 44)
                        Image(systemName: prog.definition.symbolName)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(prog.isUnlocked ? theme.colors.accentAmber : theme.colors.textMuted)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(prog.definition.title.localized(for: language))
                            .font(theme.typography.sectionTitle)
                            .foregroundStyle(prog.isUnlocked ? theme.colors.textPrimary : theme.colors.textSecondary)
                        Text(prog.definition.criteriaText.localized(for: language))
                            .font(theme.typography.caption)
                            .foregroundStyle(theme.colors.textMuted)
                    }

                    Spacer()

                    Text(
                        prog.isUnlocked
                        ? (isEn ? "Unlocked" : "已点亮")
                        : "\(prog.currentValue)/\(prog.definition.targetValue)"
                    )
                    .font(theme.typography.telemetryMono.weight(.semibold))
                    .foregroundStyle(prog.isUnlocked ? theme.colors.accentAmber : theme.colors.textSecondary)
                }
                .padding(theme.spacing.md)
                .acousticPanel(isHighlighted: prog.isUnlocked)
            }
        }
    }
}

private struct SeasonalReaderBox: Identifiable {
    let viewModel: StoryReaderViewModel
    var id: String { viewModel.story.id }
}
