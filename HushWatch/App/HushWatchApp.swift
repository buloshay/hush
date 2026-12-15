import SwiftUI

/// 【职责说明】：Hush · 声屿 watchOS 伴侣/独立应用入口（支持 watchOS 10+ 独立运行）。
/// 【设计模式】：应用声明入口（Composition Root Entry）。
/// 【设计原则】：遵循单一职责原则(SRP)与最小入口装配原则。
@main
public struct HushWatchApp: App {
    @State private var container = WatchAppContainer()

    public init() {}

    public var body: some Scene {
        WindowGroup {
            WatchRootView(container: container)
        }
    }
}
