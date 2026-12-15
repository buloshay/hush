import SwiftUI

/// 【职责说明】：为 SwiftUI `Color` 提供十六进制色值构建扩展，支持高精度定义自定义设计令牌。
/// 【设计模式】：静态工厂方法扩展（Factory Method Extension）。
/// 【设计原则】：遵循单一职责原则(SRP)，集中处理 sRGB 十六进制通道解析。
public extension Color {
    /// 【业务意图】：通过 24 位 RGB 十六进制整数与透明度创建精确的 sRGB 色彩。
    /// 【边界条件】：`alpha` 会自动裁剪至 `0.0...1.0`。
    /// 【副作用】：纯值构造，无副作用。
    init(hex: UInt32, alpha: Double = 1.0) {
        let clampedAlpha = min(max(alpha, 0.0), 1.0)
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: clampedAlpha)
    }
}

/// 【职责说明】：定义「夜幕声屿」主题及可扩展多主题的完整语义色板令牌。
/// 【设计模式】：令牌对象（Design Token Object），支撑抽象主题工厂统一切换配色。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)，杜绝业务视图中硬编码散落色值。
public struct HushColorTokens: Sendable, Equatable {
    /// 最底层深海玄武岩画布色
    public let canvasDeep: Color
    /// 画布顶部微光过渡基底色
    public let canvasElevated: Color
    /// 一级声学面板表面色
    public let surfacePrimary: Color
    /// 二级嵌套卡片或凹槽表面色
    public let surfaceRecessed: Color
    /// 金属质感细微描边色
    public let borderSubtle: Color
    /// 选中态或焦点边缘高光描边
    public let borderFocus: Color
    /// 主标题与正文高对比度象牙白
    public let textPrimary: Color
    /// 次级描述文字暖灰
    public let textSecondary: Color
    /// 弱提示与遥测刻度文字
    public let textMuted: Color
    /// 主强调色：暖琥珀真空管指示灯色（亮色主题为琥珀棕、苔原为荧光绿、水墨为朱砂红）
    public let accentAmber: Color
    /// 辅助强调色：雾青声学高频色
    public let accentMist: Color
    /// 警示与中断态：熔岩陶土色
    public let accentEmber: Color
    /// 环境微光辉映色（画布与发光边缘渲染使用）
    public let accentGlow: Color
    /// 自然植物与呼吸引导点缀色
    public let accentBotanical: Color
    /// 主题自适应表面阴影投影色
    public let shadowColor: Color
    /// 覆盖在 `accentAmber` 主按钮实心底色上的高对比文字色
    public let onAccentText: Color
    /// 四组图表与徽章等阶梯可视化色板
    public let chartPalette: [Color]

    /// 【业务意图】：提供「夜幕声屿 · Basalt & Warm Amber Acoustic Atelier」默认高对比暗色声学色板。
    /// 【边界条件】：全部色值经过深底可读性对比校准。
    /// 【副作用】：静态只读配置，无副作用。
    public static let nocturnalAtelier = HushColorTokens(
        canvasDeep: Color(hex: 0x0B0E11),
        canvasElevated: Color(hex: 0x11161C),
        surfacePrimary: Color(hex: 0x151B22),
        surfaceRecessed: Color(hex: 0x0F1419),
        borderSubtle: Color(hex: 0xFFFFFF, alpha: 0.08),
        borderFocus: Color(hex: 0xE8A85A, alpha: 0.45),
        textPrimary: Color(hex: 0xF2EFE9),
        textSecondary: Color(hex: 0x9EA8B3),
        textMuted: Color(hex: 0x7E8B99),
        accentAmber: Color(hex: 0xE8A85A),
        accentMist: Color(hex: 0x6FB6B8),
        accentEmber: Color(hex: 0xE0765E),
        accentGlow: Color(hex: 0xE8A85A),
        accentBotanical: Color(hex: 0x7EC89B),
        shadowColor: Color.black.opacity(0.45),
        onAccentText: Color(hex: 0x0B0E11),
        chartPalette: [
            Color(hex: 0xE8A85A),
            Color(hex: 0x6FB6B8),
            Color(hex: 0xD28E5D),
            Color(hex: 0xC6A8F4)
        ]
    )

    /// 【业务意图】：提供「晨雾微光 · Dawn Mist」完整浅色主题色板，融合柔和晨光纸感基底与 WCAG AA 达标对比度暖灰/棕金前景色。
    /// 【边界条件】：所有前景色在 `surfacePrimary (#FAF8F3)` 上均经过相对亮度 >= 4.5:1 校验。
    /// 【副作用】：静态只读配置，无副作用。
    public static let dawnMist = HushColorTokens(
        canvasDeep: Color(hex: 0xEFECE5),
        canvasElevated: Color(hex: 0xF7F4EE),
        surfacePrimary: Color(hex: 0xFAF8F3),
        surfaceRecessed: Color(hex: 0xEAE5DB),
        borderSubtle: Color(hex: 0x1E242B, alpha: 0.12),
        borderFocus: Color(hex: 0x9C5312, alpha: 0.55),
        textPrimary: Color(hex: 0x1E242B),
        textSecondary: Color(hex: 0x47505A),
        textMuted: Color(hex: 0x58616B),
        accentAmber: Color(hex: 0x9C5312),
        accentMist: Color(hex: 0x1F6970),
        accentEmber: Color(hex: 0xAD3B28),
        accentGlow: Color(hex: 0xD99B52),
        accentBotanical: Color(hex: 0x256843),
        shadowColor: Color(hex: 0x3D352A, alpha: 0.11),
        onAccentText: Color(hex: 0xFAF8F3),
        chartPalette: [
            Color(hex: 0x9C5312),
            Color(hex: 0x1F6970),
            Color(hex: 0x256843),
            Color(hex: 0x5C4D8C)
        ]
    )

