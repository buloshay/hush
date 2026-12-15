import Foundation
import UIKit

/// 【职责说明】：纯 Core Graphics / `UIGraphicsPDFRenderer` 驱动的 **4 页 A4 矢量个人年度回顾报告（Year in Review PDF）** 渲染器，适配全部四套视觉主题配色与中英双语可检索矢量排版。
/// 【设计模式】：模板建造者（Vector Annual PDF Renderer）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题品牌统一原则与跨 iPhone/iPad/Mac 打印导出高保真原则。
@MainActor
public enum YearInReviewPDFRenderer {
    /// 标准国际 A4 尺寸（pt）：595 × 842
    public static let a4Size = CGSize(width: 595.0, height: 842.0)

    private struct Palette {
        let background: UIColor
        let card: UIColor
        let border: UIColor
        let accentPrimary: UIColor
        let accentSecondary: UIColor
        let accentTertiary: UIColor
        let textPrimary: UIColor
        let textSecondary: UIColor
        let textMuted: UIColor
    }

    /// 【业务意图】：将 `YearInReviewReport` 绘制为严格 4 页支持 `PDFDocument` 全文搜索的矢量 PDF 数据。
    /// 【边界条件】：零数据年份仍稳妥生成 4 页优雅归档报告而不出现空指针、NaN 几何或零高图形异常。
    /// 【副作用】：纯内存 Core Graphics 绘制，无磁盘 I/O。
    public static func renderPDFData(
        report: YearInReviewReport,
        themeID: HushThemeID = .nocturnalAtelier,
        language: HushAppLanguage = .zhHans
    ) -> Data {
        let palette = makePalette(for: themeID)
        let isEn = language.effectiveLanguage() == .en
        let bounds = CGRect(origin: .zero, size: a4Size)
        let title = isEn ? "Hush \(report.year) Year in Review" : "Hush · 声屿 \(report.year) 年度回顾报告"

        let renderer = UIGraphicsPDFRenderer(
            bounds: bounds,
            format: {
                let fmt = UIGraphicsPDFRendererFormat()
                fmt.documentInfo = [
                    kCGPDFContextTitle as String: title,
                    kCGPDFContextCreator as String: "Hush · Sonic Sanctuary",
                    kCGPDFContextAuthor as String: "Hush Atelier"
                ]
                return fmt
            }()
        )

        return renderer.pdfData { ctx in
            // 第 1 页：封面仪式卡 · 个人年度关键词 · 年度四大总量总览
            ctx.beginPage()
            drawBackground(ctx.cgContext, bounds: bounds, palette: palette)
            drawPageOneCover(ctx.cgContext, bounds: bounds, report: report, palette: palette, isEn: isEn)
            drawFooter(pageIndex: 1, totalPages: 4, bounds: bounds, palette: palette, isEn: isEn)

            // 第 2 页：12 个月专注月度柱图 + 年度专注评分折线与四维分析
            ctx.beginPage()
            drawBackground(ctx.cgContext, bounds: bounds, palette: palette)
            drawPageTwoMonthlyRhythm(ctx.cgContext, bounds: bounds, report: report, palette: palette, isEn: isEn)
            drawFooter(pageIndex: 2, totalPages: 4, bounds: bounds, palette: palette, isEn: isEn)

            // 第 3 页：年度声音画像（最爱声景 · 主导声源 · 偏好季节与黄金时段）
            ctx.beginPage()
            drawBackground(ctx.cgContext, bounds: bounds, palette: palette)
            drawPageThreeSonicPortrait(ctx.cgContext, bounds: bounds, report: report, palette: palette, isEn: isEn)
            drawFooter(pageIndex: 3, totalPages: 4, bounds: bounds, palette: palette, isEn: isEn)

            // 第 4 页：成长等级 Lv.1–Lv.10 · 年度成就大事记 · 五章总结寄语
            ctx.beginPage()
            drawBackground(ctx.cgContext, bounds: bounds, palette: palette)
            drawPageFourMilestones(ctx.cgContext, bounds: bounds, report: report, palette: palette, isEn: isEn)
            drawFooter(pageIndex: 4, totalPages: 4, bounds: bounds, palette: palette, isEn: isEn)
        }
    }

    // MARK: - 四页排版实现

