import PDFKit
import SwiftUI
import UniformTypeIdentifiers

/// 【职责说明】：专注报告 PDF 预览与导出弹窗工作台，提供周报/月报切换、四主题纸面切换、原生 `PDFKit` 多页浏览及打印/分享/本地存盘能力。
/// 【设计模式】：纯表现层弹窗视图（Pure Presentational PDF Sheet View）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题一致性与跨 iPhone / iPad / Mac Catalyst 原生打印保存体验。
public struct PDFReportSheetView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.dismiss) private var dismiss

    private let viewModel: PDFReportViewModel

    public init(viewModel: PDFReportViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        @Bindable var bindableVM = viewModel
        let isEn = language.effectiveLanguage() == .en

        VStack(spacing: theme.spacing.md) {
            // 顶部标题栏
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("REPORT STUDIO · CORE GRAPHICS PDF")
                        .font(theme.typography.eyebrow)
                        .foregroundStyle(theme.colors.accentMist)
                    Text(isEn ? "Focus & Healing Summary Report" : "专注与声屿疗愈 PDF 报告")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                }
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.colors.textSecondary)
                        .frame(width: 38, height: 38)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("hush.pdfReport.close")
            }

            // 周期分段 & 四主题纸色选择
            HStack(spacing: theme.spacing.xs) {
                ForEach(FocusReportPeriod.allCases) { period in
                    let active = viewModel.selectedPeriod == period
                    Button {
                        Task { await viewModel.selectPeriod(period) }
                    } label: {
                        Text(period.shortChipTitle(isEnglish: isEn))
                            .font(theme.typography.caption.weight(.semibold))
                            .foregroundStyle(active ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background {
                                Capsule(style: .continuous)
                                    .fill(active ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                            }
                    }
                    .buttonStyle(.plain)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(HushThemeID.allCases) { tid in
                        let active = viewModel.selectedThemeID == tid
                        Button {
                            viewModel.selectTheme(tid)
                        } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(tid.isLightTheme ? Color.white : Color.black.opacity(0.8))
                                    .overlay(Circle().strokeBorder(theme.colors.accentAmber, lineWidth: 1.5))
                                    .frame(width: 10, height: 10)
                                Text(HushBilingualContentCatalog.themeDisplayName(tid, language: language))
                                    .font(theme.typography.caption.weight(.semibold))
                            }
                            .foregroundStyle(active ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 32)
                            .background {
                                Capsule(style: .continuous)
                                    .fill(active ? theme.colors.accentMist : theme.colors.surfacePrimary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // 中部：PDFKit 多页原生渲染预览区
            Group {
                if viewModel.pdfData.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    PDFKitDocumentPreview(pdfData: viewModel.pdfData)
                        .clipShape(RoundedRectangle(cornerRadius: theme.spacing.panelRadius, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: theme.spacing.panelRadius, style: .continuous)
                                .strokeBorder(theme.colors.borderSubtle, lineWidth: 1)
                        }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // 底部三大动作：系统分享 / 原生保存文件 / 系统打印
            HStack(spacing: theme.spacing.sm) {
                if let url = viewModel.shareFileURL {
                    ShareLink(item: url) {
                        HStack(spacing: 6) {
                            Image(systemName: "square.and.arrow.up")
                            Text(isEn ? "Share" : "分享")
                                .font(theme.typography.caption.weight(.bold))
                        }
                        .foregroundStyle(theme.colors.onAccentText)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(Capsule(style: .continuous).fill(theme.colors.accentAmber))
                    }
                }

                Button {
                    viewModel.isFileExporterPresented = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "folder.badge.plus")
                        Text(isEn ? "Save PDF" : "存为文件")
                            .font(theme.typography.caption.weight(.bold))
                    }
                    .foregroundStyle(theme.colors.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .acousticRecessedWell()
                }
                .buttonStyle(.plain)

                Button {
                    viewModel.triggerSystemPrint()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "printer.fill")
                        Text(isEn ? "Print" : "打印")
                            .font(theme.typography.caption.weight(.bold))
                    }
                    .foregroundStyle(theme.colors.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .acousticRecessedWell()
                }
                .buttonStyle(.plain)
            }
        }
        .padding(theme.spacing.lg)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(HushAccessibilityID.Profile.pdfReportSheet)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .task {
            await viewModel.loadAndRender(language: language)
        }
        .fileExporter(
            isPresented: $bindableVM.isFileExporterPresented,
            document: HushPDFReportDocument(pdfData: viewModel.pdfData),
            contentType: .pdf,
            defaultFilename: viewModel.suggestedFilename
        ) { _ in }
    }
}

/// 【职责说明】：包装 Apple `PDFKit.PDFView` 实现零失真矢量缩放翻页预览。
/// 【设计模式】：`UIViewRepresentable` 桥接器。
/// 【设计原则】：遵循单一职责原则(SRP)。
private struct PDFKitDocumentPreview: UIViewRepresentable {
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
