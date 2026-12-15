import SwiftUI

/// 【职责说明】：专注评分时间窗口枚举，供 7 天与 30 天专注力波动曲线切换使用。
/// 【设计模式】：枚举选项值对象（Window Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum FocusScoreTrendWindow: String, CaseIterable, Identifiable, Sendable {
    case sevenDays
    case thirtyDays

    public var id: String { rawValue }
    public var dayCount: Int { self == .sevenDays ? 7 : 30 }

    /// 中英双语展示文案
    public func title(isEnglish: Bool) -> String {
        switch self {
        case .sevenDays: return isEnglish ? "7D" : "近 7 天"
        case .thirtyDays: return isEnglish ? "30D" : "近 30 天"
        }
    }
}

/// 【职责说明】：权重方案预设枚举，一键在「标准均衡 / 稳健冲刺 / 创意探索」间切换专注评分重算策略。
/// 【设计模式】：策略映射枚举（Weight Strategy Preset）。
/// 【设计原则】：遵循开闭原则(OCP)与策略模式(Strategy)。
public enum FocusScoreWeightPreset: String, CaseIterable, Identifiable, Sendable {
    case standard
    case consistencyFocused
    case explorationFocused

    public var id: String { rawValue }

    /// 对应领域权重值对象
    public var weights: FocusScoreWeights {
        switch self {
        case .standard: return .standard
        case .consistencyFocused: return .consistencyFocused
        case .explorationFocused: return .explorationFocused
        }
    }

    /// 根据当前生效权重反向匹配预设档位
    public static func matching(weights: FocusScoreWeights) -> FocusScoreWeightPreset {
        let eps = 0.015
        if abs(weights.completionRateWeight - FocusScoreWeights.consistencyFocused.completionRateWeight) < eps &&
            abs(weights.streakWeight - FocusScoreWeights.consistencyFocused.streakWeight) < eps {
            return .consistencyFocused
        }
        if abs(weights.soundscapeExplorationWeight - FocusScoreWeights.explorationFocused.soundscapeExplorationWeight) < eps &&
            abs(weights.durationVarietyWeight - FocusScoreWeights.explorationFocused.durationVarietyWeight) < eps {
            return .explorationFocused
        }
        return .standard
    }

    /// 双语标题
    public func displayTitle(isEnglish: Bool) -> String {
        switch self {
        case .standard: return isEnglish ? "Balanced" : "标准均衡"
        case .consistencyFocused: return isEnglish ? "Consistency" : "稳健冲刺"
        case .explorationFocused: return isEnglish ? "Explorer" : "声景探索"
        }
    }
}

