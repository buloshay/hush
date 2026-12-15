import SwiftUI

/// 【职责说明】：watchOS 端「声景速播」主列表页，展现本机与遥控双模式切换、收藏精选卡片、声波律动总控与详尽声层控制入口。
/// 【设计模式】：纯声明式视图（Declarative Soundscape Hub View）。
/// 【设计原则】：遵循单一职责原则(SRP)与手表小屏单手操作人体工学原则。
public struct WatchSoundscapeListView: View {
    @Environment(\.hushWatchLanguage) private var language

    @Bindable var viewModel: WatchSoundscapeViewModel
    let connectivity: WatchConnectivityCoordinator
    let theme: any WatchThemeProtocol

    @State private var detailTarget: WatchSoundscapePresetDTO?
    @State private var crownVolumePercent: Double = 72.0

    /// 【业务意图】：构建手表声景列表主界面。
    /// 【边界条件】：所有状态变更交由 `viewModel` 处理。
    /// 【副作用】：无直接持久化或引擎调用。
    public init(
        viewModel: WatchSoundscapeViewModel,
        connectivity: WatchConnectivityCoordinator,
        theme: any WatchThemeProtocol
    ) {
        self.viewModel = viewModel
        self.connectivity = connectivity
        self.theme = theme
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                WatchConnectionStatusBadge(
                    phase: connectivity.connectionPhase,
                    queuedCount: connectivity.queuedCommandCount,
                    language: language,
                    theme: theme
                )

                targetPickerBar

                activeTransportCard

                if !viewModel.favoriteSoundscapes.isEmpty {
                    sectionHeader(WatchL10n.text(.soundFavorites, language: language))
                    ForEach(viewModel.favoriteSoundscapes) { item in
                        soundscapeRow(item)
                    }
                }

                if !viewModel.curatedSoundscapes.isEmpty {
                    sectionHeader(WatchL10n.text(.soundBuiltIn, language: language))
                    ForEach(viewModel.curatedSoundscapes) { item in
                        soundscapeRow(item)
                    }
                }
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 14)
        }
        .background(theme.canvas.ignoresSafeArea())
        .navigationTitle(WatchL10n.text(.navSoundscapes, language: language))
        .navigationDestination(item: $detailTarget) { soundscape in
            WatchSoundscapeDetailView(
                soundscape: soundscape,
                viewModel: viewModel,
                theme: theme
            )
        }
        .focusable(true)
        .digitalCrownRotation(
            $crownVolumePercent,
            from: 0,
            through: 100,
            by: 4,
            sensitivity: .medium,
            isContinuous: false,
            isHapticFeedbackEnabled: true
        )
        .onAppear {
            crownVolumePercent = (viewModel.activeMasterVolume * 100).rounded()
        }
        .onChange(of: crownVolumePercent) { _, nextVal in
            Task {
                await viewModel.adjustMasterVolume(nextVal / 100.0)
            }
        }
    }

    private var targetPickerBar: some View {
        HStack(spacing: 4) {
            targetSegmentButton(
                title: WatchL10n.text(.soundTargetWatch, language: language),
                symbol: "applewatch",
                isSelected: viewModel.playbackTarget == .watchLocal
            ) {
                viewModel.switchTarget(.watchLocal)
                crownVolumePercent = (viewModel.activeMasterVolume * 100).rounded()
            }

            targetSegmentButton(
                title: WatchL10n.text(.soundTargetPhone, language: language),
                symbol: "iphone",
                isSelected: viewModel.playbackTarget == .phoneRemote
            ) {
                viewModel.switchTarget(.phoneRemote)
                crownVolumePercent = (viewModel.activeMasterVolume * 100).rounded()
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(theme.surface)
        )
    }

    private func targetSegmentButton(
        title: String,
        symbol: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.system(.caption2, design: .rounded).weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(isSelected ? theme.canvas : theme.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 34)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(isSelected ? theme.accent : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }

    private var activeTransportCard: some View {
        let isEng = language.effectiveLanguage() == .en
        let titleText = viewModel.playbackTarget == .phoneRemote
            ? connectivity.phoneSoundscapeName
            : viewModel.selectedSoundscape.localizedName(isEnglish: isEng)

        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                WatchSoundOrbMeter(isActive: viewModel.isCurrentlyPlayingTarget, theme: theme)
                VStack(alignment: .leading, spacing: 2) {
                    Text(titleText)
                        .font(.system(.footnote, design: .rounded).weight(.semibold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    Text("\(WatchL10n.text(.soundVolume, language: language)) \(Int(crownVolumePercent))%")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(theme.textMuted)
                }
                Spacer()
                Button {
                    Task { await viewModel.toggleMasterPlayback() }
                } label: {
                    Image(systemName: viewModel.isCurrentlyPlayingTarget ? "pause.fill" : "play.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(theme.canvas)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(theme.accent))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: theme.cardCornerRadius, style: .continuous)
                .fill(theme.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: theme.cardCornerRadius, style: .continuous)
                        .strokeBorder(viewModel.isCurrentlyPlayingTarget ? theme.accent.opacity(0.6) : theme.borderSubtle, lineWidth: 1)
                )
        )
    }

    private func sectionHeader(_ title: String) -> some View {
        HStack {
            Text(title.uppercased())
                .font(.system(.caption2, design: .rounded).weight(.bold))
                .foregroundStyle(theme.textMuted)
            Spacer()
        }
        .padding(.top, 4)
        .padding(.horizontal, 4)
    }

    private func soundscapeRow(_ item: WatchSoundscapePresetDTO) -> some View {
        let isEng = language.effectiveLanguage() == .en
        let isActive: Bool = {
            if viewModel.playbackTarget == .watchLocal {
                return viewModel.selectedSoundscape.id == item.id && viewModel.isCurrentlyPlayingTarget
            } else {
                return connectivity.phoneSoundscapeID == item.id && connectivity.isPhonePlaying
            }
        }()

        return HStack(spacing: 8) {
            Button {
                Task { await viewModel.selectAndPlay(item) }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: item.symbolName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isActive ? theme.canvas : theme.accent)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(isActive ? theme.accent : theme.surfaceElevated))

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(item.localizedName(isEnglish: isEng))
                                .font(.system(.footnote, design: .rounded).weight(.semibold))
                                .foregroundStyle(theme.textPrimary)
                                .lineLimit(1)
                            if item.isCustomFromPhone {
                                Image(systemName: "iphone.radiowaves.left.and.right")
                                    .font(.system(size: 9))
                                    .foregroundStyle(theme.secondaryAccent)
                            }
                        }
                        Text(item.localizedSubtitle(isEnglish: isEng))
                            .font(.system(.caption2, design: .rounded))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 2)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                detailTarget = item
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 34, height: 38)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isActive ? theme.surfaceElevated : theme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(isActive ? theme.accent.opacity(0.65) : theme.borderSubtle, lineWidth: 1)
                )
        )
    }
}

