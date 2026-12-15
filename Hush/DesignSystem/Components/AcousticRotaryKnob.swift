import SwiftUI

/// 【职责说明】：完全自建的「夜幕声屿」精密声学旋钮控件，采用 270 度刻度圆弧、暖琥珀指示缺口、垂直阻尼拖动手势与四分位触觉反馈。
/// 【设计模式】：受控交互原语（Controlled Rotary Knob Primitive）。
/// 【设计原则】：遵循单一职责原则(SRP)与去同质化设计要求，完整支持 VoiceOver 步进调节与系统减弱动态效果。
public struct AcousticRotaryKnob: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let title: String
    private let value: Double
    private let minLabel: String
    private let maxLabel: String
    private let valueText: String
    private let accentColor: Color
    private let onChanged: (Double) -> Void
    private let onDetent: (() -> Void)?
    private let onEditingEnded: (() -> Void)?

    @State private var isDragging: Bool = false
    @State private var dragStartValue: Double = 0.0
    @State private var lastDetentBucket: Int?

    /// 【业务意图】：构建带垂直拖动手势、刻度触觉反馈与实时能量发光圆弧的自定义声学旋钮。
    /// 【边界条件】：`value` 钳位在 `0.0...1.0`；垂直拖动 `120pt` 对应全程 `0...1` 精密微调。
    /// 【副作用】：拖动过程持续触发 `onChanged`，跨四分位刻度触发 `onDetent`，松手触发 `onEditingEnded`。
    public init(
        title: String,
        value: Double,
        minLabel: String = "",
        maxLabel: String = "",
        valueText: String,
        accentColor: Color,
        onChanged: @escaping (Double) -> Void,
        onDetent: (() -> Void)? = nil,
        onEditingEnded: (() -> Void)? = nil
    ) {
        self.title = title
        self.value = min(max(value.isFinite ? value : 0.5, 0.0), 1.0)
        self.minLabel = minLabel
        self.maxLabel = maxLabel
        self.valueText = valueText
        self.accentColor = accentColor
        self.onChanged = onChanged
        self.onDetent = onDetent
        self.onEditingEnded = onEditingEnded
    }

    public var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Canvas(rendersAsynchronously: true) { context, size in
                    drawKnob(context: &context, size: size)
                }
                .frame(width: 72, height: 72)

                Text(valueText)
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(isDragging ? accentColor : theme.colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 44)
            }
            .frame(width: 82, height: 78)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if !isDragging {
                            dragStartValue = value
                            if reduceMotion {
                                isDragging = true
                            } else {
                                withAnimation(.spring(response: 0.20, dampingFraction: 0.74)) {
                                    isDragging = true
                                }
                            }
                        }
                        // 向上推或向右划均顺时针增大（行程 120pt 全满量程）
                        let delta = Double(-gesture.translation.height + gesture.translation.width * 0.45) / 120.0
                        let next = min(max(dragStartValue + delta, 0.0), 1.0)
                        let bucket = Int((next * 4.0).rounded())
                        if let prev = lastDetentBucket, prev != bucket {
                            onDetent?()
                        }
                        lastDetentBucket = bucket
                        onChanged(next)
                    }
                    .onEnded { _ in
                        if reduceMotion {
                            isDragging = false
                        } else {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.78)) {
                                isDragging = false
                            }
                        }
                        lastDetentBucket = nil
                        onEditingEnded?()
                    }
            )

            Text(title)
                .font(theme.typography.caption)
                .foregroundStyle(isDragging ? theme.colors.textPrimary : theme.colors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            if !minLabel.isEmpty || !maxLabel.isEmpty {
                HStack(spacing: 4) {
                    Text(minLabel)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Text(maxLabel)
                        .lineLimit(1)
                }
                .font(.system(size: 9, weight: .regular))
                .foregroundStyle(theme.colors.textMuted)
                .frame(maxWidth: 96)
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .acousticRecessedWell()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(valueText)
        .accessibilityHint("上下或左右轻扫调节旋钮刻度")
        .accessibilityAdjustableAction { direction in
            let step = 0.05
            let next: Double
            switch direction {
            case .increment:
                next = min(1.0, value + step)
            case .decrement:
                next = max(0.0, value - step)
            @unknown default:
                return
            }
            onChanged(next)
            onEditingEnded?()
        }
    }

    /// 【业务意图】：程序化绘制 270 度刻度圈、发光能量圆弧、金属内盘及指针缺口。
    /// 【边界条件】：起始角 `135°` 顺时针扫至 `405°`（底部留出 90° 开口方便放读数）。
    /// 【副作用】：向 `GraphicsContext` 写入矢量渲染命令。
    private func drawKnob(context: inout GraphicsContext, size: CGSize) {
        let center = CGPoint(x: size.width * 0.5, y: size.height * 0.45)
        let outerR = min(size.width, size.height) * 0.42
        let knobR = outerR * 0.68
        let startDeg = 135.0
        let sweepDeg = 270.0
        let currentDeg = startDeg + sweepDeg * value

        // 1. 外圈 11 枚精密刻度线
        for tick in 0..<11 {
            let u = Double(tick) / 10.0
            let rad = (startDeg + sweepDeg * u) * Double.pi / 180.0
            let isLit = u <= value + 0.005
            let inner = outerR * 0.85
            let outer = outerR * (tick == 5 ? 1.02 : 0.96)
            var line = Path()
            line.move(to: CGPoint(x: center.x + cos(rad) * inner, y: center.y + sin(rad) * inner))
            line.addLine(to: CGPoint(x: center.x + cos(rad) * outer, y: center.y + sin(rad) * outer))
            context.stroke(
                line,
                with: .color(isLit ? accentColor.opacity(0.9) : theme.colors.textMuted.opacity(0.32)),
                style: StrokeStyle(lineWidth: tick == 5 ? 1.8 : 1.2, lineCap: .round)
            )
        }

        // 2. 底轨凹槽圆弧
        var trackArc = Path()
        trackArc.addArc(
            center: center,
            radius: outerR * 0.78,
            startAngle: .degrees(startDeg),
            endAngle: .degrees(startDeg + sweepDeg),
            clockwise: false
        )
        context.stroke(
            trackArc,
            with: .color(theme.colors.surfaceRecessed),
            style: StrokeStyle(lineWidth: 3.4, lineCap: .round)
        )

        // 3. 激活发光能量弧
        if value > 0.005 {
            var activeArc = Path()
            activeArc.addArc(
                center: center,
                radius: outerR * 0.78,
                startAngle: .degrees(startDeg),
                endAngle: .degrees(currentDeg),
                clockwise: false
            )
            context.stroke(
                activeArc,
                with: .color(accentColor.opacity(isDragging ? 1.0 : 0.88)),
                style: StrokeStyle(lineWidth: 3.4, lineCap: .round)
            )
        }

        // 4. 金属旋钮实体与发光指针缺口
        let knobRect = CGRect(x: center.x - knobR, y: center.y - knobR, width: knobR * 2, height: knobR * 2)
        context.fill(Path(ellipseIn: knobRect), with: .color(theme.colors.surfacePrimary))
        context.stroke(
            Path(ellipseIn: knobRect),
            with: .color(isDragging ? accentColor.opacity(0.75) : theme.colors.borderSubtle),
            lineWidth: 1.2
        )

        let ptrRad = currentDeg * Double.pi / 180.0
        var ptr = Path()
        ptr.move(to: CGPoint(x: center.x + cos(ptrRad) * (knobR * 0.35), y: center.y + sin(ptrRad) * (knobR * 0.35)))
        ptr.addLine(to: CGPoint(x: center.x + cos(ptrRad) * (knobR * 0.86), y: center.y + sin(ptrRad) * (knobR * 0.86)))
        context.stroke(
            ptr,
            with: .color(accentColor),
            style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
        )
    }
}
