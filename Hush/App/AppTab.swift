import Foundation

/// 【职责说明】：定义应用一级主导航的四大功能分区：声景工作室、探索、专注计时、我的。
/// 【设计模式】：导航路由枚举（Navigation Route Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)，可无损映射为设计系统通用的 `AcousticDockItem`。
public enum AppTab: String, CaseIterable, Identifiable, Sendable {
    /// 声景混音与声源调节工作室
    case studio
    /// 统一内容发现中心：26 套声景、18 篇睡前故事/引导与 9 套疗愈课程
    case explore
    /// 专注计时与睡眠定时舱
    case focus
    /// 个人专注档案与仪器偏好设置
    case profile

    /// 唯一导航标识
    public var id: String { rawValue }

    /// 【业务意图】：提供底部悬浮导航坞显示的中文短标题。
    /// 【边界条件】：覆盖所有导航分支。
    /// 【副作用】：无副作用。
    public var title: String {
        switch self {
        case .studio:
            return "声景工作室"
        case .explore:
            return "探索"
        case .focus:
            return "专注计时"
        case .profile:
            return "我的"
        }
    }

    /// 【业务意图】：提供导航项语义图标符号名。
    /// 【边界条件】：覆盖所有导航分支。
    /// 【副作用】：无副作用。
    public var symbolName: String {
        switch self {
        case .studio:
            return "slider.horizontal.3"
        case .explore:
            return "safari.fill"
        case .focus:
            return "timer"
        case .profile:
            return "person.crop.circle"
        }
    }

    /// 【业务意图】：转换为设计系统可消费的纯数据描述项，防止设计系统反向耦合业务枚举。
    /// 【边界条件】：一对一完整映射。
    /// 【副作用】：纯值构造，无副作用。
    public var dockItem: AcousticDockItem {
        AcousticDockItem(
            id: rawValue,
            title: title,
            symbolName: symbolName,
            accessibilityLabel: "\(title)标签页"
        )
    }
}
