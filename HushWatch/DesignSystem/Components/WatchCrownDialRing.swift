import SwiftUI

/// 【职责说明】：专为 Apple Watch 圆角矩形屏幕重设计的机械表盘刻度圆环控件，结合 Canvas 细腻刻度、琥珀进度弧及表冠交互视觉，并原生适配常亮息屏（Always-On / `isLuminanceReduced`）。
/// 【设计模式】：纯展示渲染组件（Procedural Canvas Dial View）。
/// 【设计原则】：遵循单一职责原则(SRP)与硬件友好渲染原则。
public struct WatchCrownDialRing: View {
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    private let progress: Double
    private let centerHeadline: String
    private let centerSubtitle: String
    private let theme: any WatchThemeProtocol
    private let accentOverride: Color?
    private let isPulsing: Bool

    /// 【业务意图】：构造表盘机械刻度环，展现专注倒计时、伴眠进度或目标完成率。
    /// 【边界条件】：`progress` 自动钳位至 `0.0 ... 1.0`；AOD 抬腕前低亮度下自动降为细线低功耗轮廓。
    /// 【副作用】：纯渲染，无业务状态改变。
    public init(
        progress: Double,
        centerHeadline: String,
        centerSubtitle: String,
        theme: any WatchThemeProtocol,
        accentOverride: Color? = nil,
        isPulsing: Bool = false
    ) {
        self.progress = min(1.0, max(0.0, progress))
        self.centerHeadline = centerHeadline
        self.centerSubtitle = centerSubtitle
        self.theme = theme
        self.accentOverride = accentOverride
        self.isPulsing = isPulsing
    }

    public var body: some View {
        let activeColor = accentOverride ?? theme.accent
        ZStack {
            Canvas { context, size in
                let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                let radius = min(size.width, size.height) * 0.44
                let tickCount = 36

                for index in 0..<tickCount {
                    let angle = Angle.degrees(Double(index) * (360.0 / Double(tickCount)) - 90.0)
                    let isMajor = index % 3 == 0
                    let innerR = radius - (isMajor ? 7.0 : 4.0)
                    let start = CGPoint(
                        x: center.x + cos(angle.radians) * innerR,
                        y: center.y + sin(angle.radians) * innerR
                    )
                    let end = CGPoint(
                        x: center.x + cos(angle.radians) * radius,
                        y: center.y + sin(angle.radians) * radius
                    )
                    var tickPath = Path()
                    tickPath.move(to: start)
                    tickPath.addLine(to: end)
                    let threshold = Double(index) / Double(tickCount)
                    let tickColor = threshold <= progress && progress > 0
                        ? activeColor.opacity(isLuminanceReduced ? 0.55 : (isMajor ? 0.92 : 0.65))
                        : theme.textMuted.opacity(isMajor ? 0.40 : 0.20)
                    context.stroke(
                        tickPath,
                        with: .color(tickColor),
                        lineWidth: isMajor ? 1.8 : 1.0
                    )
                }

                // 外环基轨
                var baseArc = Path()
                baseArc.addArc(
                    center: center,
                    radius: radius - 11.5,
                    startAngle: .degrees(-90),
                    endAngle: .degrees(270),
                    clockwise: false
                )
                context.stroke(
                    baseArc,
                    with: .color(theme.surfaceElevated.opacity(isLuminanceReduced ? 0.35 : 0.85)),
                    style: StrokeStyle(lineWidth: 5.5, lineCap: .round)
                )

                // 动态进度亮弧
                if progress > 0.002 {
                    var activeArc = Path()
                    activeArc.addArc(
                        center: center,
                        radius: radius - 11.5,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(-90.0 + progress * 360.0),
                        clockwise: false
                    )
                    if !isLuminanceReduced {
                        context.stroke(
                            activeArc,
                            with: .color(activeColor.opacity(0.28)),
                            style: StrokeStyle(lineWidth: 10.0, lineCap: .round)
                        )
                    }
                    context.stroke(
                        activeArc,
                        with: .color(activeColor.opacity(isLuminanceReduced ? 0.65 : 1.0)),
                        style: StrokeStyle(lineWidth: 5.5, lineCap: .round)
                    )
                }
            }

            VStack(spacing: 2) {
                Text(centerHeadline)
                    .font(.system(.title3, design: .monospaced).weight(.semibold))
                    .foregroundStyle(isLuminanceReduced ? theme.textSecondary : theme.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text(centerSubtitle)
                    .font(.system(.caption2, design: .rounded).weight(.medium))
                    .foregroundStyle(isPulsing ? activeColor : theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 18)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}
