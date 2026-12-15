import SwiftUI

/// 【职责说明】：管理受实时三频段音频能量驱动的轻量粒子物理模拟状态，支持按性能治理上限动态伸缩可见粒子数量。
/// 【设计模式】：预分配粒子池模拟器（Pre-allocated Particle Field Engine）。
/// 【设计原则】：遵循单一职责原则(SRP)与高性能零掉帧渲染原则。
public struct AudioReactiveParticleFieldState: Sendable {
    public struct Particle: Sendable {
        public var angle: Double
        public var radialRatio: Double
        public var angularSpeed: Double
        public var radialVelocity: Double
        public var size: Double
        public var phaseOffset: Double
    }

    public private(set) var particles: [Particle]

    public init(maxCapacity: Int = 120) {
        var list: [Particle] = []
        list.reserveCapacity(maxCapacity)
        for idx in 0..<maxCapacity {
            // 黄金角确定性分布保证初始画面匀称高级
            let phi = Double(idx) * 2.39996323
            let ratio = sqrt(Double(idx + 1) / Double(maxCapacity + 1)) * 0.88
            let speed = ((idx.isMultiple(of: 2) ? 1.0 : -1.0) * (0.18 + Double(idx % 7) * 0.055))
            list.append(
                Particle(
                    angle: phi,
                    radialRatio: ratio,
                    angularSpeed: speed,
                    radialVelocity: 0.04 + Double(idx % 5) * 0.015,
                    size: 1.8 + Double(idx % 4) * 1.1,
                    phaseOffset: Double(idx) * 0.37
                )
            )
        }
        self.particles = list
    }

    /// 【业务意图】：按真实频段能量推进一帧粒子角度、径向脉冲与速度漂移。
    /// 【边界条件】：在无运动或暂停态下 `dt == 0` 直接跳过状态变动。
    /// 【副作用】：就地更新粒子位置状态。
    public mutating func step(
        dt: TimeInterval,
        lowEnergy: Float,
        midEnergy: Float,
        highEnergy: Float,
        activeCount: Int
    ) {
        let clampedDT = min(max(dt, 0.0), 0.1)
        guard clampedDT > 0 else { return }

        let limit = min(activeCount, particles.count)
        let lowBoost = Double(lowEnergy) * 0.28
        let midSpin = 1.0 + Double(midEnergy) * 2.4
        let highExpand = Double(highEnergy) * 0.16

        for i in 0..<limit {
            particles[i].angle += particles[i].angularSpeed * midSpin * clampedDT
            particles[i].radialRatio += (particles[i].radialVelocity + highExpand) * clampedDT * 0.45
            if particles[i].radialRatio > 0.98 {
                particles[i].radialRatio = 0.08 + lowBoost * 0.3
            }
        }
    }
}

/// 【职责说明】：渲染由实时混音内核手写 FFT 驱动的五大专业声学可视化模式（48 段频谱柱 / 立体声示波与相位 / 360° 径向频谱 / 谐波绸带 / 声场粒子），并含完整 Reduce Motion 静态仪表降级。
/// 【设计模式】：策略化 Canvas 渲染组件（Audio-Reactive Canvas Renderer）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题配色统一与性能治理适配原则。
public struct AudioReactiveVisualizerCanvas: View {
    @Environment(\.hushTheme) private var theme

    private let mode: IPadVisualizerMode
    private let frame: AudioSpectrumFrame
    private let fallbackLayers: [SoundLayer]
    private let reverbWetMix: Double
    private let masterVolume: Double
    private let isPlaying: Bool
    private let policy: VisualizerPerformancePolicy
    private let time: TimeInterval
    private let particleState: AudioReactiveParticleFieldState
    private let peakHolds: [Float]

