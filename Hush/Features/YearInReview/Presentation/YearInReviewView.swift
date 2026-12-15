import PDFKit
import SwiftUI
import UniformTypeIdentifiers

/// 【职责说明】：全屏仪式感个人「年度回顾（Year in Review）」视图，支持多年份切换、五章渐进揭示、月度节律柱状图、声音画像与 4 页高清矢量 PDF 年报在线预览/保存/打印/分享。
/// 【设计模式】：声明式表现层视图（Ceremonial Full-Screen Review View）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题适应准则与 `accessibilityReduceMotion` 舒适动效准则。
public struct YearInReviewView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    @Bindable private var viewModel: YearInReviewViewModel
    private let showsDismissButton: Bool
    private let onOpenHelp: (() -> Void)?

    /// 【业务意图】：组装个人年度回顾仪式页。
    /// 【边界条件】：兼容紧凑全屏 Sheet 与 iPad 宽屏详情列双展示场景。
    /// 【副作用】：纯视图声明与模态弹出调度。
    public init(
        viewModel: YearInReviewViewModel,
        showsDismissButton: Bool = true,
        onOpenHelp: (() -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.showsDismissButton = showsDismissButton
        self.onOpenHelp = onOpenHelp
    }

    public var body: some View {
        let isEn = language.effectiveLanguage() == .en
        @Bindable var bindableVM = viewModel

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                headerBar(isEn: isEn)
                yearPickerStrip
                chapterStageCard(isEn: isEn)
                keywordHeroCard(isEn: isEn)
                YearInReviewMonthlyBarsCard(
                    summaries: viewModel.report.monthlySummaries,
                    peakMonth: viewModel.report.peakMonth.month,
                    isEnglish: isEn
                )
                sonicPortraitCard(isEn: isEn)
                milestonesSection(isEn: isEn)
                pdfExportActionBar(isEn: isEn)
            }
            .padding(.horizontal, theme.spacing.lg)
            .padding(.top, theme.spacing.lg)
            .padding(.bottom, showsDismissButton ? theme.spacing.xl : layoutMetrics.bottomClearance(theme: theme))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
        .task {
            await viewModel.load(themeID: theme.themeID, isEnglish: isEn)
        }
        .sheet(isPresented: $bindableVM.isPDFPreviewPresented) {
            pdfPreviewModal(isEn: isEn)
        }
        .fileExporter(
            isPresented: $bindableVM.isFileExporterPresented,
            document: HushPDFReportDocument(pdfData: viewModel.pdfData),
            contentType: .pdf,
            defaultFilename: viewModel.suggestedPDFFilename
        ) { _ in }
    }

    private func headerBar(isEn: Bool) -> some View {
        HStack(alignment: .top, spacing: theme.spacing.sm) {
            VStack(alignment: .leading, spacing: 4) {
                Text("YEAR IN REVIEW · \(viewModel.selectedYear)")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.4)

                Text(HushL10n.text(.yearInReviewTitle, language: language))
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)

                Text(HushL10n.text(.yearInReviewSubtitle, language: language))
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
            }

            Spacer()

            if let onOpenHelp {
                HelpContextualButton(action: onOpenHelp, isEnglish: isEn)
            }

            if showsDismissButton {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(theme.colors.textPrimary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(theme.colors.surfacePrimary))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(HushL10n.text(.commonClose, language: language))
            }
        }
    }

    private var yearPickerStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: theme.spacing.xs) {
                ForEach(viewModel.availableYears, id: \.self) { year in
                    let selected = viewModel.selectedYear == year
                    Button {
                        viewModel.selectYear(
                            year,
                            themeID: theme.themeID,
                            isEnglish: language.effectiveLanguage() == .en
                        )
                    } label: {
                        Text("\(year)")
                            .font(theme.typography.telemetryMono.weight(selected ? .bold : .medium))
                            .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 34)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(selected ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                                    .overlay {
                                        if !selected {
                                            Capsule().strokeBorder(theme.colors.borderSubtle, lineWidth: 1)
                                        }
                                    }
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func chapterStageCard(isEn: Bool) -> some View {
        let chapters = viewModel.report.chapters
        let idx = min(max(0, viewModel.currentChapterIndex), max(0, chapters.count - 1))
        let current = chapters.isEmpty ? nil : chapters[idx]

        return ZStack {
            YearInReviewCeremonialCanvas(chapterIndex: idx)
                .frame(height: 196)

            if let ch = current {
                VStack(alignment: .leading, spacing: theme.spacing.sm) {
                    HStack {
                        AcousticBadge(text: ch.eyebrow, tone: .amber, showsIndicatorDot: true)
                        Spacer()
                        Text(ch.highlightMetric)
                            .font(theme.typography.telemetryMono.weight(.bold))
                            .foregroundStyle(theme.colors.accentMist)
                    }

                    Text(ch.title)
                        .font(theme.typography.displayTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: idx)

                    Text(ch.narrative)
                        .font(theme.typography.body)
                        .foregroundStyle(theme.colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        ForEach(chapters) { item in
                            Button {
                                viewModel.selectChapter(item.index)
                            } label: {
                                Capsule(style: .continuous)
                                    .fill(item.index == idx ? theme.colors.accentAmber : theme.colors.borderSubtle)
                                    .frame(width: item.index == idx ? 26 : 10, height: 6)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(item.eyebrow)
                        }

                        Spacer()

                        Button {
                            viewModel.advanceChapter()
                        } label: {
                            Label(isEn ? "Next Chapter" : "揭晓下一章", systemImage: "arrow.right")
                                .font(theme.typography.caption.weight(.semibold))
                                .foregroundStyle(theme.colors.accentAmber)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 4)
                }
                .padding(theme.spacing.md)
            }
        }
        .acousticPanel(isHighlighted: true)
        .accessibilityIdentifier("hush.yearInReview.chapterCard")
    }

    private func keywordHeroCard(isEn: Bool) -> some View {
        let kw = viewModel.report.personalKeyword
        return VStack(alignment: .leading, spacing: theme.spacing.xs) {
            Text(isEn ? "YOUR \(viewModel.report.year) SANCTUARY KEYWORD" : "\(viewModel.report.year) 年度个人关键词")
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.accentMist)
            Text(kw.title(isEnglish: isEn))
                .font(theme.typography.displayTitle)
                .foregroundStyle(theme.colors.accentAmber)
            Text(kw.manifesto(isEnglish: isEn))
                .font(theme.typography.body)
                .foregroundStyle(theme.colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(theme.spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .acousticPanel(isHighlighted: false)
    }

    private func sonicPortraitCard(isEn: Bool) -> some View {
        let portrait = viewModel.report.sonicPortrait
        return VStack(alignment: .leading, spacing: theme.spacing.sm) {
            Text(isEn ? "ANNUAL SONIC PORTRAIT" : "年度声音与声源画像")
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.accentBotanical)

            if layoutMetrics.usesTwoColumnDashboard {
                HStack(alignment: .top, spacing: theme.spacing.sm) {
                    portraitItem(
                        label: isEn ? "Top Soundscape" : "最常伴随声景",
                        value: portrait.topSoundscapeName
                    )
                    portraitItem(
                        label: isEn ? "Dominant Texture" : "主导声源材质",
                        value: portrait.dominantSoundName
                    )
                    portraitItem(
                        label: isEn ? "Prime Window" : "黄金专注时段",
                        value: viewModel.report.peakTimeBandLabel
                    )
                }
            } else {
                VStack(spacing: theme.spacing.xs) {
                    portraitItem(
                        label: isEn ? "Top Soundscape" : "最常伴随声景",
                        value: portrait.topSoundscapeName
                    )
                    portraitItem(
                        label: isEn ? "Dominant Texture" : "主导声源材质",
                        value: portrait.dominantSoundName
                    )
                    portraitItem(
                        label: isEn ? "Prime Window" : "黄金专注时段",
                        value: viewModel.report.peakTimeBandLabel
                    )
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private func portraitItem(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textMuted)
            Text(value)
                .font(theme.typography.caption.weight(.semibold))
                .foregroundStyle(theme.colors.textPrimary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .acousticRecessedWell()
    }

    private func milestonesSection(isEn: Bool) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            Text(isEn ? "GROWTH & MILESTONES" : "年度成长档案与大事记")
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.accentAmber)

            ForEach(viewModel.report.milestones) { event in
                HStack(spacing: theme.spacing.md) {
                    Image(systemName: event.symbolName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(theme.colors.accentAmber)
                        .frame(width: 40, height: 40)
                        .acousticRecessedWell()

                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.title)
                            .font(theme.typography.sectionTitle)
                            .foregroundStyle(theme.colors.textPrimary)
                        Text(event.detail)
                            .font(theme.typography.caption)
                            .foregroundStyle(theme.colors.textSecondary)
                    }
                    Spacer()
                }
                .padding(theme.spacing.md)
                .acousticPanel(isHighlighted: false)
            }
        }
    }

    private func pdfExportActionBar(isEn: Bool) -> some View {
        Button {
            viewModel.openPDFEdition(themeID: theme.themeID, isEnglish: isEn)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "doc.richtext.fill")
                    .font(.system(size: 16, weight: .semibold))
                Text(isEn ? "Preview & Export 4-Page Annual PDF" : "生成并预览 4 页高清矢量年度 PDF 报告")
                    .font(theme.typography.sectionTitle)
            }
            .foregroundStyle(theme.colors.onAccentText)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: theme.spacing.panelRadius, style: .continuous)
                    .fill(theme.colors.accentAmber)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("hush.yearInReview.openPDFButton")
    }

    private func pdfPreviewModal(isEn: Bool) -> some View {
        VStack(spacing: theme.spacing.md) {
            VStack(alignment: .leading, spacing: theme.spacing.xs) {
                Text(isEn ? "Annual PDF Edition" : "年度总结 PDF 典藏版")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: theme.spacing.xs) {
                        Button {
                            viewModel.isFileExporterPresented = true
                        } label: {
                            Label(HushL10n.text(.pdfReportSave, language: language), systemImage: "arrow.down.doc")
                                .font(theme.typography.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)

                        Button {
                            viewModel.triggerPrint()
                        } label: {
                            Label(HushL10n.text(.pdfReportPrint, language: language), systemImage: "printer")
                                .font(theme.typography.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)

                        if let url = viewModel.shareFileURL {
                            ShareLink(item: url) {
                                Label(isEn ? "Share" : "分享", systemImage: "square.and.arrow.up")
                                    .font(theme.typography.caption.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, theme.spacing.md)
            .padding(.top, theme.spacing.md)

            YearInReviewPDFKitPreview(pdfData: viewModel.pdfData)
                .clipShape(RoundedRectangle(cornerRadius: theme.spacing.panelRadius, style: .continuous))
                .padding(.horizontal, theme.spacing.md)
                .padding(.bottom, theme.spacing.md)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
    }
}

private struct YearInReviewPDFKitPreview: UIViewRepresentable {
    let pdfData: Data

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.backgroundColor = .clear
        view.document = PDFDocument(data: pdfData)
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        uiView.document = PDFDocument(data: pdfData)
    }
}
