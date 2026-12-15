import SwiftUI

/// 【职责说明】：单个程序化声源的沉浸式声层卡片，包含专属程序化实时动效底幕、机械开关以及弹性展开的音量与音色阻尼推子。
/// 【设计模式】：纯渲染展示组件（Presentational Card Component）+ 装饰器材质叠加。
/// 【设计原则】：遵循单一职责原则(SRP)与高内聚表现层封装。
public struct SoundLayerCard: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language

    private let layer: SoundLayer
    private let algorithmDescription: String
    private let isEnginePlaying: Bool
    private let onToggle: () -> Void
    private let onVolumeChanged: (Double) -> Void
    private let onToneChanged: (Double) -> Void
    private let onDetent: () -> Void
    private let onEditingEnded: () -> Void
    private let onBinauralBandSelected: ((BinauralBrainwaveBand) -> Void)?
    private let onBinauralCarrierChanged: ((Double) -> Void)?
    private let onBinauralBeatChanged: ((Double) -> Void)?
    private let onSolo: (() -> Void)?
    private let onResetParameters: (() -> Void)?
    private let onOpenInDesignLab: (() -> Void)?

    /// 【业务意图】：装配单个声源控制卡片。
    /// 【边界条件】：仅当声层开启且引擎处于 `.playing` 时驱动背景实时视觉化动效，其余状态省电静置；当声源为 `.binauralBeats` 时呈现脑波频段与载波/频差双调节。
    /// 【副作用】：纯声明式渲染，交互回调透传外部。
    public init(
        layer: SoundLayer,
        algorithmDescription: String,
        isEnginePlaying: Bool,
        onToggle: @escaping () -> Void,
        onVolumeChanged: @escaping (Double) -> Void,
        onToneChanged: @escaping (Double) -> Void,
        onDetent: @escaping () -> Void,
        onEditingEnded: @escaping () -> Void,
        onBinauralBandSelected: ((BinauralBrainwaveBand) -> Void)? = nil,
        onBinauralCarrierChanged: ((Double) -> Void)? = nil,
        onBinauralBeatChanged: ((Double) -> Void)? = nil,
        onSolo: (() -> Void)? = nil,
        onResetParameters: (() -> Void)? = nil,
        onOpenInDesignLab: (() -> Void)? = nil
    ) {
        self.layer = layer
        self.algorithmDescription = algorithmDescription
        self.isEnginePlaying = isEnginePlaying
        self.onToggle = onToggle
        self.onVolumeChanged = onVolumeChanged
        self.onToneChanged = onToneChanged
        self.onDetent = onDetent
        self.onEditingEnded = onEditingEnded
        self.onBinauralBandSelected = onBinauralBandSelected
        self.onBinauralCarrierChanged = onBinauralCarrierChanged
        self.onBinauralBeatChanged = onBinauralBeatChanged
        self.onSolo = onSolo
        self.onResetParameters = onResetParameters
        self.onOpenInDesignLab = onOpenInDesignLab
    }

    public var body: some View {
        let isActive = !layer.isMuted
        let shouldAnimate = isActive && isEnginePlaying
        let cardShape = RoundedRectangle(cornerRadius: theme.spacing.panelRadius, style: .continuous)

        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            // 顶部主行：图标徽章 + 名称类别 + 实时增益读数 + 机械开关
            HStack(spacing: theme.spacing.sm) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isActive ? theme.colors.accentAmber.opacity(0.16) : theme.colors.surfaceRecessed)
                        .frame(width: 42, height: 42)
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(
                                    isActive ? theme.colors.accentAmber.opacity(0.45) : theme.colors.borderSubtle,
                                    lineWidth: theme.spacing.hairlineWidth
                                )
                        }

                    Image(systemName: layer.kind.semanticSymbolName)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(isActive ? theme.colors.accentAmber : theme.colors.textMuted)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(HushBilingualContentCatalog.soundDisplayName(for: layer.kind, language: language))
                            .font(theme.typography.sectionTitle)
                            .foregroundStyle(isActive ? theme.colors.textPrimary : theme.colors.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)

                        if isActive {
                            Text("\(Int((layer.volume * 100).rounded()))%")
                                .font(theme.typography.telemetryMono)
                                .foregroundStyle(theme.colors.accentAmber)
                        }
                    }

                    Text(
                        isActive
                        ? algorithmDescription
                        : HushBilingualContentCatalog.soundCategory(for: layer.kind, language: language)
                    )
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                        .lineLimit(1)
                }

                Spacer()

                AcousticToggleSwitch(
                    isOn: isActive,
                    accessibilityLabel: "\(layer.kind.displayName)声层开关",
                    onToggle: onToggle
                )
                .accessibilityIdentifier(HushAccessibilityID.Studio.layerToggle(layer.kind.rawValue))
            }

            // 开启后弹性展开的音量与音色明暗双阻尼推子
            if isActive {
                VStack(spacing: theme.spacing.sm) {
                    AcousticFader(
                        title: "声层音量",
                        value: layer.volume,
                        accentColor: theme.colors.accentAmber,
                        valueText: "\(Int((layer.volume * 100).rounded()))%",
                        onChanged: onVolumeChanged,
                        onDetent: onDetent,
                        onEditingEnded: onEditingEnded
                    )

                    AcousticFader(
                        title: "音色明暗",
                        value: layer.tone,
                        accentColor: theme.colors.accentMist,
                        valueText: toneDescriptor(layer.tone),
                        onChanged: onToneChanged,
                        onDetent: onDetent,
                        onEditingEnded: onEditingEnded
                    )

                    if layer.kind == .binauralBeats {
                        binauralControlsSection
                    }
                }
                .padding(.top, 4)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(theme.spacing.md)
        .background {
            ZStack {
                cardShape
                    .fill(
                        LinearGradient(
                            colors: [
                                isActive ? theme.colors.surfacePrimary : theme.colors.surfaceRecessed.opacity(0.92),
                                theme.colors.surfaceRecessed
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                // 程序化声学可视化动效层
                ProceduralSoundVisualizer(
                    kind: layer.kind,
                    isAnimating: shouldAnimate,
                    intensity: layer.volume,
                    tone: layer.tone
                )
                .clipShape(cardShape)

                cardShape
                    .strokeBorder(
                        isActive ? theme.colors.borderFocus : theme.colors.borderSubtle,
                        lineWidth: theme.spacing.hairlineWidth
                    )
            }
            .shadow(
                color: isActive ? theme.colors.accentAmber.opacity(0.08) : Color.black.opacity(0.35),
                radius: isActive ? 16 : 10,
                x: 0,
                y: 8
            )
        }
        .hushPointerHoverEffect(cornerRadius: theme.spacing.panelRadius)
        .contextMenu {
            Button(action: onToggle) {
                Label(isActive ? "关闭此声层" : "开启此声层", systemImage: isActive ? "speaker.slash" : "speaker.wave.2")
            }
            if let onSolo {
                Button(action: onSolo) {
                    Label("独奏（Solo）", systemImage: "headphones")
                }
            }
            if let onResetParameters {
                Button(action: onResetParameters) {
                    Label("重置默认音量与音色", systemImage: "arrow.counterclockwise")
                }
            }
            if let onOpenInDesignLab {
                Button(action: onOpenInDesignLab) {
                    Label("在声音设计实验室精修", systemImage: "tuningfork")
                }
            }
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.82), value: isActive)
    }

    /// 【业务意图】：将 0~1 的音色明暗浮点值映射为直观的声学语义读数。
    /// 【边界条件】：分段均匀分布，覆盖低沉暖厚到清亮通透。
    /// 【副作用】：纯字符串映射。
    private func toneDescriptor(_ tone: Double) -> String {
        switch tone {
        case ..<0.28:
            return "深沉"
        case ..<0.48:
            return "温润"
        case ..<0.72:
            return "均衡"
        default:
            return "清亮"
        }
    }

    /// 【业务意图】：为「双耳节拍」专属声层渲染脑波频段快选（Delta / Theta / Alpha / Beta）与载波/差频阻尼推子。
    /// 【边界条件】：载波范围 `80~500Hz`，双耳频差范围 `0.5~30Hz`。
    /// 【副作用】：通过可选回调透传调音变化至 `SoundscapeStudioViewModel`。
    private var binauralControlsSection: some View {
        let cfg = layer.resolvedBinauralConfig
        let activeBand = cfg.brainwaveBand
        let carrierSpan = BinauralBeatConfig.carrierRangeHz.upperBound - BinauralBeatConfig.carrierRangeHz.lowerBound
        let carrierNorm = (cfg.carrierFrequencyHz - BinauralBeatConfig.carrierRangeHz.lowerBound) / carrierSpan
        let beatSpan = BinauralBeatConfig.beatRangeHz.upperBound - BinauralBeatConfig.beatRangeHz.lowerBound
        let beatNorm = (cfg.beatFrequencyHz - BinauralBeatConfig.beatRangeHz.lowerBound) / beatSpan

        return VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack(spacing: 6) {
                Image(systemName: "headphones")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.colors.accentMist)
                Text("脑波频段 · \(activeBand.displayName)（请佩戴耳机聆听）")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            HStack(spacing: 6) {
                ForEach(BinauralBrainwaveBand.allCases) { band in
                    let isSelected = band == activeBand
                    Button {
                        onBinauralBandSelected?(band)
                    } label: {
                        Text(band.shortLabel)
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 34)
                            .background {
                                Capsule(style: .continuous)
                                    .fill(isSelected ? theme.colors.accentAmber : theme.colors.surfaceRecessed)
                                    .overlay {
                                        if !isSelected {
                                            Capsule(style: .continuous)
                                                .strokeBorder(theme.colors.borderSubtle, lineWidth: theme.spacing.hairlineWidth)
                                        }
                                    }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("脑波频段 \(band.displayName)")
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                }
            }

            AcousticFader(
                title: "载波频率",
                value: carrierNorm,
                accentColor: theme.colors.accentMist,
                valueText: "\(Int(cfg.carrierFrequencyHz.rounded())) Hz",
                onChanged: { normalized in
                    let hz = BinauralBeatConfig.carrierRangeHz.lowerBound + normalized * carrierSpan
                    onBinauralCarrierChanged?(hz)
                },
                onDetent: onDetent,
                onEditingEnded: onEditingEnded
            )

            AcousticFader(
                title: "双耳频差",
                value: beatNorm,
                accentColor: theme.colors.accentAmber,
                valueText: String(format: "%.1f Hz · %@", cfg.beatFrequencyHz, activeBand.shortLabel),
                onChanged: { normalized in
                    let hz = BinauralBeatConfig.beatRangeHz.lowerBound + normalized * beatSpan
                    onBinauralBeatChanged?(hz)
                },
                onDetent: onDetent,
                onEditingEnded: onEditingEnded
            )
        }
        .padding(theme.spacing.sm)
        .acousticRecessedWell()
    }
}