/// 【职责说明】：程序化「专注评分（Focus Score 0~100）」双弧精密仪表盘 Canvas、7D/30D 评分历史折线 Canvas 与四维权重解析条组件集合。
/// 【设计模式】：无状态矢量渲染组件（Procedural Canvas Telemetry Components）。
/// 【设计原则】：遵循单一职责原则(SRP)与四主题矢量自适应原则。
public struct FocusScoreGaugeCanvas: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let breakdown: FocusScoreBreakdown
    private let isEnglish: Bool
    private let size: CGFloat

    /// 【业务意图】：构建程序化多弧专注评分仪。
    /// 【边界条件】：0~100 分边界安全钳位，自动适配明暗四主题。
    /// 【副作用】：纯视图渲染。
    public init(breakdown: FocusScoreBreakdown, isEnglish: Bool, size: CGFloat = 178) {
        self.breakdown = breakdown
        self.isEnglish = isEnglish
        self.size = size
    }

    public var body: some View {
        let clampedScore = min(100, max(0, breakdown.overallScore))
        let ratio = Double(clampedScore) / 100.0

        ZStack {
            Canvas { context, canvasSize in
                let center = CGPoint(x: canvasSize.width * 0.5, y: canvasSize.height * 0.5)
                let radius = min(canvasSize.width, canvasSize.height) * 0.41
                let startAngle = Angle.degrees(138)
                let sweepDegrees = 264.0
                let endAngle = Angle.degrees(138 + sweepDegrees)

                // 外圈刻度槽
                var trackPath = Path()
                trackPath.addArc(
                    center: center,
                    radius: radius,
                    startAngle: startAngle,
                    endAngle: endAngle,
                    clockwise: false
                )
                context.stroke(
                    trackPath,
                    with: .color(theme.colors.borderSubtle.opacity(0.7)),
                    style: StrokeStyle(lineWidth: 12, lineCap: .round)
                )

                // 精密刻度小短线（每 10 分一刻度）
                for idx in 0...20 {
                    let frac = Double(idx) / 20.0
                    let deg = 138.0 + sweepDegrees * frac
                    let rad = deg * .pi / 180.0
                    let innerR = radius - (idx % 2 == 0 ? 18 : 13)
                    let outerR = radius - 9
                    var tick = Path()
                    tick.move(to: CGPoint(x: center.x + cos(rad) * innerR, y: center.y + sin(rad) * innerR))
                    tick.addLine(to: CGPoint(x: center.x + cos(rad) * outerR, y: center.y + sin(rad) * outerR))
                    context.stroke(
                        tick,
                        with: .color(theme.colors.textMuted.opacity(idx % 2 == 0 ? 0.55 : 0.28)),
                        style: StrokeStyle(lineWidth: idx % 2 == 0 ? 1.6 : 1.0, lineCap: .round)
                    )
                }

                // 有效分值渐进能量弧
                if ratio > 0.005 {
                    let activeEnd = Angle.degrees(138 + sweepDegrees * ratio)
                    var activePath = Path()
                    activePath.addArc(
                        center: center,
                        radius: radius,
                        startAngle: startAngle,
                        endAngle: activeEnd,
                        clockwise: false
                    )
                    let gradient = Gradient(colors: [
                        theme.colors.accentMist,
                        theme.colors.accentBotanical,
                        theme.colors.accentAmber
                    ])
                    context.stroke(
                        activePath,
                        with: .linearGradient(
                            gradient,
                            startPoint: CGPoint(x: center.x - radius, y: center.y + radius * 0.4),
                            endPoint: CGPoint(x: center.x + radius, y: center.y - radius * 0.4)
                        ),
                        style: StrokeStyle(lineWidth: 12, lineCap: .round)
                    )

                    // 弧尖辉光指示珠
                    let tipRad = (138.0 + sweepDegrees * ratio) * .pi / 180.0
                    let tipCenter = CGPoint(x: center.x + cos(tipRad) * radius, y: center.y + sin(tipRad) * radius)
                    let dotRect = CGRect(x: tipCenter.x - 5, y: tipCenter.y - 5, width: 10, height: 10)
                    context.fill(Path(ellipseIn: dotRect), with: .color(theme.colors.accentGlow))
                }
            }

            VStack(spacing: 3) {
                Text(isEnglish ? "FOCUS SCORE" : "专注综合评分")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.textMuted)
                    .tracking(1.1)

                Text("\(clampedScore)")
                    .font(.system(size: size * 0.24, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(theme.colors.textPrimary)
                    .contentTransition(reduceMotion ? .identity : .numericText())

                AcousticBadge(
                    text: breakdown.grade.displayTitle(isEnglish: isEnglish),
                    tone: clampedScore >= 68 ? .amber : .mist,
                    showsIndicatorDot: true
                )
            }
            .offset(y: 6)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            isEnglish
            ? "Focus score \(clampedScore) out of 100, \(breakdown.grade.displayTitle(isEnglish: true))"
            : "专注综合评分 \(clampedScore) 分，评级 \(breakdown.grade.displayTitle(isEnglish: false))"
        )
    }
}

/// 【职责说明】：绘制 7 天 / 30 天滚动专注评分历史轨迹曲线与梯度面积填充图，完全基于矢量 `Canvas` 渲染。
/// 【设计模式】：纯矢量数据可视化组件（Canvas Line Chart）。
/// 【设计原则】：遵循单一职责原则(SRP)与高密度信息展示清晰准则。
public struct FocusScoreTrendCurveCanvas: View {
    @Environment(\.hushTheme) private var theme

