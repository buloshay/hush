import Foundation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// 【职责说明】：遵循夜幕声屿设计语言与四主题配色体系的纯 Core Graphics / `UIGraphicsPDFRenderer` 多页矢量 PDF 渲染器，零任何第三方库依赖。
/// 【设计模式】：建造者 / 模板绘制器（Handwritten Vector PDF Renderer）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题品牌对齐原则与跨 iOS / iPadOS / Mac Catalyst 高保真矢量输出原则。
@MainActor
public enum FocusReportPDFRenderer {
    /// 标准国际 A4 尺寸（pt）：595 × 842
    public static let a4Size = CGSize(width: 595.0, height: 842.0)

    /// 主题调色板转换为 Core Graphics 兼容的高对比排版色彩族
    private struct PDFPalette {
        let pageBackground: UIColor
        let cardSurface: UIColor
        let cardBorder: UIColor
        let accentPrimary: UIColor
        let accentSecondary: UIColor
        let accentTertiary: UIColor
        let textPrimary: UIColor
        let textSecondary: UIColor
        let textMuted: UIColor
    }

    /// 【业务意图】：将 `FocusReportData` 手写绘制为完整 3 页带矢量柱图、条形偏好分析、徽章图腾与品牌寄语的可搜索 PDF 二进制数据。
    /// 【边界条件】：严格生成 3 页；中文与英文正文全部以矢量文本字体绘制，支持原生文本选取、搜索与 `PDFDocument` 文本提取。
    /// 【副作用】：纯内存 Core Graphics 绘制，无磁盘 I/O。
    public static func renderPDFData(
        report: FocusReportData,
        themeID: HushThemeID = .nocturnalAtelier,
        language: HushAppLanguage = .zhHans
    ) -> Data {
        let palette = makePalette(for: themeID)
        let isEn = language.effectiveLanguage() == .en
        let pageBounds = CGRect(origin: .zero, size: a4Size)
        let renderer = UIGraphicsPDFRenderer(
            bounds: pageBounds,
            format: {
                let fmt = UIGraphicsPDFRendererFormat()
                fmt.documentInfo = [
                    kCGPDFContextTitle as String: report.period.displayTitle(isEnglish: isEn),
                    kCGPDFContextCreator as String: "Hush · Sonic Sanctuary",
                    kCGPDFContextAuthor as String: "Hush Atelier"
                ]
                return fmt
            }()
        )

        return renderer.pdfData { ctx in
            // 第 1 页：核心指标六宫格 + 手绘矢量专注趋势柱状图
            ctx.beginPage()
            drawPageBackground(in: ctx.cgContext, bounds: pageBounds, palette: palette)
            drawPageOne(ctx: ctx.cgContext, bounds: pageBounds, report: report, palette: palette, isEn: isEn)
            drawFooter(pageIndex: 1, totalPages: 3, bounds: pageBounds, palette: palette, isEn: isEn)

            // 第 2 页：声景偏好横向矢量条形图 + 声源占比 + 声浴/节奏/故事/课程/电台多维汇总
            ctx.beginPage()
            drawPageBackground(in: ctx.cgContext, bounds: pageBounds, palette: palette)
            drawPageTwo(ctx: ctx.cgContext, bounds: pageBounds, report: report, palette: palette, language: language, isEn: isEn)
            drawFooter(pageIndex: 2, totalPages: 3, bounds: pageBounds, palette: palette, isEn: isEn)

            // 第 3 页：成就徽章矢量陈列 + 全史里程碑 + 声屿寄语
            ctx.beginPage()
            drawPageBackground(in: ctx.cgContext, bounds: pageBounds, palette: palette)
            drawPageThree(ctx: ctx.cgContext, bounds: pageBounds, report: report, palette: palette, language: language, isEn: isEn)
            drawFooter(pageIndex: 3, totalPages: 3, bounds: pageBounds, palette: palette, isEn: isEn)
        }
    }

    // MARK: - 第 1 页：核心指标与矢量趋势图

