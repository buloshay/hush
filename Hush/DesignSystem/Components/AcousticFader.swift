import SwiftUI

/// 【职责说明】：完全自建的「声学阻尼推子」控件，具备凹槽轨道、四分位刻度标记、发光填充条与机械刻度触觉反馈。
/// 【设计模式】：受控展示交互原语（Controlled Custom Slider Primitive）。
/// 【设计原则】：遵循单一职责原则(SRP)与去系统默认 UI 原则，替代原生 `Slider`。
public struct AcousticFader: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let title: String
    private let value: Double
    private let accentColor: Color
    private let valueText: String
    private let onChanged: (Double) -> Void
    private let onDetent: (() -> Void)?
    private let onEditingEnded: (() -> Void)?

    @State private var isDragging: Bool = false
    @State private var lastDetentBucket: Int?

    /// 【业务意图】：构建带阻尼手势反馈的自定义声学推子。
    /// 【边界条件】：`value` 会被钳位到 `0.0...1.0`；跨越 `0% / 25% / 50% / 75% / 100%` 刻度时触发 `onDetent`。
    /// 【副作用】：拖动时实时回调 `onChanged`，松手时触发 `onEditingEnded`。
    public init(
        title: String,
        value: Double,
        accentColor: Color,
        valueText: String,
        onChanged: @escaping (Double) -> Void,
        onDetent: (() -> Void)? = nil,
        onEditingEnded: (() -> Void)? = nil
    ) {
        self.title = title
        self.value = min(max(value.isFinite ? value : 0.0, 0.0), 1.0)
        self.accentColor = accentColor
        self.valueText = valueText
        self.onChanged = onChanged
        self.onDetent = onDetent
        self.onEditingEnded = onEditingEnded
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(theme.typography.caption)
                    .foregroundStyle(isDragging ? theme.colors.textPrimary : theme.colors.textSecondary)
                Spacer()
                Text(valueText)
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(isDragging ? accentColor : theme.colors.textPrimary.opacity(0.88))
                    .contentTransition(.numericText())
            }

            GeometryReader { proxy in
                let width = max(1.0, proxy.size.width)
                let style = theme.morphology.faderStyle
                let thumbSpan: CGFloat = {
                    switch style {
                    case .machinedDetent: return isDragging ? 22 : 18
                    case .silkRibbon: return isDragging ? 28 : 24
                    case .organicSpore: return isDragging ? 20 : 16
                    case .inkBrushRule: return isDragging ? 15 : 12
                    }
                }()
                let usableWidth = max(1.0, width - thumbSpan)
                let clamped = min(max(value, 0.0), 1.0)
                let thumbOffset = usableWidth * clamped
                let fillWidth = thumbOffset + thumbSpan * 0.5

                ZStack(alignment: .leading) {
                    faderTrackLayer(style: style, thumbSpan: thumbSpan, fillWidth: fillWidth)
                    faderThumbLayer(style: style, thumbSpan: thumbSpan)
                        .offset(x: thumbOffset)
                }
                .frame(height: 30)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            if !isDragging {
                                if reduceMotion {
                                    isDragging = true
                                } else {
                                    withAnimation(theme.motion.interactiveSpring) {
                                        isDragging = true
                                    }
                                }
                            }
                            let raw = (gesture.location.x - thumbSpan * 0.5) / usableWidth
                            let next = min(max(Double(raw), 0.0), 1.0)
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
                                withAnimation(theme.motion.interactiveSpring) {
                                    isDragging = false
                                }
                            }
                            lastDetentBucket = nil
                            onEditingEnded?()
                        }
                )
            }
            .frame(height: 30)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(valueText)
        .accessibilityHint("上下轻扫可微调数值")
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

    @ViewBuilder
    private func faderTrackLayer(
        style: HushFaderMorphology,
        thumbSpan: CGFloat,
        fillWidth: CGFloat
    ) -> some View {
        switch style {
        case .machinedDetent:
            Capsule(style: .continuous)
                .fill(theme.colors.surfaceRecessed)
                .frame(height: 8)
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(theme.colors.borderSubtle, lineWidth: theme.spacing.hairlineWidth)
                }

            HStack(spacing: 0) {
                ForEach(0..<5, id: \.self) { index in
                    if index > 0 { Spacer(minLength: 0) }
                    Rectangle()
                        .fill(theme.colors.textMuted.opacity(index == 2 ? 0.50 : 0.28))
                        .frame(width: 1, height: index == 2 ? 12 : 8)
                }
            }
            .padding(.horizontal, thumbSpan * 0.5)

            Capsule(style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [accentColor.opacity(0.45), accentColor],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: max(8, fillWidth), height: 8)
                .shadow(color: accentColor.opacity(isDragging ? 0.55 : 0.25), radius: isDragging ? 8 : 4)

        case .silkRibbon:
            Capsule(style: .continuous)
                .fill(theme.colors.surfaceRecessed)
                .frame(height: 4)
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(theme.colors.borderSubtle, lineWidth: 0.7)
                }

            Capsule(style: .continuous)
                .fill(accentColor.opacity(0.85))
                .frame(width: max(4, fillWidth), height: 4)

        case .organicSpore:
            Capsule(style: .continuous)
                .fill(theme.colors.surfaceRecessed)
                .frame(height: 7)
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(theme.colors.borderSubtle, lineWidth: 1)
                }

            Capsule(style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [theme.colors.accentMist.opacity(0.55), accentColor],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: max(7, fillWidth), height: 7)
                .shadow(color: theme.colors.accentGlow.opacity(isDragging ? 0.60 : 0.30), radius: isDragging ? 9 : 4)

        case .inkBrushRule:
            Rectangle()
                .fill(theme.colors.borderSubtle)
                .frame(height: 2)

            Rectangle()
                .fill(accentColor)
                .frame(width: max(2, fillWidth), height: 2.5)
        }
    }

    @ViewBuilder
    private func faderThumbLayer(style: HushFaderMorphology, thumbSpan: CGFloat) -> some View {
        switch style {
        case .machinedDetent:
            Circle()
                .fill(theme.colors.textPrimary)
                .frame(width: thumbSpan, height: thumbSpan)
                .overlay {
                    Circle()
                        .fill(accentColor)
                        .frame(width: isDragging ? 8 : 6, height: isDragging ? 8 : 6)
                }
                .overlay {
                    Circle()
                        .strokeBorder(accentColor.opacity(0.85), lineWidth: 1.5)
                }
                .shadow(color: theme.colors.shadowColor, radius: 5, x: 0, y: 2)

        case .silkRibbon:
            Capsule(style: .continuous)
                .fill(theme.colors.surfacePrimary)
                .frame(width: thumbSpan, height: 16)
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(accentColor, lineWidth: 1.8)
                }
                .overlay {
                    Capsule(style: .continuous)
                        .fill(accentColor)
                        .frame(width: 8, height: 4)
                }
                .shadow(color: theme.colors.shadowColor, radius: 6, x: 0, y: 3)

        case .organicSpore:
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(theme.colors.surfacePrimary)
                .frame(width: thumbSpan, height: thumbSpan)
                .overlay {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(accentColor, lineWidth: 1.8)
                }
                .overlay {
                    Circle()
                        .fill(accentColor)
                        .frame(width: isDragging ? 7 : 5, height: isDragging ? 7 : 5)
                }
                .rotationEffect(.degrees(45))
                .shadow(color: theme.colors.accentGlow.opacity(0.45), radius: 6, x: 0, y: 2)

        case .inkBrushRule:
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(theme.colors.surfacePrimary)
                .frame(width: thumbSpan, height: 22)
                .overlay {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .strokeBorder(theme.colors.textPrimary, lineWidth: 1.4)
                }
                .overlay {
                    Rectangle()
                        .fill(accentColor)
                        .frame(width: 2.5, height: 12)
                }
                .shadow(color: theme.colors.shadowColor, radius: 3, x: 0, y: 1)
        }
    }
}