    private let points: [DailyFocusScorePoint]
    private let isEnglish: Bool

    /// 【业务意图】：渲染每日专注评分连续演化轨迹。
    /// 【边界条件】：单点或全零点均可稳健绘制基线而不发生除以零或越界异常。
    /// 【副作用】：纯视图渲染。
    public init(points: [DailyFocusScorePoint], isEnglish: Bool) {
        self.points = points
        self.isEnglish = isEnglish
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.xs) {
            Canvas { context, canvasSize in
                let leftPad: CGFloat = 6
                let rightPad: CGFloat = 6
                let topPad: CGFloat = 10
                let bottomPad: CGFloat = 8
                let w = max(1, canvasSize.width - leftPad - rightPad)
                let h = max(1, canvasSize.height - topPad - bottomPad)

                // 参考水平栅格（50分 & 80分）
                for refScore in [50.0, 80.0] {
                    let y = topPad + h * (1.0 - refScore / 100.0)
                    var refLine = Path()
                    refLine.move(to: CGPoint(x: leftPad, y: y))
                    refLine.addLine(to: CGPoint(x: leftPad + w, y: y))
                    context.stroke(
                        refLine,
                        with: .color(theme.colors.borderSubtle.opacity(0.55)),
                        style: StrokeStyle(lineWidth: 0.8, dash: [3, 4])
                    )
                }

                guard !points.isEmpty else { return }

                let coords: [CGPoint] = points.enumerated().map { idx, pt in
                    let xFrac = points.count == 1 ? 0.5 : Double(idx) / Double(points.count - 1)
                    let yFrac = min(1.0, max(0.0, Double(pt.score) / 100.0))
                    return CGPoint(
                        x: leftPad + w * xFrac,
                        y: topPad + h * (1.0 - yFrac)
                    )
                }

                var strokePath = Path()
                var areaPath = Path()
                if let first = coords.first, let last = coords.last {
                    strokePath.move(to: first)
                    areaPath.move(to: CGPoint(x: first.x, y: topPad + h))
                    areaPath.addLine(to: first)

                    for pt in coords.dropFirst() {
                        strokePath.addLine(to: pt)
                        areaPath.addLine(to: pt)
                    }
                    areaPath.addLine(to: CGPoint(x: last.x, y: topPad + h))
                    areaPath.closeSubpath()

                    context.fill(
                        areaPath,
                        with: .linearGradient(
                            Gradient(colors: [
                                theme.colors.accentAmber.opacity(0.28),
                                theme.colors.accentAmber.opacity(0.02)
                            ]),
                            startPoint: CGPoint(x: 0, y: topPad),
                            endPoint: CGPoint(x: 0, y: topPad + h)
                        )
                    )
                    context.stroke(
                        strokePath,
                        with: .color(theme.colors.accentAmber),
                        style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
                    )
                }

                // 节点点位（<= 10 个点全部打点，30 天仅标末点与高亮点）
                let drawAllDots = points.count <= 10
                for (idx, pt) in points.enumerated() where drawAllDots || pt.isToday || idx == points.count - 1 {
                    let c = coords[idx]
                    let r: CGFloat = pt.isToday ? 4.2 : 2.6
                    let rect = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
                    context.fill(
                        Path(ellipseIn: rect),
                        with: .color(pt.isToday ? theme.colors.accentGlow : theme.colors.accentMist)
                    )
                }
            }
            .frame(height: 112)
            .acousticRecessedWell()

            if let first = points.first, let last = points.last {
                HStack {
                    Text(first.shortLabel)
                    Spacer()
                    if points.count >= 5 {
                        Text(points[points.count / 2].shortLabel)
                        Spacer()
                    }
                    Text(isEnglish ? "Today (\(last.score))" : "今日 (\(last.score)分)")
                        .foregroundStyle(theme.colors.accentAmber)
                }
                .font(theme.typography.telemetryMono)
                .foregroundStyle(theme.colors.textMuted)
            }
        }
    }
}

