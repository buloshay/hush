import SwiftUI

/// 【职责说明】：混音台顶部全局主控面板卡片，承载播放/暂停、停止、存为声景、全部静音、能量共振视觉柱及主音量推子。
/// 【设计模式】：纯渲染展示组件（Presentational Card Component）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)，不直接持有仓库或引擎引用。
public struct MasterConsoleCard: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let engineState: AudioEngineLifecycleState
    private let activeLayerCount: Int
    private let masterVolume: Double
    private let canSaveMix: Bool
    private let onTogglePlay: () -> Void
    private let onStop: () -> Void
    private let onSaveMix: () -> Void
    private let onSilenceAll: () -> Void
    private let onMasterVolumeChanged: (Double) -> Void
    private let onSliderDetent: () -> Void
    private let onMasterVolumeCommitted: () -> Void

    /// 【业务意图】：装配主控台纯渲染卡片。
    /// 【边界条件】：全部交互通过闭包向上回调 ViewModel。
    /// 【副作用】：纯声明式渲染。
    public init(
        engineState: AudioEngineLifecycleState,
        activeLayerCount: Int,
        masterVolume: Double,
        canSaveMix: Bool,
        onTogglePlay: @escaping () -> Void,
        onStop: @escaping () -> Void,
        onSaveMix: @escaping () -> Void,
        onSilenceAll: @escaping () -> Void,
        onMasterVolumeChanged: @escaping (Double) -> Void,
        onSliderDetent: @escaping () -> Void,
        onMasterVolumeCommitted: @escaping () -> Void
    ) {
        self.engineState = engineState
        self.activeLayerCount = activeLayerCount
        self.masterVolume = masterVolume
        self.canSaveMix = canSaveMix
        self.onTogglePlay = onTogglePlay
        self.onStop = onStop
        self.onSaveMix = onSaveMix
        self.onSilenceAll = onSilenceAll
        self.onMasterVolumeChanged = onMasterVolumeChanged
        self.onSliderDetent = onSliderDetent
        self.onMasterVolumeCommitted = onMasterVolumeCommitted
    }

    public var body: some View {
        let isPlaying = engineState == .playing

        VStack(alignment: .leading, spacing: theme.spacing.md) {
            if layoutMetrics.widthTier != .compact {
                HStack(alignment: .center, spacing: theme.spacing.lg) {
                    VStack(alignment: .leading, spacing: theme.spacing.md) {
                        HStack(alignment: .center, spacing: theme.spacing.sm) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("主混音总线")
                                    .font(theme.typography.sectionTitle)
                                    .foregroundStyle(theme.colors.textPrimary)
                                Text(statusSubtitle)
                                    .font(theme.typography.caption)
                                    .foregroundStyle(isPlaying ? theme.colors.accentAmber : theme.colors.textSecondary)
                            }
                            Spacer()
                            acousticMeterBars(isPlaying: isPlaying)
                        }

                        transportActionRow(isPlaying: isPlaying)
                    }
                    .frame(maxWidth: .infinity)

                    AcousticFader(
                        title: "主输出增益",
                        value: masterVolume,
                        accentColor: theme.colors.accentAmber,
                        valueText: "\(Int((masterVolume * 100).rounded()))%",
                        onChanged: onMasterVolumeChanged,
                        onDetent: onSliderDetent,
                        onEditingEnded: onMasterVolumeCommitted
                    )
                    .frame(maxWidth: 320)
                }
            } else {
                // 顶部状态与实时能量共振柱
                HStack(alignment: .center, spacing: theme.spacing.sm) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("主混音总线")
                            .font(theme.typography.sectionTitle)
                            .foregroundStyle(theme.colors.textPrimary)
                        Text(statusSubtitle)
                            .font(theme.typography.caption)
                            .foregroundStyle(isPlaying ? theme.colors.accentAmber : theme.colors.textSecondary)
                    }

                    Spacer()

                    acousticMeterBars(isPlaying: isPlaying)
                }

                // 控制台动作按钮组
                transportActionRow(isPlaying: isPlaying)

                // 主音量阻尼推子
                AcousticFader(
                    title: "主输出增益",
                    value: masterVolume,
                    accentColor: theme.colors.accentAmber,
                    valueText: "\(Int((masterVolume * 100).rounded()))%",
                    onChanged: onMasterVolumeChanged,
                    onDetent: onSliderDetent,
                    onEditingEnded: onMasterVolumeCommitted
                )
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: isPlaying)
        .hushPointerHoverEffect(hoverScale: 1.005, cornerRadius: theme.spacing.panelRadius)
    }

    private func transportActionRow(isPlaying: Bool) -> some View {
        HStack(spacing: theme.spacing.xs) {
            Button(action: onTogglePlay) {
                HStack(spacing: 8) {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .bold))
                    Text(isPlaying ? "暂停声景" : "聆听声景")
                        .font(theme.typography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(theme.colors.onAccentText)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 44)
                .background {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(theme.colors.accentAmber)
                        .shadow(
                            color: theme.colors.accentAmber.opacity(isPlaying ? 0.35 : 0.15),
                            radius: isPlaying ? 10 : 4
                        )
                }
            }
            .buttonStyle(.plain)
            .hushPillHoverEffect()
            .accessibilityLabel(isPlaying ? "暂停声景播放" : "开始聆听声景")
            .accessibilityHint(statusSubtitle)
            .accessibilityIdentifier(HushAccessibilityID.Studio.masterPlayPauseButton)

            compactActionButton(
                symbol: "stop.fill",
                label: "停止",
                isEnabled: engineState != .idle,
                action: onStop
            )
            .hushPillHoverEffect()

            compactActionButton(
                symbol: "bookmark.fill",
                label: "保存",
                isEnabled: canSaveMix,
                action: onSaveMix
            )
            .hushPillHoverEffect()
            .accessibilityIdentifier(HushAccessibilityID.Studio.saveMixButton)

            compactActionButton(
                symbol: "speaker.slash",
                label: "清空",
                isEnabled: canSaveMix,
                action: onSilenceAll
            )
            .hushPillHoverEffect()
        }
    }

    /// 【业务意图】：生成当前引擎与开启声层数的可读提示语。
    /// 【边界条件】：覆盖空闲、运行与零声层边界。
    /// 【副作用】：无副作用。
    private var statusSubtitle: String {
        if engineState == .playing {
            return "正在合成 · \(activeLayerCount) 轨声层混响中"
        }
        if activeLayerCount > 0 {
            return "\(engineState.displayTitle) · 已就绪 \(activeLayerCount) 轨声层"
        }
        return "待机 · 开启下方任意声层或选取声景"
    }

    /// 【业务意图】：渲染响应活跃声层数与播放状态的 7 柱声学微光电平条。
    /// 【边界条件】：未播放时保持低饱和静态微亮刻度，播放时使用低功耗 20fps `TimelineView` 律动。
    /// 【副作用】：纯视觉渲染。
    private func acousticMeterBars(isPlaying: Bool) -> some View {
        let shouldAnimate = isPlaying && !reduceMotion
        return TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !shouldAnimate)) { timeline in
            let t = shouldAnimate ? timeline.date.timeIntervalSinceReferenceDate : 0.0
            let barCount = 7
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(0..<barCount, id: \.self) { index in
                    let wave = shouldAnimate
                        ? (0.35 + 0.65 * abs(sin(t * (2.6 + Double(index) * 0.45) + Double(index))))
                        : (index < activeLayerCount ? 0.35 : 0.16)
                    let height = max(4.0, 22.0 * wave * (isPlaying ? (0.4 + 0.6 * masterVolume) : 1.0))

                    Capsule(style: .continuous)
                        .fill(isPlaying ? theme.colors.accentAmber : theme.colors.textMuted.opacity(0.45))
                        .frame(width: 3, height: height)
                }
            }
            .frame(height: 24, alignment: .bottom)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .acousticRecessedWell()
        }
        .accessibilityHidden(true)
    }

    /// 【业务意图】：渲染紧凑方形控制台图标按钮（停止 / 保存 / 清空）。
    /// 【边界条件】：遵守最小 44pt 触控热区与禁用半透明态。
    /// 【副作用】：点击触发外部动作闭包。
    private func compactActionButton(
        symbol: String,
        label: String,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                Text(label)
                    .font(theme.typography.dockLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(isEnabled ? theme.colors.textPrimary : theme.colors.textMuted)
            .frame(width: 52, height: 44)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(theme.colors.surfaceRecessed)
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(theme.colors.borderSubtle, lineWidth: theme.spacing.hairlineWidth)
                    }
            }
            .opacity(isEnabled ? 1.0 : 0.48)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(label)
        .accessibilityHint(isEnabled ? "轻点执行\(label)" : "当前不可用")
    }
}
