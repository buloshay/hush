import SwiftUI

/// 【职责说明】：自定义机械真空管指示开关，具备凹槽底座、发光灯丝与阻尼回弹滑块，彻底替代原生 `Toggle`。
/// 【设计模式】：受控原子开关组件（Controlled Atomic Switch）。
/// 【设计原则】：遵循单一职责原则(SRP)与去同质化原则。
public struct AcousticToggleSwitch: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let isOn: Bool
    private let accessibilityLabel: String
    private let onToggle: () -> Void

    /// 【业务意图】：构建带声学阻尼质感与暖琥珀灯丝的自定义拨动开关。
    /// 【边界条件】：保证至少 44pt 垂直/水平可点击热区。
    /// 【副作用】：点击时执行弹簧切换动画并回调 `onToggle`。
    public init(
        isOn: Bool,
        accessibilityLabel: String,
        onToggle: @escaping () -> Void
    ) {
        self.isOn = isOn
        self.accessibilityLabel = accessibilityLabel
        self.onToggle = onToggle
    }

    public var body: some View {
        Button {
            if reduceMotion {
                onToggle()
            } else {
                withAnimation(theme.motion.interactiveSpring) {
                    onToggle()
                }
            }
        } label: {
            switchContent
                .frame(minWidth: 52, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(isOn ? "已开启" : "已关闭")
        .accessibilityHint(isOn ? "轻点关闭" : "轻点开启")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var switchContent: some View {
        switch theme.morphology.switchStyle {
        case .vacuumTube:
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule(style: .continuous)
                    .fill(isOn ? theme.colors.accentAmber.opacity(0.24) : theme.colors.surfaceRecessed)
                    .frame(width: 52, height: 28)
                    .overlay {
                        Capsule(style: .continuous)
                            .strokeBorder(
                                isOn ? theme.colors.accentAmber.opacity(0.65) : theme.colors.borderSubtle,
                                lineWidth: theme.spacing.hairlineWidth
                            )
                    }

                Circle()
                    .fill(isOn ? theme.colors.accentAmber : theme.colors.textSecondary.opacity(0.75))
                    .frame(width: 22, height: 22)
                    .overlay {
                        Circle()
                            .fill(isOn ? theme.colors.onAccentText.opacity(0.92) : theme.colors.surfaceRecessed)
                            .frame(width: 7, height: 7)
                    }
                    .shadow(
                        color: isOn ? theme.colors.accentAmber.opacity(0.55) : theme.colors.shadowColor,
                        radius: isOn ? 8 : 3,
                        x: 0,
                        y: 1
                    )
                    .padding(3)
            }

        case .pebbleSlide:
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule(style: .continuous)
                    .fill(isOn ? theme.colors.accentAmber.opacity(0.22) : theme.colors.surfaceRecessed)
                    .frame(width: 54, height: 28)
                    .overlay {
                        Capsule(style: .continuous)
                            .strokeBorder(
                                isOn ? theme.colors.accentAmber.opacity(0.55) : theme.colors.borderSubtle,
                                lineWidth: 1
                            )
                    }

                Capsule(style: .continuous)
                    .fill(isOn ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                    .frame(width: 26, height: 20)
                    .overlay {
                        Capsule(style: .continuous)
                            .strokeBorder(isOn ? Color.clear : theme.colors.borderSubtle, lineWidth: 0.8)
                    }
                    .shadow(color: theme.colors.shadowColor, radius: 4, x: 0, y: 2)
                    .padding(.horizontal, 4)
            }

        case .botanicalPod:
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule(style: .continuous)
                    .fill(isOn ? theme.colors.accentAmber.opacity(0.20) : theme.colors.surfaceRecessed)
                    .frame(width: 54, height: 28)
                    .overlay {
                        Capsule(style: .continuous)
                            .strokeBorder(
                                isOn ? theme.colors.accentGlow.opacity(0.65) : theme.colors.borderSubtle,
                                lineWidth: 1.2
                            )
                    }

                Circle()
                    .fill(isOn ? theme.colors.accentAmber : theme.colors.textMuted.opacity(0.5))
                    .frame(width: 20, height: 20)
                    .overlay {
                        Circle()
                            .strokeBorder(isOn ? theme.colors.onAccentText.opacity(0.6) : Color.clear, lineWidth: 1.5)
                            .padding(4)
                    }
                    .shadow(color: isOn ? theme.colors.accentGlow.opacity(0.6) : theme.colors.shadowColor, radius: isOn ? 8 : 3)
                    .padding(.horizontal, 4)
            }

        case .cinnabarSeal:
            ZStack(alignment: isOn ? .trailing : .leading) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(isOn ? theme.colors.accentAmber.opacity(0.14) : theme.colors.surfaceRecessed)
                    .frame(width: 52, height: 26)
                    .overlay {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(
                                isOn ? theme.colors.accentAmber : theme.colors.textPrimary.opacity(0.28),
                                lineWidth: 1.25
                            )
                    }

                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(isOn ? theme.colors.accentAmber : theme.colors.textSecondary)
                    .frame(width: 20, height: 20)
                    .overlay {
                        RoundedRectangle(cornerRadius: 1, style: .continuous)
                            .strokeBorder(theme.colors.onAccentText.opacity(isOn ? 0.65 : 0.2), lineWidth: 1)
                            .padding(3)
                    }
                    .padding(3)
            }
        }
    }
}
