import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 【职责说明】：描述当前应用窗口可用宽度的响应式分级档位，统一覆盖 iPhone 竖屏、iPad Slide Over、1/3-1/2-2/3 Split View、全屏横竖屏及台前调度（Stage Manager）。
/// 【设计模式】：响应式断点分级值对象（Window Width Breakpoint Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与去硬编码设备型号原则（基于窗口尺寸而非机型名称判定布局）。
public enum HushWindowWidthTier: String, Codable, Equatable, Sendable {
    /// 紧凑窄窗（< 520pt）：涵盖全部 iPhone 竖屏、iPad Slide Over 浮窗及 1/3 窄分屏
    case compact
    /// 中等宽度（520pt ..< 840pt）：涵盖 iPad 1/2 分屏、台前调度中窗口与部分竖屏窗口
    case medium
    /// 宽展双栏（840pt ..< 1120pt）：涵盖 iPad 全屏竖屏与 2/3 宽分屏
    case expanded
    /// 超宽全景（>= 1120pt）：涵盖 iPad 11"/12.9"/13" 横屏全屏及大型台前调度窗口
    case wide
}

/// 【职责说明】：定义当前窗口形态下的一级导航外壳结构（紧凑悬浮声学坞 vs iPad 三栏侧边导航架构）。
/// 【设计模式】：导航外壳策略枚举（Navigation Shell Mode）。
/// 【设计原则】：遵循开闭原则(OCP)与渐进降级原则（iPad 窄分屏时平滑退回紧凑悬浮坞而不挤碎内容）。
public enum HushNavigationChrome: String, Codable, Equatable, Sendable {
    /// iPhone 经典或 iPad 窄分屏（Slide Over）下的底部悬浮声学导航坞
    case floatingDock
    /// iPad 宽窗下的三栏 `NavigationSplitView` + 侧边栏架构
    case splitSidebar
}

/// 【职责说明】：聚合驱动全应用自适应多栏网格、图表尺度、拆分导航与底部安全留白的不可变布局度量值对象。
/// 【设计模式】：环境上下文布局度量 DTO（Adaptive Layout Metrics）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)，子视图只需消费抽象栏数而无需重复判断设备或分辨率。
public struct HushLayoutMetrics: Equatable, Sendable {
    /// 窗口实测宽度（pt）
    public let containerWidth: CGFloat
    /// 窗口实测高度（pt）
    public let containerHeight: CGFloat
    /// 宽度断点档位
    public let widthTier: HushWindowWidthTier
    /// 一级导航外壳形态
    public let navigationChrome: HushNavigationChrome
    /// 是否处于横向宽高于高形态
    public let isLandscape: Bool
    /// 是否运行于 iPad 设备形态
    public let isPadIdiom: Bool
    /// 混音台声层卡片网格列数（1 / 2 / 3）
    public let mixerGridColumns: Int
    /// 声景库卡片网格列数（1 / 2 / 3）
    public let libraryGridColumns: Int
    /// 成就徽章收藏网格列数（2 / 3 / 4）
    public let achievementGridColumns: Int
    /// 主题中心预览卡片列数（1 / 2）
    public let themeCardColumns: Int
    /// 统计概览 KPI 卡片列数（2 / 4）
    public let overviewMetricColumns: Int
    /// 专注计时与呼吸工作室是否开启左右双栏并排模式
    public let usesTwoColumnFocusLayout: Bool
    /// 统计中心是否开启趋势与洞察并排双栏驾驶舱模式
    public let usesTwoColumnDashboard: Bool
    /// 声音设计工作室是否开启左选源右调参双栏模式
    public let usesTwoColumnSoundDesign: Bool
    /// 全局设置是否开启左导览右明细双栏模式
    public let usesTwoColumnSettings: Bool
    /// 专注趋势自绘图表画布高度
    public let trendChartHeight: CGFloat

    /// 是否应显示底部悬浮 Dock 预留留白
    public var usesFloatingDockClearance: Bool {
        navigationChrome == .floatingDock
    }

    /// 【业务意图】：结合当前布局外壳计算页面底部的安全留白高度，避免 iPad 三栏架构下出现无意义的 96pt 底部黑边。
    /// 【边界条件】：Dock 模式下严格保留主题 `dockClearanceHeight + lg`；三栏模式仅保留常规 `xl`。
    /// 【副作用】：纯值计算，无副作用。
    public func bottomClearance(theme: HushTheme) -> CGFloat {
        usesFloatingDockClearance
            ? (theme.spacing.dockClearanceHeight + theme.spacing.lg)
            : theme.spacing.xl
    }

