import SwiftUI

/// 【职责说明】：为 9 种纯程序化声源提供专属 Canvas 实时动态声学视觉化（波形、雨丝、潮汐、火星、泛音环、闪电轮廓等）。
/// 【设计模式】：策略绘制分发（Visual Strategy Renderer）+ 低功耗按需帧驱动。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 并发安全原则，暂停态自动停止 `TimelineView` 调度以节省电量和 GPU 占用。
public struct ProceduralSoundVisualizer: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private let kind: SoundKind
    private let isAnimating: Bool
    private let intensity: Double
    private let tone: Double

    /// 【业务意图】：构建对应声源类型的动态视觉化背景画布。
    /// 【边界条件】：`intensity` 与 `tone` 自动钳位到 `0.0...1.0`；`isAnimating` 为 `false` 时渲染低饱和静止蓝图。
    /// 【副作用】：在 `isAnimating == true` 时以 30fps 驱动 SwiftUI `Canvas` 重绘。
    public init(
        kind: SoundKind,
        isAnimating: Bool,
        intensity: Double,
        tone: Double
    ) {
        self.kind = kind
        self.isAnimating = isAnimating
        self.intensity = min(max(intensity.isFinite ? intensity : 0.5, 0.0), 1.0)
        self.tone = min(max(tone.isFinite ? tone : 0.5, 0.0), 1.0)
    }

    public var body: some View {
        let shouldAnimate = isAnimating && !reduceMotion && scenePhase == .active

        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !shouldAnimate)) { timeline in
            let time = shouldAnimate ? timeline.date.timeIntervalSinceReferenceDate : 0.0
            let colors = HushSoundPaletteMapper.modulatedColorTokens(for: kind, in: theme)
            let level = isAnimating ? (0.35 + 0.65 * intensity) : (theme.isLight ? 0.24 : 0.16)
            let brightness = tone

            Canvas(rendersAsynchronously: true) { context, size in
                guard size.width > 4, size.height > 4 else { return }
                switch kind {
                case .whiteNoise:
                    drawWhiteNoise(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .pinkNoise:
                    drawPinkNoise(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .brownNoise:
                    drawBrownNoise(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .rain:
                    drawRain(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .oceanWaves:
                    drawOceanWaves(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .wind:
                    drawWind(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .campfire:
                    drawCampfire(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .windChimes:
                    drawWindChimes(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .thunder:
                    drawThunder(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .morningBirds:
                    drawMorningBirds(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .nightCrickets:
                    drawNightCrickets(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .brookStream:
                    drawBrookStream(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .cafeAmbience:
                    drawCafeAmbience(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .steamTrain:
                    drawSteamTrain(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .airplaneCabin:
                    drawAirplaneCabin(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .vintageClock:
                    drawVintageClock(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .heartbeat:
                    drawHeartbeat(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .spaceDrone:
                    drawSpaceDrone(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .singingBowl:
                    drawSingingBowl(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .binauralBeats:
                    drawBinauralBeats(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .tuningForkSet:
                    drawTuningForkSet(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .harmonicSingingBowl:
                    drawHarmonicSingingBowl(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                case .crystalResonancePad:
                    drawCrystalResonancePad(context: &context, size: size, time: time, level: level, tone: brightness, colors: colors)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: - 9 种声源专属程序化图形算法

    /// 白噪音：右侧微粒频谱点阵，随亮度与能量闪烁微振
    private func drawWhiteNoise(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        let cols = 18
        let rows = 6
        let startX = size.width * 0.25
        let spanW = size.width * 0.72
        for c in 0..<cols {
            for r in 0..<rows {
                let hash = sin(Double(c * 17 + r * 31) * 12.9898 + time * (2.5 + 3.0 * tone))
                let alpha = (0.12 + 0.36 * abs(hash)) * level
                let radius = 1.2 + 1.4 * abs(hash)
                let x = startX + (Double(c) / Double(cols - 1)) * spanW
                let y = size.height * 0.18 + (Double(r) / Double(rows - 1)) * (size.height * 0.64) + sin(time * 2.0 + Double(c)) * 2.0
                let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: rect), with: .color(colors.textPrimary.opacity(alpha)))
            }
        }
    }

    /// 粉红噪音：双层交织温暖频谱丝带
    private func drawPinkNoise(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        let steps = 44
        for layer in 0..<2 {
            var path = Path()
            let baseLine = size.height * (layer == 0 ? 0.54 : 0.66)
            for s in 0...steps {
                let u = Double(s) / Double(steps)
                let x = u * size.width
                let amp = (8.0 + 16.0 * level) * (layer == 0 ? 1.0 : 0.6)
                let y = baseLine
                    + sin(u * 7.5 + time * (1.2 + Double(layer) * 0.4)) * amp * 0.6
                    + cos(u * 13.0 - time * (0.9 + tone)) * amp * 0.4
                if s == 0 { path.move(to: CGPoint(x: x, y: y)) }
                else { path.addLine(to: CGPoint(x: x, y: y)) }
            }
            let strokeColor = layer == 0 ? colors.accentAmber : colors.accentMist
            context.stroke(
                path,
                with: .color(strokeColor.opacity(0.38 * level)),
                style: StrokeStyle(lineWidth: layer == 0 ? 2.0 : 1.3, lineCap: .round)
            )
        }
    }

    /// 深棕噪音：厚重低频潜流填充地形波
    private func drawBrownNoise(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        var path = Path()
        let steps = 36
        path.move(to: CGPoint(x: 0, y: size.height))
        for s in 0...steps {
            let u = Double(s) / Double(steps)
            let x = u * size.width
            let y = size.height * 0.62
                + sin(u * 3.8 + time * 0.75) * (10.0 * level)
                + cos(u * 2.1 - time * (0.45 + 0.3 * tone)) * (8.0 * level)
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()

        context.fill(
            path,
            with: .linearGradient(
                Gradient(colors: [
                    colors.accentAmber.opacity(0.24 * level),
                    colors.accentAmber.opacity(0.02)
                ]),
                startPoint: CGPoint(x: 0, y: size.height * 0.45),
                endPoint: CGPoint(x: 0, y: size.height)
            )
        )
    }

    /// 夜雨：细密斜落雨丝 + 底部水纹椭圆涟漪
    private func drawRain(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        let dropCount = 16
        for i in 0..<dropCount {
            let seed = Double(i) * 0.6180339887
            let progress = (time * (0.85 + 0.45 * tone + Double(i % 3) * 0.18) + seed).truncatingRemainder(dividingBy: 1.0)
            let x = ((seed * 3.7).truncatingRemainder(dividingBy: 1.0)) * size.width
            let y = progress * size.height
            let len = 10.0 + 12.0 * level
            var dropPath = Path()
            dropPath.move(to: CGPoint(x: x, y: y))
            dropPath.addLine(to: CGPoint(x: x - 3.5, y: y + len))
            context.stroke(
                dropPath,
                with: .color(colors.accentMist.opacity(0.36 * level)),
                style: StrokeStyle(lineWidth: 1.3, lineCap: .round)
            )
        }

        // 两个异步扩散水面涟漪
        for r in 0..<2 {
            let ripplePhase = (time * 0.55 + Double(r) * 0.5).truncatingRemainder(dividingBy: 1.0)
            let cx = size.width * (r == 0 ? 0.68 : 0.84)
            let cy = size.height * 0.80
            let rx = 8.0 + ripplePhase * 34.0
            let ry = rx * 0.34
            let rect = CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2)
            context.stroke(
                Path(ellipseIn: rect),
                with: .color(colors.accentMist.opacity((1.0 - ripplePhase) * 0.38 * level)),
                lineWidth: 1.1
            )
        }
    }

    /// 海浪：三层叠加渐进潮汐曲线与浪峰白沫光边
    private func drawOceanWaves(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        let steps = 48
        for wave in 0..<3 {
            var path = Path()
            let baseRatio = 0.52 + Double(wave) * 0.13
            for s in 0...steps {
                let u = Double(s) / Double(steps)
                let x = u * size.width
                let speed = 0.8 + Double(wave) * 0.35
                let amp = (9.0 - Double(wave) * 1.8) * level
                let y = size.height * baseRatio
                    + sin(u * 5.2 - time * speed + Double(wave)) * amp
                    + cos(u * 9.0 + time * (0.4 + 0.3 * tone)) * (amp * 0.35)
                if s == 0 { path.move(to: CGPoint(x: x, y: y)) }
                else { path.addLine(to: CGPoint(x: x, y: y)) }
            }
            let opacity = (0.44 - Double(wave) * 0.10) * level
            context.stroke(
                path,
                with: .color(colors.accentMist.opacity(opacity)),
                style: StrokeStyle(lineWidth: wave == 0 ? 2.1 : 1.4, lineCap: .round)
            )
        }
    }

    /// 山风：横向流动多条气旋流线
    private func drawWind(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        let steps = 40
        for line in 0..<3 {
            var path = Path()
            let baseY = size.height * (0.30 + Double(line) * 0.22)
            let phaseShift = Double(line) * 1.35
            for s in 0...steps {
                let u = Double(s) / Double(steps)
                let x = u * size.width
                let swirl = sin(u * 6.0 - time * (1.6 + 0.9 * tone) + phaseShift) * (8.0 * level)
                let taper = sin(u * Double.pi)
                let y = baseY + swirl * taper
                if s == 0 { path.move(to: CGPoint(x: x, y: y)) }
                else { path.addLine(to: CGPoint(x: x, y: y)) }
            }
            context.stroke(
                path,
                with: .color(colors.textSecondary.opacity((0.36 - Double(line) * 0.07) * level)),
                style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
            )
        }
    }

    /// 篝火：右下暖炉光晕与缓缓升腾闪烁的火星余烬
    private func drawCampfire(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        let glowCenter = CGPoint(x: size.width * 0.78, y: size.height * 0.85)
        context.drawLayer { layerCtx in
            let radius = 85.0 * (0.7 + 0.4 * level)
            let rect = CGRect(x: glowCenter.x - radius, y: glowCenter.y - radius, width: radius * 2, height: radius * 2)
            layerCtx.fill(
                Path(ellipseIn: rect),
                with: .radialGradient(
                    Gradient(colors: [
                        colors.accentAmber.opacity(0.28 * level),
                        colors.accentEmber.opacity(0.10 * level),
                        Color.clear
                    ]),
                    center: glowCenter,
                    startRadius: 2,
                    endRadius: radius
                )
            )
        }

        for ember in 0..<12 {
            let seed = Double(ember) * 0.731
            let life = (time * (0.42 + Double(ember % 4) * 0.14) + seed).truncatingRemainder(dividingBy: 1.0)
            let baseX = size.width * (0.52 + ((seed * 2.3).truncatingRemainder(dividingBy: 0.42)))
            let x = baseX + sin(time * 2.2 + Double(ember)) * 8.0
            let y = size.height * (0.92 - life * 0.78)
            let r = (1.5 + 1.8 * (1.0 - life)) * (0.7 + 0.4 * tone)
            let alpha = (1.0 - life) * 0.75 * level
            let color = ember % 3 == 0 ? colors.accentEmber : colors.accentAmber
            context.fill(
                Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                with: .color(color.opacity(alpha))
            )
        }
    }

    /// 风铃：右上方金属同心泛音光环与轻摇摆铃管剪影
    private func drawWindChimes(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        let origin = CGPoint(x: size.width * 0.78, y: size.height * 0.46)
        for ring in 0..<3 {
            let phase = (time * (0.42 + 0.2 * tone) + Double(ring) * 0.33).truncatingRemainder(dividingBy: 1.0)
            let radius = 10.0 + phase * 52.0
            let rect = CGRect(x: origin.x - radius, y: origin.y - radius, width: radius * 2, height: radius * 2)
            context.stroke(
                Path(ellipseIn: rect),
                with: .color(colors.accentAmber.opacity((1.0 - phase) * 0.42 * level)),
                lineWidth: 1.3
            )
        }

        // 三根微风摆动垂直铃管线条
        for tube in 0..<3 {
            let x = size.width * (0.70 + Double(tube) * 0.06)
            let sway = sin(time * 1.4 + Double(tube) * 0.9) * (3.5 * level)
            var p = Path()
            p.move(to: CGPoint(x: x, y: 12))
            p.addLine(to: CGPoint(x: x + sway, y: size.height * (0.42 + Double(tube) * 0.10)))
            context.stroke(
                p,
                with: .color(colors.accentAmber.opacity(0.32 * level)),
                style: StrokeStyle(lineWidth: 2.0, lineCap: .round)
            )
        }
    }

    /// 远雷：暗沉低云波动轮廓与偶发远距微弱电弧闪辉
    private func drawThunder(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        // 周期慢速非对称微弱闪辉包络
        let cycle = (time * 0.32).truncatingRemainder(dividingBy: 1.0)
        let flash = cycle < 0.08 ? sin(cycle / 0.08 * Double.pi) : 0.0
        if flash > 0.01 {
            let glowCenter = CGPoint(x: size.width * 0.74, y: size.height * 0.28)
            context.fill(
                Path(ellipseIn: CGRect(x: glowCenter.x - 90, y: glowCenter.y - 50, width: 180, height: 100)),
                with: .radialGradient(
                    Gradient(colors: [
                        colors.accentMist.opacity(0.35 * flash * level),
                        Color.clear
                    ]),
                    center: glowCenter,
                    startRadius: 2,
                    endRadius: 90
                )
            )
        }

        var path = Path()
        let steps = 32
        for s in 0...steps {
            let u = Double(s) / Double(steps)
            let x = u * size.width
            let y = size.height * 0.68 + sin(u * 4.5 + time * 0.6) * (7.0 * level) + cos(u * 10.0 - time * (0.5 + tone)) * (3.5 * level)
            if s == 0 { path.move(to: CGPoint(x: x, y: y)) }
            else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        context.stroke(
            path,
            with: .color(colors.accentMist.opacity((0.28 + 0.32 * flash) * level)),
            style: StrokeStyle(lineWidth: 1.8, lineCap: .round)
        )
    }

    /// 调音叉套组：双叉音叉对称驻波震荡弧
    private func drawTuningForkSet(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        let midY = size.height * 0.56
        for harmonic in 0..<2 {
            var path = Path()
            let steps = 40
            for s in 0...steps {
                let u = Double(s) / Double(steps)
                let x = u * size.width
                let env = sin(u * Double.pi)
                let freq = harmonic == 0 ? 4.0 : 6.0
                let y = midY + sin(u * Double.pi * freq + time * (1.8 + tone)) * (12.0 * level) * env * (harmonic == 0 ? 1.0 : -0.7)
                if s == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
            }
            context.stroke(
                path,
                with: .color((harmonic == 0 ? colors.accentAmber : colors.accentMist).opacity(0.45 * level)),
                style: StrokeStyle(lineWidth: 2.0, lineCap: .round)
            )
        }
    }

    /// 颂钵谐波层：非谐同心椭圆干涉环
    private func drawHarmonicSingingBowl(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        let center = CGPoint(x: size.width * 0.72, y: size.height * 0.54)
        let baseR = min(size.width, size.height) * 0.34
        for ring in 0..<3 {
            let phase = sin(time * (1.0 + Double(ring) * 0.45) + tone * 2.0) * 0.14
            let rx = baseR * (0.45 + Double(ring) * 0.28) * (1.0 + phase)
            let ry = baseR * (0.36 + Double(ring) * 0.24) * (1.0 - phase)
            let rect = CGRect(x: center.x - rx, y: center.y - ry, width: rx * 2, height: ry * 2)
            context.stroke(
                Path(ellipseIn: rect),
                with: .color(colors.accentAmber.opacity((0.42 - Double(ring) * 0.1) * level)),
                lineWidth: 1.8
            )
        }
    }

    /// 水晶共振垫：菱形晶格散射微光与缓慢波动包络
    private func drawCrystalResonancePad(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        let center = CGPoint(x: size.width * 0.68, y: size.height * 0.5)
        for layer in 0..<3 {
            let r = min(size.width, size.height) * (0.18 + CGFloat(layer) * 0.12) * CGFloat(1.0 + 0.08 * sin(time + Double(layer)))
            var diamond = Path()
            diamond.move(to: CGPoint(x: center.x, y: center.y - r))
            diamond.addLine(to: CGPoint(x: center.x + r, y: center.y))
            diamond.addLine(to: CGPoint(x: center.x, y: center.y + r))
            diamond.addLine(to: CGPoint(x: center.x - r, y: center.y))
            diamond.closeSubpath()
            context.stroke(
                diamond,
                with: .color((layer.isMultiple(of: 2) ? colors.accentMist : colors.accentAmber).opacity((0.36 + tone * 0.18) * level)),
                lineWidth: 1.5
            )
        }
    }
}
