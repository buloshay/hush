import Foundation

/// 【职责说明】：声明「Hush · 声屿」全套官方视觉主题枚举标识符，承载主题元数据、明暗属性及配套桌面图标名。
/// 【设计模式】：类型安全目录枚举（Typed Theme Identifier Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)，所有主题核心属性自描述，新增官方主题无需穿透修改业务视图。
public enum HushThemeID: String, CaseIterable, Codable, Identifiable, Sendable {
    /// 第一套默认暗色主题：玄武岩与暖琥珀工业声学工作室
    case nocturnalAtelier = "nocturnal_atelier"
    /// 第二套完整浅色主题：晨光宣纸微粒与柔和暖灰
    case dawnMist = "dawn_mist"
    /// 第三套暗绿自然主义主题：苔原湿地地衣与生物荧光微光
    case tundralMoss = "tundral_moss"
    /// 第四套东方极简水墨主题：黑白墨韵浓淡、宣纸留白与朱砂印章
    case inkWash = "ink_wash"

    public var id: String { rawValue }

    /// 【业务意图】：返回主题中文正式名称。
    /// 【边界条件】：覆盖全量枚举。
    /// 【副作用】：纯只读。
    public var displayName: String {
        switch self {
        case .nocturnalAtelier:
            return "夜幕声屿"
        case .dawnMist:
            return "晨雾微光"
        case .tundralMoss:
            return "苔原森林"
        case .inkWash:
            return "水墨留白"
        }
    }

    /// 【业务意图】：提供英文副标题铭牌。
    /// 【边界条件】：覆盖全量枚举。
    /// 【副作用】：纯只读。
    public var englishSubtitle: String {
        switch self {
        case .nocturnalAtelier:
            return "NOCTURNAL ATELIER"
        case .dawnMist:
            return "DAWN MIST ATELIER"
        case .tundralMoss:
            return "TUNDRAL MOSS SANCTUARY"
        case .inkWash:
            return "SUMI INK SANCTUARY"
        }
    }

    /// 【业务意图】：用一句话概括主题设计语言与控件形态特征。
    /// 【边界条件】：覆盖全量枚举。
    /// 【副作用】：纯只读。
    public var tagline: String {
        switch self {
        case .nocturnalAtelier:
            return "拉丝玄武岩暗室、真空管暖琥珀光斑与机械四分位刻度推子"
        case .dawnMist:
            return "晨光宣纸细腻颗粒、丝绒椭圆漂浮推帽与柔和柔光浮栏"
        case .tundralMoss:
            return "北欧极昼林间墨绿苔衣、生物荧光孢子滑块与呼吸植物囊开关"
        case .inkWash:
            return "水墨浓淡晕染留白、墨线方印推子与朱砂印章式开关边框"
        }
    }

    /// 【业务意图】：标记主题底色极性，驱动 `ColorScheme` 与浅/深色海报自适应渲染。
    /// 【边界条件】：`dawnMist` 与 `inkWash` 为亮色系主题；其余两套为暗色系主题。
    /// 【副作用】：纯只读。
    public var isLightTheme: Bool {
        switch self {
        case .nocturnalAtelier, .tundralMoss:
            return false
        case .dawnMist, .inkWash:
            return true
        }
    }

    /// 【业务意图】：映射对应在 `Assets.xcassets` 中配置的可选桌面应用图标名称（默认主题返回 `nil`）。
    /// 【边界条件】：严格匹配 `AppIcon*` 图标集名称。
    /// 【副作用】：纯只读。
    public var alternateIconName: String? {
        switch self {
        case .nocturnalAtelier:
            return nil
        case .dawnMist:
            return "AppIconDawnMist"
        case .tundralMoss:
            return "AppIconTundralMoss"
        case .inkWash:
            return "AppIconInkWash"
        }
    }
}