    /// 【业务意图】：提供「苔原森林 · Tundral Moss」暗绿色系自然主义主题色板，配地衣深绿层与生物荧光强调色。
    /// 【边界条件】：全部文本与植物荧光强调色在 `surfacePrimary (#16241D)` 上满足 WCAG AA 对比度要求。
    /// 【副作用】：静态只读配置，无副作用。
    public static let tundralMoss = HushColorTokens(
        canvasDeep: Color(hex: 0x0A110E),
        canvasElevated: Color(hex: 0x111C17),
        surfacePrimary: Color(hex: 0x16241D),
        surfaceRecessed: Color(hex: 0x0F1A15),
        borderSubtle: Color(hex: 0xBCE3C9, alpha: 0.12),
        borderFocus: Color(hex: 0x7EE09B, alpha: 0.52),
        textPrimary: Color(hex: 0xEAF3EC),
        textSecondary: Color(hex: 0x9FB8A8),
        textMuted: Color(hex: 0x7FA08B),
        accentAmber: Color(hex: 0x7EE09B),
        accentMist: Color(hex: 0x64D2C8),
        accentEmber: Color(hex: 0xE5916B),
        accentGlow: Color(hex: 0x5AD98A),
        accentBotanical: Color(hex: 0xA6E67C),
        shadowColor: Color(hex: 0x020604, alpha: 0.58),
        onAccentText: Color(hex: 0x0A110E),
        chartPalette: [
            Color(hex: 0x7EE09B),
            Color(hex: 0x64D2C8),
            Color(hex: 0xA6E67C),
            Color(hex: 0xE5916B)
        ]
    )

    /// 【业务意图】：提供「水墨留白 · Ink Wash」东方宣纸极简浅色色板，以墨灰层次与朱砂印章作为核心视觉语言。
    /// 【边界条件】：全部水墨文字及朱砂高亮色均严格保证 >= 4.5:1 阅读清晰度。
    /// 【副作用】：静态只读配置，无副作用。
    public static let inkWash = HushColorTokens(
        canvasDeep: Color(hex: 0xECEAE3),
        canvasElevated: Color(hex: 0xF5F3ED),
        surfacePrimary: Color(hex: 0xFBF9F5),
        surfaceRecessed: Color(hex: 0xE5E2DA),
        borderSubtle: Color(hex: 0x161616, alpha: 0.15),
        borderFocus: Color(hex: 0xB52F24, alpha: 0.65),
        textPrimary: Color(hex: 0x161616),
        textSecondary: Color(hex: 0x444442),
        textMuted: Color(hex: 0x5B5B58),
        accentAmber: Color(hex: 0xB52F24),
        accentMist: Color(hex: 0x3A4D56),
        accentEmber: Color(hex: 0x96251C),
        accentGlow: Color(hex: 0xB52F24),
        accentBotanical: Color(hex: 0x395946),
        shadowColor: Color(hex: 0x141414, alpha: 0.08),
        onAccentText: Color(hex: 0xFBF9F5),
        chartPalette: [
            Color(hex: 0xB52F24),
            Color(hex: 0x3A4D56),
            Color(hex: 0x395946),
            Color(hex: 0x5D4A42)
        ]
    )

    /// 【业务意图】：构造自定义色板令牌，供扩展主题工厂按需注入；扩展语义令牌均提供向后兼容默认值。
    /// 【边界条件】：调用方负责保证前后景文本对比度符合无障碍标准。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        canvasDeep: Color,
        canvasElevated: Color,
        surfacePrimary: Color,
        surfaceRecessed: Color,
        borderSubtle: Color,
        borderFocus: Color,
        textPrimary: Color,
        textSecondary: Color,
        textMuted: Color,
        accentAmber: Color,
        accentMist: Color,
        accentEmber: Color,
        accentGlow: Color? = nil,
        accentBotanical: Color = Color(hex: 0x7EC89B),
        shadowColor: Color = Color.black.opacity(0.45),
        onAccentText: Color = Color(hex: 0x0B0E11),
        chartPalette: [Color]? = nil
    ) {
        self.canvasDeep = canvasDeep
        self.canvasElevated = canvasElevated
        self.surfacePrimary = surfacePrimary
        self.surfaceRecessed = surfaceRecessed
        self.borderSubtle = borderSubtle
        self.borderFocus = borderFocus
        self.textPrimary = textPrimary
        self.textSecondary = textSecondary
        self.textMuted = textMuted
        self.accentAmber = accentAmber
        self.accentMist = accentMist
        self.accentEmber = accentEmber
        self.accentGlow = accentGlow ?? accentAmber
        self.accentBotanical = accentBotanical
        self.shadowColor = shadowColor
        self.onAccentText = onAccentText
        self.chartPalette = chartPalette ?? [accentAmber, accentMist, accentBotanical, accentEmber]
    }
}
