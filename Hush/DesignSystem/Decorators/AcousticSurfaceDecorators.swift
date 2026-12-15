import SwiftUI

/// 【职责说明】：为任意 SwiftUI 视图附加「声学面板」材质层（多层渐变底座、顶部微光高光边与环境投影）。
/// 【设计模式】：装饰器模式（Decorator Pattern），通过 `ViewModifier` 透明增强基础视图外观而不侵入其内容。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct AcousticPanelDecorator: ViewModifier {
    @Environment(\.hushTheme) private var theme
    private let isHighlighted: Bool

    /// 【业务意图】：初始化声学面板材质装饰器。
    /// 【边界条件】：`isHighlighted` 为真时边框与内部微光切换为暖琥珀焦点色调。
    /// 【副作用】：无副作用。
    public init(isHighlighted: Bool = false) {
        self.isHighlighted = isHighlighted
    }

    /// 【业务意图】：将内容包裹在匹配当前主题材质、高光斜角、印章角标与投影体系的面板中。
    /// 【边界条件】：依赖环境中的 `hushTheme`。
    /// 【副作用】：仅影响视图渲染修饰树。
    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: theme.spacing.panelRadius, style: .continuous)
        let strokeColor = isHighlighted ? theme.colors.borderFocus : theme.colors.borderSubtle
        let strokeWidth = theme.surfaceStyle.panelBorderWidth

        content
            .background {
                shape
                    .fill(
                        LinearGradient(
                            colors: [
                                theme.colors.surfacePrimary,
                                theme.colors.surfaceRecessed
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay {
                        if theme.surfaceStyle.usesInnerBevelHighlight {
                            shape
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [
                                            Color.white.opacity(theme.isLight ? 0.45 : 0.10),
                                            Color.clear
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    lineWidth: 1
                                )
                        }
                    }
                    .overlay {
                        shape
                            .strokeBorder(strokeColor, lineWidth: strokeWidth)
                    }
                    .overlay {
                        if theme.surfaceStyle.usesCornerSealBracket && isHighlighted {
                            cornerSealBracketOverlay(color: theme.colors.accentAmber)
                        }
                    }
                    .shadow(
                        color: theme.colors.shadowColor,
                        radius: theme.surfaceStyle.shadowRadius,
                        x: 0,
                        y: theme.surfaceStyle.shadowOffsetY
                    )
            }
    }

    private func cornerSealBracketOverlay(color: Color) -> some View {
        Canvas { context, size in
            let len: CGFloat = 10
            let inset: CGFloat = 4
            var p = Path()
            // 左上印角
            p.move(to: CGPoint(x: inset, y: inset + len))
            p.addLine(to: CGPoint(x: inset, y: inset))
            p.addLine(to: CGPoint(x: inset + len, y: inset))
            // 右下印角
            p.move(to: CGPoint(x: size.width - inset - len, y: size.height - inset))
            p.addLine(to: CGPoint(x: size.width - inset, y: size.height - inset))
            p.addLine(to: CGPoint(x: size.width - inset, y: size.height - inset - len))
            context.stroke(p, with: .color(color.opacity(0.72)), lineWidth: 1.4)
        }
        .allowsHitTesting(false)
    }
}

/// 【职责说明】：为子视图附加「凹槽声学腔体」内嵌材质装饰，用于参数读数槽、状态清单及子模块容器。
/// 【设计模式】：装饰器模式（Decorator Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public struct AcousticRecessedWellDecorator: ViewModifier {
    @Environment(\.hushTheme) private var theme

    /// 【业务意图】：初始化凹槽腔体装饰器。
    /// 【边界条件】：无特殊限制。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：为目标视图包裹深陷式凹槽容器底色与微弱内描边。
    /// 【边界条件】：读取环境 `hushTheme`。
    /// 【副作用】：仅变更视图渲染修饰树。
    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
        content
            .background {
                shape
                    .fill(theme.colors.surfaceRecessed)
                    .overlay {
                        shape
                            .strokeBorder(
                                theme.colors.borderSubtle,
                                lineWidth: theme.spacing.hairlineWidth
                            )
                    }
            }
    }
}

/// 【职责说明】：为整屏画布背景附加当前主题的基底渐变、环境光晕及程序化表面纹理肌理（拉丝/纸纹/苔原/墨晕）。
/// 【设计模式】：装饰器模式（Decorator Pattern）。
/// 【设计原则】：遵循单一职责原则(SRP)与零外部位图纹理原则，统一管理沉浸式背景氛围。
public struct AcousticCanvasDecorator: ViewModifier {
    @Environment(\.hushTheme) private var theme

