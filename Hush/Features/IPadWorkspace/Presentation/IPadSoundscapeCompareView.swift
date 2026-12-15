import SwiftUI

/// 【职责说明】：iPad 专属双栏声景 A/B 对比试听视图，左右分别装载可点击或拖拽替换的 A/B 槽位卡片，中央提供实时交叉混音推子与逐层参数差异表。
/// 【设计模式】：双栏对比容器视图（Dual-Slot Comparison Console）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题适配与拖拽交互集成原则。
public struct IPadSoundscapeCompareView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLayoutMetrics) private var layoutMetrics

    private let viewModel: SoundscapeCompareViewModel

    @State private var isDropATargeted: Bool = false
    @State private var isDropBTargeted: Bool = false

    /// 【业务意图】：装配大屏双栏 A/B 声景对比控制台。
    /// 【边界条件】：窄分屏下自动降级为纵向叠放；宽屏双栏并排呈现槽位 A 与 B。
    /// 【副作用】：纯声明式渲染与拖拽接收。
    public init(viewModel: SoundscapeCompareViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ZStack(alignment: .top) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: theme.spacing.lg) {
                    headerSection

                    if layoutMetrics.containerWidth >= 700 {
                        HStack(alignment: .top, spacing: theme.spacing.md) {
                            slotCard(soundscape: viewModel.slotASoundscape, isSlotA: true, isTargeted: isDropATargeted)
                                .dropDestination(for: SoundscapeDragPayload.self) { payloads, _ in
                                    guard let first = payloads.first else { return false }
                                    Task { await viewModel.assignDragPayload(first, toSlotA: true) }
                                    return true
                                } isTargeted: { hovering in
                                    isDropATargeted = hovering
                                }

                            slotCard(soundscape: viewModel.slotBSoundscape, isSlotA: false, isTargeted: isDropBTargeted)
                                .dropDestination(for: SoundscapeDragPayload.self) { payloads, _ in
                                    guard let first = payloads.first else { return false }
                                    Task { await viewModel.assignDragPayload(first, toSlotA: false) }
                                    return true
                                } isTargeted: { hovering in
                                    isDropBTargeted = hovering
                                }
                        }
                    } else {
                        VStack(spacing: theme.spacing.md) {
                            slotCard(soundscape: viewModel.slotASoundscape, isSlotA: true, isTargeted: isDropATargeted)
                                .dropDestination(for: SoundscapeDragPayload.self) { payloads, _ in
                                    guard let first = payloads.first else { return false }
                                    Task { await viewModel.assignDragPayload(first, toSlotA: true) }
                                    return true
                                } isTargeted: { hovering in
                                    isDropATargeted = hovering
                                }
                            slotCard(soundscape: viewModel.slotBSoundscape, isSlotA: false, isTargeted: isDropBTargeted)
                                .dropDestination(for: SoundscapeDragPayload.self) { payloads, _ in
                                    guard let first = payloads.first else { return false }
                                    Task { await viewModel.assignDragPayload(first, toSlotA: false) }
                                    return true
                                } isTargeted: { hovering in
                                    isDropBTargeted = hovering
                                }
                        }
                    }

                    crossfadeConsoleCard
                    diffMatrixCard
                }
                .padding(theme.spacing.lg)
                .padding(.bottom, layoutMetrics.bottomClearance(theme: theme))
            }

            if let toast = viewModel.statusToast {
                AcousticBadge(text: toast, tone: .amber, showsIndicatorDot: true)
                    .padding(.top, theme.spacing.xs)
                    .shadow(color: theme.colors.shadowColor, radius: 10, y: 4)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("A / B · SONIC COMPARISON")
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.accentMist)
                .tracking(1.6)
            Text("双栏声景对比试听")
                .font(theme.typography.displayTitle)
                .foregroundStyle(theme.colors.textPrimary)
            Text("可将左侧声景库任意预设直接拖入 A 或 B 槽位，拖动交叉滑块实时试听空间过渡并写入主工作室。")
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)
        }
    }

    private func slotCard(soundscape: Soundscape, isSlotA: Bool, isTargeted: Bool) -> some View {
        let slotTag = isSlotA ? "SLOT A" : "SLOT B"
        let accent = isSlotA ? theme.colors.accentAmber : theme.colors.accentMist
        let activeLayers = soundscape.layers.filter { !$0.isMuted }

        return VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack {
                AcousticBadge(text: slotTag, tone: isSlotA ? .amber : .mist, showsIndicatorDot: true)
                Spacer()
                Menu {
                    ForEach(viewModel.availableSoundscapes) { preset in
                        Button {
                            Task { await viewModel.assignPreset(preset, toSlotA: isSlotA) }
                        } label: {
                            HStack {
                                Text(preset.name)
                                if preset.id == soundscape.id {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("切换预设")
                        Image(systemName: "chevron.down")
                    }
                    .font(theme.typography.caption.weight(.semibold))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .acousticRecessedWell()
                }
                .hushPillHoverEffect()
            }

            Text(soundscape.name)
                .font(theme.typography.displayTitle)
                .foregroundStyle(theme.colors.textPrimary)

            Text(soundscape.subtitle)
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)
                .lineLimit(2)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(activeLayers) { layer in
                        Text("\(layer.kind.displayName) \(Int((layer.volume * 100).rounded()))%")
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(theme.colors.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .acousticRecessedWell()
                    }
                }
            }
        }
        .padding(theme.spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .acousticPanel(isHighlighted: isTargeted || (isSlotA ? viewModel.crossfadeBalance < 0.25 : viewModel.crossfadeBalance > 0.75))
        .overlay {
            if isTargeted {
                RoundedRectangle(cornerRadius: theme.spacing.panelRadius, style: .continuous)
                    .strokeBorder(accent, lineWidth: 2)
            }
        }
        .hushPointerHoverEffect()
    }

    private var crossfadeConsoleCard: some View {
        let pctB = Int((viewModel.crossfadeBalance * 100).rounded())
        let pctA = 100 - pctB

        return VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack {
                Text("交叉渐变控制台")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                Text("A \(pctA)%  ·  B \(pctB)%")
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(theme.colors.accentAmber)
            }

            AcousticFader(
                title: "A ↔ B 交叉混合比",
                value: viewModel.crossfadeBalance,
                accentColor: theme.colors.accentAmber,
                valueText: "A:\(pctA)% / B:\(pctB)%"
            ) { next in
                Task { await viewModel.updateCrossfadeBalance(next) }
            }

            HStack(spacing: theme.spacing.sm) {
                Button {
                    Task { await viewModel.toggleAudition() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: viewModel.isAuditioning ? "pause.fill" : "play.fill")
                        Text(viewModel.isAuditioning ? "暂停对比" : "开始试听")
                    }
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.onAccentText)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 46)
                    .background(Capsule(style: .continuous).fill(theme.colors.accentAmber))
                }
                .buttonStyle(.plain)
                .hushPillHoverEffect()

                quickSnapButton("纯听 A", target: 0.0)
                quickSnapButton("50/50 融合", target: 0.5)
                quickSnapButton("纯听 B", target: 1.0)

                Button {
                    Task { await viewModel.commitBlendedMixToMainStudio() }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.down.doc.fill")
                        Text("写入主工作室")
                    }
                    .font(theme.typography.caption.weight(.semibold))
                    .foregroundStyle(theme.colors.accentMist)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 46)
                    .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                .hushPillHoverEffect()
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: viewModel.isAuditioning)
    }

    private func quickSnapButton(_ title: String, target: Double) -> some View {
        Button {
            Task { await viewModel.snapBalance(to: target) }
        } label: {
            Text(title)
                .font(theme.typography.caption.weight(.semibold))
                .foregroundStyle(theme.colors.textPrimary)
                .padding(.horizontal, 12)
                .frame(minHeight: 46)
                .acousticRecessedWell()
        }
        .buttonStyle(.plain)
        .hushPillHoverEffect()
    }

    private var diffMatrixCard: some View {
        let diffs = viewModel.layerDiffs

        return VStack(alignment: .leading, spacing: theme.spacing.sm) {
            Text("逐声层参数对比矩阵（\(diffs.count) 路）")
                .font(theme.typography.sectionTitle)
                .foregroundStyle(theme.colors.textPrimary)

            ForEach(diffs) { diff in
                HStack(spacing: theme.spacing.sm) {
                    Text(diff.kind.displayName)
                        .font(theme.typography.body.weight(.semibold))
                        .foregroundStyle(theme.colors.textPrimary)
                        .frame(width: 96, alignment: .leading)

                    Text(diff.relationBadge)
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.accentMist)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule(style: .continuous).fill(theme.colors.accentMist.opacity(0.12)))

                    Spacer()

                    Text("A \(Int((diff.volumeA * 100).rounded()))%")
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(theme.colors.accentAmber)

                    Text("→ 混 \(Int((diff.blendedVolume * 100).rounded()))% ←")
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(theme.colors.textPrimary)

                    Text("B \(Int((diff.volumeB * 100).rounded()))%")
                        .font(theme.typography.telemetryMono)
                        .foregroundStyle(theme.colors.accentMist)
                }
                .padding(theme.spacing.sm)
                .acousticRecessedWell()
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }
}
