import SwiftUI

/// 【职责说明】：粘贴或输入 `HUSH1-...` 分享码一键导入声景弹窗，提供实时解码预览、CRC 篡改拦截提示与同 ID 冲突解决选项。
/// 【设计模式】：受控表单弹窗视图（Controlled Import Modal View）。
/// 【设计原则】：遵循单一职责原则(SRP)与四主题零默认组件准则。
public struct SoundscapeImportSheetView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.dismiss) private var dismiss

    @Bindable private var viewModel: SoundscapeImportSheetViewModel

    /// 【业务意图】：构建分享码导入恢复抽屉。
    /// 【边界条件】：输入损坏、缺帧或 CRC 校验错误时阻止写库并展示人类可读提示。
    /// 【副作用】：用户点击导入后保存至本地 SwiftData 仓库并可立即带起播放。
    public init(viewModel: SoundscapeImportSheetViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let isEn = language.effectiveLanguage() == .en

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                headerRow(isEn: isEn)
                inputSection(isEn: isEn)

                if let error = viewModel.diagnosticError {
                    HStack(alignment: .top, spacing: theme.spacing.sm) {
                        Text(error)
                            .font(theme.typography.caption)
                            .foregroundStyle(theme.colors.accentEmber)
                        Spacer(minLength: 4)
                        HelpContextualButton(
                            action: {
                                NotificationCenter.default.post(
                                    name: .hushOpenContextualHelpTopic,
                                    object: HelpTopicAnchor.shareCodeImportError.rawValue
                                )
                            },
                            isEnglish: isEn,
                            accessibilityIdentifier: "hush.import.errorHelpButton"
                        )
                    }
                    .padding(theme.spacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .acousticRecessedWell()
                }

                if let resolution = viewModel.previewResolution {
                    previewCard(resolution, isEn: isEn)
                    conflictStrategyCard(resolution, isEn: isEn)
                    confirmActionsRow(isEn: isEn)
                }
            }
            .padding(theme.spacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task {
            await viewModel.refreshExistingCatalog(isEnglish: isEn)
        }
    }

    private func headerRow(isEn: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("IMPORT · CHECKSUM VERIFIED")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.4)
                Text(HushL10n.text(.shareCodeImportTitle, language: language))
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

    private func inputSection(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack {
                Text(isEn ? "Paste HUSH1 share code or full message" : "粘贴 HUSH1 分享码或整段分享消息")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
                Spacer()
                Button {
                    viewModel.pasteFromClipboard()
                } label: {
                    Label(isEn ? "Paste" : "从剪贴板粘贴", systemImage: "doc.on.clipboard")
                        .font(theme.typography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.accentAmber)
                }
                .buttonStyle(.plain)
            }

            TextEditor(text: $viewModel.rawInputText)
                .font(theme.typography.telemetryMono)
                .foregroundStyle(theme.colors.textPrimary)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 108, maxHeight: 150)
                .padding(theme.spacing.sm)
                .acousticRecessedWell()
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private func previewCard(_ resolution: SoundscapeImportResolutionResult, isEn: Bool) -> some View {
        let preview = resolution.resolvedSoundscape
        let activeLayers = preview.layers.filter { !$0.isMuted }
        return VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack {
                AcousticBadge(
                    text: isEn ? "CRC-32 VALID" : "CRC-32 校验通过",
                    tone: .amber,
                    showsIndicatorDot: true
                )
                Spacer()
                Text(isEn ? "\(activeLayers.count) active layers" : "\(activeLayers.count) 轨启用声层")
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(theme.colors.textMuted)
            }

            Text(preview.name)
                .font(theme.typography.sectionTitle)
                .foregroundStyle(theme.colors.textPrimary)

            if !preview.subtitle.isEmpty {
                Text(preview.subtitle)
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(activeLayers) { layer in
                        AcousticBadge(
                            text: "\(HushBilingualContentCatalog.soundDisplayName(for: layer.kind, language: language)) \(Int((layer.volume * 100).rounded()))%",
                            tone: .neutral,
                            showsIndicatorDot: false
                        )
                    }
                }
            }

            if let attr = preview.remixAttribution {
                Text(attr.formattedSummary(isEnglish: isEn))
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.accentMist)
            }
        }
        .padding(theme.spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .acousticPanel(isHighlighted: true)
    }

    private func conflictStrategyCard(_ resolution: SoundscapeImportResolutionResult, isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            Text(
                resolution.hadIDConflict
                    ? (resolution.conflictedWithBuiltIn
                        ? (isEn ? "Built-in preset protected — saving as new custom copy" : "检测到同名内置预设冲突 · 已自动启用副本保护")
                        : (isEn ? "Same-ID mix detected — choose merge policy" : "检测到声景库存在同 ID 作品 · 选择合并方式"))
                    : (isEn ? "Import Mode" : "导入落库策略")
            )
            .font(theme.typography.caption.weight(.semibold))
            .foregroundStyle(resolution.hadIDConflict ? theme.colors.accentAmber : theme.colors.textSecondary)

            ForEach(SoundscapeImportConflictStrategy.allCases) { strategy in
                let isSelected = viewModel.selectedStrategy == strategy
                let disabled = resolution.conflictedWithBuiltIn && strategy != .keepBothAsNewCopy
                Button {
                    viewModel.selectedStrategy = strategy
                } label: {
                    HStack {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isSelected ? theme.colors.accentAmber : theme.colors.textMuted)
                        Text(strategy.displayTitle(isEnglish: isEn))
                            .font(theme.typography.caption.weight(isSelected ? .semibold : .regular))
                            .foregroundStyle(disabled ? theme.colors.textMuted : theme.colors.textPrimary)
                        Spacer()
                    }
                    .padding(theme.spacing.sm)
                    .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                .disabled(disabled)
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private func confirmActionsRow(isEn: Bool) -> some View {
        HStack(spacing: theme.spacing.sm) {
            Button {
                Task {
                    if await viewModel.confirmImport(autoPlay: false) != nil {
                        dismiss()
                    }
                }
            } label: {
                Text(isEn ? "Save to Library" : "保存进声景库")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .acousticRecessedWell()
            }
            .buttonStyle(.plain)

            Button {
                Task {
                    if await viewModel.confirmImport(autoPlay: true) != nil {
                        dismiss()
                    }
                }
            } label: {
                Text(isEn ? "Import & Play" : "导入并立即播放")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.onAccentText)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(
                        RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                            .fill(theme.colors.accentAmber)
                    )
            }
            .buttonStyle(.plain)
        }
    }
}