    private static func drawPageOne(
        ctx: CGContext,
        bounds: CGRect,
        report: FocusReportData,
        palette: PDFPalette,
        isEn: Bool
    ) {
        let margin: CGFloat = 40
        let contentW = bounds.width - margin * 2
        var cursorY: CGFloat = 42

        // 顶部品牌眉标与报告主标题
        drawText(
            "HUSH · SONIC SANCTUARY ARCHIVE",
            in: CGRect(x: margin, y: cursorY, width: contentW, height: 18),
            font: .monospacedSystemFont(ofSize: 10, weight: .semibold),
            color: palette.accentSecondary,
            tracking: 1.8
        )
        cursorY += 20

        drawText(
            report.period.displayTitle(isEnglish: isEn),
            in: CGRect(x: margin, y: cursorY, width: contentW, height: 34),
            font: .systemFont(ofSize: 24, weight: .bold),
            color: palette.textPrimary
        )
        cursorY += 36

        let dateFmt = DateFormatter()
        dateFmt.dateFormat = "yyyy-MM-dd"
        let spanLine = isEn
            ? "Reporting Window: \(dateFmt.string(from: report.periodStartDate)) — \(dateFmt.string(from: report.periodEndDate))"
            : "统计覆盖区间：\(dateFmt.string(from: report.periodStartDate)) 至 \(dateFmt.string(from: report.periodEndDate))"
        drawText(
            spanLine,
            in: CGRect(x: margin, y: cursorY, width: contentW, height: 18),
            font: .systemFont(ofSize: 11, weight: .regular),
            color: palette.textMuted
        )
        cursorY += 26

        // 核心 6 宫格指标卡片
        let ov = report.periodOverview
        let metrics: [(title: String, value: String, detail: String, color: UIColor)] = [
            (
                isEn ? "Focus Duration" : "本周期专注时长",
                formatMinutesOrHours(seconds: ov.totalFocusSeconds, isEn: isEn),
                isEn ? "\(ov.completedFocusCount) completed · \(ov.focusCompletionRatePercent)% rate" : "完成 \(ov.completedFocusCount) 次 · 完成率 \(ov.focusCompletionRatePercent)%",
                palette.accentPrimary
            ),
            (
                isEn ? "Focus Streak" : "连续专注天数",
                isEn ? "\(ov.currentStreakDays) days" : "\(ov.currentStreakDays) 天",
                isEn ? "Best streak: \(report.allTimeOverview.longestStreakDays) days" : "历史最长连胜：\(report.allTimeOverview.longestStreakDays) 天",
                palette.accentPrimary
            ),
            (
                isEn ? "Sleep Sanctuary" : "安眠伴随定时",
                formatMinutesOrHours(seconds: ov.totalSleepSeconds, isEn: isEn),
                isEn ? "\(ov.completedSleepCount) restful nights" : "顺利伴眠淡出 \(ov.completedSleepCount) 次",
                palette.accentSecondary
            ),
            (
                isEn ? "Breathwork Rituals" : "呼吸引导训练",
                "\(ov.totalBreathingCycles) " + (isEn ? "cycles" : "轮"),
                isEn ? "\(ov.completedBreathingCount) sessions · \(ov.totalBreathingSeconds / 60)m" : "完成 \(ov.completedBreathingCount) 次 · 约 \(ov.totalBreathingSeconds / 60) 分钟",
                palette.accentTertiary
            ),
            (
                isEn ? "Sound Bath & Tuning" : "声浴与调音疗愈",
                "\(ov.completedSoundBathCount) " + (isEn ? "sessions" : "次"),
                isEn ? "\(max(0, ov.totalSoundBathSeconds / 60)) mins resonance" : "累计声浴 \(max(0, ov.totalSoundBathSeconds / 60)) 分钟",
                palette.accentSecondary
            ),
            (
                isEn ? "Rhythm Precision" : "节奏跟练精度",
                ov.completedRhythmCount > 0 ? "\(ov.averageRhythmAccuracy)%" : "—",
                isEn ? "\(ov.completedRhythmCount) sight-reading drills" : "完成 \(ov.completedRhythmCount) 轮节奏评分",
                palette.accentPrimary
            )
        ]

        let cols = 2
        let gap: CGFloat = 12
        let cardW = (contentW - gap) / CGFloat(cols)
        let cardH: CGFloat = 86

        for (idx, item) in metrics.enumerated() {
            let row = idx / cols
            let col = idx % cols
            let rect = CGRect(
                x: margin + CGFloat(col) * (cardW + gap),
                y: cursorY + CGFloat(row) * (cardH + gap),
                width: cardW,
                height: cardH
            )
            drawCard(ctx: ctx, rect: rect, palette: palette, highlightBorder: col == 0 && row == 0)

            drawText(
                item.title,
                in: CGRect(x: rect.minX + 14, y: rect.minY + 12, width: cardW - 28, height: 16),
                font: .systemFont(ofSize: 10.5, weight: .medium),
                color: palette.textSecondary
            )
            drawText(
                item.value,
                in: CGRect(x: rect.minX + 14, y: rect.minY + 32, width: cardW - 28, height: 28),
                font: .monospacedDigitSystemFont(ofSize: 22, weight: .bold),
                color: item.color
            )
            drawText(
                item.detail,
                in: CGRect(x: rect.minX + 14, y: rect.minY + 62, width: cardW - 28, height: 16),
                font: .systemFont(ofSize: 9.5, weight: .regular),
                color: palette.textMuted
            )
        }
        cursorY += CGFloat(3) * cardH + CGFloat(2) * gap + 22

        // 手绘矢量柱状专注趋势图
        let chartRect = CGRect(x: margin, y: cursorY, width: contentW, height: 340)
        drawCard(ctx: ctx, rect: chartRect, palette: palette)
        drawText(
            isEn ? "DAILY FOCUS TREND (MINUTES PER DAY)" : "每日专注时长走势图（分钟 / 日）",
            in: CGRect(x: chartRect.minX + 16, y: chartRect.minY + 14, width: contentW - 32, height: 18),
            font: .systemFont(ofSize: 11, weight: .semibold),
            color: palette.accentSecondary
        )

        let plotArea = CGRect(
            x: chartRect.minX + 46,
            y: chartRect.minY + 46,
            width: chartRect.width - 66,
            height: chartRect.height - 84
        )
        let points = report.trendPoints
        let maxMinutes = max(30.0, points.map(\.focusMinutes).max() ?? 30.0)

        // 背景水平刻度网线
        ctx.saveGState()
        for step in 0...3 {
            let ratio = CGFloat(step) / 3.0
            let y = plotArea.maxY - ratio * plotArea.height
            ctx.setStrokeColor(palette.cardBorder.cgColor)
            ctx.setLineWidth(step == 0 ? 1.2 : 0.6)
            ctx.move(to: CGPoint(x: plotArea.minX, y: y))
            ctx.addLine(to: CGPoint(x: plotArea.maxX, y: y))
            ctx.strokePath()

            let tickValue = Int((maxMinutes * Double(ratio)).rounded())
            drawText(
                "\(tickValue)m",
                in: CGRect(x: chartRect.minX + 10, y: y - 7, width: 32, height: 14),
                font: .monospacedDigitSystemFont(ofSize: 8.5, weight: .regular),
                color: palette.textMuted,
                alignment: .right
            )
        }

        if !points.isEmpty {
            let count = points.count
            let slotW = plotArea.width / CGFloat(count)
            let barW = min(22.0, max(3.5, slotW * 0.56))
            let labelEvery = count > 14 ? 5 : 1

            for (idx, pt) in points.enumerated() {
                let frac = min(1.0, max(0.0, pt.focusMinutes / maxMinutes))
                let barH = max(pt.focusMinutes > 0.1 ? 4.0 : 1.5, CGFloat(frac) * plotArea.height)
                let bx = plotArea.minX + CGFloat(idx) * slotW + (slotW - barW) * 0.5
                let by = plotArea.maxY - barH
                let barRect = CGRect(x: bx, y: by, width: barW, height: barH)

                let fillColor = pt.isToday
                    ? palette.accentPrimary
                    : (pt.focusMinutes > 0 ? palette.accentSecondary : palette.cardBorder)
                ctx.setFillColor(fillColor.cgColor)
                let path = UIBezierPath(roundedRect: barRect, cornerRadius: min(3.0, barW * 0.4))
                ctx.addPath(path.cgPath)
                ctx.fillPath()

                if idx % labelEvery == 0 || idx == count - 1 {
                    drawText(
                        pt.shortLabel,
                        in: CGRect(x: bx - 12, y: plotArea.maxY + 6, width: barW + 24, height: 14),
                        font: .systemFont(ofSize: 8, weight: pt.isToday ? .bold : .regular),
                        color: pt.isToday ? palette.accentPrimary : palette.textMuted,
                        alignment: .center
                    )
                }
            }
        }
        ctx.restoreGState()
    }

