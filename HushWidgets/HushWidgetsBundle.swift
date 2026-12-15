import SwiftUI
import WidgetKit

/// 【职责说明】：「HushWidgets」扩展总入口，集中注册声景快捷、专注统计、锁屏专注仪、呼吸快捷与声景随机五款跨主题双语组件。
/// 【设计模式】：扩展入口捆绑器（WidgetBundle）。
/// 【设计原则】：遵循单一职责原则(SRP)。
@main
public struct HushWidgetsBundle: WidgetBundle {
    /// 【业务意图】：初始化 WidgetBundle。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：无副作用。
    public init() {}

    public var body: some Widget {
        SoundscapeQuickWidget()
        FocusStatsWidget()
        HushLockScreenWidget()
        BreathingQuickWidget()
        RandomSoundscapeWidget()
    }
}