    private static func drawPageOneCover(
        _ ctx: CGContext,
        bounds: CGRect,
        report: YearInReviewReport,
        palette: Palette,
        isEn: Bool
    ) {
        let margin: CGFloat = 42
        let contentW = bounds.width - margin * 2
        var y: CGFloat = 54

        drawText(
            "HUSH · YEAR IN REVIEW \(report.year)",
            in: CGRect(x: margin, y: y, width: contentW, height: 18),
            font: .monospacedSystemFont(ofSize: 10, weight: .bold),
            color: palette.accentSecondary
        )
        y += 28

        drawText(
            isEn ? "\(report.year) Sanctuary Chronicle" : "\(report.year) 声屿年度回响录",
            in: CGRect(x: margin, y: y, width: contentW, height: 38),
            font: .systemFont(ofSize: 28, weight: .bold),
            color: palette.textPrimary
        )
        y += 48

        // 年度关键词主卡片
        let heroRect = CGRect(x: margin, y: y, width: contentW, height: 184)
        drawCard(ctx, rect: heroRect, palette: palette, highlighted: true)
        drawText(
            isEn ? "ANNUAL PERSONAL KEYWORD" : "你的个人年度关键词",
            in: CGRect(x: heroRect.minX + 20, y: heroRect.minY + 18, width: contentW - 40, height: 16),
            font: .monospacedSystemFont(ofSize: 9.5, weight: .semibold),
            color: palette.accentPrimary
        )
        drawText(
            report.personalKeyword.title(isEnglish: isEn),
            in: CGRect(x: heroRect.minX + 20, y: heroRect.minY + 46, width: contentW - 40, height: 42),
            font: .systemFont(ofSize: 30, weight: .bold),
            color: palette.textPrimary
        )
        drawText(
            report.personalKeyword.manifesto(isEnglish: isEn),
            in: CGRect(x: heroRect.minX + 20, y: heroRect.minY + 100, width: contentW - 40, height: 66),
            font: .systemFont(ofSize: 13, weight: .regular),
            color: palette.textSecondary
        )
        y += 206

        // 四宫格核心全年指标
        let colW = (contentW - 16) / 2
        let cellH: CGFloat = 92
        let cells: [(String, String, UIColor)] = [
            (isEn ? "Focus Minutes" : "全年专注时长", "\(report.totalFocusMinutes) min", palette.accentPrimary),
            (isEn ? "Sleep Guardianship" : "全年伴眠守护", "\(report.totalSleepMinutes) min", palette.accentSecondary),
            (isEn ? "Active Days & Streak" : "活跃天 / 最长连胜", "\(report.activeDaysCount)d / \(report.longestStreakDays)d", palette.accentTertiary),
            (isEn ? "Annual Focus Score" : "年度综合评分", "\(report.annualFocusScore.overallScore) / 100", palette.accentPrimary)
        ]

        for (idx, item) in cells.enumerated() {
            let row = idx / 2
            let col = idx % 2
            let cellRect = CGRect(
                x: margin + CGFloat(col) * (colW + 16),
                y: y + CGFloat(row) * (cellH + 14),
                width: colW,
                height: cellH
            )
            drawCard(ctx, rect: cellRect, palette: palette)
            drawText(
                item.0,
                in: CGRect(x: cellRect.minX + 16, y: cellRect.minY + 16, width: colW - 32, height: 18),
                font: .systemFont(ofSize: 11, weight: .medium),
                color: palette.textSecondary
            )
            drawText(
                item.1,
                in: CGRect(x: cellRect.minX + 16, y: cellRect.minY + 44, width: colW - 32, height: 32),
                font: .monospacedSystemFont(ofSize: 22, weight: .bold),
                color: item.2
            )
        }
    }

