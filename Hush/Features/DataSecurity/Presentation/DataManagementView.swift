import SwiftUI
import UniformTypeIdentifiers

/// 【职责说明】：统一数据安全与备份中心视图，整合各数据域实时统计、一键本地备份导出/分享、原生 CSV 保存面板、拖拽 `.hushbackup` 文件入窗导入预览、iCloud Drive 自动/手动云备份列表与历史清理。
/// 【设计模式】：纯声明式渲染视图（Declarative Data Management View）。
/// 【设计原则】：遵循单一职责原则(SRP)与四主题视觉一致性原则（彻底去系统默认列表样式）。
public struct DataManagementView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.dismiss) private var dismiss

    @Bindable var viewModel: DataManagementViewModel
    let showsCloseButton: Bool

    @State private var isCSVExporterPresented: Bool = false
    @State private var pendingCSVDocument: HushCSVExportDocument?
    @State private var isDropTargeted: Bool = false

    public init(viewModel: DataManagementViewModel, showsCloseButton: Bool = true) {
        self.viewModel = viewModel
        self.showsCloseButton = showsCloseButton
    }

    private var isEnglish: Bool {
        language.effectiveLanguage() == .en
    }

    public var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                headerRow

                if let banner = viewModel.statusBanner {
                    AcousticBadge(
                        text: banner,
                        tone: viewModel.statusIsError ? .neutral : .amber,
                        showsIndicatorDot: true
                    )
                    .accessibilityIdentifier(HushAccessibilityID.Profile.backupStatusBanner)
                }

                domainInventoryCard
                portableArchiveCard
                iCloudBackupCard
                legacyToolsCard
            }
            .padding(.horizontal, theme.spacing.lg)
            .padding(.top, theme.spacing.md)
            .padding(.bottom, theme.spacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .task {
            await viewModel.refreshAll()
        }
        .fileExporter(
            isPresented: $viewModel.isFileExporterPresented,
            document: viewModel.exportedDocument,
            contentType: .hushBackup,
            defaultFilename: "Hush-Backup.hushbackup"
        ) { result in
            if case .failure(let error) = result {
                Task { @MainActor in
                    _ = error
                }
            }
        }
        .fileExporter(
            isPresented: $isCSVExporterPresented,
            document: pendingCSVDocument,
            contentType: .commaSeparatedText,
            defaultFilename: "Hush-Sessions.csv"
        ) { _ in }
        .onDrop(of: [.fileURL, .hushBackup], isTargeted: $isDropTargeted) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { droppedURL, _ in
                guard let droppedURL, HushBackupDropValidator.isSupportedBackupFileURL(droppedURL) else {
                    return
                }
                Task { @MainActor in
                    viewModel.inspectImportedFile(url: droppedURL)
                }
            }
            return true
        }
        .fileImporter(
            isPresented: $viewModel.isFileImporterPresented,
            allowedContentTypes: [.hushBackup, .json],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first {
                    viewModel.inspectImportedFile(url: url)
                }
            case .failure:
                break
            }
        }
        .sheet(isPresented: $viewModel.isImportPreviewPresented) {
            importConfirmationSheet
                .environment(\.hushTheme, theme)
                .environment(\.hushLanguage, language)
                .preferredColorScheme(theme.preferredColorScheme)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .confirmationDialog(
            HushL10n.text(.dataClearConfirmTitle, language: language),
            isPresented: $viewModel.isClearConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button(HushL10n.text(.dataClearConfirmButton, language: language), role: .destructive) {
                Task { await viewModel.confirmClearAllSessions(isEnglish: isEnglish) }
            }
            Button(HushL10n.text(.commonCancel, language: language), role: .cancel) {}
        } message: {
            Text(HushL10n.text(.dataClearConfirmMessage, language: language))
        }
    }

    private var headerRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(HushL10n.text(.dataManagementTitle, language: language))
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Text(HushL10n.text(.dataManagementSubtitle, language: language))
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
            }
            Spacer()
            HelpContextualButton(
                action: {
                    NotificationCenter.default.post(
                        name: .hushOpenContextualHelpTopic,
                        object: HelpTopicAnchor.backupAndRestore.rawValue
                    )
                },
                isEnglish: isEnglish,
                accessibilityIdentifier: "hush.backup.helpButton"
            )
            if showsCloseButton {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(theme.colors.textSecondary)
                        .frame(width: 34, height: 34)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("hush.data.close")
            }
        }
    }

    private var domainInventoryCard: some View {
        let stats = viewModel.domainStats
        return VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack {
                Label(HushL10n.text(.dataInventoryHeading, language: language), systemImage: "internaldrive.fill")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                Text(formattedByteSize(stats.estimatedArchiveBytes))
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(theme.colors.accentAmber)
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: theme.spacing.sm) {
                statTile(
                    title: HushL10n.text(.dataDomainSoundscapes, language: language),
                    value: "\(stats.soundscapesCount)",
                    detail: isEnglish ? "\(stats.customSoundscapesCount) custom" : "自建 \(stats.customSoundscapesCount) 套"
                )
                statTile(
                    title: HushL10n.text(.dataDomainSessions, language: language),
                    value: "\(stats.sessionsCount)",
                    detail: isEnglish ? "Focus · Sleep · Breathe" : "专注 · 伴眠 · 呼吸"
                )
                statTile(
                    title: HushL10n.text(.dataDomainCustomSounds, language: language),
                    value: "\(stats.customSoundsCount)",
                    detail: isEnglish ? "DSP recipes" : "设计工作室配方"
                )
                statTile(
                    title: HushL10n.text(.dataDomainProgramsAchievements, language: language),
                    value: "\(stats.programEnrollmentsCount) / \(stats.achievementUnlocksCount)",
                    detail: isEnglish ? "Plans / Badges" : "疗愈 / 徽章"
                )
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private func statTile(title: String, value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)
                .lineLimit(1)
            Text(value)
                .font(theme.typography.displayTitle)
                .foregroundStyle(theme.colors.textPrimary)
                .monospacedDigit()
            Text(detail)
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textMuted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(theme.spacing.sm)
        .acousticRecessedWell()
    }

    private var portableArchiveCard: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            Label(HushL10n.text(.dataPortableArchiveTitle, language: language), systemImage: "lock.doc.fill")
                .font(theme.typography.sectionTitle)
                .foregroundStyle(theme.colors.textPrimary)

            Text(HushL10n.text(.dataPortableArchiveDesc, language: language))
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)

            HStack(spacing: theme.spacing.sm) {
                Button {
                    Task { await viewModel.prepareFullBackupExport(isEnglish: isEnglish) }
                } label: {
                    Label(HushL10n.text(.dataExportFullButton, language: language), systemImage: "arrow.up.doc.fill")
                        .font(theme.typography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.onAccentText)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .fill(theme.colors.accentAmber)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(HushAccessibilityID.Profile.exportBackupButton)

                Button {
                    viewModel.isFileImporterPresented = true
                } label: {
                    Label(HushL10n.text(.dataImportRestoreButton, language: language), systemImage: "arrow.down.doc.fill")
                        .font(theme.typography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.accentMist)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
            }

            if let shareURL = viewModel.shareableBackupURL {
                ShareLink(
                    item: shareURL,
                    preview: SharePreview("Hush-Backup.hushbackup", image: Image(systemName: "lock.doc"))
                ) {
                    HStack {
                        Image(systemName: "square.and.arrow.up")
                            .foregroundStyle(theme.colors.accentAmber)
                        Text(HushL10n.text(.dataShareArchiveButton, language: language))
                            .font(theme.typography.body)
                            .foregroundStyle(theme.colors.textPrimary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                            .foregroundStyle(theme.colors.textMuted)
                    }
                    .padding(theme.spacing.sm)
                    .acousticRecessedWell()
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private var iCloudBackupCard: some View {
        let isAvailable = viewModel.iCloudState == .available
        return VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack {
                Label(HushL10n.text(.dataICloudTitle, language: language), systemImage: "icloud.and.arrow.up.fill")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                AcousticBadge(
                    text: isAvailable
                        ? HushL10n.text(.dataICloudAvailable, language: language)
                        : HushL10n.text(.dataICloudUnavailable, language: language),
                    tone: isAvailable ? .mist : .neutral,
                    showsIndicatorDot: true
                )
            }

            Toggle(
                isOn: Binding(
                    get: { viewModel.isICloudAutoBackupEnabled },
                    set: { nextVal in
                        Task { await viewModel.setICloudAutoBackupEnabled(nextVal, isEnglish: isEnglish) }
                    }
                )
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(HushL10n.text(.dataICloudAutoToggleTitle, language: language))
                        .font(theme.typography.body)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text(HushL10n.text(.dataICloudAutoToggleSubtitle, language: language))
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                }
            }
            .tint(theme.colors.accentAmber)

            Button {
                Task { _ = await viewModel.triggerManualICloudBackup(isEnglish: isEnglish) }
            } label: {
                HStack {
                    Image(systemName: "icloud.and.arrow.up")
                    Text(HushL10n.text(.dataICloudBackupNowButton, language: language))
                        .font(theme.typography.caption.weight(.semibold))
                }
                .foregroundStyle(theme.colors.accentAmber)
                .frame(maxWidth: .infinity, minHeight: 42)
                .acousticRecessedWell()
            }
            .buttonStyle(.plain)

            if !viewModel.cloudBackups.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(HushL10n.text(.dataICloudHistoryHeading, language: language))
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                    ForEach(viewModel.cloudBackups) { entry in
                        Button {
                            Task { await viewModel.previewICloudBackup(entry: entry) }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.fileName)
                                        .font(theme.typography.caption.weight(.semibold))
                                        .foregroundStyle(theme.colors.textPrimary)
                                        .lineLimit(1)
                                    Text("\(entry.createdAt.formatted(date: .abbreviated, time: .shortened)) · \(formattedByteSize(entry.sizeBytes))")
                                        .font(theme.typography.caption)
                                        .foregroundStyle(theme.colors.textMuted)
                                }
                                Spacer()
                                Text(HushL10n.text(.dataRestoreAction, language: language))
                                    .font(theme.typography.caption.weight(.semibold))
                                    .foregroundStyle(theme.colors.accentMist)
                            }
                            .padding(theme.spacing.sm)
                            .acousticRecessedWell()
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private var legacyToolsCard: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            Text(HushL10n.text(.dataQuickToolsHeading, language: language))
                .font(theme.typography.sectionTitle)
                .foregroundStyle(theme.colors.textPrimary)

            if let csvURL = viewModel.csvExportURL, viewModel.domainStats.sessionsCount > 0 {
                HStack(spacing: theme.spacing.xs) {
                    Button {
                        if let doc = try? HushCSVExportDocument(fileURL: csvURL) {
                            pendingCSVDocument = doc
                            isCSVExporterPresented = true
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "folder.badge.plus")
                                .foregroundStyle(theme.colors.accentAmber)
                            Text(isEnglish ? "Save CSV…" : "保存 CSV 文件…")
                                .font(theme.typography.caption.weight(.semibold))
                                .foregroundStyle(theme.colors.textPrimary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .acousticRecessedWell()
                    }
                    .buttonStyle(.plain)

                    ShareLink(
                        item: csvURL,
                        preview: SharePreview("Hush-Sessions.csv", image: Image(systemName: "tablecells"))
                    ) {
                        HStack(spacing: 6) {
                            Image(systemName: "square.and.arrow.up")
                                .foregroundStyle(theme.colors.accentMist)
                            Text(HushL10n.text(.dataExportCSVButton, language: language))
                                .font(theme.typography.caption.weight(.semibold))
                                .foregroundStyle(theme.colors.textPrimary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .acousticRecessedWell()
                    }
                }
            }

            Button {
                viewModel.isClearConfirmationPresented = true
            } label: {
                HStack {
                    Image(systemName: "trash")
                        .foregroundStyle(theme.colors.accentEmber)
                    Text(HushL10n.text(.dataClearSessionsButton, language: language))
                        .font(theme.typography.body)
                        .foregroundStyle(theme.colors.accentEmber)
                    Spacer()
                }
                .padding(theme.spacing.sm)
                .background(
                    RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                        .fill(theme.colors.accentEmber.opacity(0.10))
                        .overlay(
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .strokeBorder(theme.colors.accentEmber.opacity(0.32), lineWidth: theme.spacing.hairlineWidth)
                        )
                )
            }
            .buttonStyle(.plain)
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private var importConfirmationSheet: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                Text(HushL10n.text(.dataImportPreviewTitle, language: language))
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)

                if let preview = viewModel.pendingImportPreview {
                    VStack(alignment: .leading, spacing: theme.spacing.sm) {
                        HStack {
                            Label("SHA-256 Verified (\(preview.payloadSHA256Prefix)…)", systemImage: "checkmark.shield.fill")
                                .font(theme.typography.caption.weight(.semibold))
                                .foregroundStyle(theme.colors.accentMist)
                            Spacer()
                            Text("v\(preview.formatVersion)")
                                .font(theme.typography.telemetryMono)
                                .foregroundStyle(theme.colors.textMuted)
                        }
                        Text("\(preview.deviceName) · \(preview.createdAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(theme.typography.caption)
                            .foregroundStyle(theme.colors.textSecondary)

                        Divider().opacity(0.2)

                        Text(
                            isEnglish
                            ? "Soundscapes \(preview.soundscapesCount) · Sessions \(preview.sessionsCount) · Custom Sounds \(preview.customSoundsCount) · Programs \(preview.programEnrollmentsCount) · Badges \(preview.achievementUnlocksCount)"
                            : "声景 \(preview.soundscapesCount) · 会话 \(preview.sessionsCount) · 自定义声音 \(preview.customSoundsCount) · 疗愈 \(preview.programEnrollmentsCount) · 徽章 \(preview.achievementUnlocksCount)"
                        )
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textPrimary)
                    }
                    .padding(theme.spacing.md)
                    .acousticPanel(isHighlighted: false)
                }

                VStack(alignment: .leading, spacing: theme.spacing.sm) {
                    Text(HushL10n.text(.dataConflictStrategyTitle, language: language))
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)

                    ForEach(HushRestoreConflictStrategy.allCases) { option in
                        let selected = viewModel.selectedStrategy == option
                        Button {
                            viewModel.selectedStrategy = option
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selected ? theme.colors.accentAmber : theme.colors.textMuted)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(
                                        option == .merge
                                        ? HushL10n.text(.dataStrategyMergeTitle, language: language)
                                        : HushL10n.text(.dataStrategyOverwriteTitle, language: language)
                                    )
                                    .font(theme.typography.body.weight(.semibold))
                                    .foregroundStyle(theme.colors.textPrimary)
                                    Text(
                                        option == .merge
                                        ? HushL10n.text(.dataStrategyMergeDesc, language: language)
                                        : HushL10n.text(.dataStrategyOverwriteDesc, language: language)
                                    )
                                    .font(theme.typography.caption)
                                    .foregroundStyle(theme.colors.textSecondary)
                                }
                                Spacer()
                            }
                            .padding(theme.spacing.sm)
                            .acousticRecessedWell()
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: theme.spacing.sm) {
                    Button {
                        viewModel.isImportPreviewPresented = false
                    } label: {
                        Text(HushL10n.text(.commonCancel, language: language))
                            .font(theme.typography.body.weight(.semibold))
                            .foregroundStyle(theme.colors.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .acousticRecessedWell()
                    }
                    .buttonStyle(.plain)

                    Button {
                        Task { await viewModel.confirmRestore(isEnglish: isEnglish) }
                    } label: {
                        Text(HushL10n.text(.dataConfirmRestoreButton, language: language))
                            .font(theme.typography.body.weight(.semibold))
                            .foregroundStyle(theme.colors.onAccentText)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(
                                RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                    .fill(theme.colors.accentAmber)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(theme.spacing.lg)
        }
        .acousticCanvasBackground()
    }

    private func formattedByteSize(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(max(0, bytes)), countStyle: .file)
    }
}