    /// 【业务意图】：返回适用于不同 iPad 窗口宽度下的推荐 `NavigationSplitViewVisibility` 初始建议。
    /// 【边界条件】：超宽全景（>= 1020pt）三栏全开；普通分屏保留双栏避免主内容过窄。
    /// 【副作用】：纯只读映射。
    public var prefersAllSplitColumns: Bool {
        containerWidth >= 1020
    }

    /// iPhone 竖屏零回退基准默认布局度量
    public static let compactPhone = HushLayoutMetrics(
        containerWidth: 390,
        containerHeight: 844,
        widthTier: .compact,
        navigationChrome: .floatingDock,
        isLandscape: false,
        isPadIdiom: false,
        mixerGridColumns: 1,
        libraryGridColumns: 1,
        achievementGridColumns: 2,
        themeCardColumns: 1,
        overviewMetricColumns: 2,
        usesTwoColumnFocusLayout: false,
        usesTwoColumnDashboard: false,
        usesTwoColumnSoundDesign: false,
        usesTwoColumnSettings: false,
        trendChartHeight: 168
    )

    /// 【业务意图】：构造完整自适应布局度量。
    /// 【边界条件】：所有栏数自动钳位至少 1 列。
    /// 【副作用】：纯值构造。
    public init(
        containerWidth: CGFloat,
        containerHeight: CGFloat,
        widthTier: HushWindowWidthTier,
        navigationChrome: HushNavigationChrome,
        isLandscape: Bool,
        isPadIdiom: Bool,
        mixerGridColumns: Int,
        libraryGridColumns: Int,
        achievementGridColumns: Int,
        themeCardColumns: Int,
        overviewMetricColumns: Int,
        usesTwoColumnFocusLayout: Bool,
        usesTwoColumnDashboard: Bool,
        usesTwoColumnSoundDesign: Bool,
        usesTwoColumnSettings: Bool,
        trendChartHeight: CGFloat
    ) {
        self.containerWidth = max(1, containerWidth)
        self.containerHeight = max(1, containerHeight)
        self.widthTier = widthTier
        self.navigationChrome = navigationChrome
        self.isLandscape = isLandscape
        self.isPadIdiom = isPadIdiom
        self.mixerGridColumns = max(1, mixerGridColumns)
        self.libraryGridColumns = max(1, libraryGridColumns)
        self.achievementGridColumns = max(2, achievementGridColumns)
        self.themeCardColumns = max(1, themeCardColumns)
        self.overviewMetricColumns = max(2, overviewMetricColumns)
        self.usesTwoColumnFocusLayout = usesTwoColumnFocusLayout
        self.usesTwoColumnDashboard = usesTwoColumnDashboard
        self.usesTwoColumnSoundDesign = usesTwoColumnSoundDesign
        self.usesTwoColumnSettings = usesTwoColumnSettings
        self.trendChartHeight = max(140, trendChartHeight)
    }
}