    private static func drawPageTwoMonthlyRhythm(
        _ ctx: CGContext,
        bounds: CGRect,
        report: YearInReviewReport,
        palette: Palette,
        isEn: Bool
    ) {
        let margin: CGFloat = 42
        let contentW = bounds.width - margin * 2
        var y: CGFloat = 48

        drawText(
            isEn ? "CHAPTER II · 12-MONTH CADENCE" : "第二章 · 十二月度节奏全景",
            in: CGRect(x: margin, y: y, width: contentW, height: 18),
            font: .monospacedSystemFont(ofSize: 10, weight: .bold),
            color: palette.accentSecondary
        )
        y += 26

        drawText(
            isEn ? "Monthly Focus Minutes & Score Curve" : "1~12 月专注分布与评分演进轨迹",
            in: CGRect(x: margin, y: y, width: contentW, height: 30),
            font: .systemFont(ofSize: 21, weight: .bold),
            color: palette.textPrimary
        )
        y += 42

        // 12 个月手绘矢量柱状图
        let chartRect = CGRect(x: margin, y: y, width: contentW, height: 290)
        drawCard(ctx, rect: chartRect, palette: palette)

        let plotRect = CGRect(x: chartRect.minX + 22, y: chartRect.minY + 34, width: contentW - 44, height: 210)
        let maxMin = max(60, report.monthlySummaries.map(\.focusMinutes).max() ?? 60)
        let barSlotW = plotRect.width / 12.0
        let barW = max(12, barSlotW * 0.52)

        for (idx, item) in report.monthlySummaries.enumerated() {
            let ratio = CGFloat(item.focusMinutes) / CGFloat(maxMin)
            let h = max(4, ratio * (plotRect.height - 16))
            let bx = plotRect.minX + CGFloat(idx) * barSlotW + (barSlotW - barW) * 0.5
            let by = plotRect.maxY - h
            let barRect = CGRect(x: bx, y: by, width: barW, height: h)
            let barPath = UIBezierPath(roundedRect: barRect, cornerRadius: 4)
            ctx.saveGState()
            let isPeak = item.month == report.peakMonth.month && item.focusMinutes > 0
            (isPeak ? palette.accentPrimary : palette.accentSecondary.withAlphaComponent(0.75)).setFill()
            barPath.fill()
            ctx.restoreGState()

            drawText(
                item.shortLabel,
                in: CGRect(x: bx - 6, y: plotRect.maxY + 8, width: barW + 12, height: 16),
                font: .monospacedSystemFont(ofSize: 8.5, weight: .medium),
                color: palette.textMuted,
                alignment: .center
            )
            if item.focusMinutes > 0 {
                drawText(
                    "\(item.focusMinutes)",
                    in: CGRect(x: bx - 8, y: by - 16, width: barW + 16, height: 14),
                    font: .monospacedSystemFont(ofSize: 7.5, weight: .semibold),
                    color: palette.textSecondary,
                    alignment: .center
                )
            }
        }
        y += 312

        // 四维评分拆解卡片
        let scoreRect = CGRect(x: margin, y: y, width: contentW, height: 230)
        drawCard(ctx, rect: scoreRect, palette: palette)
        drawText(
            isEn ? "ANNUAL FOCUS SCORE BREAKDOWN" : "年度专注四维拆解明细",
            in: CGRect(x: scoreRect.minX + 20, y: scoreRect.minY + 18, width: contentW - 40, height: 16),
            font: .monospacedSystemFont(ofSize: 9.5, weight: .semibold),
            color: palette.accentPrimary
        )

        let dims: [(String, Double, UIColor)] = [
            (isEn ? "Completion Reliability" : "会话顺利完成度", report.annualFocusScore.completionScore, palette.accentPrimary),
            (isEn ? "Streak & Cadence Stability" : "连胜与规律稳定性", report.annualFocusScore.streakScore, palette.accentSecondary),
            (isEn ? "Session Duration Variety" : "单次时长结构弹性", report.annualFocusScore.durationVarietyScore, palette.accentTertiary),
            (isEn ? "Soundscape Exploration" : "声景与疗愈探索广度", report.annualFocusScore.explorationScore, palette.accentPrimary)
        ]

        for (i, d) in dims.enumerated() {
            let rowY = scoreRect.minY + 52 + CGFloat(i) * 42
            let pct = Int((min(1.0, max(0.0, d.1)) * 100.0).rounded())
            drawText(
                d.0,
                in: CGRect(x: scoreRect.minX + 20, y: rowY, width: 280, height: 16),
                font: .systemFont(ofSize: 11.5, weight: .medium),
                color: palette.textPrimary
            )
            drawText(
                "\(pct)%",
                in: CGRect(x: scoreRect.maxX - 90, y: rowY, width: 70, height: 16),
                font: .monospacedSystemFont(ofSize: 11.5, weight: .bold),
                color: d.2,
                alignment: .right
            )
            let track = CGRect(x: scoreRect.minX + 20, y: rowY + 21, width: contentW - 40, height: 8)
            ctx.saveGState()
            palette.border.withAlphaComponent(0.45).setFill()
            UIBezierPath(roundedRect: track, cornerRadius: 4).fill()
            let fillW = max(6, track.width * CGFloat(min(1.0, max(0.0, d.1))))
            d.2.setFill()
            UIBezierPath(roundedRect: CGRect(x: track.minX, y: track.minY, width: fillW, height: track.height), cornerRadius: 4).fill()
            ctx.restoreGState()
        }
    }

