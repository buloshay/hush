import SwiftUI

/// 【职责说明】：声景共创市场主界面，集内置双语策展专题、多维过滤排序、即时音频试听、一键收藏/导入、Remix 署名复制及 HUSH1 分享码互传于一体。
/// 【设计模式】：纯声明式表现层视图（Market View）。
/// 【设计原则】：遵循单一职责原则(SRP)与四主题/iPhone/iPad/Mac 全响应准则。
public struct SoundscapeMarketView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.dismiss) private var dismiss

    @Bindable private var viewModel: SoundscapeMarketViewModel
    private let showsDismissButton: Bool

    /// 【业务意图】：构建声景共创市场界面。
    /// 【边界条件】：在 iPad 侧栏详情列嵌入时隐藏关闭钮，在紧凑页面弹出 Sheet 时保留关闭钮。
    /// 【副作用】：纯视图渲染，音频与持久化动作经 ViewModel 调度。
    public init(viewModel: SoundscapeMarketViewModel, showsDismissButton: Bool = true) {
        self.viewModel = viewModel
        self.showsDismissButton = showsDismissButton
    }

    public var body: some View {
        let isEn = language.effectiveLanguage() == .en

        ZStack(alignment: .top) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: theme.spacing.lg) {
                    headerBar(isEn: isEn)
                    shareCodeBannerCard(isEn: isEn)
                    collectionsStrip(isEn: isEn)
                    filterAndSortBar(isEn: isEn)
                    listingsGrid(isEn: isEn)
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
        .sheet(item: $viewModel.activeShareViewModel) { shareVM in
            SoundscapeShareSheetView(viewModel: shareVM)
                .environment(\.hushTheme, theme)
                .environment(\.hushLanguage, language)
        }
        .sheet(
            isPresented: Binding(
                get: { viewModel.activeImportViewModel != nil },
                set: { presented in
                    if !presented { viewModel.activeImportViewModel = nil }
                }
            )
        ) {
            if let importVM = viewModel.activeImportViewModel {
                SoundscapeImportSheetView(viewModel: importVM)
                    .environment(\.hushTheme, theme)
                    .environment(\.hushLanguage, language)
            }
        }
    }

    private func headerBar(isEn: Bool) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("CO-CREATION MARKET · ZERO CLOUD")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Text(HushL10n.text(.marketTitle, language: language))
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Text(HushL10n.text(.marketSubtitle, language: language))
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
                .accessibilityLabel(HushL10n.text(.commonClose, language: language))
            }
        }
    }

    private func shareCodeBannerCard(isEn: Bool) -> some View {
        HStack(spacing: theme.spacing.md) {
            VStack(alignment: .leading, spacing: 3) {
                Text(isEn ? "Got a HUSH1 Share Code?" : "收到朋友的 HUSH1 声景口令？")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Text(isEn
                     ? "Paste binary codes to restore layers, DSP chains & remix attribution locally."
                     : "粘贴即可还原声层配比、通道 DSP、混响参数与原作者署名。")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
            }
            Spacer(minLength: 8)
            Button {
                viewModel.openImportSheet(isEnglish: isEn)
            } label: {
                Label(HushL10n.text(.shareCodeImportShort, language: language), systemImage: "qrcode.viewfinder")
                    .font(theme.typography.caption.weight(.bold))
                    .foregroundStyle(theme.colors.onAccentText)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 42)
                    .background(Capsule(style: .continuous).fill(theme.colors.accentAmber))
            }
            .buttonStyle(.plain)
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private func collectionsStrip(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            Text(isEn ? "CURATED EDITORIAL PACKS" : "双语策展精选合集")
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.textMuted)
                .tracking(1.4)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: theme.spacing.sm) {
                    ForEach(viewModel.collections) { col in
                        let isSelected = viewModel.selectedCollectionID == col.id
                        Button {
                            viewModel.toggleCollectionSelection(col.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Image(systemName: col.symbolName)
                                        .foregroundStyle(Color(hex: UInt32(col.accentHex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0xD89E52))
                                    Spacer()
                                    AcousticBadge(
                                        text: col.moodTag(isEnglish: isEn),
                                        tone: isSelected ? .amber : .neutral,
                                        showsIndicatorDot: false
                                    )
                                }
                                Text(col.title(isEnglish: isEn))
                                    .font(theme.typography.sectionTitle)
                                    .foregroundStyle(theme.colors.textPrimary)
                                    .lineLimit(1)
                                Text(col.curatedIntro(isEnglish: isEn))
                                    .font(theme.typography.caption)
                                    .foregroundStyle(theme.colors.textSecondary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(width: 248, alignment: .leading)
                            .padding(theme.spacing.md)
                            .acousticPanel(isHighlighted: isSelected)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func filterAndSortBar(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(theme.colors.textMuted)
                TextField(
                    isEn ? "Search mixes, moods, creators..." : "搜索市场配方、心情或作者署名…",
                    text: $viewModel.searchQuery
                )
                .font(theme.typography.body)
                .foregroundStyle(theme.colors.textPrimary)

                if !viewModel.searchQuery.isEmpty {
                    Button {
                        viewModel.searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(theme.colors.textMuted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 42)
            .acousticRecessedWell()

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: theme.spacing.xs) {
                    ForEach(SoundscapeMarketCategory.allCases) { cat in
                        let selected = viewModel.selectedCategory == cat
                        Button {
                            viewModel.selectedCategory = cat
                        } label: {
                            Label(cat.displayTitle(isEnglish: isEn), systemImage: cat.symbolName)
                                .font(theme.typography.caption.weight(selected ? .semibold : .regular))
                                .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.textSecondary)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 34)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(selected ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: theme.spacing.xs) {
                ForEach(SoundscapeMarketSortOrder.allCases) { order in
                    let selected = viewModel.sortOrder == order
                    Button {
                        viewModel.sortOrder = order
                    } label: {
                        Text(order.displayTitle(isEnglish: isEn))
                            .font(theme.typography.caption.weight(selected ? .semibold : .regular))
                            .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .padding(.horizontal, 11)
                            .frame(minHeight: 32)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(selected ? theme.colors.accentMist : theme.colors.surfaceRecessed)
                            )
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Button {
                    viewModel.favoritesOnly.toggle()
                } label: {
                    Image(systemName: viewModel.favoritesOnly ? "star.fill" : "star")
                        .foregroundStyle(viewModel.favoritesOnly ? theme.colors.accentAmber : theme.colors.textSecondary)
                        .frame(width: 34, height: 34)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func listingsGrid(isEn: Bool) -> some View {
        let items = viewModel.filteredListings
        let cols = Array(
            repeating: GridItem(.flexible(), spacing: theme.spacing.md),
            count: layoutMetrics.libraryGridColumns
        )

        return Group {
            if items.isEmpty {
                VStack(spacing: theme.spacing.sm) {
                    Text(isEn ? "No matching recipes found" : "暂无匹配当前条件的市场声景")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Button {
                        viewModel.resetFilters()
                    } label: {
                        Text(isEn ? "Reset Filters" : "重置筛选条件")
                            .font(theme.typography.caption.weight(.semibold))
                            .foregroundStyle(theme.colors.onAccentText)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 36)
                            .background(Capsule(style: .continuous).fill(theme.colors.accentAmber))
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity)
                .padding(theme.spacing.lg)
                .acousticPanel(isHighlighted: false)
            } else {
                LazyVGrid(columns: cols, spacing: theme.spacing.md) {
                    ForEach(items) { listing in
                        listingCard(listing, isEn: isEn)
                    }
                }
            }
        }
    }

    private func listingCard(_ listing: SoundscapeMarketListing, isEn: Bool) -> some View {
        let isAuditioning = viewModel.auditioningListingID == listing.id
        let isFav = viewModel.isFavorite(listing)
        let isImported = viewModel.isImported(listing)

        return VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(listing.title(isEnglish: isEn))
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text("\(listing.creatorAlias) · \(listing.moodTag(isEnglish: isEn))")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.accentMist)
                }
                Spacer()
                Button {
                    viewModel.toggleFavorite(listing, isEnglish: isEn)
                } label: {
                    Image(systemName: isFav ? "star.fill" : "star")
                        .foregroundStyle(isFav ? theme.colors.accentAmber : theme.colors.textMuted)
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isFav ? (isEn ? "Remove favorite" : "取消收藏") : (isEn ? "Favorite listing" : "收藏配方"))
            }

            Text(listing.curatorNote(isEnglish: isEn))
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(listing.layers.filter { !$0.isMuted }) { layer in
                        AcousticBadge(
                            text: "\(HushBilingualContentCatalog.soundDisplayName(for: layer.kind, language: language)) \(Int((layer.volume * 100).rounded()))%",
                            tone: .neutral,
                            showsIndicatorDot: false
                        )
                    }
                }
            }

            HStack(spacing: 6) {
                Button {
                    Task { await viewModel.toggleAudition(listing, isEnglish: isEn) }
                } label: {
                    Label(
                        isAuditioning ? (isEn ? "Pause" : "暂停试听") : (isEn ? "Audition" : "试听"),
                        systemImage: isAuditioning ? "pause.fill" : "play.fill"
                    )
                    .font(theme.typography.caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .foregroundStyle(isAuditioning ? theme.colors.onAccentText : theme.colors.textPrimary)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 34)
                    .background(
                        Capsule(style: .continuous)
                            .fill(isAuditioning ? theme.colors.accentAmber : theme.colors.surfaceRecessed)
                    )
                }
                .buttonStyle(.plain)

                Button {
                    Task { await viewModel.importListing(listing, autoPlay: true, isEnglish: isEn) }
                } label: {
                    Text(isImported ? (isEn ? "Imported" : "已导入") : (isEn ? "Import" : "一键导入"))
                        .font(theme.typography.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .foregroundStyle(theme.colors.onAccentText)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 34)
                        .background(Capsule(style: .continuous).fill(theme.colors.accentAmber))
                }
                .buttonStyle(.plain)

                Button {
                    Task { await viewModel.remixListing(listing, isEnglish: isEn) }
                } label: {
                    Text("Remix")
                        .font(theme.typography.caption.weight(.semibold))
                        .lineLimit(1)
                        .foregroundStyle(theme.colors.accentMist)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 34)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    viewModel.openShareSheet(for: listing, isEnglish: isEn)
                } label: {
                    Image(systemName: "qrcode")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.colors.textSecondary)
                        .frame(width: 34, height: 34)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(HushL10n.text(.shareCodeMenuAction, language: language))
            }
        }
        .padding(theme.spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .acousticPanel(isHighlighted: isAuditioning)
    }
}
