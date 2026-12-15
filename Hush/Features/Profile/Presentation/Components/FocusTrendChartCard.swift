import SwiftUI

/// 【职责说明】：完全基于 SwiftUI `Canvas` 自绘的专注时长趋势图表卡片（近 7 天发光柱状图 / 近 30 天暖琥珀面积折线图，带入场动画）。
/// 【设计模式】：程序化自绘图表组件（Custom Canvas Chart）。
/// 【设计原则】：遵循单一职责原则(SRP)与零第三方图表库依赖原则。
public struct FocusTrendChartCard: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let points: [DailyFocusPoint]
    private let selectedRange: TrendTimeRange
    private let onSelectRange: (TrendTimeRange) -> Void

    @State private var revealProgress: Double = 0.0

    /// 【业务意图】：构建近 7 天 / 近 30 天专注趋势自绘图表卡。
    /// 【边界条件】：全部日期零数据时绘制温和参考基准线与友好的零记录提示。
    /// 【副作用】：首次出现与切换时间范围时触发平滑升起入场动画。
    public init(
        points: [DailyFocusPoint],
        selectedRange: TrendTimeRange,
        onSelectRange: @escaping (TrendTimeRange) -> Void
    ) {
        self.points = points
        self.selectedRange = selectedRange
        self.onSelectRange = onSelectRange
    }

    public var body: some View {
        let totalMinutes = Int(points.reduce(0.0) { $0 + $1.focusMinutes }.rounded())
        let maxMinutes = max(10.0, points.map(\.focusMinutes).max() ?? 0.0)

        VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("专注趋势")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text("\(selectedRange.title)累计 \(totalMinutes) 分钟")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.accentAmber)
                }

                Spacer()

                rangeSwitcher
            }

            ZStack(alignment: .bottom) {
                Canvas(rendersAsynchronously: true) { context, size in
                    drawGridLines(context: &context, size: size, maxMinutes: maxMinutes)
                    if selectedRange == .sevenDays {
                        drawSevenDayBars(context: &context, size: size, maxMinutes: maxMinutes)
                    } else {
                        drawThirtyDayArea(context: &context, size: size, maxMinutes: maxMinutes)
                    }
                }
                .frame(height: layoutMetrics.trendChartHeight)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("专注趋势图表，\(selectedRange.title)累计 \(totalMinutes) 分钟")

                if totalMinutes == 0 {
                    HStack(spacing: 6) {
                        Image(systemName: "chart.bar.xaxis")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(theme.colors.accentAmber)
                        Text("该区间暂无专注记录，完成一次专注即可点亮曲线")
                            .font(theme.typography.caption)
                            .foregroundStyle(theme.colors.textSecondary)
                            .lineLimit(2)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .acousticRecessedWell()
                    .padding(.bottom, 28)
                }
            }

            xAxisLabels
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
        .onAppear {
            triggerRevealAnimation()
        }
        .onChange(of: selectedRange) { _, _ in
            triggerRevealAnimation()
        }
    }

    /// 【业务意图】：渲染 7 天 / 30 天紧凑胶囊切换开关。
    /// 【边界条件】：无外部状态修改。
    /// 【副作用】：回调外部筛选动作。
    private var rangeSwitcher: some View {
        HStack(spacing: 3) {
            ForEach(TrendTimeRange.allCases) { range in
                let isSelected = range == selectedRange
                Button {
                    onSelectRange(range)
                } label: {
                    Text(range.title)
                        .font(theme.typography.caption)
                        .fontWeight(isSelected ? .semibold : .regular)
                        .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background {
                            if isSelected {
                                Capsule(style: .continuous)
                                    .fill(theme.colors.accentAmber)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
        .padding(3)
        .acousticRecessedWell()
    }

    /// 【业务意图】：展示与图表对齐的日期刻度标签（7 天全显，30 天稀疏展示起止与中段日期）。
    /// 【边界条件】：空数据集安全返回空视图。
    /// 【副作用】：纯视图拼装。
    @ViewBuilder
    private var xAxisLabels: some View {
        if !points.isEmpty {
            if selectedRange == .sevenDays {
                HStack(spacing: 0) {
                    ForEach(points) { point in
                        Text(point.shortLabel)
                            .font(.system(size: 10, weight: point.isToday ? .bold : .regular, design: .monospaced))
                            .foregroundStyle(point.isToday ? theme.colors.accentAmber : theme.colors.textMuted)
                            .frame(maxWidth: .infinity)
                    }
                }
            } else {
                let firstLabel = points.first?.shortLabel ?? ""
                let midLabel = points.count > 15 ? points[points.count / 2].shortLabel : ""
                let lastLabel = points.last?.shortLabel ?? "今"
                HStack {
                    Text(firstLabel)
                    Spacer()
                    Text(midLabel)
                    Spacer()
                    Text(lastLabel)
                        .foregroundStyle(theme.colors.accentAmber)
                }
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(theme.colors.textMuted)
            }
        }
    }

    /// 【业务意图】：触发平滑柱形升起与曲线描边入场动画。
    /// 【边界条件】：使用 `withAnimation(.spring(...))` 柔和收敛。
    /// 【副作用】：更新 `revealProgress`。
    private func triggerRevealAnimation() {
        if reduceMotion {
            revealProgress = 1.0
        } else {
            revealProgress = 0.0
            withAnimation(.spring(response: 0.58, dampingFraction: 0.84)) {
                revealProgress = 1.0
            }
        }
    }

    /// 【业务意图】：绘制三条极细虚线水平参考网格及右侧分钟刻度标识。
    /// 【边界条件】：固定留出上下边距防止顶帽裁剪。
    /// 【副作用】：向 `GraphicsContext` 写入参考线。
    private func drawGridLines(context: inout GraphicsContext, size: CGSize, maxMinutes: Double) {
        let topPad: CGFloat = 14
        let bottomPad: CGFloat = 10
        let plotHeight = max(1.0, size.height - topPad - bottomPad)

        for step in 0...2 {
            let ratio = CGFloat(step) / 2.0
            let y = topPad + plotHeight * ratio
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y))
            line.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(
                line,
                with: .color(theme.colors.borderSubtle),
                style: StrokeStyle(lineWidth: 1, dash: [3, 4])
            )
        }

        let peakLabel = Text("\(Int(maxMinutes.rounded()))m")
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .foregroundStyle(theme.colors.textMuted)
        context.draw(peakLabel, at: CGPoint(x: 16, y: 8))
    }

    /// 【业务意图】：绘制近 7 天发光圆角柱状图（今日高亮暖琥珀，其余日使用柔琥珀渐变）。
    /// 【边界条件】：柱高按 `revealProgress` 动画插值展开。
    /// 【副作用】：向 `GraphicsContext` 绘制柱体与高光顶帽。
    private func drawSevenDayBars(context: inout GraphicsContext, size: CGSize, maxMinutes: Double) {
        guard !points.isEmpty else { return }
        let topPad: CGFloat = 14
        let bottomPad: CGFloat = 10
        let plotHeight = max(1.0, size.height - topPad - bottomPad)
        let slotWidth = size.width / CGFloat(points.count)
        let barWidth = min(22.0, slotWidth * 0.48)

        for (index, point) in points.enumerated() {
            let centerX = slotWidth * (CGFloat(index) + 0.5)
            let normalized = min(1.0, point.focusMinutes / maxMinutes) * revealProgress
            let barHeight = point.focusMinutes > 0 ? max(6.0, plotHeight * CGFloat(normalized)) : 3.0
            let originY = topPad + plotHeight - barHeight

            let rect = CGRect(
                x: centerX - barWidth * 0.5,
                y: originY,
                width: barWidth,
                height: barHeight
            )
            let barPath = Path(roundedRect: rect, cornerRadius: barWidth * 0.35)

            if point.focusMinutes > 0 {
                let topColor = point.isToday ? theme.colors.accentAmber : theme.colors.accentAmber.opacity(0.75)
                let bottomColor = theme.colors.accentAmber.opacity(0.18)
                context.fill(
                    barPath,
                    with: .linearGradient(
                        Gradient(colors: [topColor, bottomColor]),
                        startPoint: CGPoint(x: centerX, y: originY),
                        endPoint: CGPoint(x: centerX, y: topPad + plotHeight)
                    )
                )
            } else {
                context.fill(barPath, with: .color(theme.colors.surfaceRecessed))
            }
        }
    }

    /// 【业务意图】：绘制近 30 天平滑面积填充与荧光折线图。
    /// 【边界条件】：使用线性+二次中点平滑路径，防止多点过冲。
    /// 【副作用】：向 `GraphicsContext` 绘制渐变面积与亮点。
    private func drawThirtyDayArea(context: inout GraphicsContext, size: CGSize, maxMinutes: Double) {
        guard points.count >= 2 else { return }
        let topPad: CGFloat = 14
        let bottomPad: CGFloat = 10
        let plotHeight = max(1.0, size.height - topPad - bottomPad)
        let stepX = size.width / CGFloat(points.count - 1)

        var coords: [CGPoint] = []
        coords.reserveCapacity(points.count)

        for (index, point) in points.enumerated() {
            let x = CGFloat(index) * stepX
            let normalized = min(1.0, point.focusMinutes / maxMinutes) * revealProgress
            let y = topPad + plotHeight * (1.0 - CGFloat(normalized))
            coords.append(CGPoint(x: x, y: y))
        }

        var linePath = Path()
        linePath.move(to: coords[0])
        for i in 1..<coords.count {
            let prev = coords[i - 1]
            let curr = coords[i]
            let midX = (prev.x + curr.x) * 0.5
            linePath.addCurve(
                to: curr,
                control1: CGPoint(x: midX, y: prev.y),
                control2: CGPoint(x: midX, y: curr.y)
            )
        }

        var areaPath = linePath
        areaPath.addLine(to: CGPoint(x: size.width, y: topPad + plotHeight))
        areaPath.addLine(to: CGPoint(x: 0, y: topPad + plotHeight))
        areaPath.closeSubpath()

        context.fill(
            areaPath,
            with: .linearGradient(
                Gradient(colors: [
                    theme.colors.accentAmber.opacity(0.32),
                    theme.colors.accentAmber.opacity(0.02)
                ]),
                startPoint: CGPoint(x: 0, y: topPad),
                endPoint: CGPoint(x: 0, y: topPad + plotHeight)
            )
        )

        context.stroke(
            linePath,
            with: .color(theme.colors.accentAmber),
            style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
        )

        for (idx, coord) in coords.enumerated() where points[idx].focusMinutes > 0 {
            let r: CGFloat = points[idx].isToday ? 4.0 : 2.5
            let dotRect = CGRect(x: coord.x - r, y: coord.y - r, width: r * 2, height: r * 2)
            context.fill(
                Path(ellipseIn: dotRect),
                with: .color(points[idx].isToday ? theme.colors.textPrimary : theme.colors.accentAmber)
            )
        }
    }
}
