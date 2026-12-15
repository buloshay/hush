import SwiftUI

/// 【职责说明】：专注完成庆祝摘要海报分享模态页，支持风格切换、`ImageRenderer` 渲染导出 PNG 及一键系统分享。
/// 【设计模式】：纯表现层分享模态工作台（Completion Share Sheet）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct FocusCompletionShareCardSheet: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    private let summary: FocusCompletionSummary
    private let streakDays: Int

    @State private var selectedStyle: SharePosterStyle = .nocturnalAtelier
    @State private var hasSyncedInitialStyle: Bool = false
    @State private var renderedImageURL: URL?
    @State private var renderError: String?

    /// 【业务意图】：构造专注完成分享长图预览弹窗。
    /// 【边界条件】：支持传入当次完成摘要与当前连胜天数。
    /// 【副作用】：生成临时 PNG 图片供给系统分享。
    public init(
        summary: FocusCompletionSummary,
        streakDays: Int
    ) {
        self.summary = summary
        self.streakDays = max(0, streakDays)
    }

    public var body: some View {
        let cardData = ShareCardDataBuilder.buildFocusCompletionCardData(
            summary: summary,
            streakDays: streakDays
        )

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                headerBar

                FocusCompletionSharePosterView(data: cardData, style: selectedStyle)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .shadow(color: Color.black.opacity(0.45), radius: 16, y: 8)
                    .frame(maxWidth: .infinity)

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

                if let renderError {
                    Text(renderError)
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.accentEmber)
                }

                if let renderedImageURL {
                    ShareLink(
                        item: renderedImageURL,
                        preview: SharePreview("完成 \(summary.formattedDurationText) 专注 · Hush")
                    ) {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.up")
                            Text("分享专注成绩单")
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
    }

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("MILESTONE · SHARE")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentAmber)
                    .tracking(1.6)
                Text("分享专注摘要")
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
            .accessibilityLabel("关闭专注分享弹窗")
        }
    }

    private func regeneratePNG(cardData: FocusCompletionShareCardData) {
        do {
            renderedImageURL = try ShareCardImageRenderer.renderPNG(
                view: FocusCompletionSharePosterView(data: cardData, style: selectedStyle),
                fileNamePrefix: "Hush_FocusSummary"
            )
            renderError = nil
        } catch {
            renderError = error.localizedDescription
        }
    }
}
