import SwiftUI

/// 【职责说明】：定义「Hush · 声屿」的空间节奏、圆角尺度、边框厚度与悬浮导航坞底部安全留白令牌。
/// 【设计模式】：设计令牌对象（Design Token Object）。
/// 【设计原则】：遵循单一职责原则(SRP)，保证全页面几何韵律严格对齐。
public struct HushSpacingTokens: Sendable, Equatable {
    /// 极小间距（4pt）
    public let xxs: CGFloat
    /// 小间距（8pt）
    public let xs: CGFloat
    /// 紧凑内边距（12pt）
    public let sm: CGFloat
    /// 标准组件间距（16pt）
    public let md: CGFloat
    /// 区块呼吸留白（24pt）
    public let lg: CGFloat
    /// 大段落间隔（32pt）
    public let xl: CGFloat
    /// 主面板圆角
    public let panelRadius: CGFloat
    /// 凹槽或子卡片圆角
    public let wellRadius: CGFloat
    /// 胶囊圆角
    public let pillRadius: CGFloat
    /// 细微边框线宽
    public let hairlineWidth: CGFloat
    /// 为底部悬浮声学导航坞预留的滚动安全区高度
    public let dockClearanceHeight: CGFloat

    /// 【业务意图】：提供符合 iPhone 竖屏手势热区的默认空间尺度配置。
    /// 【边界条件】：所有尺寸均为正数。
    /// 【副作用】：静态只读配置，无副作用。
    public static let nocturnalAtelier = HushSpacingTokens(
        xxs: 4,
        xs: 8,
        sm: 12,
        md: 16,
        lg: 24,
        xl: 32,
        panelRadius: 24,
        wellRadius: 16,
        pillRadius: 999,
        hairlineWidth: 1,
        dockClearanceHeight: 96
    )

    /// 【业务意图】：提供「晨雾微光」主题的舒展温润大圆角与高呼吸感留白配置。
    /// 【边界条件】：保持底部悬浮栏安全区足够宽裕。
    /// 【副作用】：静态只读配置。
    public static let dawnMist = HushSpacingTokens(
        xxs: 4,
        xs: 10,
        sm: 14,
        md: 18,
        lg: 26,
        xl: 34,
        panelRadius: 26,
        wellRadius: 18,
        pillRadius: 999,
        hairlineWidth: 1,
        dockClearanceHeight: 98
    )

    /// 【业务意图】：提供「苔原森林」主题的微有机倒角几何配置。
    /// 【边界条件】：保持底部导航区安全距离。
    /// 【副作用】：静态只读配置。
    public static let tundralMoss = HushSpacingTokens(
        xxs: 4,
        xs: 8,
        sm: 12,
        md: 16,
        lg: 24,
        xl: 32,
        panelRadius: 22,
        wellRadius: 14,
        pillRadius: 999,
        hairlineWidth: 1.1,
        dockClearanceHeight: 96
    )

    /// 【业务意图】：提供「水墨留白」主题的克制直方构图、大留白与印章方折角配置。
    /// 【边界条件】：极小圆角（8/4pt）凸显宣纸画卷与印框直觉。
    /// 【副作用】：静态只读配置。
    public static let inkWash = HushSpacingTokens(
        xxs: 4,
        xs: 10,
        sm: 14,
        md: 18,
        lg: 26,
        xl: 36,
        panelRadius: 8,
        wellRadius: 4,
        pillRadius: 6,
        hairlineWidth: 1.2,
        dockClearanceHeight: 96
    )

    /// 【业务意图】：构造自定义空间尺度令牌。
    /// 【边界条件】：确保各尺寸参数非负。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        xxs: CGFloat,
        xs: CGFloat,
        sm: CGFloat,
        md: CGFloat,
        lg: CGFloat,
        xl: CGFloat,
        panelRadius: CGFloat,
        wellRadius: CGFloat,
        pillRadius: CGFloat,
        hairlineWidth: CGFloat,
        dockClearanceHeight: CGFloat
    ) {
        self.xxs = max(0, xxs)
        self.xs = max(0, xs)
        self.sm = max(0, sm)
        self.md = max(0, md)
        self.lg = max(0, lg)
        self.xl = max(0, xl)
        self.panelRadius = max(0, panelRadius)
        self.wellRadius = max(0, wellRadius)
        self.pillRadius = max(0, pillRadius)
        self.hairlineWidth = max(0.5, hairlineWidth)
        self.dockClearanceHeight = max(0, dockClearanceHeight)
    }
}
