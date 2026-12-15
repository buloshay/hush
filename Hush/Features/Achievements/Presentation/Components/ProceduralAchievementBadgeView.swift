import SwiftUI

/// 【职责说明】：100% 程序化 Canvas 绘制的成就徽章视觉组件，支持不同稀有度几何边框、分类核心图腾与未解锁剪影/进度环态。
/// 【设计模式】：纯渲染 Canvas 徽章组件（Procedural Vector Badge View）。
/// 【设计原则】：遵循单一职责原则(SRP)与零外部图片资源规范。
public struct ProceduralAchievementBadgeView: View {
    @Environment(\.hushTheme) private var theme

    private let definition: AchievementDefinition
    private let isUnlocked: Bool
    private let progressRatio: Double
    private let size: CGFloat

    /// 【业务意图】：构建程序化矢量几何成就徽章。
    /// 【边界条件】：未解锁态呈现低对比度玄武岩剪影与进度圆弧，已解锁态点亮阶级徽章光泽。
    /// 【副作用】：纯 Canvas 图形渲染。
    public init(
        definition: AchievementDefinition,
        isUnlocked: Bool,
        progressRatio: Double,
        size: CGFloat = 68
    ) {
        self.definition = definition
        self.isUnlocked = isUnlocked
        self.progressRatio = min(max(progressRatio, 0.0), 1.0)
        self.size = max(32, size)
    }

