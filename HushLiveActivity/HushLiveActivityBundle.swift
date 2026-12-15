import SwiftUI
import WidgetKit

/// 【职责说明】：「HushLiveActivity」扩展总入口，注册实时活动与灵动岛配置。
/// 【设计模式】：扩展入口捆绑器（WidgetBundle）。
/// 【设计原则】：遵循单一职责原则(SRP)。
@main
public struct HushLiveActivityBundle: WidgetBundle {
    /// 【业务意图】：初始化 Live Activity 扩展包。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：无副作用。
    public init() {}

    public var body: some Widget {
        HushSessionLiveActivity()
    }
}
