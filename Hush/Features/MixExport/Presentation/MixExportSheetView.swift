import SwiftUI
import UniformTypeIdentifiers

/// 【职责说明】：混音离线渲染与音频文件分享模态工作台，支持选择导出源（当前混音或内置/自建声景）、M4A/WAV 格式、渲染时长与实时进度可视化；在 macOS/iPadOS 上支持原生文件保存面板直存。
/// 【设计模式】：纯表现层模态视图（Pure Presentational Export Sheet）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)，全部离线渲染逻辑均委托给 `MixExportViewModel`。
public struct MixExportSheetView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.dismiss) private var dismiss

    private let viewModel: MixExportViewModel
    private let studioFallbackTitle: String

    @State private var isSavePanelPresented: Bool = false
    @State private var savePanelDocument: HushAudioExportDocument?
    @State private var saveStatusMessage: String?

    /// 【业务意图】：构建离线混音导出模态视图。
    /// 【边界条件】：所有交互关闭或取消均会优雅停止未完成渲染任务。
    /// 【副作用】：纯声明式渲染。
    public init(
        viewModel: MixExportViewModel,
        studioFallbackTitle: String
    ) {
        self.viewModel = viewModel
        self.studioFallbackTitle = studioFallbackTitle
    }

    public var body: some View {
        @Bindable var bindableVM = viewModel

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                headerBar
                sourceSelectionCard
                formatAndDurationCard
                actionAndProgressCard
            }
            .padding(theme.spacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
        .onDisappear {
            if viewModel.isExporting {
                viewModel.cancelExport()
            }
        }
        .fileExporter(
            isPresented: $isSavePanelPresented,
            document: savePanelDocument,
            contentType: savePanelDocument?.utType ?? .mpeg4Audio,
            defaultFilename: savePanelDefaultFilename
        ) { result in
            switch result {
            case .success(let savedURL):
                let isEn = language.effectiveLanguage() == .en
                saveStatusMessage = isEn
                    ? "Saved to \(savedURL.lastPathComponent)"
                    : "已保存至「\(savedURL.lastPathComponent)」"
            case .failure:
                break
            }
        }
    }

    private var savePanelDefaultFilename: String {
        let trimmed = viewModel.exportTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = trimmed.isEmpty ? "Hush-Mix" : trimmed
        let ext = viewModel.selectedFormat == .wav ? "wav" : "m4a"
        return "\(base).\(ext)"
    }

    private var headerBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text("OFFLINE MIXDOWN")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Text("离线渲染导出")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
            }
            Spacer()
            Button {
                viewModel.cancelExport()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.colors.textSecondary)
                    .frame(width: 44, height: 44)
                    .acousticRecessedWell()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭导出窗口")
        }
    }

    private var sourceSelectionCard: some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            Text("导出音源选择")
                .font(theme.typography.sectionTitle)
                .foregroundStyle(theme.colors.textPrimary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: theme.spacing.xs) {
                    sourceChip(
                        title: "当前混音台",
                        isSelected: viewModel.selectedSoundscapeID == nil
                    ) {
                        viewModel.selectSource(soundscapeID: nil, studioTitle: studioFallbackTitle)
                    }

                    ForEach(viewModel.availableSoundscapes) { soundscape in
                        sourceChip(
                            title: soundscape.name,
                            isSelected: viewModel.selectedSoundscapeID == soundscape.id
                        ) {
                            viewModel.selectSource(soundscapeID: soundscape.id, studioTitle: studioFallbackTitle)
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                Image(systemName: "waveform")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.colors.accentAmber)
                Text("将渲染 \(viewModel.resolvedActiveLayers.count) 轨声层（含通道 DSP 与全局混响）")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
            }
            .padding(.top, 2)
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private var formatAndDurationCard: some View {
        @Bindable var bindableVM = viewModel

        return VStack(alignment: .leading, spacing: theme.spacing.md) {
            VStack(alignment: .leading, spacing: theme.spacing.xs) {
                Text("导出文件名")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
                TextField("输入音频文件标题", text: $bindableVM.exportTitle)
                    .font(theme.typography.body)
                    .foregroundStyle(theme.colors.textPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .acousticRecessedWell()
            }

            VStack(alignment: .leading, spacing: theme.spacing.xs) {
                Text("输出格式")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)

                HStack(spacing: theme.spacing.xs) {
                    ForEach(AudioExportFormat.allCases) { format in
                        let isSelected = viewModel.selectedFormat == format
                        let unlocked = viewModel.isFormatUnlocked(format)
                        Button {
                            if unlocked {
                                viewModel.selectedFormat = format
                            } else {
                                viewModel.onRequestUpgrade?()
                            }
                        } label: {
                            HStack(spacing: 5) {
                                if !unlocked {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 10))
                                }
                                Text(format.displayTitle)
                            }
                            .font(theme.typography.caption)
                            .fontWeight(isSelected ? .semibold : .regular)
                            .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 40)
                            .background {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(isSelected ? theme.colors.accentAmber : theme.colors.surfaceRecessed)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.isExporting)
                        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                    }
                }
            }

            VStack(alignment: .leading, spacing: theme.spacing.xs) {
                Text("音频时长（含渐入与尾音淡出）")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 84), spacing: theme.spacing.xs)],
                    spacing: theme.spacing.xs
                ) {
                    ForEach(AudioExportDurationPreset.allCases) { preset in
                        let isSelected = viewModel.selectedDurationSeconds == preset.rawValue
                        let unlocked = viewModel.isDurationUnlocked(preset.rawValue)
                        Button {
                            if unlocked {
                                viewModel.selectedDurationSeconds = preset.rawValue
                            } else {
                                viewModel.onRequestUpgrade?()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                if !unlocked {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 9))
                                }
                                Text(preset.label)
                            }
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 38)
                            .background {
                                Capsule(style: .continuous)
                                    .fill(isSelected ? theme.colors.accentMist : theme.colors.surfaceRecessed)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.isExporting)
                        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                    }
                }

                if !viewModel.isFullExportUnlocked {
                    Text(HushL10n.text(.exportCreatorGateNote))
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.accentAmber)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private var actionAndProgressCard: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            if let error = viewModel.errorMessage {
                Text(error)
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.accentEmber)
                    .padding(theme.spacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .acousticRecessedWell()
            }

            if viewModel.isExporting {
                VStack(alignment: .leading, spacing: theme.spacing.sm) {
                    HStack {
                        Text("正在离线渲染立体声母带...")
                            .font(theme.typography.body)
                            .foregroundStyle(theme.colors.textPrimary)
                        Spacer()
                        Text("\(Int((viewModel.progress * 100).rounded()))%")
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(theme.colors.accentAmber)
                    }

                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule(style: .continuous)
                                .fill(theme.colors.canvasDeep)
                            Capsule(style: .continuous)
                                .fill(theme.colors.accentAmber)
                                .frame(width: max(12.0, proxy.size.width * viewModel.progress))
                        }
                    }
                    .frame(height: 10)

                    Button {
                        viewModel.cancelExport()
                    } label: {
                        Text("取消渲染")
                            .font(theme.typography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(theme.colors.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 44)
                            .acousticRecessedWell()
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Button {
                    viewModel.startExport()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.up.on.square")
                            .font(.system(size: 14, weight: .semibold))
                        Text("开始离线渲染导出")
                            .font(theme.typography.sectionTitle)
                    }
                    .foregroundStyle(theme.colors.onAccentText)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 50)
                    .background {
                        RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                            .fill(theme.colors.accentAmber)
                    }
                }
                .buttonStyle(.plain)
                .disabled(viewModel.resolvedActiveLayers.isEmpty)
            }

            if let result = viewModel.exportResult {
                VStack(alignment: .leading, spacing: theme.spacing.sm) {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(theme.colors.accentAmber)
                        Text("导出就绪 · \(result.fileURL.lastPathComponent)")
                            .font(theme.typography.body)
                            .foregroundStyle(theme.colors.textPrimary)
                            .lineLimit(1)
                    }

                    Text("格式：\(result.format.displayTitle) · 大小：\(MixExportViewModel.formattedFileSize(result.fileSizeBytes)) · \(result.durationSeconds) 秒")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)

                    HStack(spacing: theme.spacing.xs) {
                        Button {
                            if let doc = try? HushAudioExportDocument(fileURL: result.fileURL, format: result.format) {
                                savePanelDocument = doc
                                isSavePanelPresented = true
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "folder.badge.plus")
                                    .font(.system(size: 13, weight: .semibold))
                                Text(language.effectiveLanguage() == .en ? "Save to Disk…" : "保存到文件…")
                                    .font(theme.typography.caption.weight(.semibold))
                            }
                            .foregroundStyle(theme.colors.onAccentText)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 46)
                            .background {
                                RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                    .fill(theme.colors.accentAmber)
                            }
                        }
                        .buttonStyle(.plain)
                        .hushKeyboardFocusRing(cornerRadius: theme.spacing.wellRadius)

                        ShareLink(item: result.fileURL) {
                            HStack(spacing: 6) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 13, weight: .semibold))
                                Text(language.effectiveLanguage() == .en ? "Share…" : "分享或发送")
                                    .font(theme.typography.caption.weight(.semibold))
                            }
                            .foregroundStyle(theme.colors.onAccentText)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 46)
                            .background {
                                RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                    .fill(theme.colors.accentMist)
                            }
                        }
                        .buttonStyle(.plain)
                        .hushKeyboardFocusRing(cornerRadius: theme.spacing.wellRadius)
                    }

                    if let saveStatusMessage {
                        AcousticBadge(text: saveStatusMessage, tone: .amber, showsIndicatorDot: true)
                    }
                }
                .padding(theme.spacing.sm)
                .acousticRecessedWell()
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: viewModel.exportResult != nil)
    }

    private func sourceChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(theme.typography.caption)
                .fontWeight(isSelected ? .semibold : .regular)
                .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background {
                    Capsule(style: .continuous)
                        .fill(isSelected ? theme.colors.accentAmber : theme.colors.surfaceRecessed)
                }
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isExporting)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}