    public var body: some View {
        let palette = badgeAccentColor

        ZStack {
            Canvas { context, canvasSize in
                let center = CGPoint(x: canvasSize.width * 0.5, y: canvasSize.height * 0.5)
                let outerRadius = min(canvasSize.width, canvasSize.height) * 0.46

                // 1. 底部徽章基底多边形（随稀有度改变边数：铜6 / 银8 / 金10 / 典藏12）
                let sides = polygonSides(for: definition.tier)
                let framePath = regularPolygonPath(center: center, radius: outerRadius, sides: sides)

                if isUnlocked {
                    context.fill(
                        framePath,
                        with: .radialGradient(
                            Gradient(colors: [
                                palette.opacity(0.32),
                                palette.opacity(0.12),
                                theme.colors.surfaceRecessed
                            ]),
                            center: center,
                            startRadius: 2,
                            endRadius: outerRadius
                        )
                    )
                    context.stroke(framePath, with: .color(palette.opacity(0.85)), lineWidth: 1.8)
                } else {
                    context.fill(framePath, with: .color(theme.colors.surfaceRecessed.opacity(0.95)))
                    context.stroke(
                        framePath,
                        with: .color(theme.colors.borderSubtle),
                        style: StrokeStyle(lineWidth: 1.2, dash: [3, 3])
                    )

                    // 未解锁进度指示孤弧
                    if progressRatio > 0.02 {
                        let ringRadius = outerRadius * 0.80
                        var arc = Path()
                        arc.addArc(
                            center: center,
                            radius: ringRadius,
                            startAngle: .degrees(-90),
                            endAngle: .degrees(-90 + 360 * progressRatio),
                            clockwise: false
                        )
                        context.stroke(
                            arc,
                            with: .color(palette.opacity(0.55)),
                            style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
                        )
                    }
                }

                // 2. 分类核心几何母题图腾
                drawCategoryMotif(
                    context: &context,
                    center: center,
                    radius: outerRadius * 0.48,
                    color: isUnlocked ? palette : theme.colors.textMuted.opacity(0.42),
                    variant: definition.emblemVariant
                )
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var badgeAccentColor: Color {
        switch definition.tier {
        case .bronze:
            return theme.colors.chartPalette.count > 2 ? theme.colors.chartPalette[2] : theme.colors.accentEmber
        case .silver:
            return theme.colors.accentMist
        case .gold:
            return theme.colors.accentAmber
        case .obsidian:
            return theme.colors.chartPalette.last ?? theme.colors.accentBotanical
        }
    }

    private func polygonSides(for tier: AchievementTier) -> Int {
        switch tier {
        case .bronze: return 6
        case .silver: return 8
        case .gold: return 10
        case .obsidian: return 12
        }
    }

    private func regularPolygonPath(center: CGPoint, radius: CGFloat, sides: Int) -> Path {
        var path = Path()
        for i in 0..<sides {
            let angle = (Double(i) / Double(sides)) * 2.0 * Double.pi - Double.pi * 0.5
            let pt = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            if i == 0 {
                path.move(to: pt)
            } else {
                path.addLine(to: pt)
            }
        }
        path.closeSubpath()
        return path
    }

    private func drawCategoryMotif(
        context: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        color: Color,
        variant: Int
    ) {
        switch definition.category {
        case .focus:
            // 同心瞄准环与星核
            let rings = min(3, max(1, variant + 1))
            for idx in 0..<rings {
                let r = radius * (1.0 - Double(idx) * 0.28)
                let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
                context.stroke(Path(ellipseIn: rect), with: .color(color), lineWidth: 1.6)
            }
            let dotR = max(2.5, radius * 0.18)
            context.fill(
                Path(ellipseIn: CGRect(x: center.x - dotR, y: center.y - dotR, width: dotR * 2, height: dotR * 2)),
                with: .color(color)
            )

        case .streak:
            // 放射火焰棱柱射线
            let rays = 6 + variant * 2
            var path = Path()
            for r in 0..<rays {
                let a = (Double(r) / Double(rays)) * 2.0 * Double.pi - Double.pi * 0.5
                let len = (r % 2 == 0) ? radius : radius * 0.45
                let pt = CGPoint(x: center.x + cos(a) * len, y: center.y + sin(a) * len)
                if r == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            path.closeSubpath()
            context.stroke(path, with: .color(color), lineWidth: 1.6)
            context.fill(path, with: .color(color.opacity(0.25)))

        case .soundscape:
            // 对称五柱声波频谱
            let heights: [CGFloat] = [0.42, 0.78, 1.0, 0.72, 0.46]
            let spacing = (radius * 1.6) / 5.0
            let startX = center.x - spacing * 2.0
            for (idx, hFactor) in heights.enumerated() {
                let x = startX + CGFloat(idx) * spacing
                let barH = radius * 1.45 * hFactor
                let bar = Path(
                    roundedRect: CGRect(x: x - 1.6, y: center.y - barH * 0.5, width: 3.2, height: barH),
                    cornerRadius: 1.5
                )
                context.fill(bar, with: .color(color))
            }

        case .breathing:
            // 四瓣叶呼吸曼陀罗
            for lobe in 0..<4 {
                let angle = Double(lobe) * Double.pi * 0.5
                let offset = radius * 0.34
                let cx = center.x + cos(angle) * offset
                let cy = center.y + sin(angle) * offset
                let r = radius * 0.52
                let rect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
                context.stroke(Path(ellipseIn: rect), with: .color(color), lineWidth: 1.4)
            }

        case .program:
            // 阶梯弧线峰峦图腾
            var path = Path()
            let steps = 4
            for s in 0...steps {
                let x = center.x - radius + (CGFloat(s) / CGFloat(steps)) * radius * 2.0
                let y = center.y + radius * 0.55 - (CGFloat(s % 2 == 0 ? s : s + 1) / CGFloat(steps + 1)) * radius * 1.15
                if s == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
            }
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round))

        case .ritual:
            // 弦月与星芒复合印记
            let moonR = radius * 0.78
            let rect = CGRect(x: center.x - moonR, y: center.y - moonR, width: moonR * 2, height: moonR * 2)
            var arc = Path()
            arc.addArc(center: center, radius: moonR, startAngle: .degrees(-50), endAngle: .degrees(215), clockwise: false)
            context.stroke(arc, with: .color(color), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            _ = rect
            let starR = max(2.2, radius * 0.22)
            context.fill(
                Path(ellipseIn: CGRect(x: center.x + moonR * 0.45 - starR, y: center.y - moonR * 0.45 - starR, width: starR * 2, height: starR * 2)),
                with: .color(color)
            )
        }
    }
}