    /// 【业务意图】：初始化沉浸式画布背景装饰器。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：铺设全屏多主题渐变背景、环境辉光与程序化微纹理画布层。
    /// 【边界条件】：忽略安全区自动铺满视口。
    /// 【副作用】：添加背景渲染图层。
    public func body(content: Content) -> some View {
        content
            .background {
                ZStack(alignment: .top) {
                    LinearGradient(
                        colors: [
                            theme.colors.canvasElevated,
                            theme.colors.canvasDeep
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    RadialGradient(
                        colors: [
                            theme.colors.accentGlow.opacity(theme.surfaceStyle.glowIntensity),
                            Color.clear
                        ],
                        center: .topLeading,
                        startRadius: 10,
                        endRadius: 360
                    )

                    Canvas(rendersAsynchronously: true) { context, size in
                        drawSurfaceTexture(context: &context, size: size, style: theme.surfaceStyle.textureStyle)
                    }
                    .allowsHitTesting(false)
                }
                .ignoresSafeArea()
            }
    }

    private func drawSurfaceTexture(
        context: inout GraphicsContext,
        size: CGSize,
        style: HushTextureStyle
    ) {
        guard size.width > 16, size.height > 16 else { return }
        switch style {
        case .industrialBrushed:
            // 极细横向工业拉丝微纹
            let step: CGFloat = 14
            var y: CGFloat = 6
            while y < size.height {
                var p = Path()
                p.move(to: CGPoint(x: 0, y: y))
                p.addLine(to: CGPoint(x: size.width, y: y))
                context.stroke(p, with: .color(Color.white.opacity(0.015)), lineWidth: 0.6)
                y += step
            }

        case .morningPaperGrain:
            // 柔和晨间纤维纸质纹理散点
            for i in 0..<48 {
                let x = CGFloat((i * 79) % Int(max(1, size.width)))
                let y = CGFloat((i * 137) % Int(max(1, size.height)))
                let len = CGFloat(6 + (i % 5) * 3)
                var fiber = Path()
                fiber.move(to: CGPoint(x: x, y: y))
                fiber.addLine(to: CGPoint(x: x + len, y: y + CGFloat((i % 3) - 1) * 1.5))
                context.stroke(fiber, with: .color(theme.colors.textPrimary.opacity(0.03)), lineWidth: 0.8)
            }

        case .tundraMossLichen:
            // 苔原森林湿地林间孢子微斑与柔雾弧
            for i in 0..<24 {
                let cx = CGFloat((i * 97 + 23) % Int(max(1, size.width)))
                let cy = CGFloat((i * 163 + 41) % Int(max(1, size.height)))
                let r = CGFloat(4 + (i % 4) * 3)
                context.fill(
                    Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)),
                    with: .color(theme.colors.accentGlow.opacity(0.032))
                )
            }

        case .inkWashMist:
            // 水墨宣纸远山薄岚笔触曲线
            for band in 0..<3 {
                var path = Path()
                let baseY = size.height * (0.24 + CGFloat(band) * 0.27)
                path.move(to: CGPoint(x: 0, y: baseY))
                for step in 1...16 {
                    let u = CGFloat(step) / 16.0
                    let x = u * size.width
                    let y = baseY + sin(u * .pi * 2.2 + CGFloat(band)) * 18
                    path.addLine(to: CGPoint(x: x, y: y))
                }
                context.stroke(path, with: .color(theme.colors.textPrimary.opacity(0.035)), lineWidth: 1.4)
            }
        }
    }
}

public extension View {
    /// 【业务意图】：以语义化链式语法为视图套用主声学面板材质装饰。
    /// 【边界条件】：`isHighlighted` 控制焦点描边表现。
    /// 【副作用】：返回装饰后的复合视图。
    func acousticPanel(isHighlighted: Bool = false) -> some View {
        modifier(AcousticPanelDecorator(isHighlighted: isHighlighted))
    }

    /// 【业务意图】：以语义化链式语法为视图套用凹槽声学腔体材质装饰。
    /// 【边界条件】：无外部依赖。
    /// 【副作用】：返回装饰后的复合视图。
    func acousticRecessedWell() -> some View {
        modifier(AcousticRecessedWellDecorator())
    }

    /// 【业务意图】：以语义化链式语法为页面根视图铺设夜幕声屿环境背景。
    /// 【边界条件】：应在页面根容器调用。
    /// 【副作用】：返回带有全屏氛围背景的视图。
    func acousticCanvasBackground() -> some View {
        modifier(AcousticCanvasDecorator())
    }
}
