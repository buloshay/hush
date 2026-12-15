import SwiftUI

/// 【职责说明】：为第 8 步扩容的 11 种程序化声源提供专属「夜幕声屿」Canvas 动态视觉化图形（保持既有 9 种图形实现不变）。
/// 【设计模式】：策略绘制扩展（Procedural Canvas Visualizers Extension）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)，仅扩充新分支绘制算法而不改动原有绘图实现。
extension ProceduralSoundVisualizer {
    /// 清晨鸟鸣：优雅滑翔弧线与晨曦跃动鸣唱微光点
    func drawMorningBirds(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        let count = 5
        for i in 0..<count {
            let phase = (time * (0.24 + Double(i) * 0.05) + Double(i) * 0.21).truncatingRemainder(dividingBy: 1.0)
            let startX = size.width * (0.30 + Double(i) * 0.12)
            let yBase = size.height * (0.72 - phase * 0.48)
            var wingPath = Path()
            let wingSpan = 10.0 + 4.0 * tone
            let flap = sin(time * (6.0 + Double(i)) + Double(i)) * 4.5 * level
            wingPath.move(to: CGPoint(x: startX - wingSpan, y: yBase + flap))
            wingPath.addQuadCurve(
                to: CGPoint(x: startX, y: yBase - 3.0),
                control: CGPoint(x: startX - wingSpan * 0.5, y: yBase - 6.0)
            )
            wingPath.addQuadCurve(
                to: CGPoint(x: startX + wingSpan, y: yBase + flap),
                control: CGPoint(x: startX + wingSpan * 0.5, y: yBase - 6.0)
            )
            let fade = sin(phase * Double.pi)
            context.stroke(
                wingPath,
                with: .color((i % 2 == 0 ? colors.accentAmber : colors.accentMist).opacity(0.45 * fade * level)),
                style: StrokeStyle(lineWidth: 1.6, lineCap: .round)
            )
        }
    }

    /// 夏夜虫鸣：草丛间分立明灭的高频齿脉节奏点阵条
    func drawNightCrickets(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        let clusters = 5
        for c in 0..<clusters {
            let cx = size.width * (0.28 + Double(c) * 0.15)
            let cy = size.height * (0.36 + Double((c * 2) % 3) * 0.18)
            let chirpWindow = sin(time * (1.8 + Double(c) * 0.37) + Double(c) * 1.3)
            let pulseIntensity = chirpWindow > 0.15 ? chirpWindow : 0.12
            for bar in 0..<5 {
                let bx = cx + Double(bar - 2) * 5.0
                let bh = (4.0 + (8.0 + 6.0 * tone) * pulseIntensity * level) * (1.0 - abs(Double(bar - 2)) * 0.18)
                let rect = CGRect(x: bx - 1.2, y: cy - bh * 0.5, width: 2.4, height: bh)
                context.fill(
                    Path(roundedRect: rect, cornerRadius: 1.2),
                    with: .color(colors.accentMist.opacity(0.44 * pulseIntensity * level))
                )
            }
        }
    }

    /// 山间溪流：交错弯折溪流丝带与随水势飘升的透明水泡环
    func drawBrookStream(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        let steps = 40
        for ribbon in 0..<2 {
            var path = Path()
            let baseY = size.height * (ribbon == 0 ? 0.54 : 0.68)
            for s in 0...steps {
                let u = Double(s) / Double(steps)
                let x = u * size.width
                let ripple = sin(u * 11.0 - time * (2.6 + Double(ribbon) * 0.8)) * (6.0 + 7.0 * level)
                let secondary = cos(u * 19.0 - time * 1.9) * (2.5 + 3.0 * tone)
                let y = baseY + ripple + secondary
                if s == 0 { path.move(to: CGPoint(x: x, y: y)) }
                else { path.addLine(to: CGPoint(x: x, y: y)) }
            }
            context.stroke(
                path,
                with: .color(colors.accentMist.opacity((ribbon == 0 ? 0.42 : 0.25) * level)),
                style: StrokeStyle(lineWidth: ribbon == 0 ? 1.8 : 1.2, lineCap: .round)
            )
        }

        for b in 0..<8 {
            let phase = (time * (0.55 + Double(b % 3) * 0.18) + Double(b) * 0.14).truncatingRemainder(dividingBy: 1.0)
            let x = size.width * (0.24 + (Double((b * 29) % 10) / 10.0) * 0.70)
            let y = size.height * (0.85 - phase * 0.58)
            let r = (2.5 + 4.0 * tone) * (0.5 + 0.5 * phase)
            let rect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
            context.stroke(
                Path(ellipseIn: rect),
                with: .color(colors.textPrimary.opacity(0.32 * sin(phase * Double.pi) * level)),
                lineWidth: 1.0
            )
        }
    }

