import SwiftUI

/// 【职责说明】：用于在工程骨架占位页面展示一条结构化遥测读数或架构能力状态行。
/// 【设计模式】：值对象（View Metric Descriptor）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)。
public struct AcousticTelemetryItem: Identifiable, Sendable, Equatable {
    /// 指标键标识
    public let id: String
    /// 左侧指标标签
    public let label: String
    /// 右侧等宽数值读数
    public let value: String

    /// 【业务意图】：构建一条不可变的面板遥测展示项。
    /// 【边界条件】：若未指定 `id`，默认使用 `label` 保证列表渲染稳定。
    /// 【副作用】：纯值构造，无副作用。
    public init(id: String? = nil, label: String, value: String) {
        self.id = id ?? label
        self.label = label
        self.value = value
    }
}

/// 【职责说明】：第 1 步工程骨架专用的可编译声学画布外壳，统一呈现页面页眉、核心蓝图面板与底栏安全留白。
/// 【设计模式】：模板方法布局组件（Template Layout View）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)，将公共页面骨架抽离到设计系统，避免三页占位代码重复。
public struct AcousticPlaceholderShell: View {
    @Environment(\.hushTheme) private var theme

    private let eyebrow: String
    private let title: String
    private let subtitle: String
    private let badgeText: String
    private let badgeTone: AcousticBadgeTone
    private let telemetryItems: [AcousticTelemetryItem]
    private let roadmapItems: [String]

    /// 【业务意图】：构建统一风格的功能模块占位框架视图。
    /// 【边界条件】：自动适配纵向滚动及底部悬浮导航坞安全区高度。
    /// 【副作用】：纯 SwiftUI 声明式视图渲染。
    public init(
        eyebrow: String,
        title: String,
        subtitle: String,
        badgeText: String,
        badgeTone: AcousticBadgeTone = .amber,
        telemetryItems: [AcousticTelemetryItem],
        roadmapItems: [String]
    ) {
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.badgeText = badgeText
        self.badgeTone = badgeTone
        self.telemetryItems = telemetryItems
        self.roadmapItems = roadmapItems
    }

    public var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                headerSection
                telemetryPanel
                roadmapPanel
            }
            .padding(.horizontal, theme.spacing.lg)
            .padding(.top, theme.spacing.lg)
            .padding(.bottom, theme.spacing.dockClearanceHeight + theme.spacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
    }

    /// 【业务意图】：渲染页面顶部眉标、衬线主标题、副标题与仪器状态徽章。
    /// 【边界条件】：长文本自动折行并保持左对齐视觉轴线。
    /// 【副作用】：纯视图拼装。
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack(alignment: .center) {
                Text(eyebrow)
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Spacer()
                AcousticBadge(text: badgeText, tone: badgeTone)
            }

            Text(title)
                .font(theme.typography.displayTitle)
                .foregroundStyle(theme.colors.textPrimary)

            Text(subtitle)
                .font(theme.typography.body)
                .foregroundStyle(theme.colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 【业务意图】：渲染当前模块依赖注入与数据层就绪态遥测面板。
    /// 【边界条件】：遥测列表为空时不渲染多余占位行。
    /// 【副作用】：纯视图拼装。
    private var telemetryPanel: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            Text("模块架构遥测")
                .font(theme.typography.sectionTitle)
                .foregroundStyle(theme.colors.textPrimary)

            VStack(spacing: theme.spacing.xs) {
                ForEach(telemetryItems) { item in
                    HStack {
                        Text(item.label)
                            .font(theme.typography.caption)
                            .foregroundStyle(theme.colors.textSecondary)
                        Spacer()
                        Text(item.value)
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(theme.colors.accentAmber)
                    }
                    .padding(.horizontal, theme.spacing.sm)
                    .padding(.vertical, 10)
                    .acousticRecessedWell()
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: true)
    }

    /// 【业务意图】：展示本模块后续迭代阶段将接入的核心业务能力蓝图，明确第 1 步占位边界。
    /// 【边界条件】：每项条目清晰呈现，避免信息过载。
    /// 【副作用】：纯视图拼装。
    private var roadmapPanel: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            Text("后续业务接口预留")
                .font(theme.typography.sectionTitle)
                .foregroundStyle(theme.colors.textPrimary)

            VStack(alignment: .leading, spacing: theme.spacing.sm) {
                ForEach(Array(roadmapItems.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .top, spacing: theme.spacing.sm) {
                        Text(String(format: "0%d", index + 1))
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(theme.colors.accentMist)
                        Text(item)
                            .font(theme.typography.body)
                            .foregroundStyle(theme.colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }
}
