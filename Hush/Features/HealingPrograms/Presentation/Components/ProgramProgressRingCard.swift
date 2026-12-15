import SwiftUI

/// 【职责说明】：程序化绘制的疗愈计划进度圆环徽章与完成比例展示卡。
/// 【设计模式】：纯渲染 Canvas 指示组件（Procedural Progress Ring Component）。
/// 【设计原则】：遵循单一职责原则(SRP)与夜幕声屿设计令牌一致性。
public struct ProgramProgressRingCard: View {
    @Environment(\.hushTheme) private var theme

    private let progress: Double
    private let completedCount: Int
    private let totalCount: Int
    private let streakDays: Int
    private let accentColor: Color

    /// 【业务意图】：绘制疗愈计划完成环形进度及连续打卡徽标。
    /// 【边界条件】：百分比自动限制在 `0% ~ 100%`。
    /// 【副作用】：纯声明式渲染。
    public init(
        progress: Double,
        completedCount: Int,
        totalCount: Int,
        streakDays: Int,
        accentColor: Color
    ) {
        self.progress = min(max(progress, 0.0), 1.0)
        self.completedCount = max(0, completedCount)
        self.totalCount = max(1, totalCount)
        self.streakDays = max(0, streakDays)
        self.accentColor = accentColor
    }

    public var body: some View {
        HStack(spacing: theme.spacing.md) {
            ZStack {
                Canvas { context, size in
                    let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                    let radius = min(size.width, size.height) * 0.42
                    let trackRect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)

                    context.stroke(
                        Path(ellipseIn: trackRect),
                        with: .color(theme.colors.borderSubtle),
                        lineWidth: 6
                    )

                    if progress > 0.001 {
                        var arc = Path()
                        arc.addArc(
                            center: center,
                            radius: radius,
                            startAngle: .degrees(-90),
                            endAngle: .degrees(-90 + 360 * progress),
                            clockwise: false
                        )
                        context.stroke(
                            arc,
                            with: .color(accentColor),
                            style: StrokeStyle(lineWidth: 6, lineCap: .round)
                        )
                    }
                }

                Text("\(Int((progress * 100).rounded()))%")
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(theme.colors.textPrimary)
            }
            .frame(width: 68, height: 68)

            VStack(alignment: .leading, spacing: 5) {
                Text("已完成 \(completedCount) / \(totalCount) 天")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)

                HStack(spacing: 8) {
                    AcousticBadge(
                        text: streakDays > 0 ? "连续打卡 \(streakDays) 天" : "尚未开启打卡",
                        tone: streakDays > 0 ? .amber : .neutral,
                        showsIndicatorDot: streakDays > 0
                    )

                    if completedCount >= totalCount {
                        AcousticBadge(text: "已圆满", tone: .mist, showsIndicatorDot: false)
                    }
                }
            }
            Spacer()
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }
}
