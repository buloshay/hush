import SwiftUI

/// 【职责说明】：「Hush · 声屿」iOS / iPadOS / macOS (Catalyst) 原生应用总入口，装配主窗口与多工作区场景（单音频引擎共享、多窗口 UI 状态彻底隔离），并挂载 8 栏系统菜单栏。
/// 【设计模式】：应用入口组装器（Multi-Scene Application Entry Point）。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)，保持 iPhone 端单窗口零回退体验。
@main
public struct HushApp: App {
    @UIApplicationDelegateAdaptor(HushOrientationAppDelegate.self) private var orientationDelegate
    @State private var container: AppContainer

    /// 【业务意图】：初始化应用入口结构体；当检测到 UI 自动化测试启动参数时，自动挂载纯内存存储与隔离偏好域。
    /// 【边界条件】：常规生产冷启动保持标准磁盘持久化与完整系统集成。
    /// 【副作用】：惰性装配全局共享 `AppContainer`。
    public init() {
        let launchConfig = HushLaunchConfiguration.current
        _container = State(initialValue: AppContainer(
            inMemory: launchConfig.isUITestMode,
            preferencesSuiteName: launchConfig.ephemeralPreferencesSuiteName
        ))
    }

    public var body: some Scene {
        WindowGroup(id: HushWindowSceneID.main) {
            AppRootView(container: container)
                .preferredColorScheme(container.themeManager.currentTheme.preferredColorScheme)
        }
        .defaultSize(width: 1180, height: 780)
        .commands {
            HushAppCommands(
                dispatcher: container.commandDispatcher,
                menuState: container.menuContextState
            )
        }

        WindowGroup(id: HushWindowSceneID.workspace, for: HushWindowLaunchPayload.self) { $payload in
            AppRootView(container: container, launchPayload: payload)
                .preferredColorScheme(container.themeManager.currentTheme.preferredColorScheme)
        }
        .defaultSize(width: 1120, height: 740)
    }
}
