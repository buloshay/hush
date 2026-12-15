import SwiftUI

/// 【职责说明】：为 WidgetKit 小组件与灵动岛/锁屏实时活动提供支持全套官方 4 主题的跨进程共享调色板，不依赖主 App 复杂工程模块。
/// 【设计模式】：共享视觉调色板（Shared Cross-Process Theme Palette）。
/// 【设计原则】：遵循单一职责原则(SRP)与亮/暗双极性 WCAG 清晰对比原则。
public struct HushWidgetThemePalette: Sendable, Equatable {
    /// 最底层画布色
    public let canvasDeep: Color
    /// 面板表层色
    public let surfacePrimary: Color
    /// 内嵌凹槽表面色
    public let surfaceRecessed: Color
    /// 细微轮廓边框色
    public let borderSubtle: Color
    /// 主标题正文色
    public let textPrimary: Color
    /// 次级描述文字色
    public let textSecondary: Color
    /// 弱提示刻度文字色
    public let textMuted: Color
    /// 主强调色
    public let accentAmber: Color
    /// 辅助强调色
    public let accentMist: Color
    /// 主强调底色上的反白/深墨高对比文本色
    public let onAccentText: Color
    /// 是否属于亮色系画布主题
    public let isLight: Bool

    /// 1. 夜幕声屿（默认暗色暖琥珀）
    public static let nocturnalAtelier = HushWidgetThemePalette(
        canvasDeep: Color(red: 0x0B / 255.0, green: 0x0E / 255.0, blue: 0x11 / 255.0),
        surfacePrimary: Color(red: 0x15 / 255.0, green: 0x1B / 255.0, blue: 0x22 / 255.0),
        surfaceRecessed: Color(red: 0x0F / 255.0, green: 0x14 / 255.0, blue: 0x19 / 255.0),
        borderSubtle: Color.white.opacity(0.09),
        textPrimary: Color(red: 0xF2 / 255.0, green: 0xEF / 255.0, blue: 0xE9 / 255.0),
        textSecondary: Color(red: 0x9E / 255.0, green: 0xA8 / 255.0, blue: 0xB3 / 255.0),
        textMuted: Color(red: 0x7E / 255.0, green: 0x8B / 255.0, blue: 0x99 / 255.0),
        accentAmber: Color(red: 0xE8 / 255.0, green: 0xA8 / 255.0, blue: 0x5A / 255.0),
        accentMist: Color(red: 0x6F / 255.0, green: 0xB6 / 255.0, blue: 0xB8 / 255.0),
        onAccentText: Color(red: 0x0B / 255.0, green: 0x0E / 255.0, blue: 0x11 / 255.0),
        isLight: false
    )

    /// 2. 晨雾微光（完整浅色晨曦纸感）
    public static let dawnMist = HushWidgetThemePalette(
        canvasDeep: Color(red: 0xEF / 255.0, green: 0xEC / 255.0, blue: 0xE5 / 255.0),
        surfacePrimary: Color(red: 0xFA / 255.0, green: 0xF8 / 255.0, blue: 0xF3 / 255.0),
        surfaceRecessed: Color(red: 0xEA / 255.0, green: 0xE5 / 255.0, blue: 0xDB / 255.0),
        borderSubtle: Color(red: 0x1E / 255.0, green: 0x24 / 255.0, blue: 0x2B / 255.0).opacity(0.12),
        textPrimary: Color(red: 0x1E / 255.0, green: 0x24 / 255.0, blue: 0x2B / 255.0),
        textSecondary: Color(red: 0x47 / 255.0, green: 0x50 / 255.0, blue: 0x5A / 255.0),
        textMuted: Color(red: 0x58 / 255.0, green: 0x61 / 255.0, blue: 0x6B / 255.0),
        accentAmber: Color(red: 0x9C / 255.0, green: 0x53 / 255.0, blue: 0x12 / 255.0),
        accentMist: Color(red: 0x1F / 255.0, green: 0x69 / 255.0, blue: 0x70 / 255.0),
        onAccentText: Color(red: 0xFA / 255.0, green: 0xF8 / 255.0, blue: 0xF3 / 255.0),
        isLight: true
    )

