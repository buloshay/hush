import Observation
import SwiftUI

/// 【职责说明】：watchOS 视觉主题抽象契约，遵循开闭原则使未来无需修改页面即可扩展「晨雾微光 / 苔原森林 / 水墨留白」等手表主题。
/// 【设计模式】：抽象主题令牌策略（Theme Token Strategy Protocol）。
/// 【设计原则】：遵循开闭原则(OCP)、里氏替换原则(LSP)与手表 OLED 深底高对比原则。
public protocol WatchThemeProtocol: Sendable {
    /// 主题唯一标识符（与 iPhone 主应用主题 ID 对齐）
    var id: String { get }
    /// 最底层画布背景（OLED 真黑与微弱炭灰底色）
    var canvas: Color { get }
    /// 一级卡片表面
    var surface: Color { get }
    /// 高亮/抬升控件表层
    var surfaceElevated: Color { get }
    /// 描边轮廓色
    var borderSubtle: Color { get }
    /// 主交互强调色
    var accent: Color { get }
    /// 呼吸/刻度辉光色
    var accentGlow: Color { get }
    /// 次级自然声景强调色
    var secondaryAccent: Color { get }
    /// 主文字色
    var textPrimary: Color { get }
    /// 次级文字色
    var textSecondary: Color { get }
    /// 弱刻度/图标提示色
    var textMuted: Color { get }
    /// 完成态绿色
    var success: Color { get }
    /// 警告或长按结束色
    var warning: Color { get }
    /// 标准卡片圆角
    var cardCornerRadius: CGFloat { get }
}

/// 【职责说明】：watchOS 默认「夜幕声屿」主题（玄武岩深空暗室 + 暖琥珀微光，并兼顾 Always-On 低亮度降耗状态）。
/// 【设计模式】：具体主题策略实现（Concrete Watch Theme）。
/// 【设计原则】：遵循单一职责原则(SRP)与里氏替换原则(LSP)。
public struct NocturnalWatchTheme: WatchThemeProtocol {
    public let id: String = "nocturnal_atelier"
    public let canvas = Color(red: 0.04, green: 0.05, blue: 0.07)
    public let surface = Color(red: 0.11, green: 0.13, blue: 0.17)
    public let surfaceElevated = Color(red: 0.17, green: 0.20, blue: 0.26)
    public let borderSubtle = Color.white.opacity(0.11)
    public let accent = Color(red: 0.945, green: 0.690, blue: 0.380)
    public let accentGlow = Color(red: 0.980, green: 0.780, blue: 0.500)
    public let secondaryAccent = Color(red: 0.42, green: 0.77, blue: 0.74)
    public let textPrimary = Color(red: 0.96, green: 0.96, blue: 0.97)
    public let textSecondary = Color(red: 0.73, green: 0.77, blue: 0.84)
    public let textMuted = Color(red: 0.50, green: 0.55, blue: 0.64)
    public let success = Color(red: 0.41, green: 0.82, blue: 0.61)
    public let warning = Color(red: 0.93, green: 0.44, blue: 0.40)
    public let cardCornerRadius: CGFloat = 16

    public init() {}
}

/// 【职责说明】：watchOS 拓展预留主题示例「苔原深林」（证明表端主题系统按开闭原则可动态注册扩展，自动与 iPhone 选中主题映射）。
/// 【设计模式】：具体主题策略实现（Concrete Watch Theme）。
/// 【设计原则】：遵循开闭原则(OCP)。
public struct TundraWatchTheme: WatchThemeProtocol {
    public let id: String = "tundral_moss"
    public let canvas = Color(red: 0.03, green: 0.06, blue: 0.05)
    public let surface = Color(red: 0.08, green: 0.14, blue: 0.12)
    public let surfaceElevated = Color(red: 0.13, green: 0.21, blue: 0.18)
    public let borderSubtle = Color.white.opacity(0.10)
    public let accent = Color(red: 0.47, green: 0.89, blue: 0.67)
    public let accentGlow = Color(red: 0.64, green: 0.95, blue: 0.78)
    public let secondaryAccent = Color(red: 0.52, green: 0.80, blue: 0.92)
    public let textPrimary = Color(red: 0.94, green: 0.98, blue: 0.95)
    public let textSecondary = Color(red: 0.70, green: 0.82, blue: 0.76)
    public let textMuted = Color(red: 0.46, green: 0.60, blue: 0.53)
    public let success = Color(red: 0.47, green: 0.89, blue: 0.67)
    public let warning = Color(red: 0.92, green: 0.52, blue: 0.44)
    public let cardCornerRadius: CGFloat = 16

    public init() {}
}

/// 【职责说明】：watchOS 主题插件注册表，支持运行时安全注册新主题并在找不到匹配 ID 时自动回退到默认主题。
/// 【设计模式】：策略注册表（Registry Pattern）。
/// 【设计原则】：遵循开闭原则(OCP)与依赖倒置原则(DIP)。
public final class WatchThemeRegistry: @unchecked Sendable {
    private var storage: [String: any WatchThemeProtocol]

    /// 【业务意图】：初始化表端主题注册表并载入默认及已注册生态主题。
    /// 【边界条件】：始终保障 `"nocturnal_atelier"` 可用。
    /// 【副作用】：初始化内存映射。
    public init(themes: [any WatchThemeProtocol] = [NocturnalWatchTheme(), TundraWatchTheme()]) {
        var map: [String: any WatchThemeProtocol] = [:]
        for item in themes {
            map[item.id] = item
        }
        if map["nocturnal_atelier"] == nil {
            map["nocturnal_atelier"] = NocturnalWatchTheme()
        }
        self.storage = map
    }

    /// 【业务意图】：根据主题标识解析具体表端视觉主题（浅色主题在 OLED 手表上亦保留深色高对比映射或稳妥回落）。
    /// 【边界条件】：未命中时安全回退默认「夜幕声屿」主题，保证不空指针或破版。
    /// 【副作用】：纯只读查表。
    public func resolve(id: String) -> any WatchThemeProtocol {
        storage[id] ?? NocturnalWatchTheme()
    }
}

/// 【职责说明】：watchOS 响应式主题管理器，自动响应 iPhone 端下发的主题 ID 或用户切换偏好。
/// 【设计模式】：可观察调度状态容器（Observable Theme Manager）。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)。
@MainActor
@Observable
public final class WatchThemeManager {
    private let registry: WatchThemeRegistry
    /// 当前活跃手表主题
    public private(set) var currentTheme: any WatchThemeProtocol

    /// 【业务意图】：构造主题管理器并加载默认夜间声屿视觉体系。
    /// 【边界条件】：默认采用 `NocturnalWatchTheme`。
    /// 【副作用】：初始化当前主题属性。
    public init(registry: WatchThemeRegistry = WatchThemeRegistry(), initialThemeID: String = "nocturnal_atelier") {
        self.registry = registry
        self.currentTheme = registry.resolve(id: initialThemeID)
    }

    /// 【业务意图】：接收并应用新主题标识。
    /// 【边界条件】：未注册 ID 安全回落默认主题。
    /// 【副作用】：刷新观察者 UI。
    public func applyTheme(id: String) {
        let next = registry.resolve(id: id)
        if next.id != currentTheme.id {
            currentTheme = next
        }
    }
}
