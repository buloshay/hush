import SwiftUI

/// 【职责说明】：定义自定义视觉设计系统的抽象工厂契约，统一生产风格一致的导航坞、铭牌及占位外壳组件族。
/// 【设计模式】：抽象工厂模式（Abstract Factory Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与依赖倒置原则(DIP)，新增皮肤主题仅需新增工厂实现，无需修改业务页面。
@MainActor
public protocol HushDesignFactoryProtocol: AnyObject {
    /// 当前工厂绑定的完整视觉令牌主题
    var theme: HushTheme { get }
    /// 主题稳定标识符
    var themeID: String { get }

    /// 【业务意图】：构建符合当前主题语言的底部悬浮声学导航坞视图。
    /// 【边界条件】：`items` 不可为空；切换选中态时触发 `onSelect`。
    /// 【副作用】：返回类型擦除的 SwiftUI 视图。
    func makeDockBar(
        items: [AcousticDockItem],
        selectedID: String,
        onSelect: @escaping (String) -> Void
    ) -> AnyView

    /// 【业务意图】：构建符合当前主题语言的骨架占位画布容器。
    /// 【边界条件】：各参数为纯展示文本与遥测集合。
    /// 【副作用】：返回类型擦除的 SwiftUI 视图。
    func makePlaceholderShell(
        eyebrow: String,
        title: String,
        subtitle: String,
        badgeText: String,
        badgeTone: AcousticBadgeTone,
        telemetryItems: [AcousticTelemetryItem],
        roadmapItems: [String]
    ) -> AnyView
}

public extension HushDesignFactoryProtocol {
    /// 【业务意图】：默认从所绑定 `HushTheme` 导出唯一 ID，使旧版或扩展工厂无需手写样板属性。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：纯只读计算。
    var themeID: String { theme.id }

    /// 【业务意图】：提供简短设计特征摘要文本。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：纯只读计算。
    var displaySummary: String { theme.themeID.tagline }
}
