import UIKit

/// 【职责说明】：根据当前运行设备的界面形态（iPhone / iPad）纯函数式判定支持的屏幕旋转方向与多任务分屏许可策略。
/// 【设计模式】：策略模式（Device Orientation Policy）。
/// 【设计原则】：遵循单一职责原则(SRP)与纯函数无副作用可测试原则，保证 iPhone 维持竖屏优先而 iPad 全方向开放。
public enum DeviceOrientationPolicy: Sendable {
    /// 【业务意图】：计算指定设备类型下应当允许的屏幕方向掩码。
    /// 【边界条件】：iPad 与 Mac Catalyst 允许含倒置在内的全四向旋转与桌面缩放；iPhone 维持纯竖屏体验不回退。
    /// 【副作用】：纯值计算，无副作用。
    public static func supportedOrientations(for idiom: UIUserInterfaceIdiom) -> UIInterfaceOrientationMask {
        switch idiom {
        case .pad, .mac:
            return .all
        default:
            return .portrait
        }
    }

    /// 【业务意图】：判定设备是否处于开放全方向多窗口分屏模式（Split View / Slide Over / Stage Manager）。
    /// 【边界条件】：仅针对 iPad 形态返回 `true`。
    /// 【副作用】：纯只读判定，无副作用。
    public static func allowsMultitasking(isPadIdiom: Bool) -> Bool {
        isPadIdiom
    }
}

/// 【职责说明】：接入 SwiftUI App 生命周期的 `UIApplicationDelegate` 适配器，在运行时动态下发差异化的 iPhone / iPad 旋转方向掩码。
/// 【设计模式】：系统委托适配器（UIApplicationDelegate Adapter）。
/// 【设计原则】：遵循单一职责原则(SRP)与里氏替换原则(LSP)。
@MainActor
public final class HushOrientationAppDelegate: NSObject, UIApplicationDelegate {
    /// 【业务意图】：向 UIKit 窗口系统回报当前窗口对应的合法旋转方向掩码。
    /// 【边界条件】：优先读取关联 `window?.traitCollection.userInterfaceIdiom`，兜底读取 `UIDevice.current.userInterfaceIdiom`。
    /// 【副作用】：无状态副作用，纯系统方向查询回调。
    public func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        let idiom = window?.traitCollection.userInterfaceIdiom ?? UIDevice.current.userInterfaceIdiom
        return DeviceOrientationPolicy.supportedOrientations(for: idiom)
    }
}
