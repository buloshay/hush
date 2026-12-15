import Foundation
import SwiftData

/// 【职责说明】：全局依赖注入组合根（Composition Root），负责实例化核心基础设施、仓储、音频引擎与设计工厂。
/// 【设计模式】：组合根 / 抽象工厂组装器（Composition Root & Factory）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与迪米特法则(LoD)，通过工厂方法向视图层提供直接协作者，避免外部链式穿透内部对象。
@MainActor
public final class AppContainer {
    /// SwiftData 模型容器（支持生产磁盘与测试内存模式）
    public let modelContainer: ModelContainer
    /// 标识当前容器是否因磁盘异常而降级为内存模式
    public let isRunningInMemoryFallback: Bool

    /// 声景持久化仓储
    public let soundscapeRepository: SoundscapeRepository
    /// 声景库领域服务（管理内置预设注入与用户声景 CRUD）
    public let soundscapeLibraryService: SoundscapeLibraryManaging
    /// 专注会话持久化仓储
    public let focusSessionRepository: FocusSessionRepository
    /// 应用偏好设置仓储
    public let preferencesRepository: PreferencesRepository
    /// 跨模块异步领域事件总线
    public let eventBus: DomainEventBusProtocol
    /// 跨机型触觉反馈服务
    public let sensoryFeedback: SensoryFeedbackProviding
    /// 程序化声源合成策略注册表
    public let synthesizerRegistry: SoundSynthesizerRegistry
    /// 音频会话管理器
    public let audioSessionManager: AudioSessionManaging
    /// 真实程序化声景音频引擎
    public let audioEngine: AudioEngineControlling
    /// 主题注册表（遵循开闭原则支持动态插拔扩展主题工厂）
    public let themeRegistry: HushThemeRegistry
    /// 桌面图标动态切换适配器
    public let appIconService: AppIconSwitching
    /// 全局响应式多主题调度总控
    public let themeManager: HushThemeManager
    /// 全局键盘快捷键与菜单命令分发中介者
    public let commandDispatcher: HushCommandDispatcher
    /// 自定义视觉设计系统抽象工厂（代理当前生效主题工厂以兼容既有一级调用）
    public var designFactory: HushDesignFactoryProtocol {
        themeManager.currentFactory
    }
    /// App Groups 共享存储实例
    public let sharedStore: SharedDataStoring
    /// 实时活动与灵动岛生命周期控制器
    public let liveActivityManager: LiveActivityManaging
    /// 跨进程桌面小组件快照同步器
    public let widgetSnapshotSynchronizer: WidgetSnapshotSynchronizer
    /// 跨模块共享的独立睡眠定时器控制器
    public let sleepTimerController: SleepTimerController
    /// 用户自定义声音持久化仓储
    public let customSoundRepository: CustomSoundRepository
    /// 离线混音音频导出引擎
    public let mixExporter: MixExporting
    /// 多日疗愈计划进度持久化仓储
    public let programProgressRepository: HealingProgramProgressRepository
    /// 成就解锁档案持久化仓储
    public let achievementRepository: AchievementRepository
    /// 多日疗愈计划领域服务
    public let healingProgramProgressService: HealingProgramProgressService
    /// 本地通知调度适配器
    public let notificationScheduler: NotificationCenterScheduling
    /// 智能本地通知排程协调器
    public let smartNotificationCoordinator: SmartNotificationCoordinator
    /// 全局成就判定与庆祝协调器
    public let achievementCoordinator: AchievementCoordinator
    /// 双语国际化实时语言调度器
    public let languageManager: HushLanguageManager
    /// StoreKit 2 客户端适配器
    public let storeKitClient: StoreKitClientProtocol
    /// 创作者内购权益与离线缓存状态机
    public let entitlementManager: StoreEntitlementManager
    /// Apple HealthKit 客户端适配器
    public let healthKitClient: HealthKitClientProtocol
    /// Apple 健康正念与入眠同步协调器
    public let healthSyncCoordinator: HealthSyncCoordinator
    /// Apple Watch WatchConnectivity 双端同步与遥控协调器
    public let watchConnectivityCoordinator: PhoneWatchConnectivityCoordinator
    /// iCloud Drive 自动全量备份存储端口
    public let cloudBackupStore: HushCloudBackupStoring
    /// 全量数据备份/校验和/冲突恢复/云备份服务
    public let backupService: HushBackupService
    /// iPad / Mac 多窗口实时状态注册表（单引擎共享、多窗口 UI 隔离架构）
    public let windowRegistry: HushWindowSessionRegistry
    /// macOS 菜单条实时上下文状态模型（驱动 8 栏菜单的动态启停/勾选及三级联子菜单）
    public let menuContextState: HushMenuContextState
    /// 外接键盘媒体键与系统控制中心 Now Playing 控制器
    public let mediaRemoteController: HushMediaRemoteController
    /// 数据驱动双语内容包注册中心（声景 / 故事 / 放松引导 / 疗愈课程 / 呼吸 / 成就）
    public let contentPackRegistry: HushContentPackRegistry
    /// 睡前故事与放松脚本收藏与完成进度仓储
    public let storyFavoritesStore: StoryFavoritesStoring
    /// 节拍器跟练声学起音检测器（按需使用麦克风，拒绝权限优雅降级按键模式）
    public let rhythmOnsetDetector: RhythmOnsetDetecting
    /// 每日混音电台收听历史与收藏电台仓储
    public let radioHistoryStore: RadioHistoryStoring
    /// 声景共创市场本地收藏、已导入及署名别名仓储
    public let marketFavoritesStore: SoundscapeMarketFavoritesStoring
    /// 四季内容包本地播放足迹仓储
    public let seasonalHistoryStore: SeasonalHistoryStoring

