import SwiftUI

/// 【职责说明】：将声景档案渲染为 360×540 固定比例品牌长图海报的纯声明式视图（含程序化星图/多轨声波画布与铭牌列表），兼容 `ImageRenderer` 离屏高清出图。
/// 【设计模式】：纯渲染离屏兼容海报视图（Offscreen-Ready Poster View）。
/// 【设计原则】：遵循单一职责原则(SRP)与零动态异步时钟依赖（保障 `ImageRenderer` 帧渲染完整清晰）。
public struct SoundscapeSharePosterView: View {
    private let data: SoundscapeShareCardData
    private let style: SharePosterStyle

    /// 【业务意图】：构建可同时用于屏幕预览与 `ImageRenderer` 导出高分长图的声景海报。
    /// 【边界条件】：固定参考画幅 `360 × 540`，不使用 `TimelineView` 等异步刷新节点以免截图为空；色彩完全遵循所选 `HushTheme`。
    /// 【副作用】：纯静态声明式绘制。
    public init(
        data: SoundscapeShareCardData,
        style: SharePosterStyle = .nocturnalAtelier
    ) {
        self.data = data
        self.style = style
    }

    public var body: some View {
        let posterTheme = style.theme
        let c = posterTheme.colors
        let accent = c.accentAmber
        let secondaryAccent = c.accentMist
        let cornerRadius: CGFloat = posterTheme.spacing.panelRadius

        VStack(alignment: .leading, spacing: 16) {
            // 顶部品牌眉标与标识徽章
            HStack {
                Text("HUSH · \(posterTheme.themeID.englishSubtitle)")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent)
                    .tracking(1.6)
                Spacer()
                Text(data.isBuiltIn ? "精选声景" : "自建声场")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(c.onAccentText)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(accent))
            }

            // 中部程序化绘制的主视觉声波星图画布
            proceduralArtworkCanvas(accent: accent, secondary: secondaryAccent, colors: c, isLight: posterTheme.isLight)
                .frame(height: 172)
                .clipShape(RoundedRectangle(cornerRadius: max(8, cornerRadius - 6), style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: max(8, cornerRadius - 6), style: .continuous)
                        .strokeBorder(c.borderSubtle, lineWidth: posterTheme.surfaceStyle.panelBorderWidth)
                )

            // 声景标题与副标题
            VStack(alignment: .leading, spacing: 5) {
                Text(data.title)
                    .font(.system(size: 26, weight: .bold, design: .serif))
                    .foregroundStyle(c.textPrimary)
                    .lineLimit(2)
                Text(data.subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(c.textSecondary)
                    .lineLimit(2)
            }

            // 声层构成铭牌刻度条
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("声层配方铭牌")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(c.textSecondary)
                    Spacer()
                    if let reverbName = data.reverbName {
                        Text(reverbName)
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(accent)
                    }
                }

                VStack(spacing: 6) {
                    ForEach(data.layers) { item in
                        HStack(spacing: 8) {
                            Image(systemName: item.kind.semanticSymbolName)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(accent)
                                .frame(width: 16)
                            Text(item.displayName)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(c.textPrimary)
                                .lineLimit(1)
                            Spacer()
                            GeometryReader { proxy in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(c.surfaceRecessed)
                                    Capsule()
                                        .fill(accent.opacity(0.88))
                                        .frame(width: max(4, proxy.size.width * CGFloat(item.volumePercent) / 100.0))
                                }
                            }
                            .frame(width: 78, height: 5)
                            Text("\(item.volumePercent)%")
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(c.textSecondary)
                                .frame(width: 34, alignment: .trailing)
                        }
                    }
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: posterTheme.spacing.wellRadius, style: .continuous)
                        .fill(c.surfacePrimary)
                        .overlay(
                            RoundedRectangle(cornerRadius: posterTheme.spacing.wellRadius, style: .continuous)
                                .strokeBorder(c.borderSubtle, lineWidth: posterTheme.surfaceStyle.panelBorderWidth)
                        )
                )
            }

            if data.includePersonalStats {
                HStack(spacing: 10) {
                    statBadge(title: "连续专注", value: "\(data.streakDays) 天", colors: c, radius: posterTheme.spacing.wellRadius)
                    statBadge(title: "累计深潜", value: data.totalFocusText, colors: c, radius: posterTheme.spacing.wellRadius)
                }
            }

            Spacer(minLength: 0)

            // 底部品牌落款水印
            HStack {
                Text("Hush · 声屿｜100% 程序化实时声学合成")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(c.textMuted)
                Spacer()
                Text(data.createdAtText)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(c.textMuted)
            }
        }
        .padding(22)
        .frame(width: 360, height: 540, alignment: .topLeading)
        .background(
            LinearGradient(
                colors: [c.canvasElevated, c.canvasDeep],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }

    private func statBadge(
        title: String,
        value: String,
        colors: HushColorTokens,
        radius: CGFloat
    ) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(colors.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(colors.accentAmber)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: max(4, radius - 4), style: .continuous)
                .fill(colors.surfacePrimary)
                .overlay(
                    RoundedRectangle(cornerRadius: max(4, radius - 4), style: .continuous)
                        .strokeBorder(colors.borderSubtle, lineWidth: 0.8)
                )
        )
    }

    private func proceduralArtworkCanvas(
        accent: Color,
        secondary: Color,
        colors: HushColorTokens,
        isLight: Bool
    ) -> some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.52)

            // 主题适配底层氛围晕染
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    Gradient(colors: [
                        colors.accentGlow.opacity(isLight ? 0.16 : 0.24),
                        colors.surfaceRecessed
                    ]),
                    center: center,
                    startRadius: 8,
                    endRadius: size.width * 0.65
                )
            )

            // 基于各激活声层参数生成多条谐振波形与声源星点
            let layers = data.layers.isEmpty
                ? [ShareCardLayerItem(kind: .rain, displayName: "夜雨", volumePercent: 60)]
                : data.layers

            for (idx, item) in layers.enumerated() {
                let normVol = Double(item.volumePercent) / 100.0
                let baseY = size.height * (0.26 + Double(idx) * 0.11)
                let freq = 2.0 + Double((item.kind.rawValue.count + idx) % 4) * 1.1
                let amp = 8.0 + normVol * 18.0
                let waveColor = (idx % 2 == 0) ? accent : secondary

                var wave = Path()
                let step = 4.0
                var x = 0.0
                while x <= size.width {
                    let progress = x / max(1.0, size.width)
                    let envelope = sin(Double.pi * progress)
                    let y = baseY + sin(progress * 2.0 * Double.pi * freq + Double(idx) * 0.9) * amp * envelope
                    if x == 0.0 {
                        wave.move(to: CGPoint(x: x, y: y))
                    } else {
                        wave.addLine(to: CGPoint(x: x, y: y))
                    }
                    x += step
                }
                context.stroke(
                    wave,
                    with: .color(waveColor.opacity((isLight ? 0.55 : 0.36) + normVol * 0.42)),
                    lineWidth: 1.6
                )

                // 节点声源光点
                let nodeX = size.width * (0.18 + Double(idx) * 0.13)
                let nodeY = baseY
                let r = 3.5 + normVol * 4.0
                context.fill(
                    Path(ellipseIn: CGRect(x: nodeX - r, y: nodeY - r, width: r * 2, height: r * 2)),
                    with: .color(waveColor.opacity(0.88))
                )
            }
        }
    }
}
