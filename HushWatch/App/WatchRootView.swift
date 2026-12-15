import SwiftUI

/// 【职责说明】：watchOS 端主导航外壳，提供五大独立功能分栏（声景速播 / 专注计时 / 伴眠定时 / 呼吸教练 / 今日概览）及 Deep Link 直达路由。
/// 【设计模式】：导航容器（Watch Shell Root View）。
/// 【设计原则】：遵循单一职责原则(SRP)与 watchOS 10+ 垂直 TabView 人机指南规范。
public struct WatchRootView: View {
    @Environment(\.scenePhase) private var scenePhase

    private let container: WatchAppContainer

    @State private var selectedRoute: WatchDeepLinkRoute = .soundscapes
    @State private var soundscapeVM: WatchSoundscapeViewModel
    @State private var focusVM: WatchFocusTimerViewModel
    @State private var sleepVM: WatchSleepTimerViewModel
    @State private var breathingVM: WatchBreathingViewModel
    @State private var todayVM: WatchTodayOverviewViewModel

    public init(container: WatchAppContainer) {
        self.container = container
        _soundscapeVM = State(initialValue: container.makeSoundscapeViewModel())
        _focusVM = State(initialValue: container.makeFocusTimerViewModel())
        _sleepVM = State(initialValue: container.makeSleepTimerViewModel())
        _breathingVM = State(initialValue: container.makeBreathingViewModel())
        _todayVM = State(initialValue: container.makeTodayOverviewViewModel())
    }

    public var body: some View {
        let theme = container.themeManager.currentTheme
        let lang = container.languageManager.selectedLanguage

        TabView(selection: $selectedRoute) {
            NavigationStack {
                WatchSoundscapeListView(
                    viewModel: soundscapeVM,
                    connectivity: container.connectivityCoordinator,
                    theme: theme
                )
            }
            .tag(WatchDeepLinkRoute.soundscapes)

            NavigationStack {
                WatchFocusTimerView(
                    viewModel: focusVM,
                    connectivity: container.connectivityCoordinator,
                    theme: theme
                )
            }
            .tag(WatchDeepLinkRoute.focus)

            NavigationStack {
                WatchSleepTimerView(
                    viewModel: sleepVM,
                    theme: theme
                )
            }
            .tag(WatchDeepLinkRoute.sleep)

            NavigationStack {
                WatchBreathingView(
                    viewModel: breathingVM,
                    theme: theme
                )
            }
            .tag(WatchDeepLinkRoute.breathing)

            NavigationStack {
                WatchTodayOverviewView(
                    viewModel: todayVM,
                    connectivity: container.connectivityCoordinator,
                    languageManager: container.languageManager,
                    theme: theme
                )
            }
            .tag(WatchDeepLinkRoute.today)
        }
        .tabViewStyle(.verticalPage)
        .environment(\.hushWatchLanguage, lang)
        .environment(\.locale, container.languageManager.resolvedLocale)
        .preferredColorScheme(.dark)
        .task {
            await container.connectivityCoordinator.activate()
            await container.healthCoordinator.refreshState()
        }
        .onOpenURL { url in
            if let route = WatchDeepLinkRoute.parse(url) {
                selectedRoute = route
            }
        }
        .onChange(of: scenePhase) { _, nextPhase in
            if nextPhase == .active {
                Task {
                    await container.connectivityCoordinator.flushPendingQueueIfReachable()
                }
            }
        }
    }
}
