import SwiftUI

/// 【职责说明】：聚合颜色、字体、空间、表层肌理、动效节奏及控件几何形态为完整主题对象，并通过 SwiftUI `EnvironmentValues` 向下层视图传播。
/// 【设计模式】：环境上下文注入（Ambient Theme Context）。
/// 【设计原则】：遵循开闭原则(OCP)与依赖倒置原则(DIP)，所有组件读取环境主题而非硬编码视觉常数。
public struct HushTheme: Sendable, Equatable, Identifiable {
    /// 主题唯一标识
    public let id: String
    /// 主题显示名称
    public let name: String
    /// 强类型官方主题枚举（未知第三方扩展主题默认为 `.nocturnalAtelier` 或依据 ID 映射）
    public let themeID: HushThemeID
    /// 是否为亮色系画布主题
    public let isLight: Bool
    /// 色彩令牌集合
    public let colors: HushColorTokens
    /// 排版令牌集合
    public let typography: HushTypographyTokens
    /// 空间与圆角令牌集合
    public let spacing: HushSpacingTokens
    /// 表层肌理、辉光与阴影体系令牌
    public let surfaceStyle: HushSurfaceStyleTokens
    /// 弹簧动效个性令牌
    public let motion: HushMotionTokens
    /// 核心交互控件几何形态策略
    public let morphology: HushControlMorphology

    /// 供系统级 `.preferredColorScheme(...)` 直接读取的明暗自适应方案
    public var preferredColorScheme: ColorScheme {
        isLight ? .light : .dark
    }

    /// 【业务意图】：提供默认「夜幕声屿」主题实例。
    /// 【边界条件】：各子令牌集合对应同名预设。
    /// 【副作用】：静态只读配置，无副作用。
    public static let nocturnalAtelier = HushTheme(
        id: HushThemeID.nocturnalAtelier.rawValue,
        name: HushThemeID.nocturnalAtelier.displayName,
        themeID: .nocturnalAtelier,
        isLight: false,
        colors: .nocturnalAtelier,
        typography: .nocturnalAtelier,
        spacing: .nocturnalAtelier,
        surfaceStyle: .nocturnalAtelier,
        motion: .nocturnalAtelier,
        morphology: .nocturnalAtelier
    )

    /// 【业务意图】：提供「晨雾微光」完整浅色主题实例。
    /// 【边界条件】：全量色彩令牌经过 WCAG AA 对比度校准。
    /// 【副作用】：静态只读配置，无副作用。
    public static let dawnMist = HushTheme(
        id: HushThemeID.dawnMist.rawValue,
        name: HushThemeID.dawnMist.displayName,
        themeID: .dawnMist,
        isLight: true,
        colors: .dawnMist,
        typography: .dawnMist,
        spacing: .dawnMist,
        surfaceStyle: .dawnMist,
        motion: .dawnMist,
        morphology: .dawnMist
    )

    /// 【业务意图】：提供「苔原森林」暗绿自然主义主题实例。
    /// 【边界条件】：配备有机孢子控件与生物荧光高光。
    /// 【副作用】：静态只读配置，无副作用。
    public static let tundralMoss = HushTheme(
        id: HushThemeID.tundralMoss.rawValue,
        name: HushThemeID.tundralMoss.displayName,
        themeID: .tundralMoss,
        isLight: false,
        colors: .tundralMoss,
        typography: .tundralMoss,
        spacing: .tundralMoss,
        surfaceStyle: .tundralMoss,
        motion: .tundralMoss,
        morphology: .tundralMoss
    )

    /// 【业务意图】：提供「水墨留白」东方宣纸极简浅色主题实例。
    /// 【边界条件】：配备直方篆刻控件、朱砂强调与墨韵留白构图。
    /// 【副作用】：静态只读配置，无副作用。
    public static let inkWash = HushTheme(
        id: HushThemeID.inkWash.rawValue,
        name: HushThemeID.inkWash.displayName,
        themeID: .inkWash,
        isLight: true,
        colors: .inkWash,
        typography: .inkWash,
        spacing: .inkWash,
        surfaceStyle: .inkWash,
        motion: .inkWash,
        morphology: .inkWash
    )

    /// 官方全套四套主题集合
    public static let allBuiltIn: [HushTheme] = [
        .nocturnalAtelier,
        .dawnMist,
        .tundralMoss,
        .inkWash
    ]

    /// 【业务意图】：根据主题标识字符串安全查找内置主题（未知 ID 回落 `.nocturnalAtelier`）。
    /// 【边界条件】：保证冷启动解码永不失败。
    /// 【副作用】：纯查表计算。
    public static func builtIn(for id: String) -> HushTheme {
        allBuiltIn.first(where: { $0.id == id }) ?? .nocturnalAtelier
    }

    /// 【业务意图】：构造完整主题配置包（向后兼容旧版 5 参签名，新增属性均设安全默认值）。
    /// 【边界条件】：`id` 与 `name` 应为非空可读标识。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        id: String,
        name: String,
        themeID: HushThemeID? = nil,
        isLight: Bool = false,
        colors: HushColorTokens,
        typography: HushTypographyTokens,
        spacing: HushSpacingTokens,
        surfaceStyle: HushSurfaceStyleTokens = .nocturnalAtelier,
        motion: HushMotionTokens = .nocturnalAtelier,
        morphology: HushControlMorphology = .nocturnalAtelier
    ) {
        self.id = id
        self.name = name
        self.themeID = themeID ?? HushThemeID(rawValue: id) ?? .nocturnalAtelier
        self.isLight = isLight
        self.colors = colors
        self.typography = typography
        self.spacing = spacing
        self.surfaceStyle = surfaceStyle
        self.motion = motion
        self.morphology = morphology
    }
}

/// 【职责说明】：定义 SwiftUI 环境键值，使任意深度子视图均可无缝访问当前注入的 `HushTheme`。
/// 【设计模式】：环境键（EnvironmentKey）。
/// 【设计原则】：遵循单一职责原则(SRP)，提供默认 `.nocturnalAtelier` 兜底值。
private struct HushThemeEnvironmentKey: EnvironmentKey {
    static let defaultValue: HushTheme = .nocturnalAtelier
}

public extension EnvironmentValues {
    /// 【业务意图】：在 SwiftUI 视图树中读取或覆盖当前声学设计系统主题。
    /// 【边界条件】：未显式注入时回退到 `.nocturnalAtelier`。
    /// 【副作用】：遵循 SwiftUI 环境值传播机制。
    var hushTheme: HushTheme {
        get { self[HushThemeEnvironmentKey.self] }
        set { self[HushThemeEnvironmentKey.self] = newValue }
    }
}
