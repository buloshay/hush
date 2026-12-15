import SwiftUI

/// 【职责说明】：睡前故事与放松引导沉浸夜读器视图，集成自动平滑滚屏、当前段落聚光、夜间护眼遮罩、配套声景伴奏开关、阅读速度切换与睡眠定时淡出联动。
/// 【设计模式】：沉浸式媒体消费全屏视图（Immersive Night-Reader View）。
/// 【设计原则】：遵循单一职责原则(SRP)、Reduce Motion 无障碍降级与四主题一致性。
public struct StoryReaderView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let viewModel: StoryReaderViewModel

    /// 【业务意图】：构建沉浸夜读器视图。
    /// 【边界条件】：退出页面自动暂停并清理前台自动推进定时协程，已开启的睡眠定时将平稳接管背景声音淡出。
    /// 【副作用】：绑定展示 `StoryReaderViewModel` 状态。
    public init(viewModel: StoryReaderViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let isEn = language.effectiveLanguage() == .en

        ZStack {
            VStack(spacing: 0) {
                topBar(isEn: isEn)

                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: theme.spacing.lg) {
                            storyHeroHeader(isEn: isEn)

                            ForEach(Array(viewModel.story.segments.enumerated()), id: \.element.id) { idx, segment in
                                segmentRow(segment: segment, index: idx)
                                    .id(idx)
                            }

                            if let banner = viewModel.completionBannerMessage {
                                completionCard(banner: banner, isEn: isEn)
                            }

                            Color.clear.frame(height: 40)
                        }
                        .padding(.horizontal, theme.spacing.lg)
                        .padding(.top, theme.spacing.md)
                    }
                    .onChange(of: viewModel.currentSegmentIndex) { _, targetIndex in
                        if reduceMotion {
                            proxy.scrollTo(targetIndex, anchor: .center)
                        } else {
                            withAnimation(.easeInOut(duration: 0.65)) {
                                proxy.scrollTo(targetIndex, anchor: .center)
                            }
                        }
                    }
                }

                bottomControlDeck(isEn: isEn)
            }
            .acousticCanvasBackground()

            if viewModel.screenDimLevel.overlayOpacity > 0.01 {
                Color.black
                    .opacity(viewModel.screenDimLevel.overlayOpacity)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: viewModel.screenDimLevel)
            }
        }
        .preferredColorScheme(theme.preferredColorScheme)
        .onDisappear {
            viewModel.cleanupOnDismiss()
        }
    }

    private func topBar(isEn: Bool) -> some View {
        HStack(spacing: theme.spacing.xs) {
            Button {
                viewModel.cleanupOnDismiss()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.colors.textSecondary)
                    .frame(width: 40, height: 40)
                    .acousticRecessedWell()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(HushL10n.text(.commonClose, language: language))
            .accessibilityIdentifier(HushAccessibilityID.StoryReader.closeButton)

            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.story.category.displayName(language: language))
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                Text(viewModel.story.title.localized(for: language))
                    .font(theme.typography.caption.weight(.semibold))
                    .foregroundStyle(theme.colors.textPrimary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                viewModel.cycleScreenDimLevel()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "moon.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                    Text(viewModel.screenDimLevel.label(language: language))
                        .font(theme.typography.caption)
                }
                .foregroundStyle(theme.colors.textSecondary)
                .padding(.horizontal, 10)
                .frame(height: 34)
                .acousticRecessedWell()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isEn ? "Cycle night dimmer" : "切换夜读暗屏深度")

            Button {
                viewModel.toggleFavorite()
            } label: {
                Image(systemName: viewModel.isFavorite ? "heart.fill" : "heart")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(viewModel.isFavorite ? theme.colors.accentAmber : theme.colors.textSecondary)
                    .frame(width: 40, height: 40)
                    .acousticRecessedWell()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isEn ? "Favorite story" : "收藏本篇")
        }
        .padding(.horizontal, theme.spacing.md)
        .padding(.vertical, theme.spacing.sm)
    }

    private func storyHeroHeader(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.xs) {
            HStack {
                AcousticBadge(
                    text: viewModel.story.kind.displayName(language: language),
                    tone: viewModel.story.kind == .bedtimeStory ? .amber : .mist,
                    showsIndicatorDot: viewModel.isPlayingAutoScroll
                )
                Spacer()
                Button {
                    Task { await viewModel.toggleAccompaniment() }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: viewModel.isAccompanimentEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text(viewModel.pairedSoundscapeTitle)
                            .font(theme.typography.caption)
                            .lineLimit(1)
                    }
                    .foregroundStyle(viewModel.isAccompanimentEnabled ? theme.colors.accentAmber : theme.colors.textMuted)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(Capsule(style: .continuous).fill(theme.colors.surfacePrimary))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isEn ? "Toggle ambient accompaniment" : "开关配套环境声景")
            }

            Text(viewModel.story.title.localized(for: language))
                .font(theme.typography.displayTitle)
                .foregroundStyle(theme.colors.textPrimary)

            Text(viewModel.story.authorNote.localized(for: language))
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(theme.spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .acousticPanel(isHighlighted: false)
    }

    private func segmentRow(segment: StorySegment, index: Int) -> some View {
        let isActive = index == viewModel.currentSegmentIndex
        let isPast = index < viewModel.currentSegmentIndex

        return Button {
            viewModel.selectSegment(at: index)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(isActive ? theme.colors.accentAmber : theme.colors.borderSubtle)
                    .frame(width: isActive ? 4 : 2)
                    .padding(.vertical, 4)

                VStack(alignment: .leading, spacing: 6) {
                    if let heading = segment.heading {
                        Text(heading.localized(for: language))
                            .font(theme.typography.caption.weight(.semibold))
                            .foregroundStyle(isActive ? theme.colors.accentAmber : theme.colors.textMuted)
                    }

                    Text(segment.body.localized(for: language))
                        .font(.system(size: isActive ? 18 : 16, weight: .regular, design: .serif))
                        .lineSpacing(8)
                        .foregroundStyle(
                            isActive
                                ? theme.colors.textPrimary
                                : (isPast ? theme.colors.textMuted : theme.colors.textSecondary)
                        )
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .background {
                RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                    .fill(isActive ? theme.colors.surfacePrimary.opacity(0.92) : Color.clear)
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: isActive)
        }
        .buttonStyle(.plain)
    }

    private func completionCard(banner: String, isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack(spacing: 8) {
                Image(systemName: "moon.stars.fill")
                    .foregroundStyle(theme.colors.accentAmber)
                Text(banner)
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
            }
            Text(isEn
                 ? "Paired ambient soundscape can continue gently via sleep timer below."
                 : "下方可一键续启睡眠淡出定时，配套声景将继续安心伴眠直至自动收声。")
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)
        }
        .padding(theme.spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .acousticPanel(isHighlighted: true)
    }

    private func bottomControlDeck(isEn: Bool) -> some View {
        VStack(spacing: theme.spacing.sm) {
            VStack(spacing: 4) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule(style: .continuous)
                            .fill(theme.colors.borderSubtle)
                            .frame(height: 4)
                        Capsule(style: .continuous)
                            .fill(theme.colors.accentAmber)
                            .frame(width: max(8, geo.size.width * viewModel.overallProgress), height: 4)
                    }
                }
                .frame(height: 4)

                HStack {
                    Text(isEn
                         ? "Passage \(viewModel.currentSegmentIndex + 1)/\(max(1, viewModel.story.segments.count))"
                         : "第 \(viewModel.currentSegmentIndex + 1)/\(max(1, viewModel.story.segments.count)) 段")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                    Spacer()
                    Text(viewModel.formattedRemainingTime)
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(theme.colors.textSecondary)
                }
            }

            HStack(spacing: theme.spacing.sm) {
                Button {
                    viewModel.stepSegment(delta: -1)
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.colors.textSecondary)
                        .frame(width: 40, height: 40)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isEn ? "Previous passage" : "上一段")

                Button {
                    viewModel.stepSegment(delta: 1)
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.colors.textSecondary)
                        .frame(width: 40, height: 40)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isEn ? "Next passage" : "下一段")

                Button {
                    Task { await viewModel.toggleAutoScrollPlayback() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: viewModel.isPlayingAutoScroll ? "pause.fill" : "play.fill")
                            .font(.system(size: 13, weight: .bold))
                        Text(viewModel.isPlayingAutoScroll
                             ? (isEn ? "Pause Scroll" : "暂停伴读")
                             : (isEn ? "Begin Night Scroll" : "开启渐进夜读"))
                            .font(theme.typography.caption.weight(.semibold))
                    }
                    .foregroundStyle(theme.colors.onAccentText)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 42)
                    .background(Capsule(style: .continuous).fill(theme.colors.accentAmber))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(HushAccessibilityID.StoryReader.playAudioButton)

                if !viewModel.hasLoggedCompletion {
                    Button {
                        Task { await viewModel.completeStorySessionIfNeeded() }
                    } label: {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(theme.colors.accentMist)
                            .frame(width: 40, height: 40)
                            .acousticRecessedWell()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isEn ? "Mark completed" : "标记本篇已完成")
                }
            }

            HStack(spacing: 6) {
                ForEach(StoryReadingSpeed.allCases) { speed in
                    let selected = viewModel.paceEngine.speed == speed
                    Button {
                        viewModel.setReadingSpeed(speed)
                    } label: {
                        Text(speed.displayTitle(language: language))
                            .font(theme.typography.caption)
                            .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .padding(.horizontal, 9)
                            .frame(height: 28)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(selected ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                            )
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Menu {
                    Button(isEn ? "Sleep Fade: 15 min" : "15 分钟后淡出熄声") {
                        Task { await viewModel.triggerSleepFadeMinutes(15) }
                    }
                    Button(isEn ? "Sleep Fade: 30 min" : "30 分钟后淡出熄声") {
                        Task { await viewModel.triggerSleepFadeMinutes(30) }
                    }
                    Button(isEn ? "Sleep Fade: 45 min" : "45 分钟后淡出熄声") {
                        Task { await viewModel.triggerSleepFadeMinutes(45) }
                    }
                    if viewModel.sleepTimerActiveText != nil {
                        Button(isEn ? "Cancel Sleep Timer" : "关闭睡眠定时", role: .destructive) {
                            Task { await viewModel.triggerSleepFadeMinutes(0) }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "bed.double.fill")
                            .font(.system(size: 11))
                        Text(viewModel.sleepTimerActiveText ?? (isEn ? "Sleep Fade" : "伴眠定时"))
                            .font(theme.typography.caption)
                    }
                    .foregroundStyle(viewModel.sleepTimerActiveText != nil ? theme.colors.accentAmber : theme.colors.textSecondary)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .acousticRecessedWell()
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
        .padding(.horizontal, theme.spacing.md)
        .padding(.bottom, theme.spacing.sm)
    }
}
