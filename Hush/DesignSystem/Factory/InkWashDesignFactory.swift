import SwiftUI

/// 【职责说明】：「水墨留白 · Ink Wash」具体视觉组件族工厂实现，统一输出宣纸墨韵、方印推子与朱砂篆刻控件族。
/// 【设计模式】：抽象工厂模式（Abstract Factory Pattern）的具体工厂角色。
/// 【设计原则】：遵循单一职责原则(SRP)、里氏替换原则(LSP)与开闭原则(OCP)。
@MainActor
public final class InkWashDesignFactory: HushDesignFactoryProtocol {
    /// 当前工厂所持有的水墨留白主题令牌
    public let theme: HushTheme

    /// 【业务意图】：初始化「水墨留白」主题工厂。
    /// 【边界条件】：默认采用 `HushTheme.inkWash`。
    /// 【副作用】：无副作用。
    public init(theme: HushTheme = .inkWash) {
        self.theme = theme
    }

    /// 【业务意图】：生成注入水墨主题的底部宣纸画卷导航栏。
    /// 【边界条件】：透传选中标识与切换回调。
    /// 【副作用】：返回包裹环境主题的 `AnyView`。
    public func makeDockBar(
        items: [AcousticDockItem],
        selectedID: String,
        onSelect: @escaping (String) -> Void
    ) -> AnyView {
        AnyView(
            AcousticDockBar(
                items: items,
                selectedID: selectedID,
                onSelect: onSelect
            )
            .environment(\.hushTheme, theme)
        )
    }

    /// 【业务意图】：生成注入水墨主题的声学占位壳层。
    /// 【边界条件】：保留所有遥测展示信息。
    /// 【副作用】：返回包裹环境主题的 `AnyView`。
    public func makePlaceholderShell(
        eyebrow: String,
        title: String,
        subtitle: String,
        badgeText: String,
        badgeTone: AcousticBadgeTone,
        telemetryItems: [AcousticTelemetryItem],
        roadmapItems: [String]
    ) -> AnyView {
        AnyView(
            AcousticPlaceholderShell(
                eyebrow: eyebrow,
                title: title,
                subtitle: subtitle,
                badgeText: badgeText,
                badgeTone: badgeTone,
                telemetryItems: telemetryItems,
                roadmapItems: roadmapItems
            )
            .environment(\.hushTheme, theme)
        )
    }
}
