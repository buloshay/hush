import SwiftUI

/// 【职责说明】：完全自定义的「夜幕声屿」精密声学计时仪盘，通过 Canvas 与 TimelineView 绘制 60 刻度环、呼吸声波脉冲与发光弧形进度。
/// 【设计模式】：纯程序化绘图组件（Procedural Canvas Dial）。
/// 【设计原则】：遵循单一职责原则(SRP)与去系统默认 UI 原则，替代普通文本或系统 `ProgressView`。
public struct AcousticChronoDial: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let formattedTime: String
    private let statusLabel: String
    private let subtitleLabel: String
    private let progress: Double
    private let isAnimating: Bool
    private let accentColor: Color

    /// 【业务意图】：构建定制声学计时圆盘。
    /// 【边界条件】：`progress` 裁剪至 `0.0...1.0`；非运行态暂停内部高频重绘以省电。
    /// 【副作用】：`isAnimating` 为真时以 24fps 驱动圆盘脉冲呼吸动效。
    public init(
        formattedTime: String,
        statusLabel: String,
        subtitleLabel: String,
        progress: Double,
        isAnimating: Bool,
        accentColor: Color
    ) {
        self.formattedTime = formattedTime
        self.statusLabel = statusLabel
        self.subtitleLabel = subtitleLabel
        self.progress = min(max(progress.isFinite ? progress : 0.0, 0.0), 1.0)
        self.isAnimating = isAnimating
        self.accentColor = accentColor
    }

    public var body: some View {
        let shouldAnimate = isAnimating && !reduceMotion

        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !shouldAnimate)) { timeline in
            let time = shouldAnimate ? timeline.date.timeIntervalSinceReferenceDate : 0.0
            let colors = theme.colors

            ZStack {
                Canvas(rendersAsynchronously: true) { context, size in
                    drawDial(context: &context, size: size, time: time, shouldAnimate: shouldAnimate, colors: colors)
                }

                VStack(spacing: 8) {
                    Text(statusLabel)
                        .font(theme.typography.eyebrow)
                        .foregroundStyle(isAnimating ? accentColor : theme.colors.textSecondary)
                        .tracking(1.6)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    Text(formattedTime)
                        .font(.system(size: 48, weight: .light, design: .monospaced))
                        .foregroundStyle(theme.colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.62)
                        .contentTransition(.numericText())

                    Text(subtitleLabel)
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .padding(.horizontal, 28)
            }
            .frame(height: 276)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(statusLabel)，\(formattedTime)，\(subtitleLabel)")
        .accessibilityValue("已完成 \(Int((progress * 100).rounded()))%")
    }

    /// 【业务意图】：程序化绘制 60 刻度表圈、内腔动态声学呼吸波环、发光圆弧进度及末端追踪光点。
    /// 【边界条件】：尺寸过小时安全跳过。
    /// 【副作用】：向 `GraphicsContext` 写入矢量渲染指令。
    private func drawDial(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        shouldAnimate: Bool,
        colors: HushColorTokens
    ) {
        let diameter = min(size.width, size.height)
        guard diameter > 40 else { return }

        let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
        let outerRadius = diameter * 0.46
        let ringRadius = diameter * 0.39

        // 1. 外圈声学氛围晕光
        let ambientBreath = shouldAnimate ? (0.85 + 0.15 * sin(time * 1.4)) : 0.5
        let haloRect = CGRect(
            x: center.x - outerRadius,
            y: center.y - outerRadius,
            width: outerRadius * 2,
            height: outerRadius * 2
        )
        context.fill(
            Path(ellipseIn: haloRect),
            with: .radialGradient(
                Gradient(colors: [
                    accentColor.opacity(0.14 * ambientBreath),
                    accentColor.opacity(0.03),
                    Color.clear
                ]),
                center: center,
                startRadius: ringRadius * 0.35,
                endRadius: outerRadius
            )
        )

        // 2. 运行态中心慢速扩散呼吸波纹
        if shouldAnimate {
            for wave in 0..<2 {
                let phase = (time * 0.28 + Double(wave) * 0.5).truncatingRemainder(dividingBy: 1.0)
                let waveR = ringRadius * (0.46 + 0.46 * phase)
                let waveRect = CGRect(x: center.x - waveR, y: center.y - waveR, width: waveR * 2, height: waveR * 2)
                context.stroke(
                    Path(ellipseIn: waveRect),
                    with: .color(accentColor.opacity((1.0 - phase) * 0.24)),
                    lineWidth: 1.2
                )
            }
        }

        // 3. 60 枚精密机械表盘刻度
        for tick in 0..<60 {
            let isMajor = tick % 5 == 0
            let angle = (Double(tick) / 60.0) * 2.0 * Double.pi - Double.pi * 0.5
            let tickOuter = outerRadius * 0.98
            let tickInner = outerRadius * (isMajor ? 0.90 : 0.94)

            let p1 = CGPoint(
                x: center.x + cos(angle) * tickInner,
                y: center.y + sin(angle) * tickInner
            )
            let p2 = CGPoint(
                x: center.x + cos(angle) * tickOuter,
                y: center.y + sin(angle) * tickOuter
            )

            let tickProgress = Double(tick) / 60.0
            let isLit = progress > 0.001 && tickProgress <= progress

            var tickPath = Path()
            tickPath.move(to: p1)
            tickPath.addLine(to: p2)
            context.stroke(
                tickPath,
                with: .color(
                    isLit
                        ? accentColor.opacity(isMajor ? 0.95 : 0.65)
                        : colors.textMuted.opacity(isMajor ? 0.45 : 0.22)
                ),
                style: StrokeStyle(lineWidth: isMajor ? 1.8 : 1.0, lineCap: .round)
            )
        }

        // 4. 凹槽底轨圆环
        let trackRect = CGRect(
            x: center.x - ringRadius,
            y: center.y - ringRadius,
            width: ringRadius * 2,
            height: ringRadius * 2
        )
        context.stroke(
            Path(ellipseIn: trackRect),
            with: .color(colors.surfacePrimary),
            lineWidth: 8
        )
        context.stroke(
            Path(ellipseIn: trackRect),
            with: .color(colors.borderSubtle),
            lineWidth: 1
        )

        // 5. 发光弧形进度轨道与追踪光点
        if progress > 0.002 {
            let startAngle = Angle.degrees(-90)
            let endAngle = Angle.degrees(-90 + 360 * progress)

            var arcPath = Path()
            arcPath.addArc(
                center: center,
                radius: ringRadius,
                startAngle: startAngle,
                endAngle: endAngle,
                clockwise: false
            )

            context.stroke(
                arcPath,
                with: .color(accentColor.opacity(0.28)),
                style: StrokeStyle(lineWidth: 12, lineCap: .round)
            )
            context.stroke(
                arcPath,
                with: .color(accentColor),
                style: StrokeStyle(lineWidth: 5, lineCap: .round)
            )

            let headRad = endAngle.radians
            let headCenter = CGPoint(
                x: center.x + cos(headRad) * ringRadius,
                y: center.y + sin(headRad) * ringRadius
            )
            let dotRect = CGRect(x: headCenter.x - 5.5, y: headCenter.y - 5.5, width: 11, height: 11)
            context.fill(Path(ellipseIn: dotRect), with: .color(colors.textPrimary))
            context.stroke(Path(ellipseIn: dotRect), with: .color(accentColor), lineWidth: 2.0)
        }
    }
}