    /// 【业务意图】：构建完整的依赖注入对象图；若磁盘存储意外初始化失败，自动降级为内存容器保障 App 正常启动。
    /// 【边界条件】：`inMemory` 为 `true` 时强制使用纯内存存储（专供单元测试、UI 测试与预览）；可选 `preferencesSuiteName` 用于完全隔离 `UserDefaults`。
    /// 【副作用】：初始化本地 SwiftData 存储、CoreHaptics 服务及隔离或持久偏好仓储。
    public init(inMemory: Bool = false, preferencesSuiteName: String? = nil) {
        let resolvedContainer: ModelContainer
        let didFallback: Bool

        do {
            resolvedContainer = try HushModelContainerFactory.makeContainer(inMemory: inMemory)
            didFallback = false
        } catch {
            // 磁盘损坏或权限异常时优雅降级为内存容器，避免冷启动崩溃影响可用性与审核通过率
            if let fallback = try? HushModelContainerFactory.makeContainer(inMemory: true) {
                resolvedContainer = fallback
                didFallback = true
            } else {
                preconditionFailure("SwiftData 内存兜底容器创建失败: \(error.localizedDescription)")
            }
        }

        self.modelContainer = resolvedContainer
        self.isRunningInMemoryFallback = didFallback

        let soundscapeRepo = SwiftDataSoundscapeRepository(modelContainer: resolvedContainer)
        let libraryService = DefaultSoundscapeLibraryService(repository: soundscapeRepo)
        let sessionRepo = SwiftDataFocusSessionRepository(modelContainer: resolvedContainer)
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: preferencesSuiteName)
        let scopedDefaults = preferencesSuiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
        let bus = AsyncDomainEventBus()
        let haptics = CoreHapticsFeedbackService(preferencesRepository: prefsRepo)
        let registry = SoundSynthesizerRegistry()
        let sessionManager = DefaultAudioSessionManager()
        let engine = ProceduralAudioEngine(
            sessionManager: sessionManager,
            registry: registry
        )
        let langMgr = HushLanguageManager(
            preferencesRepository: prefsRepo,
            eventPublisher: bus,
            sensoryFeedback: haptics
        )
        let skClient = StoreKit2ClientAdapter()
        let entMgr = StoreEntitlementManager(
            client: skClient,
            userDefaults: scopedDefaults,
            sensoryFeedback: haptics,
            eventPublisher: bus
        )
        let hkClient = AppleHealthKitAdapter()
        let hkCoord = HealthSyncCoordinator(
            client: hkClient,
            sessionRepository: sessionRepo,
            preferencesRepository: prefsRepo,
            eventSubscribing: bus,
            sensoryFeedback: haptics
        )
        let watchCoord = PhoneWatchConnectivityCoordinator(
            soundscapeRepository: soundscapeRepo,
            sessionRepository: sessionRepo,
            preferencesRepository: prefsRepo,
            audioEngine: engine,
            eventBus: bus,
            entitlementProvider: entMgr
        )