/// 【职责说明】：无状态响应式布局策略决策引擎，将任意窗口尺寸与 `UserInterfaceSizeClass` 确定性映射为多端布局参数。
/// 【设计模式】：纯函数策略解析器（Stateless Adaptive Policy Resolver）。
/// 【设计原则】：遵循单一职责原则(SRP)与 100% 单元测试可控原则。
public enum HushAdaptiveLayoutPolicy: Sendable {
    /// 【业务意图】：依据实时容器尺寸、水平/垂直 SizeClass 与设备形态，推导当前帧的最优布局结构。
    /// 【边界条件】：
    /// - 极窄窗口（iPhone / iPad Slide Over 320pt / 1/3 Split View）严格回落单列及底部悬浮 Dock；
    /// - iPad 1/2 Split View（~540pt+）与全屏分阶段切换至 2/3/4 列网格及双栏控制；
    /// - 仅当 `horizontalSizeClass == .regular && width >= 680` 时启用三栏 `NavigationSplitView`。
    /// 【副作用】：纯函数计算，无任何 UI 或状态副作用。
    public static func resolve(
        containerSize: CGSize,
        horizontalSizeClass: UserInterfaceSizeClass?,
        verticalSizeClass: UserInterfaceSizeClass?,
        isPadIdiom: Bool
    ) -> HushLayoutMetrics {
        let width = max(1, containerSize.width)
        let height = max(1, containerSize.height)
        let isLandscape = width > height
        let isRegularHorizontal = horizontalSizeClass == .regular

        let tier: HushWindowWidthTier
        if width < 520 {
            tier = .compact
        } else if width < 840 {
            tier = .medium
        } else if width < 1120 {
            tier = .expanded
        } else {
            tier = .wide
        }

        let chrome: HushNavigationChrome = (isRegularHorizontal && width >= 680)
            ? .splitSidebar
            : .floatingDock

        let mixerColumns: Int
        if width >= 1060 || (isLandscape && width >= 940) {
            mixerColumns = 3
        } else if width >= 540 {
            mixerColumns = 2
        } else {
            mixerColumns = 1
        }

        let libraryColumns: Int
        if width >= 1060 {
            libraryColumns = 3
        } else if width >= 540 {
            libraryColumns = 2
        } else {
            libraryColumns = 1
        }

        let achievementColumns: Int
        if width >= 1040 {
            achievementColumns = 4
        } else if width >= 540 {
            achievementColumns = 3
        } else {
            achievementColumns = 2
        }

        let themeColumns: Int = width >= 660 ? 2 : 1
        let overviewColumns: Int = width >= 780 ? 4 : 2

        let twoColFocus = width >= 740
        let twoColDashboard = width >= 800
        let twoColSoundDesign = width >= 740
        let twoColSettings = width >= 760
        let chartHeight: CGFloat = width >= 740 ? 228 : 168

        return HushLayoutMetrics(
            containerWidth: width,
            containerHeight: height,
            widthTier: tier,
            navigationChrome: chrome,
            isLandscape: isLandscape,
            isPadIdiom: isPadIdiom,
            mixerGridColumns: mixerColumns,
            libraryGridColumns: libraryColumns,
            achievementGridColumns: achievementColumns,
            themeCardColumns: themeColumns,
            overviewMetricColumns: overviewColumns,
            usesTwoColumnFocusLayout: twoColFocus,
            usesTwoColumnDashboard: twoColDashboard,
            usesTwoColumnSoundDesign: twoColSoundDesign,
            usesTwoColumnSettings: twoColSettings,
            trendChartHeight: chartHeight
        )
    }
}

private struct HushLayoutMetricsEnvironmentKey: EnvironmentKey {
    static let defaultValue: HushLayoutMetrics = .compactPhone
}

public extension EnvironmentValues {
    /// 【业务意图】：读取或注入当前声学工作区的自适应布局度量。
    /// 【边界条件】：默认回退 `.compactPhone` 确保 iPhone 与单元测试零侵入兼容。
    /// 【副作用】：遵循 SwiftUI Environment 传播机制。
    var hushLayoutMetrics: HushLayoutMetrics {
        get { self[HushLayoutMetricsEnvironmentKey.self] }
        set { self[HushLayoutMetricsEnvironmentKey.self] = newValue }
    }
}

/// 【职责说明】：挂载于根容器的尺寸观测装饰器，在旋转、Split View 拖拽分屏及 Stage Manager 缩放时实时重算并下发 `HushLayoutMetrics`。
/// 【设计模式】：装饰器模式（ViewModifier Observer）。
/// 【设计原则】：遵循单一职责原则(SRP)。
private struct HushAdaptiveLayoutMeasurerModifier: ViewModifier {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    func body(content: Content) -> some View {
        GeometryReader { proxy in
            let isPad: Bool = {
                #if canImport(UIKit)
                let idiom = UIDevice.current.userInterfaceIdiom
                return idiom == .pad || idiom == .mac
                #else
                return false
                #endif
            }()
            let resolved = HushAdaptiveLayoutPolicy.resolve(
                containerSize: proxy.size,
                horizontalSizeClass: horizontalSizeClass,
                verticalSizeClass: verticalSizeClass,
                isPadIdiom: isPad
            )

            content
                .frame(width: proxy.size.width, height: proxy.size.height)
                .environment(\.hushLayoutMetrics, resolved)
        }
    }
}

public extension View {
    /// 【业务意图】：测量当前窗口容器实尺寸并将动态 `HushLayoutMetrics` 注入全部子视图树。
    /// 【边界条件】：占满宿主父空间以准确获取 Split View / Slide Over / Stage Manager 实际尺寸。
    /// 【副作用】：向下游环境广播最新布局度量。
    func measureHushAdaptiveLayout() -> some View {
        modifier(HushAdaptiveLayoutMeasurerModifier())
    }
}
