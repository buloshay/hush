import SwiftUI

/// 【职责说明】：全局 Schroeder 混响总线调控抽屉视图，支持开关总控、预设空间模型切换以及湿声/尺寸/预延时/高频阻尼四旋钮微调。
/// 【设计模式】：受控展示面板（Controlled Reverb Bus View）。
/// 【设计原则】：遵循单一职责原则(SRP)与去同质化设计要求。
public struct ReverbBusPanelView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    @Binding private var config: ReverbBusConfig
    private let activeSendLayerCount: Int
    private let onChanged: (ReverbBusConfig) -> Void
    private let onDetent: () -> Void

    /// 【业务意图】：构建全局 Schroeder 混响控制模态面板。
    /// 【边界条件】：实时绑定 `ReverbBusConfig` 并在任意变动时通知外层实时下发引擎。
    /// 【副作用】：纯声明式渲染，交互回调 `onChanged`。
    public init(
        config: Binding<ReverbBusConfig>,
        activeSendLayerCount: Int,
        onChanged: @escaping (ReverbBusConfig) -> Void,
        onDetent: @escaping () -> Void
    ) {
        self._config = config
        self.activeSendLayerCount = activeSendLayerCount
        self.onChanged = onChanged
        self.onDetent = onDetent
    }

    public var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                headerBar
                masterSwitchCard
                presetsCard
                knobsGridCard
            }
            .padding(theme.spacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
    }

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("SCHROEDER REVERB BUS")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Text("全局空间混响")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
            }
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.colors.textSecondary)
                    .frame(width: 44, height: 44)
                    .acousticRecessedWell()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭空间混响面板")
        }
    }

    private var masterSwitchCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("启用 Schroeder 算法混响总线")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Text(
                    activeSendLayerCount > 0
                        ? "已有 \(activeSendLayerCount) 轨声层开启混响发送（Comb × 4 + Allpass × 2）"
                        : "请先在「声音设计」或声景中为声层设置混响发送量，本页亦提供便捷预览预设"
                )
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            AcousticToggleSwitch(
                isOn: config.isEnabled,
                accessibilityLabel: "全局混响总开关"
            ) {
                config.isEnabled.toggle()
                if config.isEnabled && config.wetMix < 0.05 {
                    config.wetMix = 0.28
                }
                onChanged(config)
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: config.isEnabled)
    }

    private var presetsCard: some View {
        let presets: [(String, ReverbBusConfig)] = [
            ("关闭", .off),
            ("温润木屋", .intimateWoodRoom),
            ("空旷礼堂", .cathedralHall),
            ("山谷溶洞", .mistyCavern)
        ]

        return VStack(alignment: .leading, spacing: theme.spacing.sm) {
            Text("空间声场预设")
                .font(theme.typography.sectionTitle)
                .foregroundStyle(theme.colors.textPrimary)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: theme.spacing.xs) {
                ForEach(presets, id: \.0) { label, preset in
                    let isSelected = config == preset
                    Button {
                        config = preset
                        onChanged(preset)
                    } label: {
                        Text(label)
                            .font(theme.typography.caption)
                            .fontWeight(isSelected ? .semibold : .regular)
                            .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 42)
                            .background {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(isSelected ? theme.colors.accentAmber : theme.colors.surfaceRecessed)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private var knobsGridCard: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            Text("物理混响网络参数")
                .font(theme.typography.sectionTitle)
                .foregroundStyle(theme.colors.textPrimary)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: theme.spacing.sm) {
                AcousticRotaryKnob(
                    title: "湿声比例",
                    value: config.wetMix,
                    minLabel: "0%",
                    maxLabel: "100%",
                    valueText: "\(Int((config.wetMix * 100).rounded()))%",
                    accentColor: theme.colors.accentAmber,
                    onChanged: { u in
                        config.wetMix = u
                        config.isEnabled = true
                        onChanged(config)
                    },
                    onDetent: onDetent,
                    onEditingEnded: { onChanged(config) }
                )

                AcousticRotaryKnob(
                    title: "空间尺寸",
                    value: (config.roomSize - 0.10) / 0.85,
                    minLabel: "小厅",
                    maxLabel: "广宇",
                    valueText: "\(Int((config.roomSize * 100).rounded()))%",
                    accentColor: theme.colors.accentMist,
                    onChanged: { u in
                        config.roomSize = 0.10 + u * 0.85
                        config.isEnabled = true
                        onChanged(config)
                    },
                    onDetent: onDetent,
                    onEditingEnded: { onChanged(config) }
                )

                AcousticRotaryKnob(
                    title: "预延时",
                    value: config.preDelayMs / 80.0,
                    minLabel: "0ms",
                    maxLabel: "80ms",
                    valueText: "\(Int(config.preDelayMs.rounded())) ms",
                    accentColor: theme.colors.accentAmber,
                    onChanged: { u in
                        config.preDelayMs = u * 80.0
                        config.isEnabled = true
                        onChanged(config)
                    },
                    onDetent: onDetent,
                    onEditingEnded: { onChanged(config) }
                )

                AcousticRotaryKnob(
                    title: "高频阻尼",
                    value: config.damping,
                    minLabel: "清亮",
                    maxLabel: "柔和",
                    valueText: "\(Int((config.damping * 100).rounded()))%",
                    accentColor: theme.colors.accentMist,
                    onChanged: { u in
                        config.damping = u
                        config.isEnabled = true
                        onChanged(config)
                    },
                    onDetent: onDetent,
                    onEditingEnded: { onChanged(config) }
                )
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: config.isEnabled)
    }
}
