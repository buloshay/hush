import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// 【职责说明】：抽象桌面应用多主题图标（Alternate AppIcon）动态切换服务契约，便于扩展主题或单元测试隔离。
/// 【设计模式】：服务协议抽象（AppIcon Switching Port）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与里氏替换原则(LSP)。
@MainActor
public protocol AppIconSwitching: AnyObject {
    /// 当前运行环境是否支持动态切换应用图标
    var supportsAlternateIcons: Bool { get }
    /// 当前生效的备选图标资产名称（默认主图标返回 `nil`）
    var currentAlternateIconName: String? { get }

    /// 【业务意图】：请求系统切换为主屏幕对应主题图标；传入 `nil` 恢复默认「夜幕声屿」图标。
    /// 【边界条件】：模拟器或不支持环境下静默降级不抛致命异常。
    /// 【副作用】：可能由系统弹窗反馈桌面图标更新结果。
    func setAlternateIconName(_ iconName: String?) async -> Bool
}

/// 【职责说明】：基于 Apple 原生 `UIApplication.shared.setAlternateIconName` 的多主题桌面图标切换适配器。
/// 【设计模式】：系统适配器（UIKit AppIcon Adapter）+ 优雅降级。
/// 【设计原则】：遵循里氏替换原则(LSP)与单一职责原则(SRP)。
@MainActor
public final class SystemAppIconService: AppIconSwitching {
    public init() {}

    public var supportsAlternateIcons: Bool {
        #if canImport(UIKit)
        UIApplication.shared.supportsAlternateIcons
        #else
        false
        #endif
    }

    public var currentAlternateIconName: String? {
        #if canImport(UIKit)
        UIApplication.shared.alternateIconName
        #else
        nil
        #endif
    }

    public func setAlternateIconName(_ iconName: String?) async -> Bool {
        #if canImport(UIKit)
        guard UIApplication.shared.supportsAlternateIcons else {
            return false
        }
        guard UIApplication.shared.alternateIconName != iconName else {
            return true
        }
        do {
            try await UIApplication.shared.setAlternateIconName(iconName)
            return true
        } catch {
            return false
        }
        #else
        return false
        #endif
    }
}