    public init(
        mode: IPadVisualizerMode,
        frame: AudioSpectrumFrame,
        fallbackLayers: [SoundLayer],
        reverbWetMix: Double,
        masterVolume: Double,
        isPlaying: Bool,
        policy: VisualizerPerformancePolicy,
        time: TimeInterval,
        particleState: AudioReactiveParticleFieldState,
        peakHolds: [Float]
    ) {
        self.mode = mode
        self.frame = frame
        self.fallbackLayers = fallbackLayers
        self.reverbWetMix = reverbWetMix
        self.masterVolume = masterVolume
        self.isPlaying = isPlaying
        self.policy = policy
        self.time = time
        self.particleState = particleState
        self.peakHolds = peakHolds
    }

    public var body: some View {
        let palette = VisualizerThemePaletteMapper.palette(for: theme)
        Canvas(rendersAsynchronously: true) { context, size in
            guard size.width > 12, size.height > 12 else { return }
            drawBackgroundHalo(context: &context, size: size, palette: palette)

            if policy.tier == .staticReducedMotion {
                drawReducedMotionStaticView(context: &context, size: size, palette: palette)
                return
            }

            switch mode {
            case .spectrumBars:
                drawSpectrumBars(context: &context, size: size, palette: palette)
            case .oscilloscope:
                drawOscilloscope(context: &context, size: size, palette: palette)
            case .radialField:
                drawRadialSpectrum(context: &context, size: size, palette: palette)
            case .harmonicRibbons:
                drawHarmonicRibbons(context: &context, size: size, palette: palette)
            case .particleField:
                drawParticleField(context: &context, size: size, palette: palette)
            }
        }
    }

    // MARK: - 1. 背景径向光晕（受低频能量微呼吸驱动）

