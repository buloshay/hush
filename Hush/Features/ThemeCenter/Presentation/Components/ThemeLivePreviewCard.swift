import SwiftUI

/// 【职责说明】：单套视觉主题的实时缩略互动预览卡片，使用候选主题真实的微缩推子、开关、导航坞与色板渲染现场观感。
/// 【设计模式】：环境作用域预览组件（Scoped Live Theme Preview Card）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)，严格以候选 `HushTheme` 注入子视图树确保真实零偏差预览。
public struct ThemeLivePreviewCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let candidate: HushTheme
    private let isSelected: Bool
    private let onSelect: () -> Void

    @State private var demoFaderLevel: Double = 0.68
    @State private var demoSwitchOn: Bool = true

    /// 【业务意图】：构建绑定候选主题与激活态回调的实时预览卡片。
    /// 【边界条件】：内部微缩交互控件可实时拖动拨动供用户体验零件手感和形态差异，主按钮触发全局应用该主题。
    /// 【副作用】：本地临时维护缩略推子与开关的体验态，不影响实际音频混音。
    public init(
        candidate: HushTheme,
        isSelected: Bool,
        onSelect: @escaping () -> Void
    ) {
        self.candidate = candidate
        self.isSelected = isSelected
        self.onSelect = onSelect
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: candidate.spacing.md) {
            cardHeader
            liveStagePreview
            paletteAndActionFooter
        }
        .padding(candidate.spacing.md)
        .acousticPanel(isHighlighted: isSelected)
        .hushPointerHoverEffect(hoverScale: 1.008, cornerRadius: candidate.spacing.panelRadius)
        .environment(\.hushTheme, candidate)
        .preferredColorScheme(candidate.preferredColorScheme)
        .contextMenu {
            Button(action: onSelect) {
                Label("切换至「\(candidate.name)」", systemImage: "checkmark.circle")
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// 【业务意图】：渲染主题英文眉标、中文名称、极性铭牌与当前激活标记。
    /// 【边界条件】：在亮/暗双极性画布下保持高对比易读性。
    /// 【副作用】：点击整卡头部即可快速选中该主题。
    private var cardHeader: some View {
        HStack(alignment: .top, spacing: candidate.spacing.sm) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(candidate.themeID.englishSubtitle)
                        .font(candidate.typography.eyebrow)
                        .foregroundStyle(candidate.colors.accentMist)
                        .tracking(1.4)

                    Text(candidate.isLight ? "浅色极性" : "暗色极性")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(candidate.colors.accentAmber)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background {
                            Capsule(style: .continuous)
                                .fill(candidate.colors.accentAmber.opacity(0.14))
                        }
                }

                Text(candidate.name)
                    .font(candidate.typography.displayTitle)
                    .foregroundStyle(candidate.colors.textPrimary)
            }

            Spacer(minLength: 8)

            Button(action: onSelect) {
                HStack(spacing: 5) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle.dashed")
                        .font(.system(size: 13, weight: .semibold))
                    Text(isSelected ? "当前启用" : "应用主题")
                        .font(candidate.typography.caption.weight(.semibold))
                }
                .foregroundStyle(isSelected ? candidate.colors.onAccentText : candidate.colors.textPrimary)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background {
                    Capsule(style: .continuous)
                        .fill(isSelected ? candidate.colors.accentAmber : candidate.colors.surfaceRecessed)
                        .overlay {
                            if !isSelected {
                                Capsule(style: .continuous)
                                    .strokeBorder(candidate.colors.borderSubtle, lineWidth: candidate.spacing.hairlineWidth)
                            }
                        }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isSelected ? "\(candidate.name) 已启用" : "切换至 \(candidate.name)")
            .accessibilityIdentifier(HushAccessibilityID.Profile.themeCard(candidate.id))
        }
    }

    /// 【业务意图】：在候选主题真实微缩画布内并排渲染实机推子、开关、声波柱及底栏样式轮廓，直观呈现零件形态差异。
    /// 【边界条件】：所有子控件通过 `.environment(\.hushTheme, candidate)` 自动读取候选主题的 `morphology` 与 `surfaceStyle`。
    /// 【副作用】：支持直接在预览卡片内试拨微缩开关与拖动推子。
    private var liveStagePreview: some View {
        VStack(spacing: candidate.spacing.sm) {
            HStack(spacing: candidate.spacing.md) {
                miniatureSoundBars
                Spacer(minLength: 6)
                AcousticToggleSwitch(
                    isOn: demoSwitchOn,
                    accessibilityLabel: "\(candidate.name) 预览开关"
                ) {
                    if reduceMotion {
                        demoSwitchOn.toggle()
                    } else {
                        withAnimation(candidate.motion.interactiveSpring) {
                            demoSwitchOn.toggle()
                        }
                    }
                }
            }

            AcousticFader(
                title: faderStyleDisplayLabel,
                value: demoFaderLevel,
                accentColor: candidate.colors.accentAmber,
                valueText: "\(Int((demoFaderLevel * 100).rounded()))%"
            ) { next in
                demoFaderLevel = next
            }

            miniatureDockPreview
        }
        .padding(candidate.spacing.md)
        .background {
            RoundedRectangle(cornerRadius: candidate.spacing.wellRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [candidate.colors.canvasElevated, candidate.colors.canvasDeep],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay {
                    RoundedRectangle(cornerRadius: candidate.spacing.wellRadius, style: .continuous)
                        .strokeBorder(candidate.colors.borderSubtle, lineWidth: candidate.spacing.hairlineWidth)
                }
        }
    }

    /// 【业务意图】：绘制主题专属色彩调制的微缩声波柱阵。
    /// 【边界条件】：根据 `demoSwitchOn` 状态自动缩放波柱活跃度。
    /// 【副作用】：纯视觉装饰。
    private var miniatureSoundBars: some View {
        let heights: [CGFloat] = [10, 20, 15, 24, 13, 18, 9]
        return HStack(alignment: .center, spacing: 4) {
            ForEach(heights.indices, id: \.self) { index in
                let barColor = index.isMultiple(of: 3)
                    ? candidate.colors.accentAmber
                    : (index.isMultiple(of: 2) ? candidate.colors.accentMist : candidate.colors.accentBotanical)
                Capsule(style: .continuous)
                    .fill(demoSwitchOn ? barColor : candidate.colors.textMuted.opacity(0.35))
                    .frame(width: 4, height: demoSwitchOn ? heights[index] : 6)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background {
            RoundedRectangle(cornerRadius: candidate.spacing.wellRadius, style: .continuous)
                .fill(candidate.colors.surfaceRecessed)
        }
    }

    /// 【业务意图】：缩略展示各主题独特的底部导航坞几何形态（胶囊 / 柔光云栏 / 苔原栈台 / 宣纸画卷底座）。
    /// 【边界条件】：覆盖全量 `HushDockMorphology` 枚举分支。
    /// 【副作用】：纯展示视图。
    private var miniatureDockPreview: some View {
        let labels = ["工作室", "专注", "我的"]
        return HStack(spacing: 6) {
            ForEach(labels.indices, id: \.self) { idx in
                let active = idx == 0
                HStack(spacing: 4) {
                    Circle()
                        .fill(active ? candidate.colors.accentAmber : candidate.colors.textMuted.opacity(0.45))
                        .frame(width: 5, height: 5)
                    Text(labels[idx])
                        .font(.system(size: 10, weight: active ? .semibold : .regular))
                        .foregroundStyle(
                            active
                            ? (candidate.morphology.dockStyle == .floatingCapsule ? candidate.colors.accentAmber : candidate.colors.textPrimary)
                            : candidate.colors.textMuted
                        )
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background {
                    if active {
                        Capsule(style: .continuous)
                            .fill(candidate.colors.accentAmber.opacity(candidate.isLight ? 0.16 : 0.14))
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background {
            dockSilhouetteBackground
        }
    }

    @ViewBuilder
    private var dockSilhouetteBackground: some View {
        switch candidate.morphology.dockStyle {
        case .floatingCapsule:
            Capsule(style: .continuous)
                .fill(candidate.colors.surfacePrimary)
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(candidate.colors.borderSubtle, lineWidth: candidate.spacing.hairlineWidth)
                }
        case .frostedCloudBar:
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(candidate.colors.surfacePrimary.opacity(0.95))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(candidate.colors.borderSubtle, lineWidth: candidate.spacing.hairlineWidth)
                }
                .shadow(color: candidate.colors.shadowColor.opacity(0.4), radius: 6, y: 2)
        case .mossTerrace:
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(candidate.colors.surfacePrimary)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(candidate.colors.accentBotanical.opacity(0.55))
                        .frame(height: 1.5)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(candidate.colors.borderSubtle, lineWidth: candidate.spacing.hairlineWidth)
                }
        case .inkScrollBar:
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(candidate.colors.surfacePrimary)
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(candidate.colors.textPrimary.opacity(0.28), lineWidth: 1)
                }
        }
    }

    /// 【业务意图】：渲染 5 色调色盘条与设计语言一句话摘要。
    /// 【边界条件】：无特殊限制。
    /// 【副作用】：纯展示视图。
    private var paletteAndActionFooter: some View {
        VStack(alignment: .leading, spacing: candidate.spacing.xs) {
            HStack(spacing: 8) {
                ForEach(swatchColors.indices, id: \.self) { index in
                    Circle()
                        .fill(swatchColors[index])
                        .frame(width: 14, height: 14)
                        .overlay {
                            Circle()
                                .strokeBorder(candidate.colors.borderSubtle, lineWidth: 0.75)
                        }
                }

                Spacer()

                Text(morphologySummaryTag)
                    .font(candidate.typography.telemetryMono)
                    .foregroundStyle(candidate.colors.textMuted)
            }

            Text(candidate.themeID.tagline)
                .font(candidate.typography.caption)
                .foregroundStyle(candidate.colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var swatchColors: [Color] {
        [
            candidate.colors.canvasDeep,
            candidate.colors.surfacePrimary,
            candidate.colors.textPrimary,
            candidate.colors.accentAmber,
            candidate.colors.accentMist
        ]
    }

    private var faderStyleDisplayLabel: String {
        switch candidate.morphology.faderStyle {
        case .machinedDetent:
            return "机械刻槽推子"
        case .silkRibbon:
            return "晨光柔丝推子"
        case .organicSpore:
            return "苔原孢子推子"
        case .inkBrushRule:
            return "宣纸印章推子"
        }
    }

    private var morphologySummaryTag: String {
        switch candidate.morphology.switchStyle {
        case .vacuumTube:
            return "真空管 · 金属拉丝"
        case .pebbleSlide:
            return "鹅卵石 · 宣纸微粒"
        case .botanicalPod:
            return "植物囊 · 地衣脉络"
        case .cinnabarSeal:
            return "朱砂章 · 淡墨晕染"
        }
    }
}
