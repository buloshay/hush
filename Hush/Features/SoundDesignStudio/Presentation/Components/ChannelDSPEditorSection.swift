import SwiftUI

/// 【职责说明】：渲染单通道 DSP 效果链的三段专用编辑器（参数化三段 EQ 曲线 + 压缩/门 + 双耳空间方位雷达与混响发送）。
/// 【设计模式】：纯表现层子面板集合（Modular DSP Inspector Views）。
/// 【设计原则】：遵循单一职责原则(SRP)与去系统默认控件原则。
public struct ChannelDSPEditorSection: View {
    @Environment(\.hushTheme) private var theme

    private let activeTab: SoundDesignInspectorTab
    @Binding private var dspConfig: ChannelDSPConfig
    private let onDetent: () -> Void
    private let onCommitted: () -> Void

    /// 【业务意图】：构建绑定到通道 DSP 配置的嵌入式编辑器界面。
    /// 【边界条件】：任意子面板变更实时回写绑定值并触发 `onCommitted`。
    /// 【副作用】：通过 `Binding` 与闭包向上回传调音变化。
    public init(
        activeTab: SoundDesignInspectorTab,
        dspConfig: Binding<ChannelDSPConfig>,
        onDetent: @escaping () -> Void,
        onCommitted: @escaping () -> Void
    ) {
        self.activeTab = activeTab
        self._dspConfig = dspConfig
        self.onDetent = onDetent
        self.onCommitted = onCommitted
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            masterBypassRow

            switch activeTab {
            case .channelEQ:
                eqPanel
            case .dynamics:
                dynamicsPanel
            case .spatialAndSend:
                spatialPanel
            case .synthParams, .savedLibrary:
                EmptyView()
            }
        }
    }

    private var masterBypassRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("通道 DSP 效果链总开关")
                    .font(theme.typography.body)
                    .foregroundStyle(theme.colors.textPrimary)
                Text(dspConfig.isBypassed ? "当前整体旁路（零染色直通）" : "效果链已激活处理中")
                    .font(theme.typography.caption)
                    .foregroundStyle(dspConfig.isBypassed ? theme.colors.textMuted : theme.colors.accentAmber)
            }
            Spacer()
            AcousticToggleSwitch(
                isOn: !dspConfig.isBypassed,
                accessibilityLabel: "通道 DSP 链总开关"
            ) {
                dspConfig.isBypassed.toggle()
                onCommitted()
            }
        }
        .padding(theme.spacing.sm)
        .acousticRecessedWell()
    }

    // MARK: - 1. 参数化三段均衡器面板

    private var eqPanel: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack {
                Text("三段参量均衡（EQ）")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                AcousticToggleSwitch(
                    isOn: !dspConfig.eq.isBypassed,
                    accessibilityLabel: "均衡器旁路开关"
                ) {
                    dspConfig.eq.isBypassed.toggle()
                    if !dspConfig.eq.isBypassed && dspConfig.isBypassed {
                        dspConfig.isBypassed = false
                    }
                    onCommitted()
                }
            }

            eqFrequencyCurvePreview

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: theme.spacing.xs) {
                AcousticRotaryKnob(
                    title: "低架增益",
                    value: (dspConfig.eq.lowShelfGainDB + 12.0) / 24.0,
                    minLabel: "-12dB",
                    maxLabel: "+12dB",
                    valueText: String(format: "%+.1f dB", dspConfig.eq.lowShelfGainDB),
                    accentColor: theme.colors.accentAmber,
                    onChanged: { u in
                        dspConfig.eq.lowShelfGainDB = -12.0 + u * 24.0
                        dspConfig.eq.isBypassed = false
                        dspConfig.isBypassed = false
                        onCommitted()
                    },
                    onDetent: onDetent,
                    onEditingEnded: onCommitted
                )

                AcousticRotaryKnob(
                    title: "中频峰值",
                    value: (dspConfig.eq.midPeakGainDB + 12.0) / 24.0,
                    minLabel: "-12dB",
                    maxLabel: "+12dB",
                    valueText: String(format: "%+.1f dB", dspConfig.eq.midPeakGainDB),
                    accentColor: theme.colors.accentMist,
                    onChanged: { u in
                        dspConfig.eq.midPeakGainDB = -12.0 + u * 24.0
                        dspConfig.eq.isBypassed = false
                        dspConfig.isBypassed = false
                        onCommitted()
                    },
                    onDetent: onDetent,
                    onEditingEnded: onCommitted
                )

                AcousticRotaryKnob(
                    title: "高架增益",
                    value: (dspConfig.eq.highShelfGainDB + 12.0) / 24.0,
                    minLabel: "-12dB",
                    maxLabel: "+12dB",
                    valueText: String(format: "%+.1f dB", dspConfig.eq.highShelfGainDB),
                    accentColor: theme.colors.accentAmber,
                    onChanged: { u in
                        dspConfig.eq.highShelfGainDB = -12.0 + u * 24.0
                        dspConfig.eq.isBypassed = false
                        dspConfig.isBypassed = false
                        onCommitted()
                    },
                    onDetent: onDetent,
                    onEditingEnded: onCommitted
                )
            }

            AcousticFader(
                title: "低架拐点频率",
                value: (dspConfig.eq.lowShelfFreqHz - 40.0) / 460.0,
                accentColor: theme.colors.accentAmber,
                valueText: "\(Int(dspConfig.eq.lowShelfFreqHz.rounded())) Hz",
                onChanged: { u in
                    dspConfig.eq.lowShelfFreqHz = 40.0 + u * 460.0
                    dspConfig.eq.isBypassed = false
                    dspConfig.isBypassed = false
                    onCommitted()
                },
                onDetent: onDetent,
                onEditingEnded: onCommitted
            )

            AcousticFader(
                title: "中频扫频频率",
                value: (dspConfig.eq.midPeakFreqHz - 200.0) / 5_800.0,
                accentColor: theme.colors.accentMist,
                valueText: "\(Int(dspConfig.eq.midPeakFreqHz.rounded())) Hz",
                onChanged: { u in
                    dspConfig.eq.midPeakFreqHz = 200.0 + u * 5_800.0
                    dspConfig.eq.isBypassed = false
                    dspConfig.isBypassed = false
                    onCommitted()
                },
                onDetent: onDetent,
                onEditingEnded: onCommitted
            )

            AcousticFader(
                title: "中频品质因数 Q",
                value: (dspConfig.eq.midPeakQ - 0.4) / 7.6,
                accentColor: theme.colors.accentMist,
                valueText: String(format: "Q %.2f", dspConfig.eq.midPeakQ),
                onChanged: { u in
                    dspConfig.eq.midPeakQ = 0.4 + u * 7.6
                    dspConfig.eq.isBypassed = false
                    dspConfig.isBypassed = false
                    onCommitted()
                },
                onDetent: onDetent,
                onEditingEnded: onCommitted
            )

            AcousticFader(
                title: "高架拐点频率",
                value: (dspConfig.eq.highShelfFreqHz - 1_500.0) / 12_500.0,
                accentColor: theme.colors.accentAmber,
                valueText: "\(Int(dspConfig.eq.highShelfFreqHz.rounded())) Hz",
                onChanged: { u in
                    dspConfig.eq.highShelfFreqHz = 1_500.0 + u * 12_500.0
                    dspConfig.eq.isBypassed = false
                    dspConfig.isBypassed = false
                    onCommitted()
                },
                onDetent: onDetent,
                onEditingEnded: onCommitted
            )
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: !dspConfig.isBypassed && !dspConfig.eq.isBypassed)
    }

    private var eqFrequencyCurvePreview: some View {
        Canvas(rendersAsynchronously: true) { context, size in
            let midY = size.height * 0.5
            var zeroLine = Path()
            zeroLine.move(to: CGPoint(x: 0, y: midY))
            zeroLine.addLine(to: CGPoint(x: size.width, y: midY))
            context.stroke(zeroLine, with: .color(theme.colors.borderSubtle), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

            let isActive = !dspConfig.isBypassed && !dspConfig.eq.isBypassed
            var curve = Path()
            let steps = 72
            for s in 0...steps {
                let u = Double(s) / Double(steps)
                let freq = 20.0 * pow(1000.0, u) // 对数扫频 20Hz ~ 20kHz
                let lowFactor = 1.0 / (1.0 + pow(freq / max(40.0, dspConfig.eq.lowShelfFreqHz), 2.0))
                let highFactor = 1.0 / (1.0 + pow(max(1_000.0, dspConfig.eq.highShelfFreqHz) / freq, 2.0))
                let octDiff = log2(freq / max(100.0, dspConfig.eq.midPeakFreqHz))
                let midFactor = exp(-pow(octDiff * dspConfig.eq.midPeakQ * 1.1, 2.0))
                let totalDB = isActive
                    ? (dspConfig.eq.lowShelfGainDB * lowFactor + dspConfig.eq.midPeakGainDB * midFactor + dspConfig.eq.highShelfGainDB * highFactor)
                    : 0.0
                let clampedDB = min(max(totalDB, -14.0), 14.0)
                let y = midY - (clampedDB / 14.0) * (size.height * 0.40)
                let x = u * size.width
                if s == 0 { curve.move(to: CGPoint(x: x, y: y)) }
                else { curve.addLine(to: CGPoint(x: x, y: y)) }
            }

            context.stroke(
                curve,
                with: .color(isActive ? theme.colors.accentAmber : theme.colors.textMuted),
                style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
            )
        }
        .frame(height: 88)
        .padding(.horizontal, 6)
        .acousticRecessedWell()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("参量均衡实时频响曲线预览")
    }

    // MARK: - 2. 动态压缩与噪声门面板

    private var dynamicsPanel: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack {
                Text("通道动态压缩器与噪声门")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                AcousticToggleSwitch(
                    isOn: !dspConfig.dynamics.isBypassed,
                    accessibilityLabel: "动态处理旁路开关"
                ) {
                    dspConfig.dynamics.isBypassed.toggle()
                    if !dspConfig.dynamics.isBypassed && dspConfig.isBypassed {
                        dspConfig.isBypassed = false
                    }
                    onCommitted()
                }
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: theme.spacing.sm) {
                AcousticRotaryKnob(
                    title: "压缩阈值",
                    value: (dspConfig.dynamics.compressorThresholdDB + 40.0) / 40.0,
                    minLabel: "-40dB",
                    maxLabel: "0dB",
                    valueText: "\(Int(dspConfig.dynamics.compressorThresholdDB.rounded())) dBFS",
                    accentColor: theme.colors.accentAmber,
                    onChanged: { u in
                        dspConfig.dynamics.compressorThresholdDB = -40.0 + u * 40.0
                        dspConfig.dynamics.isBypassed = false
                        dspConfig.isBypassed = false
                        onCommitted()
                    },
                    onDetent: onDetent,
                    onEditingEnded: onCommitted
                )

                AcousticRotaryKnob(
                    title: "压缩比率",
                    value: (dspConfig.dynamics.compressorRatio - 1.0) / 11.0,
                    minLabel: "1:1",
                    maxLabel: "12:1",
                    valueText: String(format: "%.1f : 1", dspConfig.dynamics.compressorRatio),
                    accentColor: theme.colors.accentMist,
                    onChanged: { u in
                        dspConfig.dynamics.compressorRatio = 1.0 + u * 11.0
                        dspConfig.dynamics.isBypassed = false
                        dspConfig.isBypassed = false
                        onCommitted()
                    },
                    onDetent: onDetent,
                    onEditingEnded: onCommitted
                )
            }

            AcousticFader(
                title: "启动时间 Attack",
                value: (dspConfig.dynamics.attackMs - 1.0) / 99.0,
                accentColor: theme.colors.accentAmber,
                valueText: "\(Int(dspConfig.dynamics.attackMs.rounded())) ms",
                onChanged: { u in
                    dspConfig.dynamics.attackMs = 1.0 + u * 99.0
                    dspConfig.dynamics.isBypassed = false
                    dspConfig.isBypassed = false
                    onCommitted()
                },
                onDetent: onDetent,
                onEditingEnded: onCommitted
            )

            AcousticFader(
                title: "释放时间 Release",
                value: (dspConfig.dynamics.releaseMs - 20.0) / 780.0,
                accentColor: theme.colors.accentMist,
                valueText: "\(Int(dspConfig.dynamics.releaseMs.rounded())) ms",
                onChanged: { u in
                    dspConfig.dynamics.releaseMs = 20.0 + u * 780.0
                    dspConfig.dynamics.isBypassed = false
                    dspConfig.isBypassed = false
                    onCommitted()
                },
                onDetent: onDetent,
                onEditingEnded: onCommitted
            )

            HStack {
                Text("启用向下扩展噪声门")
                    .font(theme.typography.body)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                AcousticToggleSwitch(
                    isOn: dspConfig.dynamics.gateEnabled,
                    accessibilityLabel: "启用噪声门"
                ) {
                    dspConfig.dynamics.gateEnabled.toggle()
                    if dspConfig.dynamics.gateEnabled {
                        dspConfig.dynamics.isBypassed = false
                        dspConfig.isBypassed = false
                    }
                    onCommitted()
                }
            }
            .padding(theme.spacing.sm)
            .acousticRecessedWell()

            if dspConfig.dynamics.gateEnabled {
                AcousticFader(
                    title: "噪声门阈值",
                    value: (dspConfig.dynamics.gateThresholdDB + 80.0) / 70.0,
                    accentColor: theme.colors.accentEmber,
                    valueText: "\(Int(dspConfig.dynamics.gateThresholdDB.rounded())) dBFS",
                    onChanged: { u in
                        dspConfig.dynamics.gateThresholdDB = -80.0 + u * 70.0
                        onCommitted()
                    },
                    onDetent: onDetent,
                    onEditingEnded: onCommitted
                )
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: !dspConfig.isBypassed && !dspConfig.dynamics.isBypassed)
    }

    // MARK: - 3. 双耳空间化与混响发送面板

    private var spatialPanel: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack {
                Text("双耳空间方位与混响发送")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                AcousticToggleSwitch(
                    isOn: !dspConfig.spatial.isBypassed,
                    accessibilityLabel: "双耳空间化旁路开关"
                ) {
                    dspConfig.spatial.isBypassed.toggle()
                    if !dspConfig.spatial.isBypassed && dspConfig.isBypassed {
                        dspConfig.isBypassed = false
                    }
                    onCommitted()
                }
            }

            spatialRadarPreview

            AcousticFader(
                title: "水平方位 Azimuth（HRTF ITD/头影）",
                value: (dspConfig.spatial.azimuth + 1.0) * 0.5,
                accentColor: theme.colors.accentAmber,
                valueText: azimuthLabel(dspConfig.spatial.azimuth),
                onChanged: { u in
                    dspConfig.spatial.azimuth = -1.0 + u * 2.0
                    dspConfig.spatial.isBypassed = false
                    dspConfig.isBypassed = false
                    onCommitted()
                },
                onDetent: onDetent,
                onEditingEnded: onCommitted
            )

            AcousticFader(
                title: "立体声场宽度",
                value: dspConfig.spatial.stereoWidth / 2.0,
                accentColor: theme.colors.accentMist,
                valueText: "\(Int((dspConfig.spatial.stereoWidth * 100).rounded()))%",
                onChanged: { u in
                    dspConfig.spatial.stereoWidth = u * 2.0
                    dspConfig.spatial.isBypassed = false
                    dspConfig.isBypassed = false
                    onCommitted()
                },
                onDetent: onDetent,
                onEditingEnded: onCommitted
            )

            AcousticFader(
                title: "双耳全通去相关",
                value: dspConfig.spatial.binauralDecorrelation,
                accentColor: theme.colors.accentMist,
                valueText: "\(Int((dspConfig.spatial.binauralDecorrelation * 100).rounded()))%",
                onChanged: { u in
                    dspConfig.spatial.binauralDecorrelation = u
                    dspConfig.spatial.isBypassed = false
                    dspConfig.isBypassed = false
                    onCommitted()
                },
                onDetent: onDetent,
                onEditingEnded: onCommitted
            )

            AcousticFader(
                title: "全局混响总线发送量 Reverb Send",
                value: dspConfig.reverbSend,
                accentColor: theme.colors.accentAmber,
                valueText: "\(Int((dspConfig.reverbSend * 100).rounded()))%",
                onChanged: { u in
                    dspConfig.reverbSend = u
                    onCommitted()
                },
                onDetent: onDetent,
                onEditingEnded: onCommitted
            )
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: (!dspConfig.isBypassed && !dspConfig.spatial.isBypassed) || dspConfig.reverbSend > 0.01)
    }

    private var spatialRadarPreview: some View {
        let isActive = !dspConfig.isBypassed && !dspConfig.spatial.isBypassed
        let az = dspConfig.spatial.azimuth
        let widthSpread = dspConfig.spatial.stereoWidth

        return Canvas(rendersAsynchronously: true) { context, size in
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.78)
            let radius = min(size.width * 0.42, size.height * 0.68)

            // 半圆听音声场弧线
            var arc = Path()
            arc.addArc(center: center, radius: radius, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
            context.stroke(arc, with: .color(theme.colors.borderSubtle), lineWidth: 1.2)

            // 听者头部中心点
            context.fill(
                Path(ellipseIn: CGRect(x: center.x - 5, y: center.y - 5, width: 10, height: 10)),
                with: .color(theme.colors.textSecondary)
            )

            // 目标声源定位点与声场宽度扇形指示
            let angleDeg = 270.0 + az * 75.0
            let rad = angleDeg * Double.pi / 180.0
            let sourceCenter = CGPoint(x: center.x + cos(rad) * radius * 0.78, y: center.y + sin(rad) * radius * 0.78)
            let haloR = CGFloat(10.0 + widthSpread * 11.0)
            let haloRect = CGRect(x: sourceCenter.x - haloR, y: sourceCenter.y - haloR, width: haloR * 2, height: haloR * 2)

            context.fill(
                Path(ellipseIn: haloRect),
                with: .color((isActive ? theme.colors.accentAmber : theme.colors.textMuted).opacity(0.22))
            )
            context.fill(
                Path(ellipseIn: CGRect(x: sourceCenter.x - 6, y: sourceCenter.y - 6, width: 12, height: 12)),
                with: .color(isActive ? theme.colors.accentAmber : theme.colors.textSecondary)
            )
        }
        .frame(height: 98)
        .acousticRecessedWell()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("声源空间定位声场雷达图，当前方位 \(azimuthLabel(az))")
    }

    private func azimuthLabel(_ val: Double) -> String {
        if abs(val) < 0.04 { return "正中 C" }
        let pct = Int((abs(val) * 100).rounded())
        return val < 0 ? "L \(pct)%" : "R \(pct)%"
    }
}
