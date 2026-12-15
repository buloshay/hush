import Foundation

/// 【职责说明】：定义自定义阻尼推子 (`AcousticFader`) 的几何与视觉形态流派，保证跨主题产生可感知的零件级差异。
/// 【设计模式】：控件形态策略枚举（Control Morphology Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public enum HushFaderMorphology: String, Codable, Equatable, Sendable {
    /// 机械金属凹轨 + 五分位刻度 + 圆金属发光旋钮（夜幕声屿）
    case machinedDetent
    /// 晨曦柔丝细轨 + 浮空温润椭圆胶囊滑块（晨雾）
    case silkRibbon
    /// 苔原深沟槽 + 菱形荧光孢子推帽（苔原森林）
    case organicSpore
    /// 宣纸细墨直线 + 朱砂立式印章矩块推头（水墨）
    case inkBrushRule
}

/// 【职责说明】：定义真空管/开关控件 (`AcousticToggleSwitch`) 的外框及指示器几何形态流派。
/// 【设计模式】：控件形态策略枚举（Switch Morphology Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum HushSwitchMorphology: String, Codable, Equatable, Sendable {
    /// 胶囊外壳 + 内置真空管发光灯丝圆钮（夜幕声屿）
    case vacuumTube
    /// 柔光暖石滑道 + 悬空温润鹅卵石钮（晨雾）
    case pebbleSlide
    /// 墨绿植物果荚槽 + 生物荧光环抱孢子珠（苔原森林）
    case botanicalPod
    /// 方角篆刻印盒 + 墨块方章与朱砂印芯（水墨）
    case cinnabarSeal
}

/// 【职责说明】：定义底部声学导航坞 (`AcousticDockBar`) 的空间结构、悬浮轮廓及激活态指示样式。
/// 【设计模式】：控件形态策略枚举（Dock Morphology Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum HushDockMorphology: String, Codable, Equatable, Sendable {
    /// 经典暗金悬浮药丸胶囊（夜幕声屿）
    case floatingCapsule
    /// 柔和晨光云雾圆润浮栏 + 点缀光点（晨雾）
    case frostedCloudBar
    /// 深苔原栈台式面板 + 荧光顶缘线（苔原森林）
    case mossTerrace
    /// 宣纸方边画卷底座 + 墨线外框与朱砂底线印记（水墨）
    case inkScrollBar
}

/// 【职责说明】：聚合四大主题下三大核心原语控件（推子、开关、导航坞）的几何形态配置包。
/// 【设计模式】：控件形态家族值对象（Control Morphology Bundle）。
/// 【设计原则】：遵循单一职责原则(SRP)与可验证形态差异契约。
public struct HushControlMorphology: Equatable, Sendable {
    /// 推子视觉与几何结构
    public let faderStyle: HushFaderMorphology
    /// 拨动开关结构
    public let switchStyle: HushSwitchMorphology
    /// 底部导航坞结构
    public let dockStyle: HushDockMorphology

    public static let nocturnalAtelier = HushControlMorphology(
        faderStyle: .machinedDetent,
        switchStyle: .vacuumTube,
        dockStyle: .floatingCapsule
    )

    public static let dawnMist = HushControlMorphology(
        faderStyle: .silkRibbon,
        switchStyle: .pebbleSlide,
        dockStyle: .frostedCloudBar
    )

    public static let tundralMoss = HushControlMorphology(
        faderStyle: .organicSpore,
        switchStyle: .botanicalPod,
        dockStyle: .mossTerrace
    )

    public static let inkWash = HushControlMorphology(
        faderStyle: .inkBrushRule,
        switchStyle: .cinnabarSeal,
        dockStyle: .inkScrollBar
    )

    /// 【业务意图】：装配一套主题专属控件形态组合。
    /// 【边界条件】：确保各主题间具有明确可区分的几何构造。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        faderStyle: HushFaderMorphology,
        switchStyle: HushSwitchMorphology,
        dockStyle: HushDockMorphology
    ) {
        self.faderStyle = faderStyle
        self.switchStyle = switchStyle
        self.dockStyle = dockStyle
    }
}