    // MARK: - 第 2 页：声景偏好条形图 & 多模块修习汇总

    private static func drawPageTwo(
        ctx: CGContext,
        bounds: CGRect,
        report: FocusReportData,
        palette: PDFPalette,
        language: HushAppLanguage,
        isEn: Bool
    ) {
        let margin: CGFloat = 40
        let contentW = bounds.width - margin * 2
        var cursorY: CGFloat = 42

        drawText(
            isEn ? "ACOUSTIC PREFERENCES & MODALITY BREAKDOWN" : "声景配方偏好与多维修习档案",
            in: CGRect(x: margin, y: cursorY, width: contentW, height: 22),
            font: .systemFont(ofSize: 18, weight: .bold),
            color: palette.textPrimary
        )
        cursorY += 32

        // Top Soundscapes 矢量进度条卡片
        let topCard = CGRect(x: margin, y: cursorY, width: contentW, height: 232)
        drawCard(ctx: ctx, rect: topCard, palette: palette)
        drawText(
            isEn ? "MOST VISITED SOUNDSCAPES" : "高频使用声景排行榜 TOP 5",
            in: CGRect(x: topCard.minX + 16, y: topCard.minY + 14, width: contentW - 32, height: 16),
            font: .systemFont(ofSize: 10.5, weight: .semibold),
            color: palette.accentSecondary
        )

        if report.insights.topSoundscapes.isEmpty {
            drawText(
                isEn ? "Complete a focus or sound bath session to see your signature soundscape mix." : "完成任意一次专注或声浴流程后，此处将呈现你的专属声景排行统计。",
                in: CGRect(x: topCard.minX + 16, y: topCard.minY + 54, width: contentW - 32, height: 40),
                font: .systemFont(ofSize: 11, weight: .regular),
                color: palette.textMuted
            )
        } else {
            let maxSec = max(60, report.insights.topSoundscapes.map(\.totalSeconds).max() ?? 60)
            for (idx, item) in report.insights.topSoundscapes.prefix(5).enumerated() {
                let rowY = topCard.minY + 46 + CGFloat(idx) * 35
                drawText(
                    "\(idx + 1). \(item.soundscapeName)",
                    in: CGRect(x: topCard.minX + 16, y: rowY, width: 220, height: 16),
                    font: .systemFont(ofSize: 11, weight: .semibold),
                    color: palette.textPrimary
                )
                drawText(
                    isEn ? "\(item.sessionCount)x · \(item.totalSeconds / 60)m" : "\(item.sessionCount) 次 · \(max(1, item.totalSeconds / 60)) 分钟",
                    in: CGRect(x: topCard.maxX - 150, y: rowY, width: 134, height: 16),
                    font: .monospacedDigitSystemFont(ofSize: 10, weight: .regular),
                    color: palette.textMuted,
                    alignment: .right
                )
                let trackRect = CGRect(x: topCard.minX + 16, y: rowY + 19, width: contentW - 32, height: 6)
                ctx.setFillColor(palette.cardBorder.cgColor)
                ctx.addPath(UIBezierPath(roundedRect: trackRect, cornerRadius: 3).cgPath)
                ctx.fillPath()

                let ratio = CGFloat(min(1.0, max(0.08, Double(item.totalSeconds) / Double(maxSec))))
                let fillRect = CGRect(x: trackRect.minX, y: trackRect.minY, width: trackRect.width * ratio, height: 6)
                ctx.setFillColor((idx == 0 ? palette.accentPrimary : palette.accentSecondary).cgColor)
                ctx.addPath(UIBezierPath(roundedRect: fillRect, cornerRadius: 3).cgPath)
                ctx.fillPath()
            }
        }
        cursorY += 248

        // 多模块沉浸与电台汇总卡片
        let modCard = CGRect(x: margin, y: cursorY, width: contentW, height: 228)
        drawCard(ctx: ctx, rect: modCard, palette: palette)
        drawText(
            isEn ? "WELLNESS, CONTENT & DAILY RADIO SUMMARY" : "内容探索、电台收听与课程打卡汇总",
            in: CGRect(x: modCard.minX + 16, y: modCard.minY + 14, width: contentW - 32, height: 16),
            font: .systemFont(ofSize: 10.5, weight: .semibold),
            color: palette.accentSecondary
        )

        let summaryLines: [(label: String, value: String)] = [
            (isEn ? "Stories & Body Scans Completed" : "已完整阅读/跟听故事与放松脚本", "\(report.completedStoriesCount) " + (isEn ? "works" : "部作品")),
            (isEn ? "Healing Program Check-ins" : "多日疗愈计划累计打卡天数", "\(report.completedProgramsDaysCount) " + (isEn ? "days (\(report.completedProgramsCount) graduated)" : "日（已结业 \(report.completedProgramsCount) 门课程）")),
            (isEn ? "Sound Bath & Tuning Total" : "声浴与调音疗愈总场次/时长", "\(report.allTimeOverview.completedSoundBathCount) " + (isEn ? "sessions · \(report.allTimeOverview.totalSoundBathSeconds / 60)m" : "场 · \(report.allTimeOverview.totalSoundBathSeconds / 60) 分钟")),
            (isEn ? "Rhythm Training Drills" : "节拍与读谱节奏跟练记录", "\(report.allTimeOverview.completedRhythmCount) " + (isEn ? "drills · Avg \(report.allTimeOverview.averageRhythmAccuracy)%" : "轮 · 平均精准度 \(report.allTimeOverview.averageRhythmAccuracy)%")),
            (isEn ? "Weekly Radio Top Station" : "每日混音电台本周最爱", report.weeklyRadioFavorites.first.map { "\($0.title(isEnglish: isEn)) (\($0.totalMinutes)m)" } ?? (isEn ? "No station logs yet" : "暂未产生本周收听榜单"))
        ]

        for (idx, line) in summaryLines.enumerated() {
            let y = modCard.minY + 46 + CGFloat(idx) * 34
            drawText(
                line.label,
                in: CGRect(x: modCard.minX + 16, y: y, width: contentW * 0.56, height: 18),
                font: .systemFont(ofSize: 10.5, weight: .medium),
                color: palette.textSecondary
            )
            drawText(
                line.value,
                in: CGRect(x: modCard.maxX - 220, y: y, width: 204, height: 18),
                font: .monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold),
                color: palette.accentPrimary,
                alignment: .right
            )
        }
        cursorY += 244

