import SwiftUI

/// 【职责说明】：iPad 键盘快捷键速查面板，分组展示全套 22 条快捷键语义与按键帽，支持点击卡片直接试运行对应命令。
/// 【设计模式】：纯声明式命令速查视图（Command Cheat-Sheet View）。
/// 【设计原则】：遵循单一职责原则(SRP)与干原则(DRY)，直接读取 `HushCommandCatalog.allDescriptors`。
public struct KeyboardShortcutsSheetView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.dismiss) private var dismiss

    private let dispatcher: HushCommandDispatcher
    private let showsCloseButton: Bool

    /// 【业务意图】：装配键盘快捷键速查视图并注入全局命令调度器。
    /// 【边界条件】：在弹窗形态下展示右上角关闭按钮；嵌入 iPad 侧栏详情页时可隐藏关闭按钮。
    /// 【副作用】：点击任意快捷键条目将立即派发该命令。
    public init(
        dispatcher: HushCommandDispatcher,
        showsCloseButton: Bool = true
    ) {
        self.dispatcher = dispatcher
        self.showsCloseButton = showsCloseButton
    }

    public var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                headerSection

                ForEach(HushCommandCategory.allCases) { category in
                    categorySection(category)
                }
            }
            .padding(theme.spacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
    }

    private var headerSection: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("KEYBOARD · COMMANDS")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Text("快捷键与菜单命令")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Text("连接妙控键盘或长按 ⌘ 键可快速调出系统热键提示；轻点下方任意条目亦可直接触发执行。")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 10)

            if showsCloseButton {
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
                .hushPillHoverEffect()
                .accessibilityLabel("关闭快捷键速查")
            }
        }
    }

    private func categorySection(_ category: HushCommandCategory) -> some View {
        let items = HushCommandCatalog.descriptors(in: category)
        let columnsCount = layoutMetrics.containerWidth >= 680 ? 2 : 1
        let gridColumns = Array(repeating: GridItem(.flexible(), spacing: theme.spacing.sm), count: columnsCount)

        return VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack {
                Text(category.title)
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                Text("\(items.count) 项")
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(theme.colors.textMuted)
            }

            LazyVGrid(columns: gridColumns, spacing: theme.spacing.sm) {
                ForEach(items) { descriptor in
                    shortcutRow(descriptor)
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private func shortcutRow(_ descriptor: HushCommandDescriptor) -> some View {
        Button {
            Task {
                _ = await dispatcher.dispatch(descriptor.command)
                if showsCloseButton && descriptor.command != .showShortcutsCheatSheet {
                    dismiss()
                }
            }
        } label: {
            HStack(spacing: theme.spacing.sm) {
                Image(systemName: descriptor.symbolName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.colors.accentAmber)
                    .frame(width: 30, height: 30)
                    .background {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(theme.colors.accentAmber.opacity(0.14))
                    }

                VStack(alignment: .leading, spacing: 2) {
                    Text(descriptor.title)
                        .font(theme.typography.body.weight(.semibold))
                        .foregroundStyle(theme.colors.textPrimary)
                        .lineLimit(1)
                    Text(descriptor.subtitle)
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                Text(descriptor.displayShortcutBadge)
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(theme.colors.onAccentText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(theme.colors.accentMist)
                    }
            }
            .padding(theme.spacing.sm)
            .acousticRecessedWell()
            .hushPointerHoverEffect(hoverScale: 1.008, cornerRadius: 14)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(descriptor.title)，快捷键 \(descriptor.displayShortcutBadge)")
    }
}