/// 【职责说明】：渲染四大专注评分维度横条（完成度 / 连胜稳定性 / 时长结构 / 声景探索），并附带体重百分比与当前预设切换条。
/// 【设计模式】：受控复合指标展示视图（Score Dimensions Card）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct FocusScoreDimensionsCard: View {
    @Environment(\.hushTheme) private var theme

    private let breakdown: FocusScoreBreakdown
    private let activePreset: FocusScoreWeightPreset
    private let isEnglish: Bool
    private let onSelectPreset: (FocusScoreWeightPreset) -> Void

    /// 【业务意图】：构建四维度进度条与权重切换区。
    /// 【边界条件】：权重预设点击通过闭包回传 ViewModel 持久化。
    /// 【副作用】：纯视图渲染与回调调度。
    public init(
        breakdown: FocusScoreBreakdown,
        activePreset: FocusScoreWeightPreset,
        isEnglish: Bool,
        onSelectPreset: @escaping (FocusScoreWeightPreset) -> Void
    ) {
        self.breakdown = breakdown
        self.activePreset = activePreset
        self.isEnglish = isEnglish
        self.onSelectPreset = onSelectPreset
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            VStack(alignment: .leading, spacing: 6) {
                Text(isEnglish ? "SCORE WEIGHTS" : "权重偏好模式")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.textMuted)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(FocusScoreWeightPreset.allCases) { preset in
                            let selected = preset == activePreset
                            Button {
                                onSelectPreset(preset)
                            } label: {
                                Text(preset.displayTitle(isEnglish: isEnglish))
                                    .font(theme.typography.caption.weight(selected ? .semibold : .regular))
                                    .foregroundStyle(selected ? theme.colors.onAccentText : theme.colors.textSecondary)
                                    .padding(.horizontal, 10)
                                    .frame(minHeight: 30)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(selected ? theme.colors.accentAmber : theme.colors.surfaceRecessed)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            dimensionRow(
                title: isEnglish ? "Session Completion" : "会话完成度",
                weightPercent: Int((breakdown.appliedWeights.completionRateWeight * 100).rounded()),
                value: breakdown.completionScore,
                color: theme.colors.accentAmber
            )
            dimensionRow(
                title: isEnglish ? "Streak & Cadence" : "连胜稳定性",
                weightPercent: Int((breakdown.appliedWeights.streakWeight * 100).rounded()),
                value: breakdown.streakScore,
                color: theme.colors.accentMist
            )
            dimensionRow(
                title: isEnglish ? "Duration Variety" : "时长结构弹性",
                weightPercent: Int((breakdown.appliedWeights.durationVarietyWeight * 100).rounded()),
                value: breakdown.durationVarietyScore,
                color: theme.colors.accentBotanical
            )
            dimensionRow(
                title: isEnglish ? "Soundscape Exploration" : "声景探索广度",
                weightPercent: Int((breakdown.appliedWeights.soundscapeExplorationWeight * 100).rounded()),
                value: breakdown.explorationScore,
                color: theme.colors.accentGlow
            )
        }
    }

    private func dimensionRow(title: String, weightPercent: Int, value: Double, color: Color) -> some View {
        let clamped = min(1.0, max(0.0, value))
        let scorePct = Int((clamped * 100).rounded())

        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(theme.typography.caption.weight(.medium))
                    .foregroundStyle(theme.colors.textPrimary)
                Text("(\(weightPercent)%)")
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(theme.colors.textMuted)
                Spacer()
                Text("\(scorePct)%")
                    .font(theme.typography.telemetryMono.weight(.semibold))
                    .foregroundStyle(color)
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(theme.colors.surfaceRecessed)
                    Capsule(style: .continuous)
                        .fill(color)
                        .frame(width: max(4, proxy.size.width * clamped))
                }
            }
            .frame(height: 6)
        }
    }
}
