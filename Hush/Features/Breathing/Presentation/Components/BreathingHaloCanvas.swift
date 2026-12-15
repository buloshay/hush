import SwiftUI

/// 【职责说明】：程序化绘制的呼吸律动光晕画布，响应呼吸引导状态机的相位扩张/屏息/收缩缩放，完整适配系统 Reduce Motion 降级要求。
/// 【设计模式】：纯渲染 Canvas 动效视图（Procedural Canvas Visualizer）。
/// 【设计原则】：遵循单一职责原则(SRP)与高刷低功耗绘制规范，全部配色均读取 `HushTheme`。
public struct BreathingHaloCanvas: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let state: BreathingSessionState
    private let phaseKind: BreathingPhaseKind
    private let expansionScale: Double
    private let phaseProgress: Double
    private let remainingSecondsText: String
    private let cueTitle: String

    /// 【业务意图】：装配实时呼吸律动光晕可视化组件。
    /// 【边界条件】：当系统开启减少动态效果时仅展示高对比度静谧指示环而不跑频闪动画。
    /// 【副作用】：纯 Canvas 图形渲染。
    public init(
        state: BreathingSessionState,
        phaseKind: BreathingPhaseKind,
        expansionScale: Double,
        phaseProgress: Double,
        remainingSecondsText: String,
        cueTitle: String
    ) {
        self.state = state
        self.phaseKind = phaseKind
        self.expansionScale = expansionScale
        self.phaseProgress = phaseProgress
        self.remainingSecondsText = remainingSecondsText
        self.cueTitle = cueTitle
    }

    public var body: some View {
        let accent = phaseAccentColor

        ZStack {
            Canvas { context, size in
                let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                let maxRadius = min(size.width, size.height) * 0.44
                let coreRadius = maxRadius * max(0.32, expansionScale)

                // 外圈参考刻度轨
                let guideRect = CGRect(
                    x: center.x - maxRadius,
                    y: center.y - maxRadius,
                    width: maxRadius * 2,
                    height: maxRadius * 2
                )
                context.stroke(
                    Path(ellipseIn: guideRect),
                    with: .color(theme.colors.borderSubtle),
                    style: StrokeStyle(lineWidth: 1, dash: [3, 6])
                )

                // 当前相位进度弧线
                if state == .running || state == .paused {
                    let progressRadius = maxRadius + 8
                    var arc = Path()
                    arc.addArc(
                        center: center,
                        radius: progressRadius,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(-90 + 360 * phaseProgress),
                        clockwise: false
                    )
                    context.stroke(
                        arc,
                        with: .color(accent.opacity(0.85)),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round)
                    )
                }

                // 多层呼吸谐振光晕（Reduce Motion 开启时简化为单一稳态环）
                let ringCount = reduceMotion ? 1 : 4
                for idx in 0..<ringCount {
                    let factor = 1.0 - Double(idx) * 0.14
                    let r = coreRadius * factor
                    let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
                    let alpha = reduceMotion ? 0.16 : max(0.05, 0.20 - Double(idx) * 0.04)

                    if idx == 0 {
                        context.fill(
                            Path(ellipseIn: rect),
                            with: .radialGradient(
                                Gradient(colors: [
                                    accent.opacity(alpha * 1.45),
                                    accent.opacity(alpha * 0.45),
                                    accent.opacity(0.02)
                                ]),
                                center: center,
                                startRadius: r * 0.12,
                                endRadius: r
                            )
                        )
                    }

                    context.stroke(
                        Path(ellipseIn: rect),
                        with: .color(accent.opacity(0.55 - Double(idx) * 0.11)),
                        lineWidth: idx == 0 ? 1.8 : 1.0
                    )
                }

                // 屏息时的微光节点刻度点
                if !reduceMotion && (phaseKind == .holdAfterInhale || phaseKind == .holdAfterExhale) && state == .running {
                    let dots = 12
                    for d in 0..<dots {
                        let angle = (Double(d) / Double(dots)) * 2.0 * Double.pi + phaseProgress * Double.pi * 0.5
                        let px = center.x + cos(angle) * (coreRadius + 5)
                        let py = center.y + sin(angle) * (coreRadius + 5)
                        let dotRect = CGRect(x: px - 2, y: py - 2, width: 4, height: 4)
                        context.fill(Path(ellipseIn: dotRect), with: .color(accent.opacity(0.75)))
                    }
                }
            }

            // 中心高对比文字与等宽相位倒计时
            VStack(spacing: 6) {
                Text(cueTitle)
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)

                Text(remainingSecondsText)
                    .font(.system(size: 38, weight: .semibold, design: .monospaced))
                    .foregroundStyle(accent)
                    .contentTransition(.numericText())
            }
            .multilineTextAlignment(.center)
        }
        .frame(height: 290)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(cueTitle)，剩余 \(remainingSecondsText) 秒")
    }

    private var phaseAccentColor: Color {
        switch phaseKind {
        case .inhale, .holdAfterInhale:
            return theme.colors.accentMist
        case .exhale, .holdAfterExhale:
            return theme.colors.accentAmber
        }
    }
}
