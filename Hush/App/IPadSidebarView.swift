import SwiftUI

/// 【职责说明】：iPad 三栏 `NavigationSplitView` 第一栏（Sidebar），承载声屿品牌铭牌、活跃音频指示器、十大工作区导航行、可拖拽快捷声景目录与快捷键面板入口。
/// 【设计模式】：自定义主题侧边栏容器视图（Themed Sidebar View）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)，不反向依赖底层引擎状态流。
public struct IPadSidebarView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.openWindow) private var openWindow

    @Binding private var selection: IPadWorkspaceDestination
    private let studioViewModel: SoundscapeStudioViewModel
    private let focusTimerViewModel: FocusTimerViewModel
    private let onOpenShortcuts: () -> Void

    /// 【业务意图】：构建 iPad 第一栏自定义侧边栏视图。
    /// 【边界条件】：所有导航项均可被选中并在多端自适应模式下平滑切换；右侧快捷声景可点击直播或直接拖出。
    /// 【副作用】：绑定修改 `selection` 及调用播放动作。
    public init(
        selection: Binding<IPadWorkspaceDestination>,
        studioViewModel: SoundscapeStudioViewModel,
        focusTimerViewModel: FocusTimerViewModel,
        onOpenShortcuts: @escaping () -> Void
    ) {
        self._selection = selection
        self.studioViewModel = studioViewModel
        self.focusTimerViewModel = focusTimerViewModel
        self.onOpenShortcuts = onOpenShortcuts
    }

    public var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                brandHeaderCard

                sidebarSection(
                    title: "工作空间",
                    items: IPadWorkspaceDestination.allCases.filter(\.isPrimaryGroup)
                )

                quickSoundscapesSection

                sidebarSection(
                    title: "实验室与工具",
                    items: IPadWorkspaceDestination.allCases.filter { !$0.isPrimaryGroup }
                )
            }
            .padding(theme.spacing.md)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
    }

    private var brandHeaderCard: some View {
        let isPlaying = studioViewModel.engineState == .playing

        return VStack(alignment: .leading, spacing: theme.spacing.xs) {
            HStack {
                Text(HushL10n.text(.appName, language: language))
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer()
                AcousticBadge(
                    text: isPlaying ? "PLAYING" : "STANDBY",
                    tone: isPlaying ? .amber : .neutral,
                    showsIndicatorDot: isPlaying
                )
            }

            HStack(spacing: 8) {
                Button {
                    Task { await studioViewModel.toggleMasterPlayback() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text(isPlaying ? "暂停主控" : "播放 \(studioViewModel.activeSoundscapeTitle)")
                            .font(theme.typography.caption.weight(.semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(theme.colors.onAccentText)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 36)
                    .background(Capsule(style: .continuous).fill(theme.colors.accentAmber))
                }
                .buttonStyle(.plain)
                .hushPillHoverEffect()

                Button(action: onOpenShortcuts) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.colors.textSecondary)
                        .frame(width: 36, height: 36)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                .hushPillHoverEffect()
                .accessibilityLabel("快捷键速查")

                Button {
                    openWindow(
                        id: HushWindowSceneID.workspace,
                        value: HushWindowLaunchPayload(
                            destinationRawValue: selection.rawValue,
                            focusedSoundscapeID: studioViewModel.activeSoundscapeID,
                            focusedSoundscapeName: studioViewModel.activeSoundscapeTitle,
                            autoPlaySoundscape: false
                        )
                    )
                } label: {
                    Image(systemName: "plus.rectangle.on.rectangle")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.colors.accentMist)
                        .frame(width: 36, height: 36)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                .hushPillHoverEffect()
                .accessibilityLabel("新建独立窗口")
            }

            if focusTimerViewModel.isFocusSessionActive {
                HStack(spacing: 6) {
                    Image(systemName: "timer")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(theme.colors.accentMist)
                    Text("专注倒计时：\(focusTimerViewModel.formattedRemainingTime)")
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(theme.colors.accentMist)
                }
                .padding(.top, 2)
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: isPlaying)
    }

    private func sidebarSection(title: String, items: [IPadWorkspaceDestination]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.textMuted)
                .tracking(1.4)
                .padding(.horizontal, 6)

            ForEach(items) { item in
                let isSelected = selection == item
                Button {
                    if item == .shortcuts {
                        onOpenShortcuts()
                    } else {
                        selection = item
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: item.symbolName)
                            .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? theme.colors.accentAmber : theme.colors.textSecondary)
                            .frame(width: 22)

                        Text(item.title)
                            .font(theme.typography.body.weight(isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? theme.colors.textPrimary : theme.colors.textSecondary)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        if let hint = item.shortcutHint {
                            Text(hint)
                                .font(theme.typography.telemetryMono)
                                .foregroundStyle(theme.colors.textMuted)
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 40)
                    .background {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isSelected ? theme.colors.accentAmber.opacity(theme.isLight ? 0.16 : 0.14) : Color.clear)
                            .overlay {
                                if isSelected {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(theme.colors.accentAmber.opacity(0.32), lineWidth: 1)
                                }
                            }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .hushPillHoverEffect()
                .hushKeyboardFocusRing(cornerRadius: 12)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                .accessibilityIdentifier(HushAccessibilityID.Navigation.splitSidebarItem(item.rawValue))
            }
        }
    }

    private var quickSoundscapesSection: some View {
        let topPresets = Array(studioViewModel.soundscapes.prefix(6))

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("声景直达（可拖拽）")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.textMuted)
                    .tracking(1.4)
                Spacer()
                Text("\(studioViewModel.soundscapes.count)")
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(theme.colors.textMuted)
            }
            .padding(.horizontal, 6)

            ForEach(topPresets) { preset in
                let isActive = preset.id == studioViewModel.activeSoundscapeID
                Button {
                    Task { await studioViewModel.selectSoundscape(preset, autoPlay: true) }
                } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(isActive ? theme.colors.accentAmber : theme.colors.textMuted.opacity(0.45))
                            .frame(width: 6, height: 6)
                        Text(preset.name)
                            .font(theme.typography.caption.weight(isActive ? .semibold : .regular))
                            .foregroundStyle(isActive ? theme.colors.textPrimary : theme.colors.textSecondary)
                            .lineLimit(1)
                        Spacer()
                        if preset.isFavorite {
                            Image(systemName: "star.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(theme.colors.accentAmber)
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 34)
                    .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                .hushPillHoverEffect()
                .draggable(SoundscapeDragPayload(soundscape: preset))
                .contextMenu {
                    Button {
                        Task { await studioViewModel.selectSoundscape(preset, autoPlay: true) }
                    } label: {
                        Label("切换并播放", systemImage: "play.fill")
                    }
                    Button {
                        Task {
                            await studioViewModel.mergeSoundscapeLayersFromDrop(
                                SoundscapeDragPayload(soundscape: preset)
                            )
                        }
                    } label: {
                        Label("叠加入当前混音台", systemImage: "square.stack.3d.up")
                    }
                    Button {
                        Task { await studioViewModel.toggleFavorite(for: preset) }
                    } label: {
                        Label(preset.isFavorite ? "取消收藏" : "加入收藏", systemImage: preset.isFavorite ? "star.slash" : "star")
                    }
                    Button {
                        openWindow(
                            id: HushWindowSceneID.workspace,
                            value: HushWindowLaunchPayload(
                                destinationRawValue: IPadWorkspaceDestination.studio.rawValue,
                                focusedSoundscapeID: preset.id,
                                focusedSoundscapeName: preset.name,
                                autoPlaySoundscape: true
                            )
                        )
                    } label: {
                        Label("在新窗口打开", systemImage: "rectangle.badge.plus")
                    }
                }
            }
        }
    }
}
