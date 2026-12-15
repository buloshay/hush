import SwiftUI

/// 【职责说明】：专注页内的声景联动控制卡，展示当前关联声景与活跃发声声层，支持开跑前一键切换及计时期间展开混音微调。
/// 【设计模式】：纯渲染展示组件（Presentational Panel）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)。
public struct FocusSoundscapeLinkCard: View {
    @Environment(\.hushTheme) private var theme

    private let soundscapeName: String
    private let activeLayers: [SoundLayer]
    private let masterVolume: Double
    private let isSessionActive: Bool
    private let isMixerExpanded: Bool
    private let onOpenSoundscapePicker: () -> Void
    private let onToggleMixerExpanded: () -> Void
    private let onMasterVolumeChanged: (Double) -> Void
    private let onLayerVolumeChanged: (SoundKind, Double) -> Void
    private let onSliderDetent: () -> Void
    private let onCommitMix: () -> Void

    /// 【业务意图】：构建声景联动与计时中微调卡片。
    /// 【边界条件】：待机态显示「切换声景」，运行/暂停态显示「微调混音」。
    /// 【副作用】：纯声明式渲染。
    public init(
        soundscapeName: String,
        activeLayers: [SoundLayer],
        masterVolume: Double,
        isSessionActive: Bool,
        isMixerExpanded: Bool,
        onOpenSoundscapePicker: @escaping () -> Void,
        onToggleMixerExpanded: @escaping () -> Void,
        onMasterVolumeChanged: @escaping (Double) -> Void,
        onLayerVolumeChanged: @escaping (SoundKind, Double) -> Void,
        onSliderDetent: @escaping () -> Void,
        onCommitMix: @escaping () -> Void
    ) {
        self.soundscapeName = soundscapeName
        self.activeLayers = activeLayers
        self.masterVolume = masterVolume
        self.isSessionActive = isSessionActive
        self.isMixerExpanded = isMixerExpanded
        self.onOpenSoundscapePicker = onOpenSoundscapePicker
        self.onToggleMixerExpanded = onToggleMixerExpanded
        self.onMasterVolumeChanged = onMasterVolumeChanged
        self.onLayerVolumeChanged = onLayerVolumeChanged
        self.onSliderDetent = onSliderDetent
        self.onCommitMix = onCommitMix
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack(alignment: .center, spacing: theme.spacing.sm) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("联动声景")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                    Text(soundscapeName)
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                        .lineLimit(1)
                }

                Spacer()

                if isSessionActive {
                    Button(action: onToggleMixerExpanded) {
                        HStack(spacing: 5) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 12, weight: .semibold))
                            Text(isMixerExpanded ? "收起微调" : "微调声景")
                                .font(theme.typography.caption)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(theme.colors.accentAmber)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .acousticRecessedWell()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isMixerExpanded ? "收起声景混音微调" : "展开微调当前声景")
                } else {
                    Button(action: onOpenSoundscapePicker) {
                        HStack(spacing: 5) {
                            Image(systemName: "waveform.and.magnifyingglass")
                                .font(.system(size: 12, weight: .semibold))
                            Text("切换声景")
                                .font(theme.typography.caption)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(theme.colors.accentMist)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .acousticRecessedWell()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("切换伴随声景")
                    .accessibilityHint("当前声景为\(soundscapeName)")
                }
            }

            if activeLayers.isEmpty {
                Text("开始专注后将自动启用默认「深林雨夜」陪伴声景。")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: theme.spacing.xs) {
                        ForEach(activeLayers) { layer in
                            HStack(spacing: 6) {
                                Image(systemName: layer.kind.semanticSymbolName)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(isSessionActive ? theme.colors.accentAmber : theme.colors.accentMist)
                                Text(layer.kind.displayName)
                                    .font(theme.typography.caption)
                                    .foregroundStyle(theme.colors.textPrimary)
                                Text("\(Int((layer.volume * 100).rounded()))%")
                                    .font(theme.typography.telemetryMono)
                                    .foregroundStyle(theme.colors.textMuted)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .acousticRecessedWell()
                        }
                    }
                }
            }

            if isSessionActive && isMixerExpanded {
                VStack(spacing: theme.spacing.sm) {
                    AcousticFader(
                        title: "主输出增益",
                        value: masterVolume,
                        accentColor: theme.colors.accentAmber,
                        valueText: "\(Int((masterVolume * 100).rounded()))%",
                        onChanged: onMasterVolumeChanged,
                        onDetent: onSliderDetent,
                        onEditingEnded: onCommitMix
                    )

                    ForEach(activeLayers) { layer in
                        AcousticFader(
                            title: layer.kind.displayName,
                            value: layer.volume,
                            accentColor: theme.colors.accentMist,
                            valueText: "\(Int((layer.volume * 100).rounded()))%",
                            onChanged: { next in
                                onLayerVolumeChanged(layer.kind, next)
                            },
                            onDetent: onSliderDetent,
                            onEditingEnded: onCommitMix
                        )
                    }
                }
                .padding(.top, 4)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: isSessionActive)
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: isMixerExpanded)
    }
}
