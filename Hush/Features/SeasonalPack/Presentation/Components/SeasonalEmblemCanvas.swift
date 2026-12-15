import SwiftUI

/// 【职责说明】：基于四季自然意象（春苔芽、夏萤点、秋枫脉、冬雪棱）与四主题色彩实时绘制程序化季节图腾画布，兼顾 `reduceMotion` 静止优雅呈现。
/// 【设计模式】：程序化矢量图腾组件（Procedural Seasonal Emblem Canvas）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题适配原则与零静态图片依赖原则。
public struct SeasonalEmblemCanvas: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let season: HushSeason
    private let isActive: Bool
    private let size: CGFloat

    /// 【业务意图】：按四季与激活态绘制矢量纹章。
    /// 【边界条件】：在无动画或 `reduceMotion == true` 时完全稳态展示。
    /// 【副作用】：纯视图绘制。
    public init(season: HushSeason, isActive: Bool = true, size: CGFloat = 76) {
        self.season = season
        self.isActive = isActive
        self.size = size
    }

    public var body: some View {
        let accent: Color = {
            switch season {
            case .spring: return theme.colors.accentBotanical
            case .summer: return theme.colors.accentMist
            case .autumn: return theme.colors.accentAmber
            case .winter: return theme.colors.accentGlow
            }
        }()

        ZStack {
            Canvas { context, canvasSize in
                let center = CGPoint(x: canvasSize.width * 0.5, y: canvasSize.height * 0.5)
                let radius = min(canvasSize.width, canvasSize.height) * 0.44

                let ringRect = CGRect(
                    x: center.x - radius,
                    y: center.y - radius,
                    width: radius * 2,
                    height: radius * 2
                )
                context.fill(
                    Path(ellipseIn: ringRect),
                    with: .color(isActive ? accent.opacity(0.15) : theme.colors.surfaceRecessed)
                )
                context.stroke(
                    Path(ellipseIn: ringRect),
                    with: .color(isActive ? accent.opacity(0.75) : theme.colors.borderSubtle),
                    style: StrokeStyle(lineWidth: isActive ? 1.8 : 1.0)
                )

                // 四季几何意象放射线
                let spokes = season == .winter ? 6 : (season == .autumn ? 5 : 4)
                for idx in 0..<spokes {
                    let angle = -.pi / 2 + (2.0 * .pi * Double(idx) / Double(spokes))
                    let p0 = CGPoint(
                        x: center.x + cos(angle) * (radius * 0.46),
                        y: center.y + sin(angle) * (radius * 0.46)
                    )
                    let p1 = CGPoint(
                        x: center.x + cos(angle) * (radius * 0.88),
                        y: center.y + sin(angle) * (radius * 0.88)
                    )
                    var spoke = Path()
                    spoke.move(to: p0)
                    spoke.addLine(to: p1)
                    context.stroke(
                        spoke,
                        with: .color(accent.opacity(isActive ? 0.55 : 0.2)),
                        style: StrokeStyle(lineWidth: 1.4, lineCap: .round)
                    )

                    if season == .summer && isActive {
                        let dotRect = CGRect(x: p1.x - 2.2, y: p1.y - 2.2, width: 4.4, height: 4.4)
                        context.fill(Path(ellipseIn: dotRect), with: .color(accent))
                    }
                }
            }

            Image(systemName: season.symbolName)
                .font(.system(size: size * 0.34, weight: .semibold))
                .foregroundStyle(isActive ? accent : theme.colors.textMuted)
                .scaleEffect((isActive && !reduceMotion) ? 1.02 : 1.0)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
