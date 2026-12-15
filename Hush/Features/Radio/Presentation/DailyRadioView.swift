import SwiftUI

/// 【职责说明】：每日混音电台完整视图，呈现当日 DJ 文学开场导语卡片、正在播出与下一曲预告控制卡、24 小时确定性时刻表、手动心情/声源点台及本周最爱收听统计。
/// 【设计模式】：纯表现层电台视图（Pure Presentational Radio View）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题多态自适应与双语 iPhone / iPad / Mac 全布局合规原则。
public struct DailyRadioView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.dismiss) private var dismiss

    private let viewModel: DailyRadioViewModel
    private let showsDismissButton: Bool

    public init(viewModel: DailyRadioViewModel, showsDismissButton: Bool = false) {
        self.viewModel = viewModel
        self.showsDismissButton = showsDismissButton
    }

    public var body: some View {
        let isEn = language.effectiveLanguage() == .en

        ZStack(alignment: .top) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: theme.spacing.lg) {
                    headerBar(isEn: isEn)
                    djOpeningNoteCard(isEn: isEn)
                    modeSwitcher(isEn: isEn)

                    if layoutMetrics.usesTwoColumnSoundDesign {
                        HStack(alignment: .top, spacing: theme.spacing.lg) {
                            VStack(spacing: theme.spacing.lg) {
                                nowPlayingCard(isEn: isEn)
                                weeklyFavoritesAndHistoryCard(isEn: isEn)
                            }
                            .frame(maxWidth: .infinity)

                            VStack(spacing: theme.spacing.lg) {
                                if viewModel.stationMode == .manualCurator {
                                    manualCuratorCard(isEn: isEn)
                                }
                                trackQueueListCard(isEn: isEn)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    } else {
                        nowPlayingCard(isEn: isEn)
                        if viewModel.stationMode == .manualCurator {
                            manualCuratorCard(isEn: isEn)
                        }
                        trackQueueListCard(isEn: isEn)
                        weeklyFavoritesAndHistoryCard(isEn: isEn)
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
    }

    // MARK: - 顶部标题与 DJ 开场文学卡片

    private func headerBar(isEn: Bool) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("HUSH FM · \(viewModel.dailySchedule.openingNote.stationCode)")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Text(isEn ? "Daily Mix Radio" : "每日混音电台")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Text(isEn
                    ? "Deterministic 24h circadian broadcast & custom mood stations with seamless crossfades"
                    : "以日期为种子的全天候 24 小时确定性电台 · 兼容睡眠定时 · 支持手动心情点台")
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
                .accessibilityIdentifier("hush.radio.close")
            }
        }
    }

    private func djOpeningNoteCard(isEn: Bool) -> some View {
        let note = viewModel.dailySchedule.openingNote
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(note.dateKey, systemImage: "radio")
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(theme.colors.accentAmber)
                Spacer()
                AcousticBadge(text: note.moodTag(isEnglish: isEn), tone: .neutral, showsIndicatorDot: true)
            }

            Text(note.title(isEnglish: isEn))
                .font(theme.typography.sectionTitle)
                .foregroundStyle(theme.colors.textPrimary)

            Text(note.monolog(isEnglish: isEn))
                .font(theme.typography.body)
                .foregroundStyle(theme.colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(theme.spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .acousticPanel(isHighlighted: viewModel.isPlaying)
    }

    private func modeSwitcher(isEn: Bool) -> some View {
        HStack(spacing: 6) {
            ForEach(RadioStationMode.allCases) { mode in
                let selected = viewModel.stationMode == mode
                Button {
                    Task { await viewModel.switchStationMode(mode) }
                } label: {
                    Text(mode.displayTitle(isEnglish: isEn))
                        .font(theme.typography.caption.weight(.semibold))
                        .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background {
                            Capsule(style: .continuous)
                                .fill(selected ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(mode == .dailySchedule ? HushAccessibilityID.Radio.modeDailyButton : HushAccessibilityID.Radio.modeCustomButton)
            }
        }
        .padding(4)
        .acousticRecessedWell()
    }

    // MARK: - 正在播出 + 下一曲预告控制卡

    private func nowPlayingCard(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack {
                Text(viewModel.isPlaying
                    ? (isEn ? "ON AIR · CONTINUOUS MIX" : "正在播出 · 实时电台")
                    : (isEn ? "STANDBY · READY TO TUNE" : "待机调频 · 随时起播"))
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(viewModel.isPlaying ? theme.colors.accentAmber : theme.colors.textMuted)
                Spacer()
                if viewModel.isCrossfading {
                    Text(isEn ? "CROSSFADING..." : "交叉淡变过渡中…")
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(theme.colors.accentMist)
                } else if let sleep = viewModel.sleepTimer, sleep.isRunning {
                    Label(sleep.formattedRemainingTime, systemImage: "moon.zzz.fill")
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(theme.colors.accentMist)
                }
            }

            if let track = viewModel.currentTrack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(track.circadianSlot.displayTitle(isEnglish: isEn))
                        .font(theme.typography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.accentMist)

                    Text(track.title(isEnglish: isEn))
                        .font(theme.typography.displayTitle)
                        .foregroundStyle(theme.colors.textPrimary)

                    Text(track.curatorLine(isEnglish: isEn))
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 6) {
                        ForEach(track.layers.prefix(4)) { layer in
                            AcousticBadge(
                                text: HushBilingualContentCatalog.soundDisplayName(for: layer.kind, language: language),
                                tone: .neutral,
                                showsIndicatorDot: false
                            )
                        }
                    }
                    .padding(.top, 4)
                }
            }

            // 播控按钮组（上一首 / 播放暂停 / 下一首）
            HStack(spacing: theme.spacing.md) {
                Button {
                    Task { await viewModel.skipToPreviousTrack() }
                } label: {
                    Image(systemName: "backward.end.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(theme.colors.textPrimary)
                        .frame(width: 48, height: 48)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)

                Button {
                    Task { await viewModel.togglePlayback() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: viewModel.isPlaying ? "pause.fill" : "play.fill")
                        Text(viewModel.isPlaying
                            ? (isEn ? "Pause Radio" : "暂停电台")
                            : (isEn ? "Tune In" : "收听本台"))
                            .font(theme.typography.sectionTitle)
                    }
                    .foregroundStyle(theme.colors.onAccentText)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Capsule(style: .continuous).fill(theme.colors.accentAmber))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(HushAccessibilityID.Radio.playPauseButton)

                Button {
                    Task { await viewModel.skipToNextTrack() }
                } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(theme.colors.textPrimary)
                        .frame(width: 48, height: 48)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
            }

            if let upNext = viewModel.nextTrack {
                HStack(spacing: 8) {
                    Text(isEn ? "UP NEXT" : "下一曲预告")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(theme.colors.accentMist)
                    Text(upNext.title(isEnglish: isEn))
                        .font(theme.typography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    Text("\(viewModel.remainingSecondsInTrack / 60)m")
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(theme.colors.textMuted)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .acousticRecessedWell()
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: viewModel.isPlaying)
    }

    // MARK: - 手动心情与期望声源工坊

    private func manualCuratorCard(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack {
                Text(isEn ? "CURATE BY MOOD & SOUND" : "点选此刻心情与期望声源")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                Spacer()
                Button {
                    viewModel.saveCurrentManualStation()
                } label: {
                    Label(isEn ? "Save" : "收藏台标", systemImage: "bookmark.fill")
                        .font(theme.typography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.accentAmber)
                }
                .buttonStyle(.plain)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: theme.spacing.xs) {
                    ForEach(RadioMoodPreset.allCases) { mood in
                        let selected = viewModel.manualRequest.mood == mood
                        Button {
                            Task { await viewModel.selectMoodPreset(mood) }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: mood.symbolName)
                                    .font(.system(size: 12, weight: .semibold))
                                Text(mood.displayTitle(isEnglish: isEn))
                                    .font(theme.typography.caption.weight(.semibold))
                            }
                            .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 36)
                            .background {
                                Capsule(style: .continuous)
                                    .fill(selected ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(isEn ? "MUST-INCLUDE LAYERS (UP TO 3)" : "点缀期望听到的声音（最多选 3 项）")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(theme.colors.textMuted)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 6)], spacing: 6) {
                    ForEach([SoundKind.rain, .morningBirds, .campfire, .oceanWaves, .brookStream, .cafeAmbience, .harmonicSingingBowl, .tuningForkSet, .pinkNoise], id: \.id) { kind in
                        let active = viewModel.manualRequest.desiredSounds.contains(kind)
                        Button {
                            viewModel.toggleDesiredSound(kind)
                        } label: {
                            Text(HushBilingualContentCatalog.soundDisplayName(for: kind, language: language))
                                .font(theme.typography.caption.weight(.semibold))
                                .foregroundStyle(active ? theme.colors.onAccentText : theme.colors.textSecondary)
                                .frame(maxWidth: .infinity, minHeight: 34)
                                .background {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(active ? theme.colors.accentBotanical : theme.colors.surfacePrimary)
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !viewModel.savedStations.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(isEn ? "SAVED CUSTOM STATIONS" : "已收藏手动电台")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(theme.colors.textMuted)
                    ForEach(viewModel.savedStations.prefix(4)) { station in
                        HStack {
                            Button {
                                Task { await viewModel.loadSavedStation(station) }
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: station.mood.symbolName)
                                        .foregroundStyle(theme.colors.accentAmber)
                                    Text(station.title(isEnglish: isEn))
                                        .font(theme.typography.caption.weight(.semibold))
                                        .foregroundStyle(theme.colors.textPrimary)
                                        .lineLimit(1)
                                }
                            }
                            .buttonStyle(.plain)
                            Spacer()
                            Button {
                                viewModel.removeSavedStation(id: station.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 11))
                                    .foregroundStyle(theme.colors.textMuted)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .acousticRecessedWell()
                    }
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    // MARK: - 24 小时时刻表 / 曲目队列

    private func trackQueueListCard(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            Text(viewModel.stationMode == .dailySchedule
                ? (isEn ? "24H DETERMINISTIC SCHEDULE" : "今日 24 小时固定节目单")
                : (isEn ? "GENERATED MIX SEQUENCE" : "即时算法编排队列"))
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.accentMist)

            ForEach(Array(viewModel.activePlaylist.enumerated()), id: \.element.id) { idx, track in
                let isCurrent = idx == viewModel.currentTrackIndex
                Button {
                    Task { await viewModel.selectTrack(at: idx) }
                } label: {
                    HStack(spacing: theme.spacing.sm) {
                        Text(viewModel.stationMode == .dailySchedule
                            ? String(format: "%02d:00", track.hourSlot)
                            : String(format: "#%02d", idx + 1))
                            .font(theme.typography.telemetryMono.weight(.bold))
                            .foregroundStyle(isCurrent ? theme.colors.accentAmber : theme.colors.textMuted)
                            .frame(width: 48, alignment: .leading)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title(isEnglish: isEn))
                                .font(theme.typography.caption.weight(isCurrent ? .bold : .semibold))
                                .foregroundStyle(isCurrent ? theme.colors.accentAmber : theme.colors.textPrimary)
                            Text(track.circadianSlot.displayTitle(isEnglish: isEn))
                                .font(.system(size: 11))
                                .foregroundStyle(theme.colors.textMuted)
                        }
                        Spacer()
                        Text("\(track.durationMinutes)m")
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(theme.colors.textSecondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background {
                        RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                            .fill(isCurrent ? theme.colors.accentAmber.opacity(0.14) : theme.colors.surfacePrimary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    // MARK: - 本周最爱 & 最近收听历史

    private func weeklyFavoritesAndHistoryCard(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            Text(isEn ? "WEEKLY RADIO FAVORITES" : "本周最爱 & 收听足迹")
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.accentMist)

            if viewModel.weeklyFavorites.isEmpty {
                Text(isEn
                    ? "Start listening to accumulate your top tracks of the week."
                    : "播放电台后，系统会自动汇总你本周反复收听的最爱声景单元。")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textMuted)
            } else {
                ForEach(Array(viewModel.weeklyFavorites.enumerated()), id: \.element.id) { idx, fav in
                    HStack {
                        Text("\(idx + 1)")
                            .font(theme.typography.telemetryMono.weight(.bold))
                            .foregroundStyle(theme.colors.accentAmber)
                            .frame(width: 22)
                        Text(fav.title(isEnglish: isEn))
                            .font(theme.typography.caption.weight(.semibold))
                            .foregroundStyle(theme.colors.textPrimary)
                        Spacer()
                        Text(isEn ? "\(fav.playCount)x · \(fav.totalMinutes)m" : "\(fav.playCount) 次 · \(fav.totalMinutes) 分")
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(theme.colors.textSecondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .acousticRecessedWell()
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }
}