    private static func drawPageThreeSonicPortrait(
        _ ctx: CGContext,
        bounds: CGRect,
        report: YearInReviewReport,
        palette: Palette,
        isEn: Bool
    ) {
        let margin: CGFloat = 42
        let contentW = bounds.width - margin * 2
        var y: CGFloat = 48

        drawText(
            isEn ? "CHAPTER III · SONIC PORTRAIT" : "第三章 · 年度声场伴侣画像",
            in: CGRect(x: margin, y: y, width: contentW, height: 18),
            font: .monospacedSystemFont(ofSize: 10, weight: .bold),
            color: palette.accentSecondary
        )
        y += 26

        drawText(
            report.sonicPortrait.topSoundscapeName,
            in: CGRect(x: margin, y: y, width: contentW, height: 34),
            font: .systemFont(ofSize: 25, weight: .bold),
            color: palette.textPrimary
        )
        y += 46

        let portraitCard = CGRect(x: margin, y: y, width: contentW, height: 220)
        drawCard(ctx, rect: portraitCard, palette: palette, highlighted: true)

        let infoLines: [(String, String)] = [
            (isEn ? "Primary Companion Mix" : "头号伴侣声景", "\(report.sonicPortrait.topSoundscapeName) (\(report.sonicPortrait.topSoundscapeSessions))"),
            (isEn ? "Signature Layer Palette" : "声层配方脉络", report.sonicPortrait.topSoundscapeLayerSummary),
            (isEn ? "Dominant Sound Texture" : "年度主导声源", report.sonicPortrait.dominantSoundName),
            (isEn ? "Peak Seasonal Resonance" : "最高频倾听季节", report.sonicPortrait.favoriteSeason.poeticTag(isEnglish: isEn)),
            (isEn ? "Prime Focus Time Band" : "黄金专注时间窗", report.peakTimeBandLabel)
        ]

        for (idx, line) in infoLines.enumerated() {
            let rowY = portraitCard.minY + 22 + CGFloat(idx) * 37
            drawText(
                line.0,
                in: CGRect(x: portraitCard.minX + 20, y: rowY, width: 170, height: 20),
                font: .systemFont(ofSize: 11.5, weight: .medium),
                color: palette.textSecondary
            )
            drawText(
                line.1,
                in: CGRect(x: portraitCard.minX + 195, y: rowY, width: contentW - 215, height: 20),
                font: .systemFont(ofSize: 12.5, weight: .semibold),
                color: palette.textPrimary,
                alignment: .right
            )
        }
        y += 242

        // 章节叙事精选卡片
        let narrativeRect = CGRect(x: margin, y: y, width: contentW, height: 240)
        drawCard(ctx, rect: narrativeRect, palette: palette)
        drawText(
            isEn ? "SANCTUARY CHRONICLE NOTES" : "年度回响长信节选",
            in: CGRect(x: narrativeRect.minX + 20, y: narrativeRect.minY + 18, width: contentW - 40, height: 16),
            font: .monospacedSystemFont(ofSize: 9.5, weight: .semibold),
            color: palette.accentSecondary
        )

        for (idx, ch) in report.chapters.prefix(3).enumerated() {
            let cy = narrativeRect.minY + 46 + CGFloat(idx) * 60
            drawText(
                ch.title,
                in: CGRect(x: narrativeRect.minX + 20, y: cy, width: contentW - 40, height: 18),
                font: .systemFont(ofSize: 12, weight: .bold),
                color: palette.accentPrimary
            )
            drawText(
                ch.narrative,
                in: CGRect(x: narrativeRect.minX + 20, y: cy + 20, width: contentW - 40, height: 34),
                font: .systemFont(ofSize: 10.5, weight: .regular),
                color: palette.textSecondary
            )
        }
    }

