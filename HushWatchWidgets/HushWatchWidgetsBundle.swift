import SwiftUI
import WidgetKit

/// 【职责说明】：`HushWatchWidgets` watchOS 表盘复杂功能与小组件扩展总入口。
/// 【设计模式】：WidgetBundle 注册组合器。
/// 【设计原则】：遵循单一职责原则(SRP)与扩展隔离原则。
@main
public struct HushWatchWidgetsBundle: WidgetBundle {
    public init() {}

    public var body: some Widget {
        HushWatchFocusComplicationWidget()
        HushWatchQuickLaunchWidget()
    }
}