    /// 午后咖啡馆：缭绕升起的暖雾曲线与瓷杯声学涟漪圈
    func drawCafeAmbience(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        for wisp in 0..<3 {
            let baseX = size.width * (0.58 + Double(wisp) * 0.11)
            var path = Path()
            let segs = 18
            for s in 0...segs {
                let u = Double(s) / Double(segs)
                let y = size.height * (0.82 - u * 0.62)
                let sway = sin(u * 6.0 - time * (1.2 + Double(wisp) * 0.25) + Double(wisp)) * (5.0 + 7.0 * level)
                let x = baseX + sway
                if s == 0 { path.move(to: CGPoint(x: x, y: y)) }
                else { path.addLine(to: CGPoint(x: x, y: y)) }
            }
            context.stroke(
                path,
                with: .color(colors.accentAmber.opacity((0.28 + 0.12 * tone) * level)),
                style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
            )
        }

        // 右下瓷杯轻碰涟漪
        for ring in 0..<2 {
            let p = (time * 0.42 + Double(ring) * 0.5).truncatingRemainder(dividingBy: 1.0)
            let center = CGPoint(x: size.width * 0.80, y: size.height * 0.65)
            let r = 8.0 + p * 26.0
            context.stroke(
                Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                with: .color(colors.textPrimary.opacity((1.0 - p) * 0.26 * level)),
                lineWidth: 1.1
            )
        }
    }

    /// 蒸汽火车：匀速掠过的铁道枕木刻度脉冲与车窗微亮蒸汽团
    func drawSteamTrain(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        let sleeperCount = 14
        let trackY = size.height * 0.72
        let travelOffset = (time * 0.9).truncatingRemainder(dividingBy: 1.0)
        for idx in 0..<sleeperCount {
            let u = (Double(idx) / Double(sleeperCount) - travelOffset / Double(sleeperCount) + 1.0).truncatingRemainder(dividingBy: 1.0)
            let x = size.width * 0.18 + u * (size.width * 0.78)
            let isAxlePulse = idx % 4 == 0
            let h = isAxlePulse ? (10.0 + 8.0 * level) : 5.0
            let rect = CGRect(x: x - 1.5, y: trackY - h * 0.5, width: 3.0, height: h)
            context.fill(
                Path(roundedRect: rect, cornerRadius: 1.5),
                with: .color((isAxlePulse ? colors.accentAmber : colors.textMuted).opacity(0.45 * level))
            )
        }

        // 车顶飘逸向后的蒸汽脉冲圆弧
        for puff in 0..<4 {
            let p = (time * 0.65 + Double(puff) * 0.25).truncatingRemainder(dividingBy: 1.0)
            let x = size.width * (0.86 - p * 0.56)
            let y = size.height * (0.42 - p * 0.18)
            let r = 6.0 + p * (14.0 + 8.0 * tone)
            context.fill(
                Path(ellipseIn: CGRect(x: x - r, y: y - r * 0.65, width: r * 2, height: r * 1.3)),
                with: .color(colors.textPrimary.opacity((1.0 - p) * 0.14 * level))
            )
        }
    }

    /// 万米机舱：层流高速平直气流线与稳态涡扇柔光带
    func drawAirplaneCabin(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        for band in 0..<4 {
            let y = size.height * (0.28 + Double(band) * 0.16)
            var path = Path()
            let steps = 28
            for s in 0...steps {
                let u = Double(s) / Double(steps)
                let x = u * size.width
                let gentle = sin(u * 4.0 - time * (0.6 + Double(band) * 0.1)) * (1.8 * level)
                if s == 0 { path.move(to: CGPoint(x: x, y: y + gentle)) }
                else { path.addLine(to: CGPoint(x: x, y: y + gentle)) }
            }
            context.stroke(
                path,
                with: .color((band % 2 == 0 ? colors.accentMist : colors.textSecondary).opacity((0.22 + 0.12 * tone) * level)),
                style: StrokeStyle(lineWidth: band == 1 ? 1.8 : 1.1, lineCap: .round)
            )
        }
    }

    /// 复古时钟：摆锤弧线律动与扇形刻度齿标
    func drawVintageClock(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        let pivot = CGPoint(x: size.width * 0.76, y: 10.0)
        let armLength = size.height * 0.68
        let swing = sin(time * Double.pi) * (0.26 + 0.08 * level) // 精确 2 秒全摆周期 ≈ 1Hz 滴答
        let bob = CGPoint(
            x: pivot.x + sin(swing) * armLength,
            y: pivot.y + cos(swing) * armLength
        )

        var rod = Path()
        rod.move(to: pivot)
        rod.addLine(to: bob)
        context.stroke(
            rod,
            with: .color(colors.accentAmber.opacity(0.38 * level)),
            style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
        )

        let bobR = 7.5 + 2.5 * tone
        context.fill(
            Path(ellipseIn: CGRect(x: bob.x - bobR, y: bob.y - bobR, width: bobR * 2, height: bobR * 2)),
            with: .color(colors.accentAmber.opacity(0.45 * level))
        )
        context.stroke(
            Path(ellipseIn: CGRect(x: bob.x - bobR, y: bob.y - bobR, width: bobR * 2, height: bobR * 2)),
            with: .color(colors.textPrimary.opacity(0.45 * level)),
            lineWidth: 1.0
        )
    }

