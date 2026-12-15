import SwiftUI

/// 【职责说明】：声景分享卡片交互预览抽屉，支持风格切换、是否附带个人统计开关、`ImageRenderer` 实时出图与系统分享面板拉起。
/// 【设计模式】：纯表现层分享模态工作台（Share Poster Preview Sheet）。
/// 【设计原则】：遵循单一职责原则(SRP)与零冗余交互原则。
public struct SoundscapeShareCardSheet: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    private let soundscape: Soundscape
    private let overview: ProfileStatisticsOverview?

    @State private var selectedStyle: SharePosterStyle = .nocturnalAtelier
    @State private var hasSyncedInitialStyle: Bool = false
    @State private var includeStats: Bool = true
    @State private var renderedImageURL: URL?
    @State private var renderError: String?

    /// 【业务意图】：构建可交互定制与系统分享的声景海报模态抽屉。
    /// 【边界条件】：参数切换后同步重新生成可供 `ShareLink` 即时拉起的高分 PNG 临时文件。
    /// 【副作用】：写出本地临时 PNG 图档。
    public init(
        soundscape: Soundscape,
        overview: ProfileStatisticsOverview?
    ) {
        self.soundscape = soundscape
        self.overview = overview
    }

    public var body: some View {
        let cardData = ShareCardDataBuilder.buildSoundscapeCardData(
            soundscape: soundscape,
            overview: overview,
            includePersonalStats: includeStats
        )

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                headerBar

                SoundscapeSharePosterView(data: cardData, style: selectedStyle)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .shadow(color: Color.black.opacity(0.45), radius: 16, y: 8)
                    .frame(maxWidth: .infinity)

                stylePickerRow
                statsToggleRow

                if let renderError {
                    Text(renderError)
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.accentEmber)
                }

                if let renderedImageURL {
                    ShareLink(
                        item: renderedImageURL,
                        preview: SharePreview("\(soundscape.name) · 声景海报")
                    ) {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.up")
                            Text("分享高清声景海报")
                        }
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.onAccentText)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 50)
                        .background {
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .fill(theme.colors.accentAmber)
                        }
                    }
                }
            }
            .padding(theme.spacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
        .task {
            if !hasSyncedInitialStyle {
                hasSyncedInitialStyle = true
                selectedStyle = SharePosterStyle.from(themeID: theme.themeID)
            }
            regeneratePNG(cardData: cardData)
        }
        .onChange(of: selectedStyle) { _, _ in
            regeneratePNG(cardData: cardData)
        }
        .onChange(of: includeStats) { _, _ in
            let nextData = ShareCardDataBuilder.buildSoundscapeCardData(
                soundscape: soundscape,
                overview: overview,
                includePersonalStats: includeStats
            )
            regeneratePNG(cardData: nextData)
        }
    }

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("POSTER · SHARE CARD")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentAmber)
                    .tracking(1.6)
                Text("生成声景海报")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
            }
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.colors.textSecondary)
                    .frame(width: 44, height: 44)
                    .acousticRecessedWell()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭声景分享卡")
        }
    }

    private var stylePickerRow: some View {
        HStack(spacing: theme.spacing.xs) {
            ForEach(SharePosterStyle.allCases) { style in
                let active = selectedStyle == style
                Button {
                    selectedStyle = style
                } label: {
                    Text(style.displayName)
                        .font(theme.typography.caption.weight(.semibold))
                        .foregroundStyle(active ? style.theme.colors.onAccentText : theme.colors.textSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 40)
                        .background {
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .fill(active ? Color(hex: style.accentHex) : theme.colors.surfacePrimary)
                        }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var statsToggleRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("附带个人专注统计徽章")
                    .font(theme.typography.body)
                    .foregroundStyle(theme.colors.textPrimary)
                Text("展示当前连胜天数与累计深潜时长")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textMuted)
            }
            Spacer()
            AcousticToggleSwitch(
                isOn: includeStats,
                accessibilityLabel: "海报附带个人统计开关",
                onToggle: { includeStats.toggle() }
            )
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private func regeneratePNG(cardData: SoundscapeShareCardData) {
        do {
            renderedImageURL = try ShareCardImageRenderer.renderPNG(
                view: SoundscapeSharePosterView(data: cardData, style: selectedStyle),
                fileNamePrefix: "Hush_Soundscape_\(soundscape.name)"
            )
            renderError = nil
        } catch {
            renderError = error.localizedDescription
        }
    }
}
