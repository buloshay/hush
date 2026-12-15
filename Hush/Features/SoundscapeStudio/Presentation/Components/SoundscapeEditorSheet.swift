import SwiftUI

/// 【职责说明】：自定义风格声景保存与重命名模态弹窗，沿用玄武岩与暖琥珀视觉体系。
/// 【设计模式】：受控表单弹窗视图（Controlled Modal Form View）。
/// 【设计原则】：遵循单一职责原则(SRP)与去系统默认 Form 外观原则。
public struct SoundscapeEditorSheet: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    private let mode: SoundscapeEditorMode
    private let previewLayers: [SoundLayer]
    private let onSubmit: (String, String) -> Void

    @State private var nameText: String
    @State private var subtitleText: String

    /// 【业务意图】：初始化保存新声景或重命名既有声景的编辑弹窗。
    /// 【边界条件】：在 `.rename` 模式下自动预填原名称与副标题；提交时禁止空白名称。
    /// 【副作用】：管理本地表单临时输入文本。
    public init(
        mode: SoundscapeEditorMode,
        previewLayers: [SoundLayer],
        onSubmit: @escaping (String, String) -> Void
    ) {
        self.mode = mode
        self.previewLayers = previewLayers
        self.onSubmit = onSubmit
        switch mode {
        case .create:
            _nameText = State(initialValue: "")
            _subtitleText = State(initialValue: "")
        case .rename(let soundscape):
            _nameText = State(initialValue: soundscape.name)
            _subtitleText = State(initialValue: soundscape.subtitle)
        }
    }

    public var body: some View {
        let isRename: Bool = {
            if case .rename = mode { return true }
            return false
        }()
        let trimmedName = nameText.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(alignment: .leading, spacing: theme.spacing.lg) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(isRename ? "EDIT ARCHIVE" : "SAVE MIX")
                        .font(theme.typography.eyebrow)
                        .foregroundStyle(theme.colors.accentMist)
                        .tracking(1.4)
                    Text(isRename ? "重命名声景" : "保存为专属声景")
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
                .accessibilityLabel("关闭编辑窗口")
            }

            VStack(alignment: .leading, spacing: theme.spacing.md) {
                inputField(
                    title: "声景名称",
                    placeholder: "例如：午夜书斋、秋雨松窗",
                    text: $nameText,
                    accessibilityIdentifier: HushAccessibilityID.Studio.editorNameField
                )

                inputField(
                    title: "氛围描述（可选）",
                    placeholder: "留空将自动汇总声层构成",
                    text: $subtitleText,
                    accessibilityIdentifier: nil
                )
            }

            if !previewLayers.isEmpty {
                VStack(alignment: .leading, spacing: theme.spacing.xs) {
                    Text("包含声层构成（\(previewLayers.count) 轨）")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: theme.spacing.xs) {
                            ForEach(previewLayers) { layer in
                                HStack(spacing: 5) {
                                    Image(systemName: layer.kind.semanticSymbolName)
                                        .font(.system(size: 11))
                                        .foregroundStyle(theme.colors.accentAmber)
                                    Text("\(layer.kind.displayName) \(Int((layer.volume * 100).rounded()))%")
                                        .font(theme.typography.caption)
                                        .foregroundStyle(theme.colors.textPrimary)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .acousticRecessedWell()
                            }
                        }
                    }
                }
            }

            Spacer()

            HStack(spacing: theme.spacing.sm) {
                Button {
                    dismiss()
                } label: {
                    Text("取消")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 50)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)

                Button {
                    onSubmit(nameText, subtitleText)
                } label: {
                    Text(isRename ? "确认修改" : "保存声景")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.onAccentText)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 50)
                        .background {
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .fill(trimmedName.isEmpty ? theme.colors.textMuted.opacity(0.4) : theme.colors.accentAmber)
                        }
                }
                .buttonStyle(.plain)
                .disabled(trimmedName.isEmpty)
                .accessibilityIdentifier(HushAccessibilityID.Studio.editorSaveConfirmButton)
            }
        }
        .padding(theme.spacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .acousticCanvasBackground()
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    /// 【业务意图】：构建统一暗色凹槽输入框。
    /// 【边界条件】：单行流畅编辑。
    /// 【副作用】：绑定修改输入文本状态。
    private func inputField(
        title: String,
        placeholder: String,
        text: Binding<String>,
        accessibilityIdentifier: String?
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)

            TextField("", text: text, prompt: Text(placeholder).foregroundStyle(theme.colors.textMuted))
                .font(theme.typography.body)
                .foregroundStyle(theme.colors.textPrimary)
                .padding(.horizontal, theme.spacing.sm)
                .padding(.vertical, 12)
                .acousticRecessedWell()
                .accessibilityIdentifier(accessibilityIdentifier ?? "")
        }
    }
}