    /// 安心心跳：平滑柔和的低饱和暖琥珀双峰脉搏波曲线
    func drawHeartbeat(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        var path = Path()
        let steps = 72
        let midY = size.height * 0.62
        let beatPhase = (time * 1.03).truncatingRemainder(dividingBy: 1.0)
        let pulseGlow = beatPhase < 0.25 ? sin(beatPhase / 0.25 * Double.pi) : 0.2

        for s in 0...steps {
            let u = Double(s) / Double(steps)
            let x = u * size.width
            let localPhase = (u * 2.2 - time * 0.55).truncatingRemainder(dividingBy: 1.0)
            let wrapped = localPhase < 0 ? localPhase + 1.0 : localPhase

            // S1 + S2 双圆润心搏峰形
            let s1 = exp(-pow((wrapped - 0.35) / 0.032, 2.0)) * 22.0
            let s2 = exp(-pow((wrapped - 0.54) / 0.028, 2.0)) * 13.0
            let y = midY - (s1 + s2) * level * (0.75 + 0.25 * tone)
            if s == 0 { path.move(to: CGPoint(x: x, y: y)) }
            else { path.addLine(to: CGPoint(x: x, y: y)) }
        }

        context.stroke(
            path,
            with: .color(colors.accentEmber.opacity((0.28 + 0.34 * pulseGlow) * level)),
            style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round)
        )
    }

    /// 深空长音：倾斜旋转轨道椭圆与漂浮和声微星光点
    func drawSpaceDrone(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        let center = CGPoint(x: size.width * 0.72, y: size.height * 0.50)
        for orbit in 0..<3 {
            let rx = (34.0 + Double(orbit) * 24.0) * (0.85 + 0.15 * level)
            let ry = rx * 0.42
            let angle = time * (0.14 + Double(orbit) * 0.05) + Double(orbit) * 0.8

            var orbitPath = Path()
            let segs = 40
            for s in 0...segs {
                let theta = (Double(s) / Double(segs)) * 2.0 * Double.pi
                let lx = cos(theta) * rx
                let ly = sin(theta) * ry
                let px = center.x + lx * cos(angle) - ly * sin(angle)
                let py = center.y + lx * sin(angle) + ly * cos(angle)
                if s == 0 { orbitPath.move(to: CGPoint(x: px, y: py)) }
                else { orbitPath.addLine(to: CGPoint(x: px, y: py)) }
            }
            context.stroke(
                orbitPath,
                with: .color((orbit == 1 ? colors.accentAmber : colors.accentMist).opacity(0.28 * level)),
                lineWidth: 1.1
            )

            let nodeAngle = time * (0.5 + Double(orbit) * 0.2) + Double(orbit) * 2.1
            let nlx = cos(nodeAngle) * rx
            let nly = sin(nodeAngle) * ry
            let nx = center.x + nlx * cos(angle) - nly * sin(angle)
            let ny = center.y + nlx * sin(angle) + nly * cos(angle)
            let nr = 2.0 + 1.5 * tone
            context.fill(
                Path(ellipseIn: CGRect(x: nx - nr, y: ny - nr, width: nr * 2, height: nr * 2)),
                with: .color(colors.textPrimary.opacity(0.50 * level))
            )
        }
    }

    /// 颂钵冥想：同心青铜谐振驻波圆环向外缓缓呼吸扩散
    func drawSingingBowl(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        let center = CGPoint(x: size.width * 0.74, y: size.height * 0.50)
        for ring in 0..<4 {
            let phase = (time * 0.22 + Double(ring) * 0.25).truncatingRemainder(dividingBy: 1.0)
            let radius = 12.0 + phase * (56.0 + 14.0 * tone)
            let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
            context.stroke(
                Path(ellipseIn: rect),
                with: .color(colors.accentAmber.opacity((1.0 - phase) * 0.44 * level)),
                lineWidth: 1.5 - CGFloat(phase) * 0.6
            )
        }
    }

    /// 双耳节拍：左右耳两组微频偏正弦波（琥珀 vs 雾青）叠加形成直观拍频包络
    func drawBinauralBeats(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        tone: Double,
        colors: HushColorTokens
    ) {
        let steps = 56
        let midY = size.height * 0.54
        let baseFreqCycles = 4.5 + 2.0 * tone

        for channel in 0..<2 {
            var path = Path()
            let freqOffset = channel == 0 ? 0.0 : 0.75
            let speed = channel == 0 ? 1.4 : 1.75
            let amp = (11.0 + 10.0 * level)

            for s in 0...steps {
                let u = Double(s) / Double(steps)
                let x = u * size.width
                let env = sin(u * Double.pi)
                let y = midY + sin(u * (baseFreqCycles + freqOffset) * 2.0 * Double.pi - time * speed) * amp * env
                if s == 0 { path.move(to: CGPoint(x: x, y: y)) }
                else { path.addLine(to: CGPoint(x: x, y: y)) }
            }

            let strokeColor = channel == 0 ? colors.accentAmber : colors.accentMist
            context.stroke(
                path,
                with: .color(strokeColor.opacity(0.45 * level)),
                style: StrokeStyle(lineWidth: 1.7, lineCap: .round)
            )
        }
    }
}