        let themeReg = HushThemeRegistry()
        let iconService = SystemAppIconService()
        let themeMgr = HushThemeManager(
            registry: themeReg,
            preferencesRepository: prefsRepo,
            eventPublisher: bus,
            sensoryFeedback: haptics,
            appIconService: iconService,
            entitlementProvider: entMgr
        )
        let cmdDispatcher = HushCommandDispatcher()
        let sharedStore = AppGroupSharedStore.shared
        let liveActivityMgr = SystemLiveActivityManager()
        let snapshotSync = WidgetSnapshotSynchronizer(
            soundscapeRepository: soundscapeRepo,
            sessionRepository: sessionRepo,
            preferencesRepository: prefsRepo,
            audioEngine: engine,
            sharedStore: sharedStore,
            eventSubscribing: bus
        )
        let sleepController = SleepTimerController(
            audioEngine: engine,
            sessionRepository: sessionRepo,
            preferencesRepository: prefsRepo,
            sensoryFeedback: haptics,
            eventPublisher: bus,
            liveActivityManager: liveActivityMgr
        )
        let customSoundRepo = SwiftDataCustomSoundRepository(modelContainer: resolvedContainer)
        let exporter = OfflineMixExporter(registry: registry)
        let programRepo = SwiftDataProgramProgressRepository(modelContainer: resolvedContainer)
        let achieveRepo = SwiftDataAchievementRepository(modelContainer: resolvedContainer)
        let packRegistry = HushContentPackRegistry.shared
        let storiesSuite = preferencesSuiteName.map { "\($0).stories" } ?? (inMemory ? "com.hush.tests.stories.\(UUID().uuidString)" : nil)
        let storiesStore = UserDefaultsStoryFavoritesStore(suiteName: storiesSuite)
        let onsetDet = AVAudioEngineMicrophoneOnsetDetector()
        let radioSuite = preferencesSuiteName.map { "\($0).radio" } ?? (inMemory ? "com.hush.tests.radio.\(UUID().uuidString)" : nil)
        let radioStore = UserDefaultsRadioHistoryStore(suiteName: radioSuite)
        let marketSuite = preferencesSuiteName.map { "\($0).market" } ?? (inMemory ? "com.hush.tests.market.\(UUID().uuidString)" : nil)
        let marketStore = UserDefaultsSoundscapeMarketFavoritesStore(suiteName: marketSuite)
        let seasonalSuite = preferencesSuiteName.map { "\($0).seasonal" } ?? (inMemory ? "com.hush.tests.seasonal.\(UUID().uuidString)" : nil)
        let seasonalStore = UserDefaultsSeasonalHistoryStore(suiteName: seasonalSuite)
        let programService = HealingProgramProgressService(
            repository: programRepo,
            eventPublisher: bus
        )
        let notifAdapter = UserNotificationCenterAdapter()
        let notifCoord = SmartNotificationCoordinator(
            scheduler: notifAdapter,
            preferencesRepository: prefsRepo,
            sessionRepository: sessionRepo,
            programProgressRepository: programRepo
        )
        let achieveCoord = AchievementCoordinator(
            achievementRepository: achieveRepo,
            sessionRepository: sessionRepo,
            soundscapeRepository: soundscapeRepo,
            customSoundRepository: customSoundRepo,
            programProgressRepository: programRepo,
            storyFavoritesStore: storiesStore,
            sensoryFeedback: haptics,
            eventSubscribing: bus
        )
        let iCloudStore = AppleICloudDriveBackupStore()
        let backupSvc = HushBackupService(
            soundscapeRepository: soundscapeRepo,
            sessionRepository: sessionRepo,
            customSoundRepository: customSoundRepo,
            programProgressRepository: programRepo,
            achievementRepository: achieveRepo,
            preferencesRepository: prefsRepo,
            entitlementProvider: entMgr,
            cloudStore: iCloudStore,
            eventPublisher: bus
        )
        let winRegistry = HushWindowSessionRegistry()
        let menuCtx = HushMenuContextState()
        let mediaCtrl = HushMediaRemoteController(dispatcher: cmdDispatcher)

