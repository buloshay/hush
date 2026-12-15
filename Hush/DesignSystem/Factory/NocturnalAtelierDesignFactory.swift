import SwiftUI

/// 【职责说明】：「夜幕声屿 · Nocturnal Atelier」具体视觉组件族工厂实现，统一输出玄武岩与暖琥珀风格控件。
/// 【设计模式】：抽象工厂模式（Abstract Factory Pattern）的具体工厂角色。
/// 【设计原则】：遵循单一职责原则(SRP)与里氏替换原则(LSP)，保证全应用组件视觉调性严格一致。
@MainActor
public final class NocturnalAtelierDesignFactory: HushDesignFactoryProtocol {
    /// 当前工厂所持有的设计系统主题令牌
    public let theme: HushTheme

    /// 【业务意图】：初始化「夜幕声屿」主题组件工厂。
    /// 【边界条件】：默认使用 `HushTheme.nocturnalAtelier`，亦支持传入变体主题用于预览。
    /// 【副作用】：无副作用。
    public init(theme: HushTheme = .nocturnalAtelier) {
        self.theme = theme
    }

    /// 【业务意图】：生成带环境主题注入的悬浮声学导航坞。
    /// 【边界条件】：透传当前选中的 `selectedID` 与切换回调。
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

    /// 【业务意图】：生成带环境主题注入的声学占位画布壳层。
    /// 【边界条件】：保留所有遥测与能力清单展示逻辑。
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
