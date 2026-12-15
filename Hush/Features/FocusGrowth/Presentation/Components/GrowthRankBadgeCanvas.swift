import SwiftUI

/// 【职责说明】：基于 `GrowthRankTier` 阶梯边数与四主题色调程序化绘制 Lv.1「初闻声屿」至 Lv.10「声屿主理人」几何徽章 Canvas，用于成长中心与成就收藏馆双场景复用。
/// 【设计模式】：纯矢量程序化徽章组件（Procedural Geometric Emblem Canvas）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题适配原则与零位图资源准则。
public struct GrowthRankBadgeCanvas: View {
    @Environment(\.hushTheme) private var theme

    private let tier: GrowthRankTier
    private let isUnlocked: Bool
    private let size: CGFloat

    /// 【业务意图】：按等级与解锁态渲染几何多边形图腾徽章。
    /// 【边界条件】：未解锁态自动降低描边饱和度以区分已达成荣誉。
    /// 【副作用】：纯视图渲染。
    public init(tier: GrowthRankTier, isUnlocked: Bool, size: CGFloat = 68) {
        self.tier = tier
        self.isUnlocked = isUnlocked
        self.size = size
    }

    public var body: some View {
        let tierAccent: Color = {
            if !isUnlocked { return theme.colors.textMuted }
            switch tier.level {
            case 1...3: return theme.colors.accentMist
            case 4...6: return theme.colors.accentBotanical
            case 7...9: return theme.colors.accentAmber
            default: return theme.colors.accentGlow
            }
        }()

        ZStack {
            Canvas { context, canvasSize in
                let center = CGPoint(x: canvasSize.width * 0.5, y: canvasSize.height * 0.5)
                let outerRadius = min(canvasSize.width, canvasSize.height) * 0.45
                let innerRadius = outerRadius * 0.78
                let sides = tier.polygonSides

                let outerPoly = regularPolygon(center: center, radius: outerRadius, sides: sides)
                let innerPoly = regularPolygon(center: center, radius: innerRadius, sides: sides, angleOffset: .pi / Double(sides))

                context.fill(
                    outerPoly,
                    with: .color(isUnlocked ? tierAccent.opacity(0.16) : theme.colors.surfaceRecessed.opacity(0.7))
                )
                context.stroke(
                    outerPoly,
                    with: .color(isUnlocked ? tierAccent.opacity(0.85) : theme.colors.borderSubtle),
                    style: StrokeStyle(lineWidth: isUnlocked ? 2.0 : 1.0, lineJoin: .round)
                )

                // 高阶等级绘制内切谐波正多边形
                if tier.level >= 4 {
                    context.stroke(
                        innerPoly,
                        with: .color(tierAccent.opacity(isUnlocked ? 0.45 : 0.2)),
                        style: StrokeStyle(lineWidth: 1.1, dash: tier.level >= 8 ? [] : [3, 3])
                    )
                }

                // 顶点高光钉点
                if isUnlocked && tier.level >= 2 {
                    for i in 0..<sides {
                        let angle = -.pi / 2 + (2.0 * .pi * Double(i) / Double(sides))
                        let vx = center.x + cos(angle) * outerRadius
                        let vy = center.y + sin(angle) * outerRadius
                        let dot = CGRect(x: vx - 1.8, y: vy - 1.8, width: 3.6, height: 3.6)
                        context.fill(Path(ellipseIn: dot), with: .color(tierAccent))
                    }
                }
            }

            VStack(spacing: 1) {
                Image(systemName: tier.emblemSymbolName)
                    .font(.system(size: size * 0.28, weight: .semibold))
                    .foregroundStyle(isUnlocked ? tierAccent : theme.colors.textMuted.opacity(0.7))

                Text("L\(tier.level)")
                    .font(.system(size: max(9, size * 0.14), weight: .bold, design: .monospaced))
                    .foregroundStyle(isUnlocked ? theme.colors.textPrimary : theme.colors.textMuted)
            }
        }
        .frame(width: size, height: size)
        .opacity(isUnlocked ? 1.0 : 0.62)
        .accessibilityHidden(true)
    }

    private func regularPolygon(center: CGPoint, radius: CGFloat, sides: Int, angleOffset: Double = 0) -> Path {
        let count = max(3, sides)
        var path = Path()
        for i in 0..<count {
            let angle = -.pi / 2 + angleOffset + (2.0 * .pi * Double(i) / Double(count))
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
}
