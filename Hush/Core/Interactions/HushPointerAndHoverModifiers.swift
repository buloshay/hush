import SwiftUI
import UIKit

/// 【职责说明】：为支持鼠标指针、Apple Pencil 悬停与触控板交互的 iPad 控件提供符合四主题视觉语言的轻量指针悬停反馈修饰器。
/// 【设计模式】：装饰器模式（Pointer & Hover ViewModifier）。
/// 【设计原则】：遵循单一职责原则(SRP)与无障碍 Reduce Motion 尊重原则。
public struct HushPointerHoverModifier: ViewModifier {
    @Environment(\.hushTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isHovered: Bool = false

    private let hoverScale: CGFloat
    private let cornerRadius: CGFloat

    /// 【业务意图】：构建卡片与面板通用的 iPad 指针悬停高亮与微缩放修饰器。
    /// 【边界条件】：在无指针设备（iPhone）上 `.onHover` 静默无开销；开启 Reduce Motion 时禁用放大形变，仅保留柔和高亮轮廓。
    /// 【副作用】：维护轻量本地悬停态。
    public init(hoverScale: CGFloat = 1.012, cornerRadius: CGFloat = 18) {
        self.hoverScale = hoverScale
        self.cornerRadius = cornerRadius
    }

    public func body(content: Content) -> some View {
        content
            .scaleEffect(isHovered && !reduceMotion ? hoverScale : 1.0)
            .overlay {
                if isHovered {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(theme.colors.accentAmber.opacity(0.45), lineWidth: 1.2)
                        .allowsHitTesting(false)
                }
            }
            .hoverEffect(.highlight)
            .onHover { hovering in
                if reduceMotion {
                    isHovered = hovering
                } else {
                    withAnimation(theme.motion.interactiveSpring) {
                        isHovered = hovering
                    }
                }
            }
    }
}

/// 【职责说明】：专为胶囊按键、侧边栏入口及小芯片设计的细粒度 iPad 指针磁吸（`.lift`）修饰器。
/// 【设计模式】：装饰器模式（ViewModifier）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct HushPillHoverModifier: ViewModifier {
    @Environment(\.hushTheme) private var theme
    @State private var isHovered: Bool = false

    public init() {}

    public func body(content: Content) -> some View {
        content
            .brightness(isHovered ? (theme.isLight ? -0.02 : 0.04) : 0)
            .hoverEffect(.lift)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

public extension View {
    /// 【业务意图】：为任意自定义声学卡片或交互模块附加 iPad 触控板/鼠标悬停轮廓高亮与系统指针特效。
    /// 【边界条件】：不遮挡内部按钮手势与 VoiceOver 语义焦点。
    /// 【副作用】：附加 SwiftUI `.hoverEffect` 与 `.onHover`。
    func hushPointerHoverEffect(hoverScale: CGFloat = 1.012, cornerRadius: CGFloat = 18) -> some View {
        modifier(HushPointerHoverModifier(hoverScale: hoverScale, cornerRadius: cornerRadius))
    }

    /// 【业务意图】：为胶囊按钮、快捷标签与工具栏控件附加微亮且带系统指针磁吸抬升的效果。
    /// 【边界条件】：纯装饰无状态侵入。
    /// 【副作用】：附加 `.hoverEffect(.lift)`。
    func hushPillHoverEffect() -> some View {
        modifier(HushPillHoverModifier())
    }
}