        self.soundscapeRepository = soundscapeRepo
        self.soundscapeLibraryService = libraryService
        self.focusSessionRepository = sessionRepo
        self.preferencesRepository = prefsRepo
        self.eventBus = bus
        self.sensoryFeedback = haptics
        self.synthesizerRegistry = registry
        self.audioSessionManager = sessionManager
        self.audioEngine = engine
        self.themeRegistry = themeReg
        self.appIconService = iconService
        self.themeManager = themeMgr
        self.commandDispatcher = cmdDispatcher
        self.sharedStore = sharedStore
        self.liveActivityManager = liveActivityMgr
        self.widgetSnapshotSynchronizer = snapshotSync
        self.sleepTimerController = sleepController
        self.customSoundRepository = customSoundRepo
        self.mixExporter = exporter
        self.programProgressRepository = programRepo
        self.achievementRepository = achieveRepo
        self.healingProgramProgressService = programService
        self.notificationScheduler = notifAdapter
        self.smartNotificationCoordinator = notifCoord
        self.achievementCoordinator = achieveCoord
        self.languageManager = langMgr
        self.storeKitClient = skClient
        self.entitlementManager = entMgr
        self.healthKitClient = hkClient
        self.healthSyncCoordinator = hkCoord
        self.watchConnectivityCoordinator = watchCoord
        self.cloudBackupStore = iCloudStore
        self.backupService = backupSvc
        self.windowRegistry = winRegistry
        self.menuContextState = menuCtx
        self.mediaRemoteController = mediaCtrl
        self.contentPackRegistry = packRegistry
        self.storyFavoritesStore = storiesStore
        self.rhythmOnsetDetector = onsetDet
        self.radioHistoryStore = radioStore
        self.marketFavoritesStore = marketStore
        self.seasonalHistoryStore = seasonalStore
    }

    /// 【业务意图】：构建「声景工作室」视图模型，仅暴露其直接需要的协议依赖。
    /// 【边界条件】：必须在主线程（`@MainActor`）调用。
    /// 【副作用】：创建新的视图模型实例。
    public func makeStudioViewModel() -> SoundscapeStudioViewModel {
        SoundscapeStudioViewModel(
            libraryService: soundscapeLibraryService,
            preferencesRepository: preferencesRepository,
            audioEngine: audioEngine,
            synthesizerRegistry: synthesizerRegistry,
            sensoryFeedback: sensoryFeedback,
            eventPublisher: eventBus,
            sleepTimer: sleepTimerController,
            customSoundRepository: customSoundRepository,
            mixExporter: mixExporter,
            sessionRepository: focusSessionRepository,
            entitlementManager: entitlementManager
        )
    }

    /// 【业务意图】：构建「专注计时」视图模型，装配完整专注状态机、声景库联动、睡眠控制、呼吸引导及疗愈计划入口。
    /// 【边界条件】：必须在主线程调用。
    /// 【副作用】：创建新的视图模型实例。
    public func makeFocusTimerViewModel() -> FocusTimerViewModel {
        FocusTimerViewModel(
            sessionRepository: focusSessionRepository,
            soundscapeLibrary: soundscapeLibraryService,
            preferencesRepository: preferencesRepository,
            audioEngine: audioEngine,
            sleepTimer: sleepTimerController,
            sensoryFeedback: sensoryFeedback,
            eventBus: eventBus,
            liveActivityManager: liveActivityManager,
            healingProgramService: healingProgramProgressService,
            storiesBuilder: { [weak self] in
                self?.makeBedtimeStoriesViewModel()
            }
        )
    }

    /// 【业务意图】：构建指定睡前故事或放松引导脚本的沉浸夜读阅读器视图模型。
    /// 【边界条件】：必须在主线程调用，自动注入当前应用首选语言、音频引擎、睡眠定时器与会话仓储。
    /// 【副作用】：创建新阅读器视图模型实例。
    public func makeStoryReaderViewModel(story: BedtimeStoryItem) -> StoryReaderViewModel {
        StoryReaderViewModel(
            story: story,
            contentRegistry: contentPackRegistry,
            audioEngine: audioEngine,
            sleepTimer: sleepTimerController,
            sessionRepository: focusSessionRepository,
            favoritesStore: storyFavoritesStore,
            sensoryFeedback: sensoryFeedback,
            eventPublisher: eventBus,
            language: languageManager.selectedLanguage
        )
    }

    /// 【业务意图】：构建「睡前故事与放松引导」图书馆视图模型。
    /// 【边界条件】：必须在主线程调用。
    /// 【副作用】：创建新视图模型实例。
    public func makeBedtimeStoriesViewModel() -> BedtimeStoriesViewModel {
        BedtimeStoriesViewModel(
            contentRegistry: contentPackRegistry,
            favoritesStore: storyFavoritesStore,
            sensoryFeedback: sensoryFeedback,
            makeReaderViewModel: { [weak self] story in
                guard let self else {
                    fatalError("AppContainer 已释放")
                }
                return self.makeStoryReaderViewModel(story: story)
            }
        )
    }

    /// 【业务意图】：构建「探索」统一内容发现中心视图模型，联动工作室播控与计时器课程启动。
    /// 【边界条件】：必须在主线程调用。
    /// 【副作用】：创建新视图模型实例。
    public func makeExploreViewModel(
        studioViewModel: SoundscapeStudioViewModel,
        focusTimerViewModel: FocusTimerViewModel,
        makeMetronomeViewModel: (() -> MetronomeViewModel)? = nil,
        onRequestSplitMetronome: (() -> Void)? = nil,
        makeDailyRadioViewModel: (() -> DailyRadioViewModel)? = nil,
        onRequestSplitRadio: (() -> Void)? = nil,
        makeSoundBathViewModel: (() -> SoundBathViewModel)? = nil,
        onRequestSplitSoundBath: (() -> Void)? = nil,
        makeSoundscapeMarketViewModel: (() -> SoundscapeMarketViewModel)? = nil,
        onRequestSplitMarket: (() -> Void)? = nil,
        makeImportSheetViewModel: (() -> SoundscapeImportSheetViewModel)? = nil,
        makeSeasonalShowcaseViewModel: (() -> SeasonalShowcaseViewModel)? = nil,
        onRequestSplitSeasonal: (() -> Void)? = nil
    ) -> ExploreContentViewModel {
        ExploreContentViewModel(
            contentRegistry: contentPackRegistry,
            favoritesStore: storyFavoritesStore,
            sensoryFeedback: sensoryFeedback,
            onSelectSoundscape: { [weak studioViewModel] soundscape in
                await studioViewModel?.selectSoundscape(soundscape, autoPlay: true)
            },
            makeReaderViewModel: { [weak self] story in
                guard let self else {
                    fatalError("AppContainer 已释放")
                }
                return self.makeStoryReaderViewModel(story: story)
            },
            makeProgramsViewModel: { [weak self, weak focusTimerViewModel] initialProgram in
                guard let self else {
                    fatalError("AppContainer 已释放")
                }
                let vm = self.makeHealingProgramsViewModel { payload in
                    Task { @MainActor in
                        await focusTimerViewModel?.launchProgramDay(payload)
                    }
                }
                vm.selectedProgram = initialProgram
                return vm
            },
            makeMetronomeViewModel: makeMetronomeViewModel,
            onRequestSplitMetronome: onRequestSplitMetronome,
            makeDailyRadioViewModel: makeDailyRadioViewModel,
            onRequestSplitRadio: onRequestSplitRadio,
            makeSoundBathViewModel: makeSoundBathViewModel,
            onRequestSplitSoundBath: onRequestSplitSoundBath,
            makeSoundscapeMarketViewModel: makeSoundscapeMarketViewModel,
            onRequestSplitMarket: onRequestSplitMarket,
            makeImportSheetViewModel: makeImportSheetViewModel,
            makeSeasonalShowcaseViewModel: makeSeasonalShowcaseViewModel,
            onRequestSplitSeasonal: onRequestSplitSeasonal
        )
    }

    /// 【业务意图】：构建「我的声屿」个人统计中心与全局设置视图模型。
    /// 【边界条件】：必须在主线程调用。
    /// 【副作用】：创建新的视图模型实例。
    public func makeProfileViewModel() -> ProfileViewModel {
        ProfileViewModel(
            soundscapeRepository: soundscapeRepository,
            sessionRepository: focusSessionRepository,
            preferencesRepository: preferencesRepository,
            sensoryFeedback: sensoryFeedback,
            eventBus: eventBus,
            achievementCoordinator: achievementCoordinator,
            entitlementManager: entitlementManager,
            healthSyncCoordinator: healthSyncCoordinator,
            languageManager: languageManager,
            notificationSettingsBuilder: { [weak self] in
                self?.makeNotificationSettingsViewModel()
            },
            achievementGalleryBuilder: { [weak self] in
                self?.makeAchievementGalleryViewModel()
            },
            themeSelectionBuilder: { [weak self] in
                self?.makeThemeSelectionViewModel()
            },
            dataManagementBuilder: { [weak self] onCSV, onClear in
                self?.makeDataManagementViewModel(onCSVRequested: onCSV, onClearAllSessionsRequested: onClear)
            },
            pdfReportBuilder: { [weak self] in
                self?.makePDFReportViewModel()
            },
            focusGrowthBuilder: { [weak self] in
                self?.makeFocusGrowthViewModel()
            },
            yearInReviewBuilder: { [weak self] in
                self?.makeYearInReviewViewModel()
            },
            helpCenterBuilder: { [weak self] anchor in
                self?.makeHelpCenterViewModel(initialAnchor: anchor)
            }
        )
    }

    /// 【业务意图】：构建「数据管理与云备份中心」视图模型。
    /// 【边界条件】：必须在主线程调用。
    /// 【副作用】：创建新实例。
    public func makeDataManagementViewModel(
        onCSVRequested: (() -> URL?)? = nil,
        onClearAllSessionsRequested: (() async -> Void)? = nil
    ) -> DataManagementViewModel {
        DataManagementViewModel(
            backupService: backupService,
            preferencesRepository: preferencesRepository,
            sensoryFeedback: sensoryFeedback,
            onCSVRequested: onCSVRequested,
            onClearAllSessionsRequested: onClearAllSessionsRequested
        )
    }

    /// 【业务意图】：构建「视觉主题中心」视图模型，驱动四套全链路主题切换与预览。
    /// 【边界条件】：必须在主线程调用。
    /// 【副作用】：创建新实例。
    public func makeThemeSelectionViewModel() -> ThemeSelectionViewModel {
        ThemeSelectionViewModel(
            themeManager: themeManager,
            appIconService: appIconService,
            entitlementManager: entitlementManager
        )
    }

    /// 【业务意图】：构建 iPad 大屏双栏声景 A/B 对比试听视图模型。
    /// 【边界条件】：必须在主线程调用，复复用当前工作室混音状态。
    /// 【副作用】：创建新实例。
    public func makeSoundscapeCompareViewModel(
        studioViewModel: SoundscapeStudioViewModel
    ) -> SoundscapeCompareViewModel {
        SoundscapeCompareViewModel(
            audioEngine: audioEngine,
            sensoryFeedback: sensoryFeedback,
            studioViewModel: studioViewModel
        )
    }

    /// 【业务意图】：构建独立全屏「呼吸引导室」视图模型。
    /// 【边界条件】：必须在主线程调用。
    /// 【副作用】：创建新实例。
    public func makeBreathingViewModel(
        activeSoundscapeID: UUID?,
        activeSoundscapeName: String
    ) -> BreathingViewModel {
        BreathingViewModel(
            audioEngine: audioEngine,
            sessionRepository: focusSessionRepository,
            preferencesRepository: preferencesRepository,
            sensoryFeedback: sensoryFeedback,
            eventPublisher: eventBus,
            activeSoundscapeID: activeSoundscapeID,
            activeSoundscapeName: activeSoundscapeName
        )
    }

    /// 【业务意图】：构建「声景疗愈计划」视图模型，注入当日启动闭环回调。
    /// 【边界条件】：必须在主线程调用。
    /// 【副作用】：创建新实例。
    public func makeHealingProgramsViewModel(
        onLaunchDay: @escaping (HealingProgramLaunchPayload) -> Void
    ) -> HealingProgramsViewModel {
        HealingProgramsViewModel(
            progressService: healingProgramProgressService,
            sensoryFeedback: sensoryFeedback,
            onLaunchDay: onLaunchDay
        )
    }

    /// 【业务意图】：构建「成就收藏馆」视图模型。
    /// 【边界条件】：必须在主线程调用。
    /// 【副作用】：创建新实例。
    public func makeAchievementGalleryViewModel() -> AchievementGalleryViewModel {
        AchievementGalleryViewModel(
            coordinator: achievementCoordinator,
            sensoryFeedback: sensoryFeedback,
            growthSnapshotProvider: { [weak self] in
                guard let self else { return nil }
                let sessions = (try? await self.focusSessionRepository.fetchAll()) ?? []
                let customCount = ((try? await self.soundscapeRepository.fetchAll()) ?? []).filter { !$0.isBuiltIn }.count
                let prefs = self.preferencesRepository.load()
                let achievedWeeks = prefs.resolvedWeeklyGoalArchive.filter(\.isAchieved).count
                return GrowthExperienceEngine.evaluate(
                    sessions: sessions,
                    customSoundscapesCount: customCount,
                    unlockedAchievementsCount: self.achievementCoordinator.unlockedCount,
                    achievedWeeksCount: achievedWeeks
                )
            },
            seasonalProgressProvider: { [weak self] in
                guard let self else { return [] }
                let played = self.seasonalHistoryStore.playedSeasons()
                let completedStories = self.storyFavoritesStore.completedBedtimeStoryIDs()
                    .union(self.storyFavoritesStore.completedRelaxationScriptIDs())
                return SeasonalAchievementEngine.evaluateAll(
                    definitions: self.contentPackRegistry.catalog.seasonalPack.achievements,
                    playedSeasons: played,
                    completedStoryIDs: completedStories
                )
            }
        )
    }

    /// 【业务意图】：构建「智能通知与提醒」视图模型。
    /// 【边界条件】：必须在主线程调用。
    /// 【副作用】：创建新实例。
    public func makeNotificationSettingsViewModel() -> NotificationSettingsViewModel {
        NotificationSettingsViewModel(
            coordinator: smartNotificationCoordinator,
            preferencesRepository: preferencesRepository,
            soundscapeRepository: soundscapeRepository,
            sensoryFeedback: sensoryFeedback
        )
    }

    /// 【业务意图】：构建首次启动产品介绍轮播引导页视图模型。
    /// 【边界条件】：必须在主线程调用。
    /// 【副作用】：创建新的视图模型实例，完成时透传 `onFinish`。
    public func makeOnboardingViewModel(onFinish: @escaping () -> Void = {}) -> OnboardingViewModel {
        OnboardingViewModel(
            preferencesRepository: preferencesRepository,
            sensoryFeedback: sensoryFeedback,
            onFinish: onFinish
        )
    }

    /// 【业务意图】：构建「节拍器与节奏训练工作室」视图模型，共享核心程序化音频总线与历史档案库。
    /// 【边界条件】：必须在主线程调用。
    /// 【副作用】：创建新的节拍训练视图模型实例。
    public func makeMetronomeViewModel(studioViewModel: SoundscapeStudioViewModel) -> MetronomeViewModel {
        MetronomeViewModel(
            audioEngine: audioEngine,
            sessionRepository: focusSessionRepository,
            sensoryFeedback: sensoryFeedback,
            eventPublisher: eventBus,
            onsetDetector: rhythmOnsetDetector,
            studioSoundscapeProvider: { [weak studioViewModel] in
                (studioViewModel?.activeSoundscapeID, studioViewModel?.activeSoundscapeTitle ?? "自由练习")
            }
        )
    }

    /// 【业务意图】：构建「每日混音电台」独立播控视图模型。
    /// 【边界条件】：必须在主线程调用，兼容共享睡眠定时控制器。
    /// 【副作用】：创建电台视图模型实例。
    public func makeDailyRadioViewModel() -> DailyRadioViewModel {
        DailyRadioViewModel(
            audioEngine: audioEngine,
            historyStore: radioHistoryStore,
            sensoryFeedback: sensoryFeedback,
            sleepTimer: sleepTimerController
        )
    }

    /// 【业务意图】：构建「声浴与调音疗愈」多阶段编排视图模型，可联动呼吸引导教练与睡眠定时。
    /// 【边界条件】：必须在主线程调用。
    /// 【副作用】：创建声浴疗愈视图模型实例。
    public func makeSoundBathViewModel() -> SoundBathViewModel {
        SoundBathViewModel(
            audioEngine: audioEngine,
            sessionRepository: focusSessionRepository,
            sensoryFeedback: sensoryFeedback,
            eventPublisher: eventBus,
            sleepTimer: sleepTimerController,
            makeBreathingViewModel: { [weak self] sid, sname in
                guard let self else {
                    fatalError("AppContainer 已释放")
                }
                return self.makeBreathingViewModel(activeSoundscapeID: sid, activeSoundscapeName: sname)
            }
        )
    }

    /// 【业务意图】：构建「手写 Core Graphics PDF 专注报告」生成与导出视图模型。
    /// 【边界条件】：必须在主线程调用。
    /// 【副作用】：创建报告工坊视图模型实例。
    public func makePDFReportViewModel() -> PDFReportViewModel {
        PDFReportViewModel(
            sessionRepository: focusSessionRepository,
            soundscapeRepository: soundscapeRepository,
            achievementRepository: achievementRepository,
            programProgressRepository: programProgressRepository,
            storyFavoritesStore: storyFavoritesStore,
            radioHistoryStore: radioHistoryStore,
            initialThemeID: themeManager.currentTheme.themeID,
            initialLanguage: languageManager.selectedLanguage,
            sensoryFeedback: sensoryFeedback
        )
    }

    /// 【业务意图】：构建「声景共创市场」视图模型，连通本地混音引擎实时试听及声景库保存/Remix 切换。
    /// 【边界条件】：必须在主线程调用；零服务端网络请求。
    /// 【副作用】：创建声景市场视图模型实例。
    public func makeSoundscapeMarketViewModel(
        studioViewModel: SoundscapeStudioViewModel
    ) -> SoundscapeMarketViewModel {
        SoundscapeMarketViewModel(
            libraryService: soundscapeLibraryService,
            audioEngine: audioEngine,
            synthesizerRegistry: synthesizerRegistry,
            preferencesRepository: preferencesRepository,
            favoritesStore: marketFavoritesStore,
            sensoryFeedback: sensoryFeedback,
            onActivateSoundscape: { [weak studioViewModel] soundscape, autoPlay in
                await studioViewModel?.refreshSoundscapesList()
                await studioViewModel?.selectSoundscape(soundscape, autoPlay: autoPlay)
            },
            onRequestRemix: { [weak studioViewModel] remixed in
                await studioViewModel?.refreshSoundscapesList()
                await studioViewModel?.selectSoundscape(remixed, autoPlay: true)
            }
        )
    }

    /// 【业务意图】：构建「生成声景 HUSH1 分享码」视图模型。
    /// 【边界条件】：必须在主线程调用。
    /// 【副作用】：创建分享码弹窗视图模型实例。
    public func makeSoundscapeShareSheetViewModel(
        soundscape: Soundscape,
        studioViewModel: SoundscapeStudioViewModel
    ) -> SoundscapeShareSheetViewModel {
        SoundscapeShareSheetViewModel(
            soundscape: soundscape,
            sensoryFeedback: sensoryFeedback,
            onRequestRemix: { [weak studioViewModel] source in
                await studioViewModel?.remixSoundscape(source)
            }
        )
    }

    /// 【业务意图】：构建「HUSH1 口令导入声景」视图模型，校验并落盘导入配方后自动刷新并切换工作台声景。
    /// 【边界条件】：必须在主线程调用。
    /// 【副作用】：创建分享码导入视图模型实例。
    public func makeSoundscapeImportSheetViewModel(
        studioViewModel: SoundscapeStudioViewModel,
        isEnglish: Bool = false,
        initialText: String = ""
    ) -> SoundscapeImportSheetViewModel {
        SoundscapeImportSheetViewModel(
            libraryService: soundscapeLibraryService,
            preferencesRepository: preferencesRepository,
            sensoryFeedback: sensoryFeedback,
            isEnglish: isEnglish,
            initialText: initialText,
            onImported: { [weak studioViewModel] soundscape, autoPlay in
                await studioViewModel?.refreshSoundscapesList()
                await studioViewModel?.selectSoundscape(soundscape, autoPlay: autoPlay)
            }
        )
    }

    /// 【业务意图】：构建「专注评分与个人成长中心」视图模型，串联四维评分、10 阶称号、每周目标与确定性洞察周报及 PDF 报告入口。
    /// 【边界条件】：必须在主线程调用。
    /// 【副作用】：创建成长中心视图模型实例。
    public func makeFocusGrowthViewModel() -> FocusGrowthViewModel {
        FocusGrowthViewModel(
            sessionRepository: focusSessionRepository,
            soundscapeRepository: soundscapeRepository,
            preferencesRepository: preferencesRepository,
            achievementCoordinator: achievementCoordinator,
            sensoryFeedback: sensoryFeedback,
            pdfReportBuilder: { [weak self] in
                self?.makePDFReportViewModel()
            }
        )
    }

    /// 【业务意图】：构建「四季内容馆」视图模型，同步注入播放回调与故事夜读器工厂。
    /// 【边界条件】：必须在主线程调用；若关联工作室已释放则安全空返。
    /// 【副作用】：创建四季内容视图模型实例。
    public func makeSeasonalShowcaseViewModel(
        studioViewModel: SoundscapeStudioViewModel
    ) -> SeasonalShowcaseViewModel {
        SeasonalShowcaseViewModel(
            contentRegistry: contentPackRegistry,
            seasonalStore: seasonalHistoryStore,
            storyFavoritesStore: storyFavoritesStore,
            sensoryFeedback: sensoryFeedback,
            onPlaySoundscape: { [weak studioViewModel] soundscape in
                await studioViewModel?.selectSoundscape(soundscape, autoPlay: true)
            },
            makeReaderViewModel: { [weak self] story in
                guard let self else {
                    fatalError("AppContainer 已释放")
                }
                return self.makeStoryReaderViewModel(story: story)
            }
        )
    }

    /// 【业务意图】：构建「个人年度回顾（Year in Review）」与 4 页矢量年报 PDF 视图模型。
    /// 【边界条件】：必须在主线程调用。
    /// 【副作用】：创建年度回顾视图模型实例。
    public func makeYearInReviewViewModel() -> YearInReviewViewModel {
        YearInReviewViewModel(
            sessionRepository: focusSessionRepository,
            soundscapeRepository: soundscapeRepository,
            preferencesRepository: preferencesRepository,
            achievementCoordinator: achievementCoordinator,
            seasonalStore: seasonalHistoryStore,
            contentRegistry: contentPackRegistry,
            sensoryFeedback: sensoryFeedback
        )
    }

    /// 【业务意图】：构建「应用内帮助中心」视图模型，支持直接定位特定锚点或文章 ID。
    /// 【边界条件】：必须在主线程调用；零联网副作用。
    /// 【副作用】：创建帮助中心视图模型实例。
    public func makeHelpCenterViewModel(
        initialAnchor: HelpTopicAnchor? = nil,
        initialArticleID: String? = nil
    ) -> HelpCenterViewModel {
        HelpCenterViewModel(
            contentRegistry: contentPackRegistry,
            sensoryFeedback: sensoryFeedback,
            initialAnchor: initialAnchor,
            initialArticleID: initialArticleID
        )
    }
}
