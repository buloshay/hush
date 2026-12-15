import SwiftUI

/// 【职责说明】：将专注完成庆祝摘要渲染为 360×480 品牌成就海报长图（程序化星轨光环 + 有效时长 + 连胜 + 伴随声景）。
/// 【设计模式】：纯渲染离屏兼容海报视图（Offscreen-Ready Completion Poster View）。
/// 【设计原则】：遵循单一职责原则(SRP)与零异步闪烁渲染原则。
public struct FocusCompletionSharePosterView: View {
    private let data: FocusCompletionShareCardData
    private let style: SharePosterStyle

    /// 【业务意图】：构建用于预览与高分 PNG 导出的专注成就分享海报。
    /// 【边界条件】：固定参考尺寸 `360 × 480`。
    /// 【副作用】：纯声明式绘图。
    public init(
        data: FocusCompletionShareCardData,
        style: SharePosterStyle = .nocturnalAtelier
    ) {
        self.data = data
        self.style = style
    }

    public var body: some View {
        let posterTheme = style.theme
        let c = posterTheme.colors
        let accent = c.accentAmber
        let cornerRadius = max(8, posterTheme.spacing.panelRadius - 6)

        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("HUSH · \(posterTheme.themeID.englishSubtitle)")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent)
                    .tracking(1.6)
                Spacer()
                Text("完成度 \(data.completionPercentage)%")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(c.onAccentText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(accent))
            }

            // 中央程序化同心轨道仪盘画布
            ZStack {
                Canvas { context, size in
                    let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                    let maxR = min(size.width, size.height) * 0.44

                    context.fill(
                        Path(CGRect(origin: .zero, size: size)),
                        with: .radialGradient(
                            Gradient(colors: [
                                c.accentGlow.opacity(posterTheme.isLight ? 0.15 : 0.22),
                                c.surfaceRecessed
                            ]),
                            center: center,
                            startRadius: 6,
                            endRadius: maxR * 1.4
                        )
                    )

                    for ring in 0..<4 {
                        let r = maxR * (1.0 - Double(ring) * 0.19)
                        let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
                        context.stroke(
                            Path(ellipseIn: rect),
                            with: .color(accent.opacity(0.22 + Double(ring) * 0.14)),
                            lineWidth: ring == 0 ? 1.5 : 1.0
                        )
                    }

                    var progressArc = Path()
                    let arcR = maxR * 0.90
                    progressArc.addArc(
                        center: center,
                        radius: arcR,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(-90 + 360.0 * Double(data.completionPercentage) / 100.0),
                        clockwise: false
                    )
                    context.stroke(
                        progressArc,
                        with: .color(accent),
                        style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                    )
                }

                VStack(spacing: 4) {
                    Text(data.durationText)
                        .font(.system(size: 34, weight: .bold, design: .monospaced))
                        .foregroundStyle(c.textPrimary)
                    Text("安静专注落定")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(c.textSecondary)
                }
            }
            .frame(height: 196)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(c.borderSubtle, lineWidth: posterTheme.surfaceStyle.panelBorderWidth)
            )

            // 指标组合卡片
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("伴随声景")
                        .font(.system(size: 11))
                        .foregroundStyle(c.textSecondary)
                    Text(data.soundscapeName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(c.textPrimary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: posterTheme.spacing.wellRadius, style: .continuous)
                        .fill(c.surfacePrimary)
                        .overlay(
                            RoundedRectangle(cornerRadius: posterTheme.spacing.wellRadius, style: .continuous)
                                .strokeBorder(c.borderSubtle, lineWidth: 0.8)
                        )
                )

                VStack(alignment: .trailing, spacing: 4) {
                    Text("当前连胜")
                        .font(.system(size: 11))
                        .foregroundStyle(c.textSecondary)
                    Text("\(data.streakDays) 天")
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(accent)
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: posterTheme.spacing.wellRadius, style: .continuous)
                        .fill(c.surfacePrimary)
                        .overlay(
                            RoundedRectangle(cornerRadius: posterTheme.spacing.wellRadius, style: .continuous)
                                .strokeBorder(c.borderSubtle, lineWidth: 0.8)
                        )
                )
            }

            Spacer(minLength: 0)

            HStack {
                Text("Hush · 声屿｜专注声景工作室")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(c.textMuted)
                Spacer()
                Text(data.completedAtText)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(c.textMuted)
            }
        }
        .padding(22)
        .frame(width: 360, height: 480, alignment: .topLeading)
        .background(
            LinearGradient(
                colors: [c.canvasElevated, c.canvasDeep],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }
}
