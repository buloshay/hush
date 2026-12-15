import Foundation

/// 【职责说明】：watchOS 应用端依赖注入组合根（Composition Root），负责实例化主题、双语、音频引擎、Taptic、HealthKit 与 WatchConnectivity 协调中心。
/// 【设计模式】：组合根模式（Composition Root / Factory）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与迪米特法则(LoD)。
@MainActor
public final class WatchAppContainer {
    public let themeRegistry: WatchThemeRegistry
    public let themeManager: WatchThemeManager
    public let languageManager: WatchLanguageManager
    public let haptics: WatchHapticProviding
    public let audioEngine: WatchAudioEngineProtocol
    public let sessionStore: WatchLocalSessionStore
    public let healthKitClient: WatchHealthKitProtocol
    public let healthCoordinator: WatchHealthWriteCoordinator
    public let transport: WatchConnectivityTransportProtocol
    public let pendingCommandQueue: WatchPendingCommandQueue
    public let connectivityCoordinator: WatchConnectivityCoordinator

    /// 【业务意图】：构建 watchOS 完整应用对象图；单测环境通过 `enableHardwareAudio = false` 关闭真机音频节点挂起。
    /// 【边界条件】：默认装载真机音频引擎、Watch HealthKit 适配器与 WatchConnectivity 系统传输层。
    /// 【副作用】：初始化本地存储并恢复离线状态快照。
    public init(
        userDefaults: UserDefaults = .standard,
        enableHardwareAudio: Bool = true
    ) {
        let themeReg = WatchThemeRegistry()
        let themeMgr = WatchThemeManager(registry: themeReg)
        let langMgr = WatchLanguageManager(userDefaults: userDefaults)
        let hapticService = SystemWatchTapticEngine()
        let audio = WatchProceduralAudioEngine(enableHardwareOutput: enableHardwareAudio)
        let complicationStore = WatchComplicationSharedStore(userDefaults: userDefaults)
        let store = WatchLocalSessionStore(userDefaults: userDefaults, complicationStore: complicationStore)
        let hkClient = AppleWatchHealthKitAdapter(userDefaults: userDefaults)
        let hkCoord = WatchHealthWriteCoordinator(client: hkClient, userDefaults: userDefaults)
        let trans = SystemWatchConnectivityTransport()
        let queue = WatchPendingCommandQueue(userDefaults: userDefaults)
        let connCoord = WatchConnectivityCoordinator(
            transport: trans,
            pendingQueue: queue,
            sessionStore: store,
            themeManager: themeMgr,
            languageManager: langMgr
        )

        self.themeRegistry = themeReg
        self.themeManager = themeMgr
        self.languageManager = langMgr
        self.haptics = hapticService
        self.audioEngine = audio
        self.sessionStore = store
        self.healthKitClient = hkClient
        self.healthCoordinator = hkCoord
        self.transport = trans
        self.pendingCommandQueue = queue
        self.connectivityCoordinator = connCoord
    }

    public func makeSoundscapeViewModel() -> WatchSoundscapeViewModel {
        WatchSoundscapeViewModel(
            audioEngine: audioEngine,
            sessionStore: sessionStore,
            connectivity: connectivityCoordinator,
            haptics: haptics,
            languageManager: languageManager
        )
    }

    public func makeFocusTimerViewModel() -> WatchFocusTimerViewModel {
        WatchFocusTimerViewModel(
            audioEngine: audioEngine,
            sessionStore: sessionStore,
            connectivity: connectivityCoordinator,
            healthCoordinator: healthCoordinator,
            haptics: haptics,
            languageManager: languageManager
        )
    }

    public func makeSleepTimerViewModel() -> WatchSleepTimerViewModel {
        WatchSleepTimerViewModel(
            audioEngine: audioEngine,
            sessionStore: sessionStore,
            connectivity: connectivityCoordinator,
            healthCoordinator: healthCoordinator,
            haptics: haptics,
            languageManager: languageManager
        )
    }

    public func makeBreathingViewModel() -> WatchBreathingViewModel {
        WatchBreathingViewModel(
            sessionStore: sessionStore,
            connectivity: connectivityCoordinator,
            healthCoordinator: healthCoordinator,
            haptics: haptics,
            languageManager: languageManager
        )
    }

    public func makeTodayOverviewViewModel() -> WatchTodayOverviewViewModel {
        WatchTodayOverviewViewModel(
            sessionStore: sessionStore,
            connectivity: connectivityCoordinator,
            healthCoordinator: healthCoordinator,
            languageManager: languageManager,
            haptics: haptics
        )
    }
}
