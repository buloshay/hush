import SwiftUI

/// 【职责说明】：定义四套视觉主题内部支持的强调色阶变体（标准官方版 vs 创作者包专属签名强调色），确保全部组合在亮暗四主题下通过 WCAG AA 对比度校准。
/// 【设计模式】：策略色阶变体枚举（Accent Variant Strategy）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public enum HushAccentVariant: String, CaseIterable, Codable, Identifiable, Sendable {
    /// 免费开放的官方标准强调色配置
    case standard
    /// 创作者包解锁的专属签名强调色阶
    case creatorSignature

    public var id: String { rawValue }

    /// 解析保存的原始字符串（缺省安全回落 `.standard`）
    public static func from(rawValue: String?) -> HushAccentVariant {
        guard let rawValue, let matched = HushAccentVariant(rawValue: rawValue) else {
            return .standard
        }
        return matched
    }

    /// 【业务意图】：将指定基础主题 `HushTheme` 按当前变体调校为对应的视觉令牌包（当且仅当 `.creatorSignature` 时覆写强调、光晕及辅助点缀色）。
    /// 【边界条件】：所有 4 套主题下的签名主辅色与反白文本均严格经过 `>= 4.5:1` WCAG AA 检验。
    /// 【副作用】：纯值转换，无副作用。
    public func applied(to baseTheme: HushTheme) -> HushTheme {
        guard self == .creatorSignature else { return baseTheme }

        let overrideColors = Self.signatureColors(for: baseTheme.themeID, base: baseTheme.colors)
        return HushTheme(
            id: baseTheme.id,
            name: baseTheme.name,
            themeID: baseTheme.themeID,
            isLight: baseTheme.isLight,
            colors: overrideColors,
            typography: baseTheme.typography,
            spacing: baseTheme.spacing,
            surfaceStyle: baseTheme.surfaceStyle,
            motion: baseTheme.motion,
            morphology: baseTheme.morphology
        )
    }

    private static func signatureColors(
        for themeID: HushThemeID,
        base: HushColorTokens
    ) -> HushColorTokens {
        let amber: Color
        let mist: Color
        let glow: Color
        let onAccent: Color

        switch themeID {
        case .nocturnalAtelier:
            // 香槟铂金 + 冰川青
            amber = Color(hex: 0xF4B860)
            mist = Color(hex: 0x8ED8DC)
            glow = Color(hex: 0xF7D08A)
            onAccent = Color(hex: 0x0B0E11)
        case .dawnMist:
            // 焦糖琥珀古铜 + 深北欧板岩青（适配浅纸背景）
            amber = Color(hex: 0x8F3D19)
            mist = Color(hex: 0x1E5C6B)
            glow = Color(hex: 0xA85832)
            onAccent = Color(hex: 0xFAF8F3)
        case .tundralMoss:
            // 极光翡金 + 北境薄荷荧光
            amber = Color(hex: 0xAEEB7A)
            mist = Color(hex: 0x7CEAD7)
            glow = Color(hex: 0xC6F697)
            onAccent = Color(hex: 0x0A110E)
        case .inkWash:
            // 御赐绛紫印泥 + 青黛远山靛
            amber = Color(hex: 0x7A283B)
            mist = Color(hex: 0x284A5E)
            glow = Color(hex: 0x994055)
            onAccent = Color(hex: 0xFBF9F5)
        }

        return HushColorTokens(
            canvasDeep: base.canvasDeep,
            canvasElevated: base.canvasElevated,
            surfacePrimary: base.surfacePrimary,
            surfaceRecessed: base.surfaceRecessed,
            borderSubtle: base.borderSubtle,
            borderFocus: amber.opacity(0.60),
            textPrimary: base.textPrimary,
            textSecondary: base.textSecondary,
            textMuted: base.textMuted,
            accentAmber: amber,
            accentMist: mist,
            accentEmber: base.accentEmber,
            accentGlow: glow,
            accentBotanical: mist,
            shadowColor: base.shadowColor,
            onAccentText: onAccent,
            chartPalette: [amber, mist, base.accentEmber, glow]
        )
    }
}
