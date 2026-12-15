import SwiftUI

/// 【职责说明】：绘制节拍器摆锤与可交互逐拍重音灯阵画布（机械摆杆动态弧线 + 拍号节拍格子点击循环 5 级重音 + Reduce Motion 静态高对比指示降级）。
/// 【设计模式】：纯表现层 Canvas 组件（Presentational Metronome Pendulum & Beat Grid）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题一致性与 Reduce Motion 合规原则。
public struct MetronomePendulumAndGridCanvas: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let isRunning: Bool
    private let currentBeatIndex: Int
    private let currentSubdivisionIndex: Int
    private let subdivisionSteps: Int
    private let barIndex: Int
    private let effectiveBPM: Double
    private let beatAccents: [BeatAccentLevel]
    private let beatPulseToken: UInt64
    private let onTapBeatAccent: (Int) -> Void

    @State private var pendulumSide: Bool = false

    /// 【业务意图】：构建绑定节拍器遥测态的双重视觉展示组件。
    /// 【边界条件】：自动适配从 2 拍到 12 拍的各类复合拍号；重音柱格保留至少 44pt 可触达热区。
    /// 【副作用】：点击单拍柱格透传索引回调至外部 ViewModel。
    public init(
        isRunning: Bool,
        currentBeatIndex: Int,
        currentSubdivisionIndex: Int,
        subdivisionSteps: Int,
        barIndex: Int,
        effectiveBPM: Double,
        beatAccents: [BeatAccentLevel],
        beatPulseToken: UInt64,
        onTapBeatAccent: @escaping (Int) -> Void
    ) {
        self.isRunning = isRunning
        self.currentBeatIndex = currentBeatIndex
        self.currentSubdivisionIndex = currentSubdivisionIndex
        self.subdivisionSteps = max(1, subdivisionSteps)
        self.barIndex = barIndex
        self.effectiveBPM = effectiveBPM
        self.beatAccents = beatAccents
        self.beatPulseToken = beatPulseToken
        self.onTapBeatAccent = onTapBeatAccent
    }

    public var body: some View {
        let isEn = language.effectiveLanguage() == .en
        VStack(spacing: theme.spacing.md) {
            // 顶部：机械声学摆锤弧度仪 + BPM/小节指示
            ZStack {
                Canvas(rendersAsynchronously: true) { context, size in
                    drawPendulumArc(context: &context, size: size)
                }
                .frame(height: 122)

                VStack(spacing: 4) {
                    Text("\(Int(effectiveBPM.rounded()))")
                        .font(.system(size: 40, weight: .bold, design: .monospaced))
                        .foregroundStyle(isRunning ? theme.colors.accentAmber : theme.colors.textPrimary)
                        .contentTransition(.numericText())
                    Text(isEn ? "BPM · BAR \(barIndex + 1)" : "BPM · 第 \(barIndex + 1) 小节")
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(theme.colors.textMuted)
                }
                .padding(.top, 28)
            }
            .acousticRecessedWell()
            .onChange(of: currentBeatIndex) { _, _ in
                guard !reduceMotion, isRunning else { return }
                let beatDuration = min(0.85, max(0.14, 60.0 / max(30.0, effectiveBPM) * 0.85))
                withAnimation(.easeInOut(duration: beatDuration)) {
                    pendulumSide.toggle()
                }
            }
            .onChange(of: isRunning) { _, running in
                if !running {
                    pendulumSide = false
                }
            }

            // 中部：逐拍 5 级重音可视化控制条（点击每柱即可切换：重音 / 次重音 / 普通 / 轻拍 / 静音）
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(isEn ? "BEAT ACCENT MATRIX (TAP TO CYCLE)" : "逐拍重音分布（轻触单拍可循环切换强弱/静音）")
                        .font(theme.typography.eyebrow)
                        .foregroundStyle(theme.colors.textMuted)
                    Spacer()
                    if subdivisionSteps > 1 {
                        HStack(spacing: 4) {
                            ForEach(0..<subdivisionSteps, id: \.self) { subIdx in
                                let lit = isRunning && subIdx == currentSubdivisionIndex
                                Circle()
                                    .fill(lit ? theme.colors.accentMist : theme.colors.borderSubtle)
                                    .frame(width: 7, height: 7)
                            }
                        }
                    }
                }

                HStack(spacing: 6) {
                    ForEach(Array(beatAccents.enumerated()), id: \.offset) { idx, level in
                        let isActiveBeat = isRunning && idx == currentBeatIndex
                        beatCell(index: idx, level: level, isActive: isActiveBeat, isEn: isEn)
                    }
                }
            }
        }
    }

    private func beatCell(index: Int, level: BeatAccentLevel, isActive: Bool, isEn: Bool) -> some View {
        let fillHeightFraction: CGFloat = {
            switch level {
            case .mute: return 0.14
            case .ghost: return 0.34
            case .normal: return 0.56
            case .secondary: return 0.78
            case .accent: return 1.0
            }
        }()
        let barColor: Color = {
            if level == .mute { return theme.colors.textMuted.opacity(0.35) }
            if level == .accent { return theme.colors.accentAmber }
            if level == .secondary { return theme.colors.accentMist }
            return theme.colors.accentBotanical
        }()

        return Button {
            onTapBeatAccent(index)
        } label: {
            VStack(spacing: 4) {
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(theme.colors.surfacePrimary)
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(barColor.opacity(isActive ? 1.0 : (level == .mute ? 0.30 : 0.65)))
                        .frame(height: max(6, 46 * fillHeightFraction))
                        .padding(3)
                }
                .frame(height: 52)
                .overlay {
                    if isActive {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(barColor, lineWidth: 2.0)
                    }
                }

                Text("\(index + 1)")
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(isActive ? barColor : theme.colors.textMuted)
            }
            .frame(maxWidth: .infinity, minHeight: 68)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isEn
            ? "Beat \(index + 1), \(level.displayLabel(isEnglish: true))"
            : "第 \(index + 1) 拍，\(level.displayLabel(isEnglish: false))")
    }

    private func drawPendulumArc(context: inout GraphicsContext, size: CGSize) {
        let pivot = CGPoint(x: size.width * 0.5, y: size.height * 0.92)
        let armLength = min(size.width * 0.38, size.height * 0.76)

        // 背景刻度扇弧
        var arc = Path()
        arc.addArc(
            center: pivot,
            radius: armLength,
            startAngle: .degrees(-130),
            endAngle: .degrees(-50),
            clockwise: false
        )
        context.stroke(
            arc,
            with: .color(theme.colors.borderSubtle.opacity(0.8)),
            style: StrokeStyle(lineWidth: 2.0, dash: [4, 5])
        )

        // 左右止点锚标
        for deg in [-130.0, -90.0, -50.0] {
            let rad = deg * .pi / 180.0
            let pt = CGPoint(x: pivot.x + cos(rad) * armLength, y: pivot.y + sin(rad) * armLength)
            let dotR: CGFloat = deg == -90.0 ? 3.5 : 2.5
            context.fill(
                Path(ellipseIn: CGRect(x: pt.x - dotR, y: pt.y - dotR, width: dotR * 2, height: dotR * 2)),
                with: .color(theme.colors.textMuted.opacity(0.6))
            )
        }

        // 计算当前摆角（Reduce Motion 下停驻正中仅随拍点闪烁）
        let angleDeg: Double
        if reduceMotion || !isRunning {
            angleDeg = -90.0
        } else {
            angleDeg = pendulumSide ? -56.0 : -124.0
        }
        let rad = angleDeg * .pi / 180.0
        let tip = CGPoint(x: pivot.x + cos(rad) * armLength, y: pivot.y + sin(rad) * armLength)

        // 摆杆连接线
        var stem = Path()
        stem.move(to: pivot)
        stem.addLine(to: tip)
        context.stroke(
            stem,
            with: .color(isRunning ? theme.colors.accentAmber.opacity(0.85) : theme.colors.borderSubtle),
            style: StrokeStyle(lineWidth: 3.0, lineCap: .round)
        )

        // 摆锤重块光晕
        let hammerColor = currentBeatIndex == 0 && isRunning ? theme.colors.accentAmber : theme.colors.accentMist
        let r: CGFloat = isRunning ? 8.5 : 6.0
        context.fill(
            Path(ellipseIn: CGRect(x: tip.x - r, y: tip.y - r, width: r * 2, height: r * 2)),
            with: .color(hammerColor)
        )
    }
}
