import SwiftUI

/// 【职责说明】：根据每篇帮助文章指定的 `HelpDiagramKind` 在 `Canvas` 上纯代码绘制对应产品架构示意图（声层拓扑、DSP 链路、HUSH1 信封、评分四象限、四季时间轮、多端协同等），自动跟随四主题极性。
/// 【设计模式】：策略映射程序化矢量绘板（Procedural Schematic Diagram Canvas）。
/// 【设计原则】：遵循单一职责原则(SRP)、零静态图依赖与四主题自适应原则。
public struct HelpDiagramCanvas: View {
    @Environment(\.hushTheme) private var theme

    private let kind: HelpDiagramKind
    private let isEnglish: Bool

    /// 【业务意图】：构建对应教学示意图画布。
    /// 【边界条件】：所有坐标相对 `size` 等比例计算，适配紧凑手机屏与大屏窗口。
    /// 【副作用】：纯视图渲染。
    public init(kind: HelpDiagramKind, isEnglish: Bool) {
        self.kind = kind
        self.isEnglish = isEnglish
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Canvas { ctx, size in
                drawDiagram(ctx, size: size)
            }
            .frame(height: 118)
            .acousticRecessedWell()

            Text(captionText)
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textMuted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(captionText)
    }

    private func drawDiagram(_ ctx: GraphicsContext, size: CGSize) {
        let midY = size.height * 0.5
        let primary = theme.colors.accentAmber
        let mist = theme.colors.accentMist
        let leaf = theme.colors.accentBotanical
        let rail = theme.colors.borderSubtle

        switch kind {
        case .layerMixerTopology, .dspSignalChain:
            let nodeXs: [CGFloat] = [size.width * 0.14, size.width * 0.38, size.width * 0.62, size.width * 0.86]
            let colors = [mist, leaf, primary, theme.colors.accentGlow]
            var wire = Path()
            wire.move(to: CGPoint(x: nodeXs[0], y: midY))
            wire.addLine(to: CGPoint(x: nodeXs[3], y: midY))
            ctx.stroke(wire, with: .color(rail), style: StrokeStyle(lineWidth: 2, dash: [4, 3]))

            for (i, x) in nodeXs.enumerated() {
                let r: CGFloat = 18
                let rect = CGRect(x: x - r, y: midY - r, width: r * 2, height: r * 2)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 8), with: .color(colors[i].opacity(0.18)))
                ctx.stroke(Path(roundedRect: rect, cornerRadius: 8), with: .color(colors[i]), style: StrokeStyle(lineWidth: 1.8))
            }

