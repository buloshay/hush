import SwiftUI

/// 【职责说明】：展示 Mac Catalyst / Designed for iPad 双形态用户使用指南、沙盒文件能力矩阵（WAV/M4A/CSV/备份拖放）、外接键盘媒体键与 Touch Bar 架构取舍说明的模态页面。
/// 【设计模式】：纯表现层帮助指引视图（Mac User Guide Sheet）。
/// 【设计原则】：遵循单一职责原则(SRP)、四主题视觉一致性与完整中英双语适配。
public struct MacCapabilitiesGuideSheet: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.dismiss) private var dismiss

    private let onOpenShortcuts: () -> Void

    /// 【业务意图】：构建 Mac 平台使用指南与能力说明弹窗。
    /// 【边界条件】：允许一键跳转快捷键速查弹窗。
    /// 【副作用】：纯声明式展示。
    public init(onOpenShortcuts: @escaping () -> Void = {}) {
        self.onOpenShortcuts = onOpenShortcuts
    }

    public var body: some View {
        let isEn = language.effectiveLanguage() == .en
        let runtime = HushPlatformRuntime.current()
        let matrix = MacPlatformCapabilities.matrix(language: language)

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                headerRow(isEn: isEn)

                runtimeHeroCard(runtime: runtime, isEn: isEn)

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 300), spacing: theme.spacing.md)],
                    spacing: theme.spacing.md
                ) {
                    ForEach(matrix) { entry in
                        capabilityCard(entry)
                    }
                }
            }
            .padding(theme.spacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
    }

    private func headerRow(isEn: Bool) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text("MACOS · CATALYST SANCTUARY")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Text(isEn ? "Mac User Guide & Capabilities" : "Hush Mac 使用指南与能力说明")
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
                    .frame(width: 40, height: 40)
                    .acousticRecessedWell()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(HushL10n.text(.commonClose, language: language))
        }
    }

    private func runtimeHeroCard(runtime: HushPlatformRuntime, isEn: Bool) -> some View {
        HStack(alignment: .center, spacing: theme.spacing.md) {
            Image(systemName: "desktopcomputer")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(theme.colors.accentAmber)
                .frame(width: 54, height: 54)
                .acousticRecessedWell()

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(runtime.displayTitle(language: language))
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    AcousticBadge(text: "macOS 14+", tone: .mist, showsIndicatorDot: true)
                }

                Text(isEn
                     ? "Drop any .hushbackup file directly onto a Hush window to inspect and restore, press F7 / F8 / F9 media keys anytime, or open independent Studio & Visualizer windows via the Window menu."
                     : "可直接将桌面上的 .hushbackup 备份拖入任意 Hush 窗口触发一键校验恢复；随时使用键盘媒体键 F7/F8/F9 控制播控，或在菜单栏“窗口”并行开启多个独立声景工作区。")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            Button {
                dismiss()
                onOpenShortcuts()
            } label: {
                Text(isEn ? "Shortcuts (⌘/)" : "查看快捷键 (⌘/)")
                    .font(theme.typography.caption.weight(.semibold))
                    .foregroundStyle(theme.colors.onAccentText)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 38)
                    .background(Capsule(style: .continuous).fill(theme.colors.accentAmber))
            }
            .buttonStyle(.plain)
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: true)
    }

    private func capabilityCard(_ item: MacCapabilityDescriptor) -> some View {
        let tone: AcousticBadgeTone = {
            switch item.status {
            case .supported: return .amber
            case .conditional: return .mist
            case .unavailableByPlatform, .intentionallyOmitted: return .neutral
            }
        }()

        return VStack(alignment: .leading, spacing: theme.spacing.xs) {
            HStack {
                Image(systemName: item.symbolName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.colors.accentAmber)
                Text(item.title)
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                    .lineLimit(1)
                Spacer()
                AcousticBadge(text: item.status.badgeTitle(language: language), tone: tone)
            }

            Text(item.detail)
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(theme.spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .acousticPanel(isHighlighted: item.status == .supported)
    }
}
