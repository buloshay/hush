import SwiftUI

/// 【职责说明】：为 macOS 全键盘导航（Full Keyboard Access / Tab 焦点遍历）提供贴合四套视觉主题语言的高对比焦点轮廓修饰器，兼顾 Reduce Motion 无障碍偏好。
/// 【设计模式】：视图装饰器（Keyboard Focus Ring ViewModifier）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题一致性及 WCAG AA 焦点可见性规范。
public struct HushKeyboardFocusRingModifier: ViewModifier {
    @Environment(\.hushTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool

    private let cornerRadius: CGFloat

    public init(cornerRadius: CGFloat = 14) {
        self.cornerRadius = cornerRadius
    }

    public func body(content: Content) -> some View {
        content
            .focusable(true)
            .focused($isFocused)
            .overlay {
                if isFocused {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(theme.colors.borderFocus, lineWidth: 2.2)
                        .shadow(color: theme.colors.accentGlow.opacity(0.35), radius: 6)
                        .allowsHitTesting(false)
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: isFocused)
    }
}

public extension View {
    /// 【业务意图】：使自定义按钮或卡片支持 macOS Tab 键盘焦点遍历并在获焦时渲染与当前主题协调的焦点高亮环。
    /// 【边界条件】：不截获原有点击与辅助功能标签；在仅触屏设备（iPhone）上几乎零视觉开销。
    /// 【副作用】：绑定 SwiftUI `@FocusState`。
    func hushKeyboardFocusRing(cornerRadius: CGFloat = 14) -> some View {
        modifier(HushKeyboardFocusRingModifier(cornerRadius: cornerRadius))
    }
}
