import SwiftUI

/// 【职责说明】：描述自定义悬浮声学导航坞中的单个导航项模型，使组件与业务 Tab 枚举彻底解耦。
/// 【设计模式】：视图数据描述符（View Descriptor Value Object）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与迪米特法则(LoD)，设计系统不反向依赖 App 模块的枚举定义。
public struct AcousticDockItem: Identifiable, Sendable, Equatable {
    /// 导航项稳定标识
    public let id: String
    /// 展示标题
    public let title: String
    /// 语义图标名
    public let symbolName: String
    /// 无障碍朗读提示
    public let accessibilityLabel: String

    /// 【业务意图】：构造导航坞项描述对象。
    /// 【边界条件】：所有文本字段均为非空展示字符串。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        id: String,
        title: String,
        symbolName: String,
        accessibilityLabel: String
    ) {
        self.id = id
        self.title = title
        self.symbolName = symbolName
        self.accessibilityLabel = accessibilityLabel
    }
}

/// 【职责说明】：完全自建的悬浮胶囊声学导航坞，替代系统默认 `TabView` 底部栏，具备定制指示光斑与阻尼动画。
/// 【设计模式】：受控展示组件（Controlled Presentational Component）。
/// 【设计原则】：遵循单一职责原则(SRP)与接口隔离原则(ISP)，仅通过回调通知选中态切换。
public struct AcousticDockBar: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var indicatorNamespace

    private let items: [AcousticDockItem]
    private let selectedID: String
    private let onSelect: (String) -> Void

    /// 【业务意图】：初始化悬浮声学导航坞。
    /// 【边界条件】：`items` 建议 3~5 项以保障 iPhone 单手握持触控宽度（每项高度 >= 48pt）。
    /// 【副作用】：点击选项时触发 `onSelect` 回调并执行弹性光斑过渡动画。
    public init(
        items: [AcousticDockItem],
        selectedID: String,
        onSelect: @escaping (String) -> Void
    ) {
        self.items = items
        self.selectedID = selectedID
        self.onSelect = onSelect
    }

    public var body: some View {
        let dockStyle = theme.morphology.dockStyle
        let cornerRadius: CGFloat = {
            switch dockStyle {
            case .floatingCapsule: return 999
            case .frostedCloudBar: return 28
            case .mossTerrace: return 22
            case .inkScrollBar: return 8
            }
        }()

        HStack(spacing: theme.spacing.xs) {
            ForEach(items) { item in
                dockButton(for: item, dockStyle: dockStyle)
            }
        }
        .padding(dockStyle == .inkScrollBar ? 5 : 6)
        .background {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(theme.colors.surfacePrimary.opacity(0.96))
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(
                            dockStyle == .inkScrollBar ? theme.colors.textPrimary.opacity(0.24) : theme.colors.borderSubtle,
                            lineWidth: theme.surfaceStyle.panelBorderWidth
                        )
                }
                .overlay(alignment: .top) {
                    if dockStyle == .mossTerrace {
                        Capsule(style: .continuous)
                            .fill(theme.colors.accentGlow.opacity(0.32))
                            .frame(width: 80, height: 1.5)
                            .padding(.top, 1)
                    }
                }
                .shadow(color: theme.colors.shadowColor, radius: theme.surfaceStyle.shadowRadius, x: 0, y: 10)
        }
        .padding(.horizontal, theme.spacing.lg)
    }

    /// 【业务意图】：渲染单个导航按钮及匹配主题形态的指示底座。
    /// 【边界条件】：使用自定义排布，保证至少 44pt 可点击热区。
    /// 【副作用】：触发点击动画与外部选中回调。
    private func dockButton(for item: AcousticDockItem, dockStyle: HushDockMorphology) -> some View {
        let isSelected = item.id == selectedID
        return Button {
            guard !isSelected else { return }
            if reduceMotion {
                onSelect(item.id)
            } else {
                withAnimation(theme.motion.interactiveSpring) {
                    onSelect(item.id)
                }
            }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: item.symbolName)
                    .font(.system(size: 16, weight: isSelected ? .semibold : .regular))
                Text(item.title)
                    .font(theme.typography.dockLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(isSelected ? theme.colors.accentAmber : theme.colors.textSecondary)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 50)
            .background {
                if isSelected {
                    selectedIndicator(for: dockStyle)
                        .matchedGeometryEffect(id: "AcousticDockIndicator", in: indicatorNamespace)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hushKeyboardFocusRing(cornerRadius: 18)
        .accessibilityLabel(item.accessibilityLabel)
        .accessibilityHint("切换至\(item.title)")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityIdentifier(HushAccessibilityID.Navigation.dockTab(item.id))
    }

    @ViewBuilder
    private func selectedIndicator(for dockStyle: HushDockMorphology) -> some View {
        switch dockStyle {
        case .floatingCapsule:
            Capsule(style: .continuous)
                .fill(theme.colors.accentAmber.opacity(0.14))
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(theme.colors.accentAmber.opacity(0.34), lineWidth: theme.spacing.hairlineWidth)
                }

        case .frostedCloudBar:
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(theme.colors.accentAmber.opacity(0.12))
                .overlay(alignment: .top) {
                    Circle()
                        .fill(theme.colors.accentAmber)
                        .frame(width: 4, height: 4)
                        .padding(.top, 4)
                }

        case .mossTerrace:
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(theme.colors.accentAmber.opacity(0.16))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(theme.colors.accentGlow.opacity(0.38), lineWidth: 1)
                }

        case .inkScrollBar:
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(theme.colors.accentAmber.opacity(0.08))
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(theme.colors.accentAmber)
                        .frame(height: 2)
                        .padding(.horizontal, 14)
                }
        }
    }
}
