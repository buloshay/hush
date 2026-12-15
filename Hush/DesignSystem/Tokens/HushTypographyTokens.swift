import SwiftUI

/// 【职责说明】：定义「Hush · 声屿」的排版字阶令牌，融合人文衬线展示标题与精密等宽声学遥测读数。
/// 【设计模式】：设计令牌对象（Design Token Object）。
/// 【设计原则】：遵循单一职责原则(SRP)，统一管理全应用字体语义，支持系统动态字体缩放。
public struct HushTypographyTokens: Sendable, Equatable {
    /// 顶部眉标与声学仪器分类标识
    public let eyebrow: Font
    /// 页面衬线展示主标题
    public let displayTitle: Font
    /// 卡片与区块副标题
    public let sectionTitle: Font
    /// 常规正文说明
    public let body: Font
    /// 辅助注释文字
    public let caption: Font
    /// 等宽仪器数值读数（采样率、时长、分贝等）
    public let telemetryMono: Font
    /// 导航坞标签文字
    public let dockLabel: Font

    /// 【业务意图】：提供「夜幕声屿」主题的默认排版阶梯，全部基于系统语义字阶以完整响应 Dynamic Type 无障碍缩放。
    /// 【边界条件】：基于系统字阶与设计风格比例配置，兼容动态字体缩放。
    /// 【副作用】：静态只读配置，无副作用。
    public static let nocturnalAtelier = HushTypographyTokens(
        eyebrow: .system(.caption2, design: .monospaced, weight: .semibold),
        displayTitle: .system(.title, design: .serif, weight: .semibold),
        sectionTitle: .system(.headline, design: .default, weight: .semibold),
        body: .system(.subheadline, design: .default, weight: .regular),
        caption: .system(.footnote, design: .default, weight: .regular),
        telemetryMono: .system(.footnote, design: .monospaced, weight: .medium),
        dockLabel: .system(.caption2, design: .default, weight: .medium)
    )

    /// 【业务意图】：提供「晨雾微光」主题的轻盈人文排版阶梯（圆润无衬线正文 + 通透衬线展示标题）。
    /// 【边界条件】：兼容系统动态字体缩放。
    /// 【副作用】：静态只读配置。
    public static let dawnMist = HushTypographyTokens(
        eyebrow: .system(.caption2, design: .rounded, weight: .semibold),
        displayTitle: .system(.title, design: .serif, weight: .medium),
        sectionTitle: .system(.headline, design: .rounded, weight: .semibold),
        body: .system(.subheadline, design: .rounded, weight: .regular),
        caption: .system(.footnote, design: .rounded, weight: .regular),
        telemetryMono: .system(.footnote, design: .monospaced, weight: .medium),
        dockLabel: .system(.caption2, design: .rounded, weight: .medium)
    )

    /// 【业务意图】：提供「苔原森林」主题的自然主义排版阶梯（圆润展示字形搭配清晰生态遥测读数）。
    /// 【边界条件】：兼容系统动态字体缩放。
    /// 【副作用】：静态只读配置。
    public static let tundralMoss = HushTypographyTokens(
        eyebrow: .system(.caption2, design: .monospaced, weight: .semibold),
        displayTitle: .system(.title, design: .rounded, weight: .bold),
        sectionTitle: .system(.headline, design: .rounded, weight: .semibold),
        body: .system(.subheadline, design: .default, weight: .regular),
        caption: .system(.footnote, design: .default, weight: .regular),
        telemetryMono: .system(.footnote, design: .monospaced, weight: .semibold),
        dockLabel: .system(.caption2, design: .rounded, weight: .semibold)
    )

    /// 【业务意图】：提供「水墨留白」主题的东方宣纸文人书卷字阶（高权重衬线大小标题 + 克制宋体阅读正文）。
    /// 【边界条件】：兼容系统动态字体缩放。
    /// 【副作用】：静态只读配置。
    public static let inkWash = HushTypographyTokens(
        eyebrow: .system(.caption2, design: .serif, weight: .semibold),
        displayTitle: .system(.title, design: .serif, weight: .bold),
        sectionTitle: .system(.headline, design: .serif, weight: .semibold),
        body: .system(.subheadline, design: .serif, weight: .regular),
        caption: .system(.footnote, design: .default, weight: .regular),
        telemetryMono: .system(.footnote, design: .monospaced, weight: .medium),
        dockLabel: .system(.caption2, design: .serif, weight: .medium)
    )

    /// 【业务意图】：构造自定义字体令牌配置。
    /// 【边界条件】：所有字体层级均应具备清晰视觉区分度。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        eyebrow: Font,
        displayTitle: Font,
        sectionTitle: Font,
        body: Font,
        caption: Font,
        telemetryMono: Font,
        dockLabel: Font
    ) {
        self.eyebrow = eyebrow
        self.displayTitle = displayTitle
        self.sectionTitle = sectionTitle
        self.body = body
        self.caption = caption
        self.telemetryMono = telemetryMono
        self.dockLabel = dockLabel
    }
}
