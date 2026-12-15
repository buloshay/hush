import SwiftUI

/// 【职责说明】：「晨雾微光 · Dawn Mist」具体视觉组件族工厂实现，统一输出柔光纸感、丝绒推子与晨雾浮栏控件族。
/// 【设计模式】：抽象工厂模式（Abstract Factory Pattern）的具体工厂角色。
/// 【设计原则】：遵循单一职责原则(SRP)、里氏替换原则(LSP)与开闭原则(OCP)。
@MainActor
public final class DawnMistDesignFactory: HushDesignFactoryProtocol {
    /// 当前工厂所持有的晨雾浅色主题令牌
    public let theme: HushTheme

    /// 【业务意图】：初始化「晨雾微光」主题工厂。
    /// 【边界条件】：默认采用 `HushTheme.dawnMist`。
    /// 【副作用】：无副作用。
    public init(theme: HushTheme = .dawnMist) {
        self.theme = theme
    }

    /// 【业务意图】：生成注入晨雾主题环境的悬浮声学导航坞。
    /// 【边界条件】：透传当前选中项与回调。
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

    /// 【业务意图】：生成注入晨雾主题环境的声学占位画布壳层。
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