    private static func drawPageFourMilestones(
        _ ctx: CGContext,
        bounds: CGRect,
        report: YearInReviewReport,
        palette: Palette,
        isEn: Bool
    ) {
        let margin: CGFloat = 42
        let contentW = bounds.width - margin * 2
        var y: CGFloat = 48

        drawText(
            isEn ? "CHAPTER IV · RANK & MILESTONES" : "第四章 · 成长勋章与年度大事记",
            in: CGRect(x: margin, y: y, width: contentW, height: 18),
            font: .monospacedSystemFont(ofSize: 10, weight: .bold),
            color: palette.accentSecondary
        )
        y += 26

        drawText(
            "Lv.\(report.growthSnapshot.currentTier.level) · \(report.growthSnapshot.currentTier.title(isEnglish: isEn))",
            in: CGRect(x: margin, y: y, width: contentW, height: 34),
            font: .systemFont(ofSize: 25, weight: .bold),
            color: palette.textPrimary
        )
        y += 46

        for milestone in report.milestones {
            let card = CGRect(x: margin, y: y, width: contentW, height: 86)
            drawCard(ctx, rect: card, palette: palette)
            drawText(
                milestone.title,
                in: CGRect(x: card.minX + 18, y: card.minY + 16, width: contentW - 36, height: 22),
                font: .systemFont(ofSize: 14, weight: .bold),
                color: palette.accentPrimary
            )
            drawText(
                milestone.detail,
                in: CGRect(x: card.minX + 18, y: card.minY + 42, width: contentW - 36, height: 32),
                font: .systemFont(ofSize: 11.5, weight: .regular),
                color: palette.textSecondary
            )
            y += 100
        }

        y += 12
        let closing = CGRect(x: margin, y: y, width: contentW, height: 140)
        drawCard(ctx, rect: closing, palette: palette, highlighted: true)
        drawText(
            isEn ? "ONWARD INTO \(report.year + 1)" : "致步入 \(report.year + 1) 年的你",
            in: CGRect(x: closing.minX + 20, y: closing.minY + 20, width: contentW - 40, height: 20),
            font: .monospacedSystemFont(ofSize: 10, weight: .bold),
            color: palette.accentSecondary
        )
        drawText(
            isEn
            ? "Every session stored quietly on your device remains solely yours. May the seasons ahead carry calmer depth and unhurried joy."
            : "所有专注刻度均安静封存于你自己的本地声屿，不被追踪，也不必迎合任何喧嚣。愿下一年的春雨秋风里，你依然拥有属于自己的整片从容。",
            in: CGRect(x: closing.minX + 20, y: closing.minY + 48, width: contentW - 40, height: 74),
            font: .systemFont(ofSize: 12.5, weight: .regular),
            color: palette.textPrimary
        )
    }

    // MARK: - Core Graphics 原语绘制

    private static func drawBackground(_ ctx: CGContext, bounds: CGRect, palette: Palette) {
        ctx.saveGState()
        palette.background.setFill()
        ctx.fill(bounds)
        ctx.restoreGState()
    }

    private static func drawCard(_ ctx: CGContext, rect: CGRect, palette: Palette, highlighted: Bool = false) {
        let path = UIBezierPath(roundedRect: rect, cornerRadius: 14)
        ctx.saveGState()
        palette.card.setFill()
        path.fill()
        (highlighted ? palette.accentPrimary.withAlphaComponent(0.65) : palette.border).setStroke()
        path.lineWidth = highlighted ? 1.5 : 0.9
        path.stroke()
        ctx.restoreGState()
    }

    private static func drawFooter(
        pageIndex: Int,
        totalPages: Int,
        bounds: CGRect,
        palette: Palette,
        isEn: Bool
    ) {
        let label = isEn ? "Page \(pageIndex) / \(totalPages)" : "第 \(pageIndex) 页 / 共 \(totalPages) 页"
        drawText(
            "Hush · Sonic Sanctuary · 100% Local",
            in: CGRect(x: 42, y: bounds.height - 34, width: 280, height: 16),
            font: .monospacedSystemFont(ofSize: 8.5, weight: .regular),
            color: palette.textMuted
        )
        drawText(
            label,
            in: CGRect(x: bounds.width - 182, y: bounds.height - 34, width: 140, height: 16),
            font: .monospacedSystemFont(ofSize: 8.5, weight: .medium),
            color: palette.textMuted,
            alignment: .right
        )
    }