    private func drawBackgroundHalo(
        context: inout GraphicsContext,
        size: CGSize,
        palette: VisualizerThemePalette
    ) {
        let center = CGPoint(x: size.width * 0.5, y: size.height * 0.48)
        let bassPulse = CGFloat(frame.isRealSignalActive ? frame.lowBandEnergy : 0.18)
        let radius = min(size.width, size.height) * ((isPlaying ? 0.42 : 0.32) + bassPulse * 0.14)
        let gradient = Gradient(colors: [
            palette.backgroundGlowPrimary,
            palette.backgroundGlowSecondary,
            Color.clear
        ])
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
            with: .radialGradient(gradient, center: center, startRadius: 10, endRadius: radius)
        )
    }

    // MARK: - 2. 模式一：48 段真实 FFT 频谱柱 + 下落峰值帽 + 倒影

    private func drawSpectrumBars(
        context: inout GraphicsContext,
        size: CGSize,
        palette: VisualizerThemePalette
    ) {
        let bands = resolvedSpectrumBands()
        let barCount = bands.count
        let horizontalPad: CGFloat = 28
        let usableWidth = max(120, size.width - horizontalPad * 2)
        let slotWidth = usableWidth / CGFloat(barCount)
        let barWidth = max(3.5, slotWidth * 0.62)
        let baselineY = size.height * 0.61
        let maxHeight = size.height * 0.38
        let ampScale = isPlaying ? max(0.32, masterVolume) : 0.14

        // 中轴基线
        var baseLine = Path()
        baseLine.move(to: CGPoint(x: horizontalPad, y: baselineY))
        baseLine.addLine(to: CGPoint(x: size.width - horizontalPad, y: baselineY))
        context.stroke(baseLine, with: .color(palette.graticuleStroke), lineWidth: 1)

        for idx in 0..<barCount {
            let normX = Double(idx) / Double(max(1, barCount - 1))
            let energy = Double(bands[idx])
            let h = max(6, CGFloat(energy * ampScale) * maxHeight)
            let x = horizontalPad + CGFloat(idx) * slotWidth + (slotWidth - barWidth) * 0.5

            let color: Color
            if normX < 0.34 {
                color = palette.lowBandColor
            } else if normX < 0.70 {
                color = palette.midBandColor
            } else {
                color = palette.highBandColor
            }

            // 主频谱柱
            let rect = CGRect(x: x, y: baselineY - h, width: barWidth, height: h)
            context.fill(
                Path(roundedRect: rect, cornerRadius: barWidth * 0.45),
                with: .color(color.opacity(isPlaying ? 0.88 : 0.34))
            )

            // 对称微弱倒影
            let reflH = h * 0.26
            let reflRect = CGRect(x: x, y: baselineY + 3, width: barWidth, height: reflH)
            context.fill(
                Path(roundedRect: reflRect, cornerRadius: barWidth * 0.4),
                with: .color(color.opacity(isPlaying ? 0.22 : 0.08))
            )

            // 峰值保持帽（Peak Hold Cap）
            if isPlaying, idx < peakHolds.count {
                let peakY = baselineY - max(6, CGFloat(Double(peakHolds[idx]) * ampScale) * maxHeight) - 5
                let capRect = CGRect(x: x, y: peakY, width: barWidth, height: 2.5)
                context.fill(
                    Path(roundedRect: capRect, cornerRadius: 1.2),
                    with: .color(palette.peakCapColor.opacity(0.85))
                )
            }
        }
    }

    // MARK: - 3. 模式二：实时立体声波形示波器 + Lissajous 相位图

    private func drawOscilloscope(
        context: inout GraphicsContext,
        size: CGSize,
        palette: VisualizerThemePalette
    ) {
        let pad: CGFloat = 28
        let scopeRect = CGRect(
            x: pad,
            y: size.height * 0.22,
            width: max(120, size.width - pad * 2),
            height: size.height * 0.48
        )

        // 精密仪表标尺网格
        for row in 0...4 {
            let y = scopeRect.minY + (scopeRect.height / 4.0) * CGFloat(row)
            var hLine = Path()
            hLine.move(to: CGPoint(x: scopeRect.minX, y: y))
            hLine.addLine(to: CGPoint(x: scopeRect.maxX, y: y))
            context.stroke(
                hLine,
                with: .color(palette.graticuleStroke),
                style: StrokeStyle(lineWidth: row == 2 ? 1.2 : 0.7, dash: row == 2 ? [] : [4, 4])
            )
        }
        for col in 0...8 {
            let x = scopeRect.minX + (scopeRect.width / 8.0) * CGFloat(col)
            var vLine = Path()
            vLine.move(to: CGPoint(x: x, y: scopeRect.minY))
            vLine.addLine(to: CGPoint(x: x, y: scopeRect.maxY))
            context.stroke(vLine, with: .color(palette.graticuleStroke.opacity(0.55)), lineWidth: 0.7)
        }

        let leftWave = resolvedWaveform(channel: 0)
        let rightWave = resolvedWaveform(channel: 1)
        let count = min(leftWave.count, rightWave.count)
        guard count > 1 else { return }

        let midY = scopeRect.midY
        let amp = scopeRect.height * 0.42

        var leftPath = Path()
        var rightPath = Path()
        for i in 0..<count {
            let u = CGFloat(i) / CGFloat(count - 1)
            let x = scopeRect.minX + u * scopeRect.width
            let ptL = CGPoint(x: x, y: midY - CGFloat(leftWave[i]) * amp)
            let ptR = CGPoint(x: x, y: midY - CGFloat(rightWave[i]) * amp)
            if i == 0 {
                leftPath.move(to: ptL)
                rightPath.move(to: ptR)
            } else {
                leftPath.addLine(to: ptL)
                rightPath.addLine(to: ptR)
            }
        }

        context.stroke(
            rightPath,
            with: .color(palette.waveformRightColor.opacity(isPlaying ? 0.65 : 0.28)),
            style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round)
        )
        context.stroke(
            leftPath,
            with: .color(palette.waveformLeftColor.opacity(isPlaying ? 0.92 : 0.38)),
            style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round)
        )

        // 右上角 Lissajous 立体声相位矢量圈（展现声场宽度与双耳互相关）
        let lissSize = min(92, min(size.width, size.height) * 0.20)
        let lissCenter = CGPoint(x: scopeRect.maxX - lissSize * 0.55, y: scopeRect.minY + lissSize * 0.55)
        context.stroke(
            Path(ellipseIn: CGRect(
                x: lissCenter.x - lissSize * 0.45,
                y: lissCenter.y - lissSize * 0.45,
                width: lissSize * 0.9,
                height: lissSize * 0.9
            )),
            with: .color(palette.graticuleStroke),
            lineWidth: 1
        )
        var lissPath = Path()
        for i in 0..<count {
            let l = CGFloat(leftWave[i])
            let r = CGFloat(rightWave[i])
            // 中/侧矩阵旋转 45 度显示立体声宽
            let sx = (l - r) * lissSize * 0.34
            let sy = (l + r) * lissSize * 0.34
            let pt = CGPoint(x: lissCenter.x + sx, y: lissCenter.y - sy)
            if i == 0 { lissPath.move(to: pt) } else { lissPath.addLine(to: pt) }
        }
        context.stroke(lissPath, with: .color(palette.highBandColor.opacity(0.75)), lineWidth: 1.4)
    }

    // MARK: - 4. 模式三：360° 极坐标真实 FFT 径向频谱 + 混响极光环

    private func drawRadialSpectrum(
        context: inout GraphicsContext,
        size: CGSize,
        palette: VisualizerThemePalette
    ) {
        let center = CGPoint(x: size.width * 0.5, y: size.height * 0.47)
        let baseR = min(size.width, size.height) * 0.16
        let maxBarSpan = min(size.width, size.height) * 0.19
        let bands = resolvedSpectrumBands()
        let spokes = max(36, bands.count)

        // 内核低频呼吸圈
        let coreR = baseR * (0.72 + CGFloat(frame.lowBandEnergy) * 0.32)
        context.stroke(
            Path(ellipseIn: CGRect(x: center.x - coreR, y: center.y - coreR, width: coreR * 2, height: coreR * 2)),
            with: .color(palette.lowBandColor.opacity(isPlaying ? 0.72 : 0.25)),
            style: StrokeStyle(lineWidth: 2.6)
        )

        // 72 根 360° 径向对称真实频谱射线
        for i in 0..<spokes {
            let angle = (Double(i) / Double(spokes)) * .pi * 2.0 - .pi * 0.5 + time * (isPlaying ? 0.08 : 0.0)
            // 前半圈正序，后半圈镜像形成美观全环共振对称
            let bandIdx = i < bands.count ? i : max(0, bands.count - 1 - (i - bands.count))
            let val = CGFloat(bands[min(bandIdx, bands.count - 1)])
            let innerR = baseR + 4
            let outerR = innerR + max(6, val * maxBarSpan)

            let p0 = CGPoint(x: center.x + CGFloat(cos(angle)) * innerR, y: center.y + CGFloat(sin(angle)) * innerR)
            let p1 = CGPoint(x: center.x + CGFloat(cos(angle)) * outerR, y: center.y + CGFloat(sin(angle)) * outerR)

            var spoke = Path()
            spoke.move(to: p0)
            spoke.addLine(to: p1)

            let ratio = Double(bandIdx) / Double(max(1, bands.count - 1))
            let spokeColor = ratio < 0.35 ? palette.lowBandColor : (ratio < 0.7 ? palette.midBandColor : palette.highBandColor)
            context.stroke(
                spoke,
                with: .color(spokeColor.opacity(isPlaying ? 0.86 : 0.32)),
                style: StrokeStyle(lineWidth: 3.0, lineCap: .round)
            )
        }

        // 外围空间混响波动光环
        let reverbRadius = baseR + maxBarSpan * 0.88 + CGFloat(reverbWetMix) * 22
        var aura = Path()
        let samples = 72
        for s in 0...samples {
            let a = (Double(s) / Double(samples)) * .pi * 2.0
            let mod = sin(a * 5.0 + time * 1.4) * (4.0 + Double(frame.midBandEnergy) * 14.0)
            let r = reverbRadius + CGFloat(mod)
            let pt = CGPoint(x: center.x + CGFloat(cos(a)) * r, y: center.y + CGFloat(sin(a)) * r)
            if s == 0 { aura.move(to: pt) } else { aura.addLine(to: pt) }
        }
        context.stroke(aura, with: .color(palette.midBandColor.opacity(0.45)), style: StrokeStyle(lineWidth: 1.6))
    }

    // MARK: - 5. 模式四：三频能量驱动立体声谐波绸带

    private func drawHarmonicRibbons(
        context: inout GraphicsContext,
        size: CGSize,
        palette: VisualizerThemePalette
    ) {
        let midY = size.height * 0.48
        let steps = 90
        let bandEnergies: [(Float, Color, Double)] = [
            (frame.lowBandEnergy, palette.lowBandColor, 1.8),
            (frame.midBandEnergy, palette.midBandColor, 3.1),
            (frame.highBandEnergy, palette.highBandColor, 4.7)
        ]

        for (idx, config) in bandEnergies.enumerated() {
            let energy = Double(frame.isRealSignalActive ? config.0 : Float(0.22 + Double(idx) * 0.08))
            let amplitude = CGFloat(energy * (isPlaying ? max(0.35, masterVolume) : 0.25)) * size.height * 0.22
            let phase = time * (isPlaying ? (1.4 + Double(idx) * 0.45) : 0.0) + Double(idx) * 1.1

            var path = Path()
            for step in 0...steps {
                let u = Double(step) / Double(steps)
                let x = CGFloat(u) * size.width
                let env = sin(u * .pi)
                let bandSample = frame.spectrumBands.isEmpty ? 0.5 : Double(frame.spectrumBands[min(frame.spectrumBands.count - 1, step * frame.spectrumBands.count / max(1, steps + 1))])
                let yOff = (sin(u * .pi * config.2 * 2 + phase) * 0.65 + cos(u * .pi * 9 - phase) * bandSample * 0.35) * Double(amplitude) * env
                let pt = CGPoint(x: x, y: midY + CGFloat(yOff))
                if step == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            context.stroke(
                path,
                with: .color(config.1.opacity(isPlaying ? 0.82 : 0.34)),
                style: StrokeStyle(lineWidth: CGFloat(3.4 - Double(idx) * 0.5), lineCap: .round, lineJoin: .round)
            )
        }
    }

    // MARK: - 6. 模式五：受真实频段能量与治理上限驱动的粒子声场

    private func drawParticleField(
        context: inout GraphicsContext,
        size: CGSize,
        palette: VisualizerThemePalette
    ) {
        let center = CGPoint(x: size.width * 0.5, y: size.height * 0.47)
        let maxR = min(size.width, size.height) * 0.44
        let energyBoost = CGFloat(frame.isRealSignalActive ? (frame.rmsLevel * 1.6 + frame.highBandEnergy * 0.6) : 0.22)

        // 可见粒子数直接响应性能治理策略 `maxParticleCount` 与当前 RMS 能量
        let ratio = frame.isRealSignalActive ? max(0.35, min(1.0, Double(frame.rmsLevel) * 2.2 + 0.35)) : 0.45
        let visibleCount = max(8, min(policy.maxParticleCount, Int(Double(policy.maxParticleCount) * ratio)))
        let count = min(visibleCount, particleState.particles.count)

        var renderedCenters: [CGPoint] = []
        renderedCenters.reserveCapacity(count)

        for i in 0..<count {
            let p = particleState.particles[i]
            let r = CGFloat(p.radialRatio) * maxR * (0.85 + CGFloat(frame.lowBandEnergy) * 0.28)
            let x = center.x + CGFloat(cos(p.angle)) * r
            let y = center.y + CGFloat(sin(p.angle)) * r
            let pt = CGPoint(x: x, y: y)
            renderedCenters.append(pt)

            let sizeFactor = 1.0 + CGFloat(frame.midBandEnergy) * 0.9
            let radius = CGFloat(p.size) * sizeFactor
            let color: Color = i.isMultiple(of: 3)
                ? palette.particleSparkColor
                : (i.isMultiple(of: 2) ? palette.particleCoreColor : palette.highBandColor)
            let alpha = min(0.95, 0.28 + Double(energyBoost) * 0.68)

            context.fill(
                Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                with: .color(color.opacity(alpha))
            )
        }

        // 在中高帧率下绘制邻近声场微连线，体现粒子群体共振结构
        if policy.tier != .eco15fps, renderedCenters.count > 4 {
            let maxLinkDistSq: CGFloat = 68 * 68
            var linksPath = Path()
            let linkLimit = min(renderedCenters.count, 42)
            for i in 0..<linkLimit {
                let a = renderedCenters[i]
                for j in (i + 1)..<linkLimit {
                    let b = renderedCenters[j]
                    let dx = a.x - b.x
                    let dy = a.y - b.y
                    if dx * dx + dy * dy <= maxLinkDistSq {
                        linksPath.move(to: a)
                        linksPath.addLine(to: b)
                    }
                }
            }
            context.stroke(
                linksPath,
                with: .color(palette.midBandColor.opacity(0.16 + Double(frame.midBandEnergy) * 0.18)),
                lineWidth: 0.9
            )
        }
    }

    // MARK: - 7. Reduce Motion 静态高对比度降级画布

    private func drawReducedMotionStaticView(
        context: inout GraphicsContext,
        size: CGSize,
        palette: VisualizerThemePalette
    ) {
        // 渲染静态三频能量柱与静止 24 柱低对比频谱快照，零闪烁零运动
        let bands = resolvedSpectrumBands()
        let step = max(1, bands.count / 24)
        let horizontalPad: CGFloat = 32
        let usableWidth = max(120, size.width - horizontalPad * 2)
        let colCount = min(24, bands.count / step)
        let slotW = usableWidth / CGFloat(max(1, colCount))
        let barW = max(5, slotW * 0.56)
        let baselineY = size.height * 0.58
        let maxH = size.height * 0.30

        for i in 0..<colCount {
            let energy = Double(bands[i * step])
            let h = max(10, CGFloat(energy) * maxH)
            let x = horizontalPad + CGFloat(i) * slotW + (slotW - barW) * 0.5
            let colColor = i < 8 ? palette.lowBandColor : (i < 16 ? palette.midBandColor : palette.highBandColor)
            context.fill(
                Path(roundedRect: CGRect(x: x, y: baselineY - h, width: barW, height: h), cornerRadius: 4),
                with: .color(colColor.opacity(0.82))
            )
        }
    }

    // MARK: - 信号降级兜底计算（确保未播放或无源预览下画面依然协调有序）

    private func resolvedSpectrumBands() -> [Float] {
        if frame.isRealSignalActive && !frame.spectrumBands.isEmpty {
            return frame.spectrumBands
        }
        let barCount = 48
        var fallback = [Float](repeating: 0.08, count: barCount)
        guard !fallbackLayers.isEmpty else { return fallback }
        for idx in 0..<barCount {
            let normFreq = Double(idx) / Double(barCount - 1)
            var sum = 0.0
            for (lIdx, layer) in fallbackLayers.enumerated() {
                let center = min(max(0.14 + layer.tone * 0.70 + Double(lIdx % 3) * 0.05, 0.06), 0.94)
                let dist = normFreq - center
                sum += layer.volume * exp(-(dist * dist) / 0.045) * 0.45
            }
            fallback[idx] = Float(min(max(sum, 0.08), 0.85))
        }
        return fallback
    }

    private func resolvedWaveform(channel: Int) -> [Float] {
        if frame.isRealSignalActive {
            return channel == 0 ? frame.waveformLeft : frame.waveformRight
        }
        var rest = [Float](repeating: 0, count: 128)
        let phase = channel == 0 ? 0.0 : 0.65
        for i in 0..<128 {
            let u = Double(i) / 127.0
            rest[i] = Float(sin(u * .pi * 4.0 + phase) * 0.14)
        }
        return rest
    }
}