/// 【职责说明】：watchOS 声景详情与独立声层即时开关页，支持手腕端不依赖手机逐层开关自然音色。
/// 【设计模式】：详情配置子页（Soundscape Layer Inspector View）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct WatchSoundscapeDetailView: View {
    @Environment(\.hushWatchLanguage) private var language

    let soundscape: WatchSoundscapePresetDTO
    @Bindable var viewModel: WatchSoundscapeViewModel
    let theme: any WatchThemeProtocol

    public init(
        soundscape: WatchSoundscapePresetDTO,
        viewModel: WatchSoundscapeViewModel,
        theme: any WatchThemeProtocol
    ) {
        self.soundscape = soundscape
        self.viewModel = viewModel
        self.theme = theme
    }

    public var body: some View {
        let isEng = language.effectiveLanguage() == .en
        let layersToShow = viewModel.selectedSoundscape.id == soundscape.id && !viewModel.watchLayers.isEmpty
            ? viewModel.watchLayers
            : soundscape.layers

        ScrollView {
            VStack(spacing: 8) {
                VStack(spacing: 4) {
                    Image(systemName: soundscape.symbolName)
                        .font(.title3)
                        .foregroundStyle(theme.accent)
                    Text(soundscape.localizedName(isEnglish: isEng))
                        .font(.system(.headline, design: .rounded))
                        .foregroundStyle(theme.textPrimary)
                        .multilineTextAlignment(.center)
                    Text(soundscape.localizedSubtitle(isEnglish: isEng))
                        .font(.system(.caption2, design: .rounded))
                        .foregroundStyle(theme.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.bottom, 4)

                Button {
                    Task { await viewModel.selectAndPlay(soundscape) }
                } label: {
                    let playing = viewModel.selectedSoundscape.id == soundscape.id && viewModel.isCurrentlyPlayingTarget
                    Label(
                        WatchL10n.text(playing ? .soundStop : .soundPlay, language: language),
                        systemImage: playing ? "stop.fill" : "play.fill"
                    )
                }
                .buttonStyle(
                    WatchAcousticPillButtonStyle(
                        fillColor: theme.accent,
                        borderColor: theme.accentGlow,
                        foregroundColor: theme.canvas
                    )
                )

                HStack {
                    Text(WatchL10n.text(.soundLayers, language: language))
                        .font(.system(.caption2, design: .rounded).weight(.bold))
                        .foregroundStyle(theme.textMuted)
                    Spacer()
                }
                .padding(.top, 4)

                ForEach(layersToShow) { layer in
                    let kind = WatchSoundKind.mapFromPhoneKey(layer.soundKindKey)
                    Button {
                        Task {
                            viewModel.selectedSoundscape = soundscape
                            await viewModel.toggleWatchLayer(id: layer.id)
                        }
                    } label: {
                        HStack {
                            Image(systemName: kind.symbolName)
                                .foregroundStyle(layer.isEnabled ? theme.accent : theme.textMuted)
                                .frame(width: 22)
                            Text(kind.localizedTitle(isEnglish: isEng))
                                .font(.system(.caption, design: .rounded).weight(.medium))
                                .foregroundStyle(theme.textPrimary)
                            Spacer()
                            Image(systemName: layer.isEnabled ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(layer.isEnabled ? theme.accent : theme.textMuted)
                        }
                        .padding(.horizontal, 10)
                        .frame(minHeight: 42)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(layer.isEnabled ? theme.surfaceElevated : theme.surface)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 12)
        }
        .background(theme.canvas.ignoresSafeArea())
    }
}
