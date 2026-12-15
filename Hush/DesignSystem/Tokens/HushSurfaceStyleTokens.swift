import SwiftUI

/// 【职责说明】：定义各视觉主题画布与面板表层的材质纹理渲染流派，供装饰器层绘制真实表面肌理。
/// 【设计模式】：质感策略枚举（Surface Texture Strategy）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public enum HushTextureStyle: String, Codable, Equatable, Sendable {
    /// 精密工业微拉丝金属粒纹（夜幕声屿）
    case industrialBrushed
    /// 柔和晨间暖灰纸质细纤维纹（晨雾）
    case morningPaperGrain
    /// 暗绿苔藓湿润有机孢子星点（苔原森林）
    case tundraMossLichen
    /// 宣纸墨韵晕染层峦留白（水墨）
    case inkWashMist
}

/// 【职责说明】：封装主题的质感纹理、环境发光强度、投影弥散体系、线宽及装饰角标策略。
/// 【设计模式】：不可变质感令牌包（Surface Style Tokens）。
/// 【设计原则】：遵循单一职责原则(SRP)与值语义并发安全(`Sendable`)。
public struct HushSurfaceStyleTokens: Equatable, Sendable {
    /// 表面程序化微纹理流派
    public let textureStyle: HushTextureStyle
    /// 画布顶部环境辉光强度（0.0 ~ 0.35）
    public let glowIntensity: Double
    /// 卡片外投影半径
    public let shadowRadius: CGFloat
    /// 卡片外投影垂直偏移
    public let shadowOffsetY: CGFloat
    /// 面板轮廓描边线宽
    public let panelBorderWidth: CGFloat
    /// 是否在面板顶缘绘出高光内斜角线
    public let usesInnerBevelHighlight: Bool
    /// 是否在聚焦面板四角绘制东方朱砂/墨线角标（水墨主题特征）
    public let usesCornerSealBracket: Bool

    /// 夜幕声屿默认质感参数
    public static let nocturnalAtelier = HushSurfaceStyleTokens(
        textureStyle: .industrialBrushed,
        glowIntensity: 0.12,
        shadowRadius: 18,
        shadowOffsetY: 10,
        panelBorderWidth: 1.0,
        usesInnerBevelHighlight: true,
        usesCornerSealBracket: false
    )

    /// 晨雾微光：柔和纸纹、轻浮投影与低对比轮廓
    public static let dawnMist = HushSurfaceStyleTokens(
        textureStyle: .morningPaperGrain,
        glowIntensity: 0.16,
        shadowRadius: 16,
        shadowOffsetY: 6,
        panelBorderWidth: 1.0,
        usesInnerBevelHighlight: true,
        usesCornerSealBracket: false
    )

    /// 苔原森林：深苔肌理、浓郁生物荧光辉光与深邃林荫投影
    public static let tundralMoss = HushSurfaceStyleTokens(
        textureStyle: .tundraMossLichen,
        glowIntensity: 0.15,
        shadowRadius: 20,
        shadowOffsetY: 12,
        panelBorderWidth: 1.2,
        usesInnerBevelHighlight: true,
        usesCornerSealBracket: false
    )

    /// 水墨留白：轻量阴影、清晰宣纸边框与焦点朱砂角标
    public static let inkWash = HushSurfaceStyleTokens(
        textureStyle: .inkWashMist,
        glowIntensity: 0.06,
        shadowRadius: 8,
        shadowOffsetY: 3,
        panelBorderWidth: 1.25,
        usesInnerBevelHighlight: false,
        usesCornerSealBracket: true
    )

    /// 【业务意图】：构造表面风格与光影材质令牌包。
    /// 【边界条件】：参数经安全区间钳位。
    /// 【副作用】：纯值构造。
    public init(
        textureStyle: HushTextureStyle,
        glowIntensity: Double,
        shadowRadius: CGFloat,
        shadowOffsetY: CGFloat,
        panelBorderWidth: CGFloat,
        usesInnerBevelHighlight: Bool,
        usesCornerSealBracket: Bool
    ) {
        self.textureStyle = textureStyle
        self.glowIntensity = min(max(glowIntensity, 0.0), 0.35)
        self.shadowRadius = max(0, shadowRadius)
        self.shadowOffsetY = shadowOffsetY
        self.panelBorderWidth = max(0.5, panelBorderWidth)
        self.usesInnerBevelHighlight = usesInnerBevelHighlight
        self.usesCornerSealBracket = usesCornerSealBracket
    }
}