        // 活跃声层比重分布小条
        let layerCard = CGRect(x: margin, y: cursorY, width: contentW, height: 224)
        drawCard(ctx: ctx, rect: layerCard, palette: palette)
        drawText(
            isEn ? "TOP PROCEDURAL LAYERS DISTRIBUTION" : "最常用程序化声源成分占比",
            in: CGRect(x: layerCard.minX + 16, y: layerCard.minY + 14, width: contentW - 32, height: 16),
            font: .systemFont(ofSize: 10.5, weight: .semibold),
            color: palette.accentSecondary
        )
        for (idx, stat) in report.insights.layerStats.prefix(5).enumerated() {
            let y = layerCard.minY + 46 + CGFloat(idx) * 32
            let pct = Int((stat.shareRatio * 100.0).rounded())
            drawText(
                HushBilingualContentCatalog.soundDisplayName(for: stat.kind, language: language),
                in: CGRect(x: layerCard.minX + 16, y: y, width: 200, height: 16),
                font: .systemFont(ofSize: 11, weight: .semibold),
                color: palette.textPrimary
            )
            drawText(
                "\(pct)% (\(stat.usageCount)x)",
                in: CGRect(x: layerCard.maxX - 110, y: y, width: 94, height: 16),
                font: .monospacedDigitSystemFont(ofSize: 10, weight: .medium),
                color: palette.textMuted,
                alignment: .right
            )
        }
    }

    // MARK: - 第 3 页：成就勋章陈列 & 品牌寄语

    private static func drawPageThree(
        ctx: CGContext,
        bounds: CGRect,
        report: FocusReportData,
        palette: PDFPalette,
        language: HushAppLanguage,
        isEn: Bool
    ) {
        let margin: CGFloat = 40
        let contentW = bounds.width - margin * 2
        var cursorY: CGFloat = 42

        drawText(
            isEn ? "ACHIEVEMENT VAULT & SANCTUARY REFLECTION" : "声屿成就印记收藏与阶段回响",
            in: CGRect(x: margin, y: cursorY, width: contentW, height: 22),
            font: .systemFont(ofSize: 18, weight: .bold),
            color: palette.textPrimary
        )
        cursorY += 30

        let unlocked = report.unlockedAchievements.count
        let total = report.totalAchievementsCount
        drawText(
            isEn
                ? "Unlocked \(unlocked) of \(total) acoustic sanctuary badges"
                : "累计点亮成就印记 \(unlocked) / \(total) 枚",
            in: CGRect(x: margin, y: cursorY, width: contentW, height: 18),
            font: .systemFont(ofSize: 11, weight: .semibold),
            color: palette.accentPrimary
        )
        cursorY += 28

        let cols = 3
        let gap: CGFloat = 10
        let cellW = (contentW - gap * 2) / CGFloat(cols)
        let cellH: CGFloat = 88

        let showcase = Array(report.unlockedAchievements.prefix(12))
        if showcase.isEmpty {
            let emptyCard = CGRect(x: margin, y: cursorY, width: contentW, height: 110)
            drawCard(ctx: ctx, rect: emptyCard, palette: palette)
            drawText(
                isEn ? "Your first completed session will illuminate your inaugural bronze seal here." : "当你完成第一次专注、呼吸、故事或声浴练习后，每一枚点亮的青铜与黑曜石徽章都将铭刻在此。",
                in: CGRect(x: emptyCard.minX + 18, y: emptyCard.minY + 38, width: contentW - 36, height: 40),
                font: .systemFont(ofSize: 11, weight: .regular),
                color: palette.textSecondary
            )
            cursorY += 130
        } else {
            for (idx, def) in showcase.enumerated() {
                let r = idx / cols
                let c = idx % cols
                let rect = CGRect(
                    x: margin + CGFloat(c) * (cellW + gap),
                    y: cursorY + CGFloat(r) * (cellH + gap),
                    width: cellW,
                    height: cellH
                )
                drawCard(ctx: ctx, rect: rect, palette: palette)

                // 绘制小矢量成就徽章圆环
                let ringCenter = CGPoint(x: rect.minX + 22, y: rect.minY + 24)
                let ringColor: UIColor = {
                    switch def.tier {
                    case .bronze, .gold: return palette.accentPrimary
                    case .silver, .obsidian: return palette.accentSecondary
                    }
                }()
                ctx.setStrokeColor(ringColor.cgColor)
                ctx.setLineWidth(2.2)
                ctx.strokeEllipse(in: CGRect(x: ringCenter.x - 10, y: ringCenter.y - 10, width: 20, height: 20))

                let badgeTitle = HushBilingualContentCatalog.achievementTitle(def, language: language)
                drawText(
                    badgeTitle,
                    in: CGRect(x: rect.minX + 38, y: rect.minY + 15, width: cellW - 46, height: 20),
                    font: .systemFont(ofSize: 10.5, weight: .bold),
                    color: palette.textPrimary
                )
                drawText(
                    HushBilingualContentCatalog.achievementTierTitle(def.tier, language: language),
                    in: CGRect(x: rect.minX + 12, y: rect.minY + 42, width: cellW - 24, height: 14),
                    font: .systemFont(ofSize: 9, weight: .semibold),
                    color: ringColor
                )
                drawText(
                    HushBilingualContentCatalog.achievementSubtitle(def, language: language),
                    in: CGRect(x: rect.minX + 12, y: rect.minY + 58, width: cellW - 24, height: 24),
                    font: .systemFont(ofSize: 8.5, weight: .regular),
                    color: palette.textMuted
                )
            }
            let rowCount = (showcase.count + cols - 1) / cols
            cursorY += CGFloat(rowCount) * cellH + CGFloat(max(0, rowCount - 1)) * gap + 18
        }

        // Focus Score + 成长等级 + 周报洞察摘要卡（打通 Step 21 个人成长体系）
        if let score = report.focusScore, let growth = report.growthSnapshot {
            let growthRect = CGRect(x: margin, y: min(cursorY, 515), width: contentW, height: 112)
            drawCard(ctx: ctx, rect: growthRect, palette: palette)

            let rankTitle = growth.currentTier.title(isEnglish: isEn)
            drawText(
                isEn
                    ? "FOCUS SCORE & SANCTUARY RANK · Lv.\(growth.currentTier.level) \(rankTitle)"
                    : "专注综合评分与成长段位 · Lv.\(growth.currentTier.level)「\(rankTitle)」",
                in: CGRect(x: growthRect.minX + 16, y: growthRect.minY + 12, width: contentW - 32, height: 16),
                font: .systemFont(ofSize: 10, weight: .bold),
                color: palette.accentSecondary,
                tracking: 0.8
            )

            drawText(
                "\(score.overallScore)/100",
                in: CGRect(x: growthRect.minX + 16, y: growthRect.minY + 34, width: 110, height: 32),
                font: .monospacedDigitSystemFont(ofSize: 24, weight: .bold),
                color: palette.accentPrimary
            )
            drawText(
                score.grade.displayTitle(isEnglish: isEn) + " · \(growth.totalXP) XP",
                in: CGRect(x: growthRect.minX + 16, y: growthRect.minY + 68, width: 160, height: 16),
                font: .systemFont(ofSize: 9.5, weight: .semibold),
                color: palette.textMuted
            )

            let insightEngine = PersonalWeeklyInsightEngine.generate(
                sessions: [],
                isEnglish: isEn,
                referenceDate: report.generatedAt
            )
            let headlineText: String
            let suggestionText: String
            if let existing = report.weeklyInsight, !isEn {
                headlineText = existing.headline
                suggestionText = existing.growthSuggestions.first ?? existing.trendInterpretation
            } else if isEn {
                headlineText = "\(score.grade.displayTitle(isEnglish: true)) — \(score.totalFocusMinutes)m logged (\(score.completionRatePercent)% completion)"
                suggestionText = insightEngine.growthSuggestions.first ?? insightEngine.trendInterpretation
            } else {
                headlineText = "\(score.grade.displayTitle(isEnglish: false)) · \(score.totalFocusMinutes) 分钟（完成度 \(score.completionRatePercent)%）"
                suggestionText = insightEngine.growthSuggestions.first ?? insightEngine.trendInterpretation
            }
            drawText(
                headlineText,
                in: CGRect(x: growthRect.minX + 150, y: growthRect.minY + 36, width: contentW - 168, height: 22),
                font: .systemFont(ofSize: 10.5, weight: .bold),
                color: palette.textPrimary
            )
            drawText(
                suggestionText,
                in: CGRect(x: growthRect.minX + 150, y: growthRect.minY + 60, width: contentW - 168, height: 42),
                font: .systemFont(ofSize: 9.5, weight: .regular),
                color: palette.textSecondary
            )
            cursorY = growthRect.maxY + 14
        }

        // 底部品牌原创结语卡
        let noteRect = CGRect(x: margin, y: max(cursorY, 646), width: contentW, height: 108)
        drawCard(ctx: ctx, rect: noteRect, palette: palette, highlightBorder: true)
        drawText(
            isEn ? "FROM THE SONIC ATELIER" : "声屿手记 · 致安静前行的你",
            in: CGRect(x: noteRect.minX + 18, y: noteRect.minY + 14, width: contentW - 36, height: 16),
            font: .systemFont(ofSize: 10, weight: .bold),
            color: palette.accentPrimary,
            tracking: 1.4
        )
        drawText(
            isEn
                ? "Attention is not forced through noise; it deepens when the room around you feels unhurried. Keep honoring small boundaries of rain, breath, and overtones — the quiet island grows one deliberate hour at a time."
                : "真正持久的专注从来不是在喧嚣里硬撑出来的，而是为自己砌好一道有雨水、微风与泛音护持的安全边界。每一段不被打扰的时间胶囊，都在替未来的你留住清醒与笃定。",
            in: CGRect(x: noteRect.minX + 18, y: noteRect.minY + 38, width: contentW - 36, height: 60),
            font: .systemFont(ofSize: 10.5, weight: .regular),
            color: palette.textSecondary
        )
    }

    // MARK: - 矢量辅件 & 调色板

    private static func drawPageBackground(in ctx: CGContext, bounds: CGRect, palette: PDFPalette) {
        ctx.setFillColor(palette.pageBackground.cgColor)
        ctx.fill(bounds)
    }

    private static func drawCard(ctx: CGContext, rect: CGRect, palette: PDFPalette, highlightBorder: Bool = false) {
        ctx.saveGState()
        let path = UIBezierPath(roundedRect: rect, cornerRadius: 12)
        ctx.setFillColor(palette.cardSurface.cgColor)
        ctx.addPath(path.cgPath)
        ctx.fillPath()

        ctx.setStrokeColor((highlightBorder ? palette.accentPrimary : palette.cardBorder).cgColor)
        ctx.setLineWidth(highlightBorder ? 1.2 : 0.8)
        ctx.addPath(path.cgPath)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private static func drawFooter(pageIndex: Int, totalPages: Int, bounds: CGRect, palette: PDFPalette, isEn: Bool) {
        let footer = isEn
            ? "Hush · Sonic Sanctuary Report  |  Page \(pageIndex) / \(totalPages)"
            : "Hush · 声屿专注报告  |  第 \(pageIndex) 页 / 共 \(totalPages) 页"
        drawText(
            footer,
            in: CGRect(x: 40, y: bounds.height - 32, width: bounds.width - 80, height: 16),
            font: .monospacedSystemFont(ofSize: 9, weight: .regular),
            color: palette.textMuted,
            alignment: .center
        )
    }

    private static func drawText(
        _ string: String,
        in rect: CGRect,
        font: UIFont,
        color: UIColor,
        alignment: NSTextAlignment = .left,
        tracking: CGFloat = 0
    ) {
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        style.lineBreakMode = .byWordWrapping
        style.lineSpacing = 3
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: style,
            .kern: tracking
        ]
        NSAttributedString(string: string, attributes: attrs).draw(in: rect)
    }

    private static func formatMinutesOrHours(seconds: Int, isEn: Bool) -> String {
        let mins = max(0, seconds) / 60
        if mins >= 60 {
            let h = mins / 60
            let rem = mins % 60
            return isEn ? "\(h)h \(rem)m" : "\(h)小时 \(rem)分"
        }
        return isEn ? "\(mins) mins" : "\(mins) 分钟"
    }

    private static func makePalette(for themeID: HushThemeID) -> PDFPalette {
        switch themeID {
        case .nocturnalAtelier:
            return PDFPalette(
                pageBackground: UIColor(red: 0.075, green: 0.082, blue: 0.098, alpha: 1.0),
                cardSurface: UIColor(red: 0.115, green: 0.125, blue: 0.148, alpha: 1.0),
                cardBorder: UIColor(red: 0.22, green: 0.24, blue: 0.28, alpha: 1.0),
                accentPrimary: UIColor(red: 0.92, green: 0.67, blue: 0.34, alpha: 1.0),
                accentSecondary: UIColor(red: 0.52, green: 0.72, blue: 0.85, alpha: 1.0),
                accentTertiary: UIColor(red: 0.48, green: 0.78, blue: 0.60, alpha: 1.0),
                textPrimary: UIColor(red: 0.94, green: 0.94, blue: 0.96, alpha: 1.0),
                textSecondary: UIColor(red: 0.76, green: 0.78, blue: 0.82, alpha: 1.0),
                textMuted: UIColor(red: 0.56, green: 0.58, blue: 0.64, alpha: 1.0)
            )
        case .dawnMist:
            return PDFPalette(
                pageBackground: UIColor(red: 0.965, green: 0.955, blue: 0.935, alpha: 1.0),
                cardSurface: UIColor(red: 0.99, green: 0.985, blue: 0.975, alpha: 1.0),
                cardBorder: UIColor(red: 0.85, green: 0.82, blue: 0.78, alpha: 1.0),
                accentPrimary: UIColor(red: 0.74, green: 0.42, blue: 0.20, alpha: 1.0),
                accentSecondary: UIColor(red: 0.28, green: 0.52, blue: 0.62, alpha: 1.0),
                accentTertiary: UIColor(red: 0.30, green: 0.56, blue: 0.42, alpha: 1.0),
                textPrimary: UIColor(red: 0.16, green: 0.15, blue: 0.14, alpha: 1.0),
                textSecondary: UIColor(red: 0.34, green: 0.32, blue: 0.30, alpha: 1.0),
                textMuted: UIColor(red: 0.52, green: 0.49, blue: 0.46, alpha: 1.0)
            )
        case .tundralMoss:
            return PDFPalette(
                pageBackground: UIColor(red: 0.065, green: 0.105, blue: 0.088, alpha: 1.0),
                cardSurface: UIColor(red: 0.095, green: 0.148, blue: 0.124, alpha: 1.0),
                cardBorder: UIColor(red: 0.19, green: 0.28, blue: 0.23, alpha: 1.0),
                accentPrimary: UIColor(red: 0.45, green: 0.84, blue: 0.62, alpha: 1.0),
                accentSecondary: UIColor(red: 0.56, green: 0.78, blue: 0.76, alpha: 1.0),
                accentTertiary: UIColor(red: 0.88, green: 0.74, blue: 0.42, alpha: 1.0),
                textPrimary: UIColor(red: 0.92, green: 0.95, blue: 0.93, alpha: 1.0),
                textSecondary: UIColor(red: 0.74, green: 0.82, blue: 0.77, alpha: 1.0),
                textMuted: UIColor(red: 0.54, green: 0.63, blue: 0.58, alpha: 1.0)
            )
        case .inkWash:
            return PDFPalette(
                pageBackground: UIColor(red: 0.968, green: 0.962, blue: 0.945, alpha: 1.0),
                cardSurface: UIColor(red: 0.992, green: 0.990, blue: 0.985, alpha: 1.0),
                cardBorder: UIColor(red: 0.82, green: 0.81, blue: 0.78, alpha: 1.0),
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

/// 【职责说明】：遵循 SwiftUI `FileDocument` 契约的标准 `.pdf` 导出文档包装器，适配原生文件存储面板与 Mac `NSSavePanel`。
/// 【设计模式】：文件导出文档适配器（FileDocument Adapter）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct HushPDFReportDocument: FileDocument, Sendable {
    public static var readableContentTypes: [UTType] { [.pdf] }

    public let pdfData: Data

    public init(pdfData: Data) {
        self.pdfData = pdfData
    }

    public init(configuration: ReadConfiguration) throws {
        self.pdfData = configuration.file.regularFileContents ?? Data()
    }

    public func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: pdfData)
    }
}

/// 【职责说明】：基于原生 `UIPrintInteractionController` 的跨平台（iOS / iPadOS / Mac Catalyst）PDF 打印门面。
/// 【设计模式】：系统能力适配器（Print Adapter）。
/// 【设计原则】：遵循单一职责原则(SRP)。
@MainActor
public enum HushPDFPrintService {
    public static func printPDF(data: Data, jobName: String) {
        guard UIPrintInteractionController.canPrint(data) else { return }
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = jobName
        controller.printInfo = info
        controller.printingItem = data
        controller.present(animated: true, completionHandler: nil)
    }
}
