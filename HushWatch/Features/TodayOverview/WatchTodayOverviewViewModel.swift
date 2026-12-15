import Foundation
import Observation

/// 【职责说明】：watchOS 端「今日概览」统计卡片视图模型，汇总当日专注分钟、连胜天火、七日柱图数据与 Apple 健康直写开关状态。
/// 【设计模式】：MVVM 视图模型（ViewModel）。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)。
@MainActor
@Observable
public final class WatchTodayOverviewViewModel {
    private let sessionStore: WatchLocalSessionStore
    private let connectivity: WatchConnectivityCoordinator
    private let healthCoordinator: WatchHealthWriteCoordinator
    private let languageManager: WatchLanguageManager
    private let haptics: WatchHapticProviding

    /// 【业务意图】：构造今日概览视图模型。
    /// 【边界条件】：不直接访问外部磁盘，统归底层存储协调。
    /// 【副作用】：无副作用。
    public init(
        sessionStore: WatchLocalSessionStore,
        connectivity: WatchConnectivityCoordinator,
        healthCoordinator: WatchHealthWriteCoordinator,
        languageManager: WatchLanguageManager,
        haptics: WatchHapticProviding
    ) {
        self.sessionStore = sessionStore
        self.connectivity = connectivity
        self.healthCoordinator = healthCoordinator
        self.languageManager = languageManager
        self.haptics = haptics
    }

    public var stats: WatchTodayStatsSnapshot {
        sessionStore.todayStats
    }

    public var goalProgress: Double {
        guard stats.dailyGoalMinutes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(stats.todayFocusMinutes) / Double(stats.dailyGoalMinutes)))
    }

    public var healthState: WatchHealthAuthState {
        healthCoordinator.authState
    }

    public var isHealthSyncEnabled: Bool {
        healthCoordinator.isSyncEnabled
    }

    public func refreshHealthAndSync() async {
        await healthCoordinator.refreshState()
        await connectivity.sendCommand(.requestFullStateSync, queueIfOffline: false)
    }

    public func authorizeHealth() async {
        haptics.play(.crownDetent)
        _ = await healthCoordinator.authorizeAndEnable()
    }

    public func selectLanguage(_ lang: WatchAppLanguage) {
        haptics.play(.crownDetent)
        languageManager.selectLanguage(lang)
        sessionStore.publishComplicationState(
            activeSoundscapeName: connectivity.phoneSoundscapeName,
            isAudioPlaying: connectivity.isPhonePlaying,
            activeTimerPhase: connectivity.mirroredPhoneSession?.phase ?? .idle,
            activeTimerEndDate: connectivity.mirroredPhoneSession?.targetEndDate,
            preferredLanguageCode: lang.rawValue,
            reloadWidgets: true
        )
    }
}
