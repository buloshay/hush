import SwiftUI

/// 【职责说明】：渲染年度回顾报告（Year in Review）仪式感背景光环、12 月份声量柱状图画布与随章节推进的程序化矢量纹理，支持 `accessibilityReduceMotion` 无动效平稳模式与四主题配色。
/// 【设计模式】：程序化仪式感画布组件（Ceremonial Vector Canvas）。
/// 【设计原则】：遵循单一职责原则(SRP)与四主题视觉自适应原则。
public struct YearInReviewCeremonialCanvas: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let chapterIndex: Int
    private let accentRatio: Double

    /// 【业务意图】：随年度回顾章节推进渲染呼应当前主题的极简声环纹路。
    /// 【边界条件】：在无动画或 `reduceMotion` 开启时不执行形变过渡。
    /// 【副作用】：纯矢量绘制。
    public init(chapterIndex: Int, accentRatio: Double = 0.65) {
        self.chapterIndex = chapterIndex
        self.accentRatio = accentRatio
    }

    public var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            let baseR = min(size.width, size.height) * 0.34

            for ring in 0..<4 {
                let factor = 1.0 + Double(ring) * 0.28 + (reduceMotion ? 0 : Double(chapterIndex % 3) * 0.04)
                let r = baseR * factor
                let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
                let color = ring.isMultiple(of: 2) ? theme.colors.accentAmber : theme.colors.accentMist
                context.stroke(
                    Path(ellipseIn: rect),
                    with: .color(color.opacity(max(0.06, 0.24 - Double(ring) * 0.05) * max(0.3, accentRatio))),
                    style: StrokeStyle(lineWidth: 1.4, dash: ring == 1 ? [6, 6] : [])
                )
            }
        }
        .accessibilityHidden(true)
    }
}

/// 【职责说明】：绘制年度 12 个月专注时长柱状节奏图及峰谷标注，供应用内年度回顾第二章沉浸式查看。
/// 【设计模式】：纯矢量柱状图组件（Monthly Bar Canvas）。
/// 【设计原则】：遵循单一职责原则(SRP)与零数据安全零线渲染原则。
public struct YearInReviewMonthlyBarsCard: View {
    @Environment(\.hushTheme) private var theme

    private let summaries: [MonthlyFocusSummary]
    private let peakMonth: Int
    private let isEnglish: Bool

    /// 【业务意图】：在年度回顾界面清晰渲染全年 1~12 月专注时长对比条。
    /// 【边界条件】：全零月度仍等分渲染安全低基线。
    /// 【副作用】：纯视图绘制。
    public init(summaries: [MonthlyFocusSummary], peakMonth: Int, isEnglish: Bool) {
        self.summaries = summaries
        self.peakMonth = peakMonth
        self.isEnglish = isEnglish
    }

    public var body: some View {
        let maxMinutes = max(30, summaries.map(\.focusMinutes).max() ?? 30)

        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack {
                Text(isEnglish ? "12-MONTH FOCUS CADENCE" : "全年十二月度专注节律")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                Spacer()
                Text(isEnglish ? "Peak M\(peakMonth)" : "高峰 \(peakMonth) 月")
                    .font(theme.typography.telemetryMono.weight(.bold))
                    .foregroundStyle(theme.colors.accentAmber)
            }

            HStack(alignment: .bottom, spacing: 6) {
                ForEach(summaries) { item in
                    let frac = min(1.0, max(0.04, Double(item.focusMinutes) / Double(maxMinutes)))
                    let isPeak = item.month == peakMonth && item.focusMinutes > 0
                    VStack(spacing: 4) {
                        Spacer(minLength: 0)
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(isPeak ? theme.colors.accentAmber : theme.colors.accentMist.opacity(0.65))
                            .frame(height: max(6, CGFloat(frac) * 112))
                        Text("\(item.month)")
                            .font(theme.typography.caption)
                            .foregroundStyle(isPeak ? theme.colors.accentAmber : theme.colors.textMuted)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 138)
            .padding(theme.spacing.sm)
            .acousticRecessedWell()
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            isEnglish
            ? "12-month focus cadence chart, peak month M\(peakMonth)"
            : "全年十二月度专注节律柱状图，高峰 \(peakMonth) 月"
        )
    }
}
