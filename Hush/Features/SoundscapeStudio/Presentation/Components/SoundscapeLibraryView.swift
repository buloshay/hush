import SwiftUI

/// 【职责说明】：声景库纯渲染视图，支持分类筛选、一键平滑切换声景、收藏星标及用户自建声景的重命名与删除入口。
/// 【设计模式】：纯渲染展示组件（Presentational List View）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)。
public struct SoundscapeLibraryView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.hushLayoutMetrics) private var layoutMetrics

    private let soundscapes: [Soundscape]
    private let creatorExclusiveSoundscapes: [Soundscape]
    private let isCreatorUnlocked: Bool
    private let activeSoundscapeID: UUID?
    private let selectedFilter: SoundscapeLibraryFilter
    private let canSaveCurrentMix: Bool
    private let onSelectFilter: (SoundscapeLibraryFilter) -> Void
    private let onSelectSoundscape: (Soundscape) -> Void
    private let onSelectCreatorSoundscape: ((Soundscape) -> Void)?
    private let onToggleFavorite: (Soundscape) -> Void
    private let onRenameSoundscape: (Soundscape) -> Void
    private let onDeleteSoundscape: (Soundscape) -> Void
    private let onCreateFromCurrentMix: () -> Void
    private let onShareSoundscape: ((Soundscape) -> Void)?
    private let onShareCode: ((Soundscape) -> Void)?
    private let onRemixSoundscape: ((Soundscape) -> Void)?
    private let onOpenImportCode: (() -> Void)?
    private let onMergeIntoMixer: ((Soundscape) -> Void)?
    private let forceSingleColumn: Bool

    /// 【业务意图】：装配声景库列表视图。
    /// 【边界条件】：全部交互动作经闭包回传给 `SoundscapeStudioViewModel`。
    /// 【副作用】：纯声明式渲染。
    public init(
        soundscapes: [Soundscape],
        creatorExclusiveSoundscapes: [Soundscape] = [],
        isCreatorUnlocked: Bool = true,
        activeSoundscapeID: UUID?,
        selectedFilter: SoundscapeLibraryFilter,
        canSaveCurrentMix: Bool,
        onSelectFilter: @escaping (SoundscapeLibraryFilter) -> Void,
        onSelectSoundscape: @escaping (Soundscape) -> Void,
        onSelectCreatorSoundscape: ((Soundscape) -> Void)? = nil,
        onToggleFavorite: @escaping (Soundscape) -> Void,
        onRenameSoundscape: @escaping (Soundscape) -> Void,
        onDeleteSoundscape: @escaping (Soundscape) -> Void,
        onCreateFromCurrentMix: @escaping () -> Void,
        onShareSoundscape: ((Soundscape) -> Void)? = nil,
        onShareCode: ((Soundscape) -> Void)? = nil,
        onRemixSoundscape: ((Soundscape) -> Void)? = nil,
        onOpenImportCode: (() -> Void)? = nil,
        onMergeIntoMixer: ((Soundscape) -> Void)? = nil,
        forceSingleColumn: Bool = false
    ) {
        self.soundscapes = soundscapes
        self.creatorExclusiveSoundscapes = creatorExclusiveSoundscapes
        self.isCreatorUnlocked = isCreatorUnlocked
        self.activeSoundscapeID = activeSoundscapeID
        self.selectedFilter = selectedFilter
        self.canSaveCurrentMix = canSaveCurrentMix
        self.onSelectFilter = onSelectFilter
        self.onSelectSoundscape = onSelectSoundscape
        self.onSelectCreatorSoundscape = onSelectCreatorSoundscape
        self.onToggleFavorite = onToggleFavorite
        self.onRenameSoundscape = onRenameSoundscape
        self.onDeleteSoundscape = onDeleteSoundscape
        self.onCreateFromCurrentMix = onCreateFromCurrentMix
        self.onShareSoundscape = onShareSoundscape
        self.onShareCode = onShareCode
        self.onRemixSoundscape = onRemixSoundscape
        self.onOpenImportCode = onOpenImportCode
        self.onMergeIntoMixer = onMergeIntoMixer
        self.forceSingleColumn = forceSingleColumn
    }

    public var body: some View {
        let colCount = forceSingleColumn ? 1 : layoutMetrics.libraryGridColumns
        let gridColumns = Array(repeating: GridItem(.flexible(), spacing: theme.spacing.md), count: colCount)

        VStack(alignment: .leading, spacing: theme.spacing.md) {
            filterAndCreateBar

            if soundscapes.isEmpty {
                emptyStateCard
            } else {
                LazyVGrid(columns: gridColumns, alignment: .leading, spacing: theme.spacing.md) {
                    ForEach(soundscapes) { soundscape in
                        soundscapeCard(for: soundscape)
                    }
                }
            }

            if !creatorExclusiveSoundscapes.isEmpty && (selectedFilter == .all || selectedFilter == .builtIn) {
                VStack(alignment: .leading, spacing: theme.spacing.sm) {
                    HStack {
                        Text(HushL10n.text(.studioBadgeCreatorExclusive, language: language))
                            .font(theme.typography.sectionTitle)
                            .foregroundStyle(theme.colors.textPrimary)
                        Spacer()
                        AcousticBadge(
                            text: isCreatorUnlocked ? "UNLOCKED" : "CREATOR PACK",
                            tone: .amber,
                            showsIndicatorDot: isCreatorUnlocked
                        )
                    }

                    LazyVGrid(columns: gridColumns, alignment: .leading, spacing: theme.spacing.md) {
                        ForEach(creatorExclusiveSoundscapes) { exclusive in
                            creatorExclusiveCard(exclusive)
                        }
                    }
                }
                .padding(.top, theme.spacing.xs)
            }
        }
    }

    private func creatorExclusiveCard(_ soundscape: Soundscape) -> some View {
        let isSelected = soundscape.id == activeSoundscapeID
        let localizedName = HushBilingualContentCatalog.soundscapeTitle(for: soundscape, language: language)
        let localizedSub = HushBilingualContentCatalog.soundscapeSubtitle(for: soundscape, language: language)

        return Button {
            onSelectCreatorSoundscape?(soundscape)
        } label: {
            VStack(alignment: .leading, spacing: theme.spacing.xs) {
                HStack {
                    Image(systemName: isCreatorUnlocked ? "sparkles" : "lock.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.colors.accentAmber)
                    Text(localizedName)
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Spacer()
                    AcousticBadge(
                        text: HushL10n.text(.studioBadgeCreatorExclusive, language: language),
                        tone: .amber,
                        showsIndicatorDot: isSelected
                    )
                }

                Text(localizedSub)
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
            .padding(theme.spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .acousticPanel(isHighlighted: isSelected)
            .hushPointerHoverEffect(cornerRadius: theme.spacing.panelRadius)
        }
        .buttonStyle(.plain)
    }

    /// 【业务意图】：渲染筛选胶囊条与「保存当前混音」快捷按钮。
    /// 【边界条件】：横向可滑动兼容窄屏 iPhone，避免换行挤压。
    /// 【副作用】：纯视图拼装。
    private var filterAndCreateBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: theme.spacing.xs) {
                ForEach(SoundscapeLibraryFilter.allCases) { filter in
                    let isSelected = filter == selectedFilter
                    Button {
                        onSelectFilter(filter)
                    } label: {
                        Text(filter.title)
                            .font(theme.typography.caption)
                            .fontWeight(isSelected ? .semibold : .regular)
                            .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background {
                                Capsule(style: .continuous)
                                    .fill(isSelected ? theme.colors.accentAmber : theme.colors.surfacePrimary)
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

                Button(action: onCreateFromCurrentMix) {
                    HStack(spacing: 5) {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                        Text("存为声景")
                            .font(theme.typography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(canSaveCurrentMix ? theme.colors.accentMist : theme.colors.textMuted)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background {
                        Capsule(style: .continuous)
                            .fill(theme.colors.accentMist.opacity(canSaveCurrentMix ? 0.14 : 0.05))
                            .overlay {
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        theme.colors.accentMist.opacity(canSaveCurrentMix ? 0.35 : 0.12),
                                        lineWidth: theme.spacing.hairlineWidth
                                    )
                            }
                    }
                }
                .buttonStyle(.plain)

                if let onOpenImportCode {
                    Button(action: onOpenImportCode) {
                        HStack(spacing: 5) {
                            Image(systemName: "qrcode.viewfinder")
                                .font(.system(size: 11, weight: .semibold))
                            Text(HushL10n.text(.shareCodeImportShort, language: language))
                                .font(theme.typography.caption)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(theme.colors.accentAmber)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background {
                            Capsule(style: .continuous)
                                .fill(theme.colors.accentAmber.opacity(0.12))
                                .overlay {
                                    Capsule(style: .continuous)
                                        .strokeBorder(theme.colors.accentAmber.opacity(0.32), lineWidth: theme.spacing.hairlineWidth)
                                }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// 【业务意图】：当当前筛选结果为空（如尚未收藏或尚未自建声景）时展示友好的引导卡片。
    /// 【边界条件】：针对不同筛选态提供明确引导文本。
    /// 【副作用】：纯视图拼装。
    private var emptyStateCard: some View {
        let isFavoritesFilter = selectedFilter == .favorites
        let emblemSymbol = isFavoritesFilter ? "star" : "slider.horizontal.3"
        let emblemColor = isFavoritesFilter ? theme.colors.accentAmber : theme.colors.accentMist

        return VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack(spacing: theme.spacing.sm) {
                ZStack {
                    Circle()
                        .fill(emblemColor.opacity(0.14))
                        .frame(width: 44, height: 44)
                        .overlay {
                            Circle()
                                .strokeBorder(emblemColor.opacity(0.35), lineWidth: 1)
                        }
                    Image(systemName: emblemSymbol)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(emblemColor)
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(isFavoritesFilter ? "暂无收藏声景" : "还没有个人创作声景")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text(isFavoritesFilter ? "FAVORITE ARCHIVE" : "CUSTOM SOUNDSCAPES")
                        .font(theme.typography.eyebrow)
                        .foregroundStyle(emblemColor)
                }
            }

            Text(
                isFavoritesFilter
                    ? "点亮任意声景卡片右上角星标，即可将其固定在这里，桌面小组件也会优先呈现你的收藏。"
                    : "在混音台自由调校多个声层后，点击右上角「保存」或下方按钮即可沉淀为个人专属声景。"
            )
            .font(theme.typography.body)
            .foregroundStyle(theme.colors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)

            if isFavoritesFilter {
                Button {
                    onSelectFilter(.all)
                } label: {
                    Text("浏览全部精选声景")
                        .font(theme.typography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(theme.colors.onAccentText)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(Capsule(style: .continuous).fill(theme.colors.accentAmber))
                }
                .buttonStyle(.plain)
            } else if selectedFilter == .custom {
                Button(action: onCreateFromCurrentMix) {
                    Text("将当前混音存为声景")
                        .font(theme.typography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(theme.colors.onAccentText)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(Capsule(style: .continuous).fill(theme.colors.accentAmber))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(theme.spacing.lg)
        .acousticPanel(isHighlighted: false)
    }

    /// 【业务意图】：渲染单个声景预设卡片，含标题、氛围描述、来源徽章、收藏/编辑操作及声层构成可视化胶囊条。
    /// 【边界条件】：内置声景隐藏重命名与删除入口；当前激活声景高亮暖琥珀边界并显示指示点。
    /// 【副作用】：点击整卡一键切换声景；点击操作按钮触发收藏/编辑/删除。
    private func soundscapeCard(for soundscape: Soundscape) -> some View {
        let isSelected = soundscape.id == activeSoundscapeID
        let visibleLayers = soundscape.layers.filter { !$0.isMuted }

        return VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack(alignment: .top, spacing: theme.spacing.sm) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        if isSelected {
                            Circle()
                                .fill(theme.colors.accentAmber)
                                .frame(width: 7, height: 7)
                                .shadow(color: theme.colors.accentAmber.opacity(0.7), radius: 4)
                        }
                        Text(HushBilingualContentCatalog.soundscapeTitle(for: soundscape, language: language))
                            .font(theme.typography.sectionTitle)
                            .foregroundStyle(theme.colors.textPrimary)

                        AcousticBadge(
                            text: soundscape.isBuiltIn
                                ? HushL10n.text(.studioBadgeCurated, language: language)
                                : HushL10n.text(.studioBadgeCustom, language: language),
                            tone: soundscape.isBuiltIn ? .mist : .amber,
                            showsIndicatorDot: false
                        )
                    }

                    Text(HushBilingualContentCatalog.soundscapeSubtitle(for: soundscape, language: language))
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                        .lineLimit(2)

                    if let attribution = soundscape.remixAttribution {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.triangle.branch")
                                .font(.system(size: 10, weight: .semibold))
                            Text(attribution.formattedSummary(isEnglish: language.effectiveLanguage() == .en))
                                .lineLimit(1)
                        }
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.accentMist)
                    }
                }

                Spacer()

                HStack(spacing: 4) {
                    if let onShareSoundscape {
                        Button {
                            onShareSoundscape(soundscape)
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(theme.colors.textMuted)
                                .frame(width: 36, height: 36)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("生成「\(soundscape.name)」海报卡片")
                    }

                    Button {
                        onToggleFavorite(soundscape)
                    } label: {
                        Image(systemName: soundscape.isFavorite ? "star.fill" : "star")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(soundscape.isFavorite ? theme.colors.accentAmber : theme.colors.textMuted)
                            .frame(width: 36, height: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(soundscape.isFavorite ? "取消收藏\(soundscape.name)" : "收藏\(soundscape.name)")

                    if !soundscape.isBuiltIn || onShareCode != nil || onRemixSoundscape != nil {
                        Menu {
                            if let onShareCode {
                                Button(HushL10n.text(.shareCodeMenuAction, language: language), systemImage: "barcode.viewfinder") {
                                    onShareCode(soundscape)
                                }
                            }
                            if let onRemixSoundscape {
                                Button(HushL10n.text(.remixDuplicateAction, language: language), systemImage: "arrow.triangle.branch") {
                                    onRemixSoundscape(soundscape)
                                }
                            }
                            if !soundscape.isBuiltIn {
                                Button("重命名", systemImage: "pencil") {
                                    onRenameSoundscape(soundscape)
                                }
                                Button("删除声景", systemImage: "trash", role: .destructive) {
                                    onDeleteSoundscape(soundscape)
                                }
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(theme.colors.textSecondary)
                                .frame(width: 36, height: 36)
                                .contentShape(Rectangle())
                        }
                    }
                }
            }

            // 声层构成标签矩阵（声源图标 + 中文名 + 音量条）
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: theme.spacing.xs) {
                    ForEach(visibleLayers) { layer in
                        layerCompositionChip(layer)
                    }
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: isSelected)
        .hushPointerHoverEffect(cornerRadius: theme.spacing.panelRadius)
        .contentShape(RoundedRectangle(cornerRadius: theme.spacing.panelRadius, style: .continuous))
        .onTapGesture {
            onSelectSoundscape(soundscape)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(HushAccessibilityID.Studio.presetCard(soundscape.id.uuidString))
        .draggable(SoundscapeDragPayload(soundscape: soundscape))
        .contextMenu {
            Button {
                onSelectSoundscape(soundscape)
            } label: {
                Label("切换并播放", systemImage: "play.fill")
            }
            if let onMergeIntoMixer {
                Button {
                    onMergeIntoMixer(soundscape)
                } label: {
                    Label("叠加到当前混音", systemImage: "square.stack.3d.up")
                }
            }
            Button {
                onToggleFavorite(soundscape)
            } label: {
                Label(soundscape.isFavorite ? "取消收藏" : "设为收藏", systemImage: soundscape.isFavorite ? "star.slash" : "star")
            }
            if let onShareSoundscape {
                Button {
                    onShareSoundscape(soundscape)
                } label: {
                    Label("生成分享海报", systemImage: "square.and.arrow.up")
                }
            }
            if let onShareCode {
                Button {
                    onShareCode(soundscape)
                } label: {
                    Label(HushL10n.text(.shareCodeMenuAction, language: language), systemImage: "barcode.viewfinder")
                }
            }
            if let onRemixSoundscape {
                Button {
                    onRemixSoundscape(soundscape)
                } label: {
                    Label(HushL10n.text(.remixDuplicateAction, language: language), systemImage: "arrow.triangle.branch")
                }
            }
            if !soundscape.isBuiltIn {
                Button {
                    onRenameSoundscape(soundscape)
                } label: {
                    Label("重命名", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    onDeleteSoundscape(soundscape)
                } label: {
                    Label("删除声景", systemImage: "trash")
                }
            }
        }
    }

    /// 【业务意图】：渲染声景卡片底部的单个声层构成小铭牌，直觉化呈现各声源的音量占比。
    /// 【边界条件】：音量宽度限制在 16~40pt 之间保持视觉平衡。
    /// 【副作用】：纯视图拼装。
    private func layerCompositionChip(_ layer: SoundLayer) -> some View {
        HStack(spacing: 6) {
            Image(systemName: layer.kind.semanticSymbolName)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(theme.colors.accentMist)
            Text(layer.kind.displayName)
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textPrimary.opacity(0.9))
            Text("\(Int((layer.volume * 100).rounded()))%")
                .font(theme.typography.telemetryMono)
                .foregroundStyle(theme.colors.textMuted)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .acousticRecessedWell()
    }
}
