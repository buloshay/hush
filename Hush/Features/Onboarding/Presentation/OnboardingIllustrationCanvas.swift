import SwiftUI

/// 【职责说明】：为首次启动引导页提供全程序化绘制的「夜幕声屿」动态声学插画，严禁使用静态位图素材或系统占位图标堆砌。
/// 【设计模式】：策略绘制分发（Procedural Illustration Renderer）+ 减弱动态效果适配。
/// 【设计原则】：遵循单一职责原则(SRP)与无障碍减弱动态效果规范（Reduce Motion 自动停帧静置）。
public struct OnboardingIllustrationCanvas: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let kind: OnboardingIllustrationKind
    private let accent: OnboardingAccentTone

    /// 【业务意图】：初始化引导页程序化插画画布。
    /// 【边界条件】：当系统开启 `accessibilityReduceMotion` 时自动冻结时间相位，呈现安静的精密矢量静态画面。
    /// 【副作用】：在正常模式下以 24fps 驱动平滑 `Canvas` 渲染。
    public init(
        kind: OnboardingIllustrationKind,
        accent: OnboardingAccentTone
    ) {
        self.kind = kind
        self.accent = accent
    }

    public var body: some View {
        let shouldAnimate = !reduceMotion
        let primaryColor = accent == .amber ? theme.colors.accentAmber : theme.colors.accentMist
        let secondaryColor = accent == .amber ? theme.colors.accentMist : theme.colors.accentAmber

        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !shouldAnimate)) { timeline in
            let time = shouldAnimate ? timeline.date.timeIntervalSinceReferenceDate : 0.0
            let colors = theme.colors

            Canvas(rendersAsynchronously: true) { context, size in
                guard size.width > 40, size.height > 40 else { return }
                drawBackdropHalo(context: &context, size: size, primary: primaryColor)

                switch kind {
                case .proceduralSynth:
                    drawProceduralSynth(
                        context: &context,
                        size: size,
                        time: time,
                        primary: primaryColor,
                        secondary: secondaryColor,
                        colors: colors
                    )
                case .focusSanctuary:
                    drawFocusSanctuary(
                        context: &context,
                        size: size,
                        time: time,
                        primary: primaryColor,
                        secondary: secondaryColor,
                        colors: colors
                    )
                case .systemEcosystem:
                    drawSystemEcosystem(
                        context: &context,
                        size: size,
                        time: time,
                        primary: primaryColor,
                        secondary: secondaryColor,
                        colors: colors
                    )
                }
            }
        }
        .frame(height: 220)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    // MARK: - 3 组程序化声屿插画算法

    /// 绘制中央底层柔光声学晕圈（随当前主题氛围亮度自适应调节）
    private func drawBackdropHalo(context: inout GraphicsContext, size: CGSize, primary: Color) {
        let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
        let radius = min(size.width, size.height) * 0.48
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        let peakOpacity = theme.isLight ? 0.22 : 0.18
        let glowColor = theme.colors.accentGlow
        context.fill(
            Path(ellipseIn: rect),
            with: .radialGradient(
                Gradient(colors: [
                    glowColor.opacity(peakOpacity * 0.65),
                    primary.opacity(0.06),
                    Color.clear
                ]),
                center: center,
                startRadius: 8,
                endRadius: radius
            )
        )
    }

    /// 第 1 页：9 轨谐振声学同心环与双层实时合成正弦丝带
    private func drawProceduralSynth(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        primary: Color,
        secondary: Color,
        colors: HushColorTokens
    ) {
        let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
        let baseR = min(size.width, size.height) * 0.36

        for ring in 0..<3 {
            let r = baseR * (0.48 + Double(ring) * 0.24) + sin(time * 1.1 + Double(ring)) * 2.5
            let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
            context.stroke(
                Path(ellipseIn: rect),
                with: .color((ring == 1 ? secondary : primary).opacity(0.28 - Double(ring) * 0.06)),
                lineWidth: 1.2
            )
        }

        // 双层交织声波带
        let steps = 64
        for layer in 0..<2 {
            var path = Path()
            let amp = layer == 0 ? 24.0 : 14.0
            let freq = layer == 0 ? 2.6 : 4.1
            let speed = layer == 0 ? 1.5 : -1.1
            for s in 0...steps {
                let u = Double(s) / Double(steps)
                let envelope = sin(u * Double.pi)
                let x = size.width * 0.10 + u * (size.width * 0.80)
                let y = center.y + sin(u * freq * Double.pi * 2.0 + time * speed) * amp * envelope
                if s == 0 {
                    path.move(to: CGPoint(x: x, y: y))
                } else {
                    path.addLine(to: CGPoint(x: x, y: y))
                }
            }
            context.stroke(
                path,
                with: .color((layer == 0 ? primary : secondary).opacity(layer == 0 ? 0.92 : 0.62)),
                style: StrokeStyle(lineWidth: layer == 0 ? 2.4 : 1.5, lineCap: .round)
            )
        }

        // 底部 9 枚频谱刻度微点
        for idx in 0..<9 {
            let u = Double(idx) / 8.0
            let x = size.width * 0.24 + u * (size.width * 0.52)
            let h = 10.0 + 18.0 * abs(sin(time * 2.2 + Double(idx) * 0.7))
            let barRect = CGRect(x: x - 2, y: size.height * 0.80 - h * 0.5, width: 4, height: h)
            context.fill(
                Path(roundedRect: barRect, cornerRadius: 2),
                with: .color((idx % 2 == 0 ? primary : colors.textSecondary).opacity(0.68))
            )
        }
    }

    /// 第 2 页：精密 36 刻度声学仪盘弧线、发光追踪点与渐弱助眠水波
    private func drawFocusSanctuary(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        primary: Color,
        secondary: Color,
        colors: HushColorTokens
    ) {
        let center = CGPoint(x: size.width * 0.5, y: size.height * 0.48)
        let dialR = min(size.width, size.height) * 0.34

        for tick in 0..<36 {
            let angle = (Double(tick) / 36.0) * 2.0 * Double.pi - Double.pi * 0.5
            let isMajor = tick % 3 == 0
            let inner = dialR * (isMajor ? 0.88 : 0.93)
            let outer = dialR * 1.02
            var line = Path()
            line.move(to: CGPoint(x: center.x + cos(angle) * inner, y: center.y + sin(angle) * inner))
            line.addLine(to: CGPoint(x: center.x + cos(angle) * outer, y: center.y + sin(angle) * outer))
            context.stroke(
                line,
                with: .color(colors.textMuted.opacity(isMajor ? 0.65 : 0.28)),
                style: StrokeStyle(lineWidth: isMajor ? 1.8 : 1.0, lineCap: .round)
            )
        }

        let sweepProgress = 0.68 + 0.08 * sin(time * 0.8)
        let startAngle = Angle.degrees(-90)
        let endAngle = Angle.degrees(-90 + 360 * sweepProgress)
        var arc = Path()
        arc.addArc(center: center, radius: dialR * 0.78, startAngle: startAngle, endAngle: endAngle, clockwise: false)
        context.stroke(
            arc,
            with: .color(primary.opacity(0.92)),
            style: StrokeStyle(lineWidth: 3.4, lineCap: .round)
        )

        let dotRad = endAngle.radians
        let dotCenter = CGPoint(
            x: center.x + cos(dotRad) * (dialR * 0.78),
            y: center.y + sin(dotRad) * (dialR * 0.78)
        )
        let dotRect = CGRect(x: dotCenter.x - 5, y: dotCenter.y - 5, width: 10, height: 10)
        context.fill(Path(ellipseIn: dotRect), with: .color(colors.textPrimary))

        // 内圈三音阶共鸣环（象征钵铃提示音与渐弱淡出）
        for idx in 0..<2 {
            let phase = (time * 0.32 + Double(idx) * 0.5).truncatingRemainder(dividingBy: 1.0)
            let r = dialR * (0.28 + 0.36 * phase)
            let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
            context.stroke(
                Path(ellipseIn: rect),
                with: .color(secondary.opacity((1.0 - phase) * 0.45)),
                lineWidth: 1.4
            )
        }
    }

    /// 第 3 页：灵动岛胶囊、桌面小组件轮廓与本地加密护盾脉冲
    private func drawSystemEcosystem(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        primary: Color,
        secondary: Color,
        colors: HushColorTokens
    ) {
        let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)

        // 顶部象征灵动岛胶囊
        let islandW: CGFloat = 132
        let islandH: CGFloat = 34
        let islandRect = CGRect(
            x: center.x - islandW * 0.5,
            y: size.height * 0.16,
            width: islandW,
            height: islandH
        )
        context.fill(
            Path(roundedRect: islandRect, cornerRadius: islandH * 0.5),
            with: .color(colors.canvasDeep)
        )
        context.stroke(
            Path(roundedRect: islandRect, cornerRadius: islandH * 0.5),
            with: .color(primary.opacity(0.65)),
            lineWidth: 1.4
        )
        let dotR: CGFloat = 4 + CGFloat(sin(time * 2.2) * 1.0)
        let islandDot = CGRect(
            x: islandRect.minX + 14 - dotR,
            y: islandRect.midY - dotR,
            width: dotR * 2,
            height: dotR * 2
        )
        context.fill(Path(ellipseIn: islandDot), with: .color(primary))

        // 左右两张悬浮小组件玻璃面板轮廓
        let cardOffsets: [(CGFloat, CGFloat, Color)] = [
            (-54, 10, primary),
            (54, 18, secondary)
        ]
        for (dx, dy, tint) in cardOffsets {
            let floatY = sin(time * 1.4 + Double(dx)) * 3.0
            let cardRect = CGRect(
                x: center.x + dx - 44,
                y: center.y + dy + floatY - 30,
                width: 88,
                height: 68
            )
            context.fill(
                Path(roundedRect: cardRect, cornerRadius: 16),
                with: .color(colors.surfacePrimary.opacity(0.95))
            )
            context.stroke(
                Path(roundedRect: cardRect, cornerRadius: 16),
                with: .color(tint.opacity(0.45)),
                lineWidth: 1.2
            )
            let barRect = CGRect(x: cardRect.minX + 12, y: cardRect.minY + 14, width: 32, height: 5)
            context.fill(Path(roundedRect: barRect, cornerRadius: 2.5), with: .color(tint.opacity(0.85)))
            let subBarRect = CGRect(x: cardRect.minX + 12, y: cardRect.minY + 26, width: 52, height: 4)
            context.fill(Path(roundedRect: subBarRect, cornerRadius: 2), with: .color(colors.textMuted.opacity(0.5)))
        }
    }
}