    private static func drawText(
        _ string: String,
        in rect: CGRect,
        font: UIFont,
        color: UIColor,
        alignment: NSTextAlignment = .left
    ) {
        let para = NSMutableParagraphStyle()
        para.alignment = alignment
        para.lineBreakMode = .byWordWrapping
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: para
        ]
        (string as NSString).draw(in: rect, withAttributes: attrs)
    }

    private static func makePalette(for themeID: HushThemeID) -> Palette {
        switch themeID {
        case .nocturnalAtelier:
            return Palette(
                background: UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0),
                card: UIColor(red: 0.13, green: 0.15, blue: 0.18, alpha: 1.0),
                border: UIColor(red: 0.24, green: 0.27, blue: 0.31, alpha: 1.0),
                accentPrimary: UIColor(red: 0.90, green: 0.65, blue: 0.34, alpha: 1.0),
                accentSecondary: UIColor(red: 0.50, green: 0.72, blue: 0.80, alpha: 1.0),
                accentTertiary: UIColor(red: 0.48, green: 0.76, blue: 0.60, alpha: 1.0),
                textPrimary: UIColor(red: 0.94, green: 0.93, blue: 0.90, alpha: 1.0),
                textSecondary: UIColor(red: 0.72, green: 0.75, blue: 0.79, alpha: 1.0),
                textMuted: UIColor(red: 0.50, green: 0.54, blue: 0.59, alpha: 1.0)
            )
        case .dawnMist:
            return Palette(
                background: UIColor(red: 0.96, green: 0.94, blue: 0.91, alpha: 1.0),
                card: UIColor(red: 0.99, green: 0.98, blue: 0.96, alpha: 1.0),
                border: UIColor(red: 0.85, green: 0.82, blue: 0.77, alpha: 1.0),
                accentPrimary: UIColor(red: 0.76, green: 0.45, blue: 0.18, alpha: 1.0),
                accentSecondary: UIColor(red: 0.26, green: 0.48, blue: 0.56, alpha: 1.0),
                accentTertiary: UIColor(red: 0.32, green: 0.58, blue: 0.42, alpha: 1.0),
                textPrimary: UIColor(red: 0.16, green: 0.15, blue: 0.14, alpha: 1.0),
                textSecondary: UIColor(red: 0.38, green: 0.37, blue: 0.35, alpha: 1.0),
                textMuted: UIColor(red: 0.56, green: 0.54, blue: 0.51, alpha: 1.0)
            )
        case .tundralMoss:
            return Palette(
                background: UIColor(red: 0.07, green: 0.11, blue: 0.09, alpha: 1.0),
                card: UIColor(red: 0.11, green: 0.17, blue: 0.14, alpha: 1.0),
                border: UIColor(red: 0.20, green: 0.29, blue: 0.24, alpha: 1.0),
                accentPrimary: UIColor(red: 0.54, green: 0.84, blue: 0.62, alpha: 1.0),
                accentSecondary: UIColor(red: 0.55, green: 0.76, blue: 0.74, alpha: 1.0),
                accentTertiary: UIColor(red: 0.88, green: 0.74, blue: 0.42, alpha: 1.0),
                textPrimary: UIColor(red: 0.92, green: 0.95, blue: 0.93, alpha: 1.0),
                textSecondary: UIColor(red: 0.74, green: 0.82, blue: 0.77, alpha: 1.0),
                textMuted: UIColor(red: 0.54, green: 0.63, blue: 0.58, alpha: 1.0)
            )
        case .inkWash:
            return Palette(
                background: UIColor(red: 0.968, green: 0.962, blue: 0.945, alpha: 1.0),
                card: UIColor(red: 0.992, green: 0.990, blue: 0.985, alpha: 1.0),
                border: UIColor(red: 0.82, green: 0.81, blue: 0.78, alpha: 1.0),
                accentPrimary: UIColor(red: 0.72, green: 0.16, blue: 0.14, alpha: 1.0),
                accentSecondary: UIColor(red: 0.20, green: 0.22, blue: 0.24, alpha: 1.0),
                accentTertiary: UIColor(red: 0.36, green: 0.38, blue: 0.40, alpha: 1.0),
                textPrimary: UIColor(red: 0.10, green: 0.11, blue: 0.12, alpha: 1.0),
                textSecondary: UIColor(red: 0.28, green: 0.30, blue: 0.32, alpha: 1.0),
                textMuted: UIColor(red: 0.48, green: 0.50, blue: 0.52, alpha: 1.0)
            )
        }
    }
}