    /// 3. 苔原森林（暗绿苔藓与生物荧光）
    public static let tundralMoss = HushWidgetThemePalette(
        canvasDeep: Color(red: 0x0A / 255.0, green: 0x11 / 255.0, blue: 0x0E / 255.0),
        surfacePrimary: Color(red: 0x16 / 255.0, green: 0x24 / 255.0, blue: 0x1D / 255.0),
        surfaceRecessed: Color(red: 0x0F / 255.0, green: 0x1A / 255.0, blue: 0x15 / 255.0),
        borderSubtle: Color(red: 0xBC / 255.0, green: 0xE3 / 255.0, blue: 0xC9 / 255.0).opacity(0.14),
        textPrimary: Color(red: 0xEA / 255.0, green: 0xF3 / 255.0, blue: 0xEC / 255.0),
        textSecondary: Color(red: 0x9F / 255.0, green: 0xB8 / 255.0, blue: 0xA8 / 255.0),
        textMuted: Color(red: 0x7F / 255.0, green: 0xA0 / 255.0, blue: 0x8B / 255.0),
        accentAmber: Color(red: 0x7E / 255.0, green: 0xE0 / 255.0, blue: 0x9B / 255.0),
        accentMist: Color(red: 0x64 / 255.0, green: 0xD2 / 255.0, blue: 0xC8 / 255.0),
        onAccentText: Color(red: 0x0A / 255.0, green: 0x11 / 255.0, blue: 0x0E / 255.0),
        isLight: false
    )

    /// 4. 水墨留白（东方宣纸与朱砂）
    public static let inkWash = HushWidgetThemePalette(
        canvasDeep: Color(red: 0xEC / 255.0, green: 0xEA / 255.0, blue: 0xE3 / 255.0),
        surfacePrimary: Color(red: 0xFB / 255.0, green: 0xF9 / 255.0, blue: 0xF5 / 255.0),
        surfaceRecessed: Color(red: 0xE5 / 255.0, green: 0xE2 / 255.0, blue: 0xDA / 255.0),
        borderSubtle: Color(red: 0x16 / 255.0, green: 0x16 / 255.0, blue: 0x16 / 255.0).opacity(0.16),
        textPrimary: Color(red: 0x16 / 255.0, green: 0x16 / 255.0, blue: 0x16 / 255.0),
        textSecondary: Color(red: 0x44 / 255.0, green: 0x44 / 255.0, blue: 0x42 / 255.0),
        textMuted: Color(red: 0x5B / 255.0, green: 0x5B / 255.0, blue: 0x58 / 255.0),
        accentAmber: Color(red: 0xB5 / 255.0, green: 0x2F / 255.0, blue: 0x24 / 255.0),
        accentMist: Color(red: 0x3A / 255.0, green: 0x4D / 255.0, blue: 0x56 / 255.0),
        onAccentText: Color(red: 0xFB / 255.0, green: 0xF9 / 255.0, blue: 0xF5 / 255.0),
        isLight: true
    )

    /// 【业务意图】：根据共享容器持久化来的 `themeID` 解析小组件与灵动岛对应的专属配色调色板。
    /// 【边界条件】：未知 ID 安全回退默认 `.nocturnalAtelier`。
    /// 【副作用】：纯只读查表。
    public static func palette(forThemeID rawID: String) -> HushWidgetThemePalette {
        switch rawID {
        case "dawn_mist":
            return .dawnMist
        case "tundral_moss":
            return .tundralMoss
        case "ink_wash":
            return .inkWash
        default:
            return .nocturnalAtelier
        }
    }
}

/// 【职责说明】：向后兼容的默认夜幕声屿静态色板别名，保持既有调用稳定可用。
/// 【设计模式】：兼容门面（Compatibility Facade）。
/// 【设计原则】：遵循开闭原则(OCP)。
public enum NocturnalWidgetPalette {
    public static let canvasDeep = HushWidgetThemePalette.nocturnalAtelier.canvasDeep
    public static let surfacePrimary = HushWidgetThemePalette.nocturnalAtelier.surfacePrimary
    public static let surfaceRecessed = HushWidgetThemePalette.nocturnalAtelier.surfaceRecessed
    public static let borderSubtle = HushWidgetThemePalette.nocturnalAtelier.borderSubtle
    public static let textPrimary = HushWidgetThemePalette.nocturnalAtelier.textPrimary
    public static let textSecondary = HushWidgetThemePalette.nocturnalAtelier.textSecondary
    public static let textMuted = HushWidgetThemePalette.nocturnalAtelier.textMuted
    public static let accentAmber = HushWidgetThemePalette.nocturnalAtelier.accentAmber
    public static let accentMist = HushWidgetThemePalette.nocturnalAtelier.accentMist
}