        case .shareCodeEnvelope, .backupArchiveFlow:
            let boxW = size.width * 0.22
            let boxH: CGFloat = 46
            let xs: [CGFloat] = [size.width * 0.10, size.width * 0.39, size.width * 0.68]
            let boxColors = [mist, primary, leaf]
            for (i, bx) in xs.enumerated() {
                let rect = CGRect(x: bx, y: midY - boxH * 0.5, width: boxW, height: boxH)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 10), with: .color(boxColors[i].opacity(0.15)))
                ctx.stroke(Path(roundedRect: rect, cornerRadius: 10), with: .color(boxColors[i]), style: StrokeStyle(lineWidth: 1.6))
                if i < 2 {
                    var arrow = Path()
                    arrow.move(to: CGPoint(x: rect.maxX + 3, y: midY))
                    arrow.addLine(to: CGPoint(x: xs[i + 1] - 3, y: midY))
                    ctx.stroke(arrow, with: .color(theme.colors.textMuted), style: StrokeStyle(lineWidth: 1.6))
                }
            }

        case .focusScoreFourAxes, .seasonalWheel:
            let c = CGPoint(x: size.width * 0.5, y: midY)
            let r = min(size.width, size.height) * 0.36
            for idx in 0..<4 {
                let angle = Double(idx) * (.pi / 2.0) + .pi / 4.0
                let tip = CGPoint(x: c.x + cos(angle) * r, y: c.y + sin(angle) * r)
                var line = Path()
                line.move(to: c)
                line.addLine(to: tip)
                ctx.stroke(line, with: .color(rail), style: StrokeStyle(lineWidth: 1.3))
                let dotRect = CGRect(x: tip.x - 6, y: tip.y - 6, width: 12, height: 12)
                let col = [primary, mist, leaf, theme.colors.accentGlow][idx]
                ctx.fill(Path(ellipseIn: dotRect), with: .color(col))
            }
            let ringRect = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
            ctx.stroke(Path(ellipseIn: ringRect), with: .color(primary.opacity(0.6)), style: StrokeStyle(lineWidth: 1.8))

        case .yearInReviewTimeline:
            let barCount = 12
            let step = (size.width - 36) / CGFloat(barCount)
            let heights: [CGFloat] = [26, 34, 48, 30, 56, 66, 44, 58, 72, 62, 50, 64]
            for i in 0..<barCount {
                let bx = 18 + CGFloat(i) * step + step * 0.2
                let bh = heights[i]
                let rect = CGRect(x: bx, y: size.height - 16 - bh, width: max(5, step * 0.6), height: bh)
                ctx.fill(
                    Path(roundedRect: rect, cornerRadius: 3),
                    with: .color(i == 8 ? primary : mist.opacity(0.7))
                )
            }

        case .themeMorphologyMatrix, .bilingualPipeline, .keyboardMapLayout, .multiDeviceMesh:
            let cellW = (size.width - 56) / 4.0
            let cols = [primary, mist, leaf, theme.colors.accentGlow]
            for i in 0..<4 {
                let cx = 16 + CGFloat(i) * (cellW + 8)
                let rect = CGRect(x: cx, y: 20, width: cellW, height: size.height - 40)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 10), with: .color(cols[i].opacity(0.14)))
                ctx.stroke(Path(roundedRect: rect, cornerRadius: 10), with: .color(cols[i].opacity(0.8)), style: StrokeStyle(lineWidth: 1.4))
            }
        }
    }

    private var captionText: String {
        switch kind {
        case .layerMixerTopology:
            return isEnglish ? "Schematic: Multi-Layer Balance → Pan → Tone → Master" : "示意图：多轨音量 → 左右声像 → 音色明暗 → 主总线"
        case .themeMorphologyMatrix:
            return isEnglish ? "Schematic: 4 Independent Control & Surface Tokens" : "示意图：四套主题独立调色、纹路与控件几何体系"
        case .bilingualPipeline:
            return isEnglish ? "Schematic: Live Catalog Switching Across Views & PDFs" : "示意图：语言引擎零重启串联界面、故事与 PDF"
        case .keyboardMapLayout:
            return isEnglish ? "Schematic: Conflict-Free Shortcuts & Mac Menu Bar" : "示意图：全局快捷键目录与 Mac 八栏菜单联动"
        case .dspSignalChain:
            return isEnglish ? "Schematic: 3-Band EQ → Dynamics → HRTF Spatial → Reverb" : "示意图：三段 EQ → 动态压缩 → 空间化 → 混响母线"
        case .shareCodeEnvelope:
            return isEnglish ? "Schematic: Recipe → zlib Compression → CRC-32 HUSH1 Token" : "示意图：声景配方 → zlib 压缩 → CRC-32 校验口令"
        case .focusScoreFourAxes:
            return isEnglish ? "Schematic: Completion · Streak · Duration Variety · Exploration" : "示意图：完成度 · 连胜 · 时长弹性 · 声景探索四维融合"
        case .yearInReviewTimeline:
            return isEnglish ? "Schematic: 12-Month Rhythm Aggregation → Peak & Keyword" : "示意图：十二月度时间窗聚合 → 峰谷与年度关键词"
        case .seasonalWheel:
            return isEnglish ? "Schematic: Spring · Summer · Autumn · Winter Cycle" : "示意图：春谷雨 · 夏萤河 · 秋风谣 · 冬初雪四时轮转"
        case .backupArchiveFlow:
            return isEnglish ? "Schematic: Snapshot JSON → SHA-256 Digest → Safe Restore" : "示意图：全量快照 → SHA-256 摘要校验 → 冲突安全恢复"
        case .multiDeviceMesh:
            return isEnglish ? "Schematic: iPhone · iPad Split · Mac Catalyst · Watch" : "示意图：iPhone · iPad 分栏 · Mac 桌面 · 手腕表端协同"
        }
    }
}
