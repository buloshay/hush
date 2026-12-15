import SwiftUI

/// 【职责说明】：声景分享码生成、血缘署名追溯与系统分享面板，完全适配四主题与双端尺寸。
/// 【设计模式】：受控展示表单视图（Presentational Share Code Sheet）。
/// 【设计原则】：遵循单一职责原则(SRP)与去默认表单同质化视觉准则。
public struct SoundscapeShareSheetView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.dismiss) private var dismiss

    @Bindable private var viewModel: SoundscapeShareSheetViewModel

    /// 【业务意图】：构建声景 `HUSH1-...` 分享码导出界面。
    /// 【边界条件】：无任何网络请求。
    /// 【副作用】：支持复制到系统剪贴板与 `ShareLink` 文本导出。
    public init(viewModel: SoundscapeShareSheetViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let isEn = language.effectiveLanguage() == .en

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                headerRow(isEn: isEn)
                summaryCard(isEn: isEn)

                if let banner = viewModel.statusBanner {
                    AcousticBadge(text: banner, tone: .amber, showsIndicatorDot: true)
                }

                if let err = viewModel.errorMessage {
                    errorWell(err)
                } else {
                    shareCodeCard(isEn: isEn)
                    actionsSection(isEn: isEn)
                }
            }
            .padding(theme.spacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func headerRow(isEn: Bool) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text("BINARY CODEC · CRC-32 SEALED")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.4)
                Text(HushL10n.text(.shareCodeSheetTitle, language: language))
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
                    .frame(width: 40, height: 40)
                    .acousticRecessedWell()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(HushL10n.text(.commonClose, language: language))
        }
    }

    private func summaryCard(isEn: Bool) -> some View {
        let activeLayers = viewModel.soundscape.layers.filter { !$0.isMuted }
        return VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack {
                Text(viewModel.soundscape.name)
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                AcousticBadge(
                    text: isEn ? "\(activeLayers.count) active layers" : "\(activeLayers.count) 轨活跃声层",
                    tone: .amber,
                    showsIndicatorDot: true
                )
            }

            if !viewModel.soundscape.subtitle.isEmpty {
                Text(viewModel.soundscape.subtitle)
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
            }

            if let attr = viewModel.soundscape.remixAttribution {
                Text(attr.formattedSummary(isEnglish: isEn))
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.accentMist)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .acousticRecessedWell()
            }
        }
        .padding(theme.spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .acousticPanel(isHighlighted: false)
    }

    private func shareCodeCard(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack {
                Text(isEn ? "SHARE CODE" : "专属二进制分享口令")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.textMuted)
                    .tracking(1.4)
                Spacer()
                Text("v\(SoundscapeShareCodeCodec.currentFormatVersion) · \(viewModel.encodedByteCount) B")
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(theme.colors.accentAmber)
            }

            Text(viewModel.shareCode)
                .font(theme.typography.telemetryMono)
                .foregroundStyle(theme.colors.textPrimary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(theme.spacing.md)
                .acousticRecessedWell()

            Text(isEn
                 ? "Encodes every layer, DSP chain, Schroeder reverb, and remix lineage offline—zero cloud upload."
                 : "完整封装全部声层配比、通道 DSP 参数、全局混响与署名血缘；纯粹本地计算，绝不上传云端。")
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textMuted)
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: true)
    }

    private func actionsSection(isEn: Bool) -> some View {
        VStack(spacing: theme.spacing.sm) {
            HStack(spacing: theme.spacing.sm) {
                Button {
                    viewModel.copyShareCode(isEnglish: isEn)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.on.doc.fill")
                        Text(HushL10n.text(.shareCodeCopyAction, language: language))
                            .font(theme.typography.sectionTitle)
                    }
                    .foregroundStyle(theme.colors.onAccentText)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(
                        RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                            .fill(theme.colors.accentAmber)
                    )
                }
                .buttonStyle(.plain)

                ShareLink(item: viewModel.shareMessageText(isEnglish: isEn)) {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.up")
                        Text(isEn ? "System Share" : "系统分享")
                            .font(theme.typography.sectionTitle)
                    }
                    .foregroundStyle(theme.colors.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .acousticRecessedWell()
                }
            }

            Button {
                Task {
                    await viewModel.remixAsCustom(isEnglish: isEn)
                    dismiss()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.triangle.branch")
                    Text(HushL10n.text(.remixDuplicateAction, language: language))
                        .font(theme.typography.sectionTitle)
                }
                .foregroundStyle(theme.colors.accentMist)
                .frame(maxWidth: .infinity, minHeight: 46)
                .acousticRecessedWell()
            }
            .buttonStyle(.plain)
        }
    }

    private func errorWell(_ message: String) -> some View {
        Text(message)
            .font(theme.typography.body)
            .foregroundStyle(theme.colors.accentEmber)
            .padding(theme.spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .acousticRecessedWell()
    }
}
