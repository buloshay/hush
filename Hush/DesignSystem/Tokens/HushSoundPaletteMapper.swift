import SwiftUI

/// 【职责说明】：定义单个程序化声源在特定主题下渲染实时动态视觉画布时的配色组（主线条色、次波纹色、光晕色与线框透明度）。
/// 【设计模式】：视觉配色映射值对象（Sound Visual Palette DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与亮/暗主题画布高可读性自适配原则。
public struct SoundVisualPalette: Equatable, Sendable {
    public let primary: Color
    public let secondary: Color
    public let glow: Color
    public let strokeOpacity: Double

    public init(
        primary: Color,
        secondary: Color,
        glow: Color,
        strokeOpacity: Double
    ) {
        self.primary = primary
        self.secondary = secondary
        self.glow = glow
        self.strokeOpacity = min(max(strokeOpacity, 0.25), 1.0)
    }
}

/// 【职责说明】：将 20 种纯程序化声源 (`SoundKind`) 按当前注入的 4 套设计系统主题动态映射为精准契合各自设计语言的颜色组。
/// 【设计模式】：纯函数调色映射表（Theme × SoundKind Palette Mapper）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)，彻底消除声源画布中的静态单一配色假设。
public enum HushSoundPaletteMapper: Sendable {
    /// 【业务意图】：结合声源生态属性（气动噪音、水文降水、火光热能、林间生物、律动谐振）与当前主题色彩族返回最清晰的视觉配色。
    /// 【边界条件】：覆盖全量 20 种 `SoundKind` × 全套 `HushThemeID`；确保亮色系（晨雾/水墨）下描边稳固可见、暗色系（夜幕/苔原）下发光克制清澈。
    /// 【副作用】：纯值计算，无副作用。
    public static func palette(for kind: SoundKind, in theme: HushTheme) -> SoundVisualPalette {
        let c = theme.colors
        let strokeBoost: Double = theme.isLight ? 0.92 : 0.78

        switch kind {
        // 水系与降水家族：夜雨、海浪、远雷、山间溪流
        case .rain, .oceanWaves, .thunder, .brookStream:
            return SoundVisualPalette(
                primary: c.accentMist,
                secondary: c.accentBotanical,
                glow: c.accentGlow,
                strokeOpacity: strokeBoost
            )

        // 热能与温暖家族：篝火、午后咖啡馆、复古钟摆、安心心跳
        case .campfire, .cafeAmbience, .vintageClock, .heartbeat:
            return SoundVisualPalette(
                primary: c.accentAmber,
                secondary: c.accentEmber,
                glow: c.accentGlow,
                strokeOpacity: strokeBoost
            )

        // 自然林木与生灵家族：山风、清晨鸟鸣、夏夜虫鸣、风铃
        case .wind, .morningBirds, .nightCrickets, .windChimes:
            return SoundVisualPalette(
                primary: c.accentBotanical,
                secondary: c.accentMist,
                glow: c.accentAmber,
                strokeOpacity: strokeBoost
            )

        // 噪音底谱与机械旅途家族：白/粉/棕噪音、蒸汽火车、客舱低鸣
        case .whiteNoise, .pinkNoise, .brownNoise, .steamTrain, .airplaneCabin:
            return SoundVisualPalette(
                primary: c.chartPalette.first ?? c.accentMist,
                secondary: c.chartPalette.last ?? c.accentAmber,
                glow: c.accentGlow,
                strokeOpacity: strokeBoost * 0.95
            )

        // 深邃宇宙、冥想谐振、双耳脑波与声浴调音家族
        case .spaceDrone, .singingBowl, .binauralBeats, .tuningForkSet, .harmonicSingingBowl, .crystalResonancePad:
            return SoundVisualPalette(
                primary: c.accentAmber,
                secondary: c.accentMist,
                glow: c.accentGlow,
                strokeOpacity: strokeBoost
            )
        }
    }

    /// 【业务意图】：将指定主题的一组声学色彩打包成适配原 `ProceduralSoundVisualizer` 与 `+ExpandedKinds` 的 `HushColorTokens` 代理对象。
    /// 【边界条件】：在原有 `HushColorTokens` 基础上按该声源主题调性柔化或切换高光主色，让 20 套渲染实现零重写即享主题联动。
    /// 【副作用】：纯值构造，无副作用。
    public static func modulatedColorTokens(for kind: SoundKind, in theme: HushTheme) -> HushColorTokens {
        let base = theme.colors
        let mapped = palette(for: kind, in: theme)
        return HushColorTokens(
            canvasDeep: base.canvasDeep,
            canvasElevated: base.canvasElevated,
            surfacePrimary: base.surfacePrimary,
            surfaceRecessed: base.surfaceRecessed,
            borderSubtle: base.borderSubtle,
            borderFocus: base.borderFocus,
            textPrimary: base.textPrimary,
            textSecondary: base.textSecondary,
            textMuted: base.textMuted,
            accentAmber: mapped.primary,
            accentMist: mapped.secondary,
            accentEmber: base.accentEmber,
            accentGlow: mapped.glow,
            accentBotanical: base.accentBotanical,
            shadowColor: base.shadowColor,
            onAccentText: base.onAccentText,
            chartPalette: base.chartPalette
        )
    }
}
