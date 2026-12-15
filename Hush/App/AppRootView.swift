import SwiftUI
import UniformTypeIdentifiers

/// 【职责说明】：应用主导航根视图，承载四大主分区、iPad/Mac 三栏拆分壳、Mac 标题栏同步、拖放备份直达以及 Deep Link / 硬件媒体键桥接。
/// 【设计模式】：容器视图（Shell Container View）+ 中介者协调（Root Integration Mediator）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)，不直接操作底层数据引擎细节。
public struct AppRootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow

    private let container: AppContainer
    private let launchPayload: HushWindowLaunchPayload?

    @SceneStorage(HushWindowSceneID.sceneStorageKey) private var restorationData: Data?
    @State private var windowID: UUID = UUID()
    @State private var hasAppliedWindowRestoration: Bool = false
    @State private var selectedTab: AppTab = .studio
    @State private var splitSelection: IPadWorkspaceDestination = .studio
    @State private var splitProfileSection: IPadProfileSection = .allDashboard
    @State private var studioViewModel: SoundscapeStudioViewModel
    @State private var exploreViewModel: ExploreContentViewModel
    @State private var storiesViewModel: BedtimeStoriesViewModel
    @State private var focusTimerViewModel: FocusTimerViewModel
    @State private var profileViewModel: ProfileViewModel
    @State private var compareViewModel: SoundscapeCompareViewModel
    @State private var metronomeViewModel: MetronomeViewModel
    @State private var dailyRadioViewModel: DailyRadioViewModel
    @State private var soundBathViewModel: SoundBathViewModel
    @State private var soundscapeMarketViewModel: SoundscapeMarketViewModel
    @State private var focusGrowthViewModel: FocusGrowthViewModel
    @State private var seasonalShowcaseViewModel: SeasonalShowcaseViewModel
    @State private var yearInReviewViewModel: YearInReviewViewModel
    @State private var helpCenterViewModel: HelpCenterViewModel
    @State private var onboardingViewModel: OnboardingViewModel
    @State private var isOnboardingPresented: Bool
    @State private var isShortcutsSheetPresented: Bool = false
    @State private var isMacGuidePresented: Bool = false
    @State private var activeChrome: HushNavigationChrome = .floatingDock

    /// 【业务意图】：通过组合根初始化根视图，预先固化各 Tab 与大屏工作区的 `@State` 视图模型及首次启动引导状态。
    /// 【边界条件】：确保在 `@MainActor` 下创建所有视图模型；未完成引导的冷启动将展示轮播引导层。
    /// 【副作用】：初始化主 Tab、大屏对比试听与引导页的 ViewModel 实例。
    public init(container: AppContainer, launchPayload: HushWindowLaunchPayload? = nil) {
        self.container = container
        self.launchPayload = launchPayload
        let prefs = container.preferencesRepository.load()
        let studioVM = container.makeStudioViewModel()
        let focusVM = container.makeFocusTimerViewModel()
        let metVM = container.makeMetronomeViewModel(studioViewModel: studioVM)
        let radioVM = container.makeDailyRadioViewModel()
        let bathVM = container.makeSoundBathViewModel()
        let marketVM = container.makeSoundscapeMarketViewModel(studioViewModel: studioVM)
        let growthVM = container.makeFocusGrowthViewModel()
        let seasonalVM = container.makeSeasonalShowcaseViewModel(studioViewModel: studioVM)
        let yearVM = container.makeYearInReviewViewModel()
        let helpVM = container.makeHelpCenterViewModel()
        _studioViewModel = State(initialValue: studioVM)
        _focusTimerViewModel = State(initialValue: focusVM)
        _metronomeViewModel = State(initialValue: metVM)
        _dailyRadioViewModel = State(initialValue: radioVM)
        _soundBathViewModel = State(initialValue: bathVM)
        _soundscapeMarketViewModel = State(initialValue: marketVM)
        _focusGrowthViewModel = State(initialValue: growthVM)
        _seasonalShowcaseViewModel = State(initialValue: seasonalVM)
        _yearInReviewViewModel = State(initialValue: yearVM)
        _helpCenterViewModel = State(initialValue: helpVM)
        _exploreViewModel = State(initialValue: container.makeExploreViewModel(
            studioViewModel: studioVM,
            focusTimerViewModel: focusVM,
            makeMetronomeViewModel: { metVM },
            onRequestSplitMetronome: {
                NotificationCenter.default.post(name: .hushOpenMetronomeSplitDestination, object: nil)
            },
            makeDailyRadioViewModel: { radioVM },
            onRequestSplitRadio: {
                NotificationCenter.default.post(name: .hushOpenRadioSplitDestination, object: nil)
            },
            makeSoundBathViewModel: { bathVM },
            onRequestSplitSoundBath: {
                NotificationCenter.default.post(name: .hushOpenSoundBathSplitDestination, object: nil)
            },
            makeSoundscapeMarketViewModel: { marketVM },
            onRequestSplitMarket: {
                NotificationCenter.default.post(name: .hushOpenMarketSplitDestination, object: nil)
            },
            makeImportSheetViewModel: {
                container.makeSoundscapeImportSheetViewModel(
                    studioViewModel: studioVM,
                    isEnglish: container.languageManager.selectedLanguage.effectiveLanguage() == .en
                )
            },
            makeSeasonalShowcaseViewModel: { seasonalVM },
            onRequestSplitSeasonal: {
                NotificationCenter.default.post(name: .hushOpenSeasonalSplitDestination, object: nil)
            }
        ))
        _storiesViewModel = State(initialValue: container.makeBedtimeStoriesViewModel())
        _profileViewModel = State(initialValue: container.makeProfileViewModel())
        _compareViewModel = State(initialValue: container.makeSoundscapeCompareViewModel(studioViewModel: studioVM))
        _onboardingViewModel = State(initialValue: container.makeOnboardingViewModel())
        let launchConfig = HushLaunchConfiguration.current
        let initialOnboarding: Bool
        if launchConfig.shouldResetOnboarding {
            initialOnboarding = true
        } else if launchConfig.shouldSkipOnboarding {
            initialOnboarding = false
        } else {
            initialOnboarding = launchPayload == nil ? !prefs.hasCompletedOnboarding : false
        }
        _isOnboardingPresented = State(initialValue: initialOnboarding)
    }

    public var body: some View {
        let activeTheme = container.themeManager.currentTheme
        let activeFactory = container.themeManager.currentFactory
        let baseView = rootShellContainer(activeTheme: activeTheme, activeFactory: activeFactory)
        let themedView = applyThemeAndSheets(to: baseView, activeTheme: activeTheme)
        let stepped = applyWindowActivitiesAndDrop(to: themedView)
        let notified = applyNavigationNotifications(to: stepped)
        return applyStateChangeObservers(to: notified)
    }

    @ViewBuilder
    private func rootShellContainer(
        activeTheme: HushTheme,
        activeFactory: HushDesignFactoryProtocol
    ) -> some View {
        AdaptiveRootShellContainer { layoutMetrics in
            ZStack(alignment: .bottom) {
                if layoutMetrics.navigationChrome == .splitSidebar {
                    IPadSplitRootView(
                        selection: $splitSelection,
                        profileSection: $splitProfileSection,
                        container: container,
                        studioViewModel: studioViewModel,
                        exploreViewModel: exploreViewModel,
                        storiesViewModel: storiesViewModel,
                        focusTimerViewModel: focusTimerViewModel,
                        profileViewModel: profileViewModel,
                        compareViewModel: compareViewModel,
                        metronomeViewModel: metronomeViewModel,
                        dailyRadioViewModel: dailyRadioViewModel,
                        soundBathViewModel: soundBathViewModel,
                        soundscapeMarketViewModel: soundscapeMarketViewModel,
                        focusGrowthViewModel: focusGrowthViewModel,
                        seasonalShowcaseViewModel: seasonalShowcaseViewModel,
                        yearInReviewViewModel: yearInReviewViewModel,
                        helpCenterViewModel: helpCenterViewModel,
                        onOpenShortcuts: {
                            isShortcutsSheetPresented = true
                        }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity)
                } else {
                    ZStack(alignment: .bottom) {
                        activeTabContent(designFactory: activeFactory)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .transition(.opacity)

                        activeFactory.makeDockBar(
                            items: AppTab.allCases.map(\.dockItem),
                            selectedID: selectedTab.rawValue,
                            onSelect: handleTabSelection
                        )
                        .padding(.bottom, activeTheme.spacing.xs)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                if isOnboardingPresented {
                    OnboardingView(viewModel: onboardingViewModel)
                        .zIndex(10)
                        .transition(.opacity)
                }

                if let unlocked = container.achievementCoordinator.activeBannerAchievement {
                    VStack {
                        AchievementUnlockBannerView(achievement: unlocked) {
                            container.achievementCoordinator.dismissActiveBanner()
                        }
                        .padding(.top, activeTheme.spacing.xs)
                        Spacer()
                    }
                    .zIndex(9)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
            }
            .onAppear {
                activeChrome = layoutMetrics.navigationChrome
            }
            .onChange(of: layoutMetrics.navigationChrome) { _, nextChrome in
                activeChrome = nextChrome
            }
            .onChange(of: splitSelection) { _, nextDest in
                selectedTab = nextDest.correspondingAppTab
            }
            .onChange(of: selectedTab) { _, nextTab in
                if layoutMetrics.navigationChrome == .floatingDock {
                    switch nextTab {
                    case .studio:
                        if splitSelection.correspondingAppTab != .studio {
                            splitSelection = .studio
                        }
                    case .explore:
                        if splitSelection.correspondingAppTab != .explore {
                            splitSelection = .explore
                        }
                    case .focus:
                        splitSelection = .focus
                    case .profile:
                        if splitSelection.correspondingAppTab != .profile {
                            splitSelection = .profile
                        }
                    }
                }
            }
        }
        .measureHushAdaptiveLayout()
    }

    @ViewBuilder
    private func applyThemeAndSheets<V: View>(
        to content: V,
        activeTheme: HushTheme
    ) -> some View {
        content
            .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.82), value: container.achievementCoordinator.activeBannerAchievement?.id)
            .animation(reduceMotion ? nil : activeTheme.motion.interactiveSpring, value: activeTheme.id)
            .environment(\.hushTheme, activeTheme)
            .environment(\.hushLanguage, container.languageManager.selectedLanguage)
            .environment(\.locale, container.languageManager.resolvedLocale)
            .preferredColorScheme(activeTheme.preferredColorScheme)
            .sheet(isPresented: $isShortcutsSheetPresented) {
                KeyboardShortcutsSheetView(dispatcher: container.commandDispatcher)
                    .environment(\.hushTheme, activeTheme)
                    .preferredColorScheme(activeTheme.preferredColorScheme)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $isMacGuidePresented) {
                MacCapabilitiesGuideSheet(
                    onOpenShortcuts: {
                        isShortcutsSheetPresented = true
                    }
                )
                .environment(\.hushTheme, activeTheme)
                .environment(\.hushLanguage, container.languageManager.selectedLanguage)
                .preferredColorScheme(activeTheme.preferredColorScheme)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
            .hushMacWindowChrome(titleSnapshot: currentWindowTitleSnapshot(), theme: activeTheme)
    }

    @ViewBuilder
    private func applyWindowActivitiesAndDrop<V: View>(to content: V) -> some View {
        content
            .task {
                await applyInitialWindowStateIfNeeded()
                await bootstrapSystemIntegrations()
            }
            .onDisappear {
                container.windowRegistry.unregister(windowID: windowID)
            }
            .onChange(of: onboardingViewModel.isCompleted) { _, completed in
                if completed {
                    dismissOnboarding(persistIfNeeded: false)
                }
            }
            .onChange(of: container.themeManager.currentThemeID) { _, _ in
                Task {
                    await container.widgetSnapshotSynchronizer.syncNow(reloadTimelines: true)
                }
            }
            .onOpenURL { url in
                Task { await handleDeepLink(url) }
            }
            .onContinueUserActivity(HushWindowSceneID.restorationActivityType) { activity in
                if let restored = HushWindowStateCodec.extractState(from: activity) {
                    Task { await applyRestorationState(restored) }
                }
            }
            .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                if let url = activity.webpageURL {
                    Task { await handleDeepLink(url) }
                }
            }
            .userActivity(HushWindowSceneID.restorationActivityType) { activity in
                HushWindowStateCodec.populateUserActivity(activity, from: currentRestorationState())
            }
            .dropDestination(for: SoundscapeDragPayload.self) { items, _ in
                guard let first = items.first else { return false }
                Task {
                    await studioViewModel.mergeSoundscapeLayersFromDrop(first)
                }
                return true
            }
            .onDrop(of: [.fileURL, .hushBackup], isTargeted: nil) { providers in
                handleDroppedBackupProviders(providers)
            }
    }

    private func handleDroppedBackupProviders(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        _ = provider.loadObject(ofClass: URL.self) { droppedURL, _ in
            guard let droppedURL, HushBackupDropValidator.isSupportedBackupFileURL(droppedURL) else {
                return
            }
            Task { @MainActor in
                selectedTab = .profile
                splitSelection = .settings
                profileViewModel.presentDataManagement()
                profileViewModel.activeDataManagementViewModel?.inspectImportedFile(url: droppedURL)
            }
        }
        return true
    }

    @ViewBuilder
    private func applyNavigationNotifications<V: View>(to content: V) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .hushOpenMetronomeSplitDestination)) { _ in
                splitSelection = .metronome
                selectedTab = .explore
            }
            .onReceive(NotificationCenter.default.publisher(for: .hushOpenRadioSplitDestination)) { _ in
                splitSelection = .radio
                selectedTab = .explore
            }
            .onReceive(NotificationCenter.default.publisher(for: .hushOpenSoundBathSplitDestination)) { _ in
                splitSelection = .soundBath
                selectedTab = .explore
            }
            .onReceive(NotificationCenter.default.publisher(for: .hushOpenMarketSplitDestination)) { _ in
                splitSelection = .soundscapeMarket
                selectedTab = .explore
            }
            .onReceive(NotificationCenter.default.publisher(for: .hushOpenFocusGrowthSplitDestination)) { _ in
                splitSelection = .focusGrowth
                selectedTab = .profile
            }
            .onReceive(NotificationCenter.default.publisher(for: .hushOpenSeasonalSplitDestination)) { _ in
                splitSelection = .seasonal
                selectedTab = .explore
            }
            .onReceive(NotificationCenter.default.publisher(for: .hushOpenContextualHelpTopic)) { note in
                let rawAnchor = note.object as? String
                let anchor = rawAnchor.flatMap { HelpTopicAnchor(rawValue: $0) }
                if activeChrome == .splitSidebar {
                    if let anchor {
                        helpCenterViewModel.openTopic(anchor)
                    }
                    splitSelection = .helpCenter
                } else {
                    selectedTab = .profile
                    profileViewModel.presentHelpCenter(anchor: anchor)
                }
            }
            .onChange(of: scenePhase) { _, nextPhase in
                Task { await handleScenePhaseChange(nextPhase) }
            }
            .onChange(of: selectedTab) { _, _ in
                persistWindowStateSnapshot()
                syncMacMenuContextAndNowPlaying()
            }
            .onChange(of: splitSelection) { _, _ in
                persistWindowStateSnapshot()
                syncMacMenuContextAndNowPlaying()
            }
    }

    @ViewBuilder
    private func applyStateChangeObservers<V: View>(to content: V) -> some View {
        content
            .onChange(of: studioViewModel.activeSoundscapeID) { _, _ in
                persistWindowStateSnapshot()
                syncMacMenuContextAndNowPlaying()
            }
            .onChange(of: studioViewModel.engineState) { _, _ in
                syncMacMenuContextAndNowPlaying()
            }
            .onChange(of: studioViewModel.masterVolume) { _, _ in
                syncMacMenuContextAndNowPlaying()
            }
            .onChange(of: focusTimerViewModel.phase) { _, _ in
                syncMacMenuContextAndNowPlaying()
                Task { await container.watchConnectivityCoordinator.pushCurrentState() }
            }
            .onChange(of: container.sleepTimerController.phase) { _, _ in
                syncMacMenuContextAndNowPlaying()
                Task { await container.watchConnectivityCoordinator.pushCurrentState() }
            }
            .onChange(of: container.languageManager.selectedLanguage) { _, _ in
                syncMacMenuContextAndNowPlaying()
                Task { await container.watchConnectivityCoordinator.pushCurrentState() }
            }
            .onChange(of: container.themeManager.currentThemeID) { _, _ in
                syncMacMenuContextAndNowPlaying()
            }
    }

    /// 【业务意图】：根据当前选中的 `AppTab` 渲染对应垂直业务模块页面。
    /// 【边界条件】：覆盖全量 `AppTab` 分支。
    /// 【副作用】：纯声明式视图分支切换。
    @ViewBuilder
    private func activeTabContent(designFactory: HushDesignFactoryProtocol) -> some View {
        switch selectedTab {
        case .studio:
            SoundscapeStudioView(
                viewModel: studioViewModel,
                designFactory: designFactory
            )
        case .explore:
            ExploreContentView(viewModel: exploreViewModel)
        case .focus:
            FocusTimerView(
                viewModel: focusTimerViewModel,
                designFactory: designFactory
            )
        case .profile:
            ProfileView(
                viewModel: profileViewModel,
                designFactory: designFactory
            )
        }
    }

    /// 【业务意图】：响应悬浮导航坞点击事件，切换活跃页签并联动触发机械触觉反馈。
    /// 【边界条件】：无效原始 ID 将安全忽略；重复点击当前页签不触发多余反馈。
    /// 【副作用】：变更 `selectedTab` 状态并驱动触觉引擎。
    private func handleTabSelection(_ rawID: String) {
        guard let nextTab = AppTab(rawValue: rawID), nextTab != selectedTab else {
            return
        }
        selectedTab = nextTab
        container.sensoryFeedback.trigger(.dockSwitch)
    }

    /// 【业务意图】：启动时注册扩展/Siri 命令实时处理器、消费冷启动挂起命令并同步 App Groups 桌面快照。
    /// 【边界条件】：仅运行于主应用根视图生命周期。
    /// 【副作用】：开启快照事件同步并注册命令回调。
    private func bootstrapSystemIntegrations() async {
        let isUITestMode = HushLaunchConfiguration.current.isUITestMode
        if !isUITestMode {
            await container.widgetSnapshotSynchronizer.startObservingIfNeeded()

            await HushExtensionCommandBridge.shared.registerHandler { command in
                await executeExtensionCommand(command)
            }

            await drainPendingExtensionCommands()
            await container.entitlementManager.bootstrap()
            await container.healthSyncCoordinator.bootstrap()
            await container.smartNotificationCoordinator.refreshSchedules()
        }
        container.themeManager.reloadFromPreferences()
        await container.achievementCoordinator.startMonitoringIfNeeded()

        container.commandDispatcher.registerHandler { command in
            await handleKeyboardCommand(command)
        }

        container.commandDispatcher.registerMacActionHandler { action in
            await handleMacMenuAction(action)
        }

        container.mediaRemoteController.registerIfNeeded { [weak studioViewModel] in
            studioViewModel?.engineState == .playing
        }
        syncMacMenuContextAndNowPlaying()

        container.watchConnectivityCoordinator.configureCallbacks(
            activeSessionProvider: {
                currentWatchActiveSessionSnapshot()
            },
            commandHandler: { command in
                await executeWatchRemoteCommand(command)
            }
        )
        await container.watchConnectivityCoordinator.activateAndStartObserving()
    }

    /// 【业务意图】：将来自菜单栏与键盘的热键动作统一调度至各领域模块与当前响应式导航外壳。
    /// 【边界条件】：在紧致 Dock 模式与三栏 Split 模式均可完美落点；不阻塞或中断正在进行的异步计时循环。
    /// 【副作用】：调度播放/专注/呼吸/主题/面板切换状态。
    private func handleKeyboardCommand(_ command: HushAppCommand) async {
        dismissOnboarding(persistIfNeeded: true)
        switch command {
        case .togglePlayback:
            await studioViewModel.toggleMasterPlayback()
        case .stopPlayback:
            await studioViewModel.stopPlayback()
        case .silenceAllLayers:
            await studioViewModel.silenceAllLayers()
        case .volumeUp:
            await studioViewModel.adjustMasterVolume(delta: 0.08)
        case .volumeDown:
            await studioViewModel.adjustMasterVolume(delta: -0.08)
        case .previousSoundscape:
            await studioViewModel.selectAdjacentSoundscape(offset: -1)
        case .nextSoundscape:
            await studioViewModel.selectAdjacentSoundscape(offset: 1)

        case .toggleFocusSession:
            selectedTab = .focus
            splitSelection = .focus
            focusTimerViewModel.selectMode(.focus)
            if focusTimerViewModel.phase == .focusing || focusTimerViewModel.phase == .paused {
                await focusTimerViewModel.togglePauseOrResumeFromExternal()
            } else {
                await focusTimerViewModel.startFocus()
            }
        case .stopFocusSession:
            if focusTimerViewModel.isFocusSessionActive {
                await focusTimerViewModel.stopFromExternal()
            } else if container.sleepTimerController.isRunning {
                await container.sleepTimerController.cancel()
            }
        case .toggleSleepTimer:
            selectedTab = .focus
            splitSelection = .focus
            focusTimerViewModel.selectMode(.sleep)
            if container.sleepTimerController.isRunning {
                await container.sleepTimerController.cancel()
            } else {
                await container.sleepTimerController.start(
                    minutes: container.sleepTimerController.selectedMinutes,
                    soundscapeID: studioViewModel.activeSoundscapeID,
                    soundscapeName: studioViewModel.activeSoundscapeTitle,
                    fallbackLayers: studioViewModel.layers
                )
            }
        case .toggleBreathingStudio:
            selectedTab = .focus
            splitSelection = .focus
            if focusTimerViewModel.isBreathingStudioPresented {
                focusTimerViewModel.isBreathingStudioPresented = false
            } else {
                focusTimerViewModel.presentBreathingStudio()
            }
        case .openHealingPrograms:
            selectedTab = .focus
            splitSelection = .focus
            focusTimerViewModel.presentHealingPrograms()
        case .toggleMetronome:
            await metronomeViewModel.togglePlayback()
        case .metronomeBPMUp:
            await metronomeViewModel.adjustBPM(delta: 2)
        case .metronomeBPMDown:
            await metronomeViewModel.adjustBPM(delta: -2)
        case .openMetronome:
            selectedTab = .explore
            if activeChrome == .splitSidebar {
                splitSelection = .metronome
            } else {
                exploreViewModel.openMetronomeStudio(prefersSplitColumn: false)
            }
        case .openDailyRadio:
            selectedTab = .explore
            if activeChrome == .splitSidebar {
                splitSelection = .radio
            } else {
                exploreViewModel.openDailyRadio(prefersSplitColumn: false)
            }
        case .openSoundBath:
            selectedTab = .explore
            if activeChrome == .splitSidebar {
                splitSelection = .soundBath
            } else {
                exploreViewModel.openSoundBath(prefersSplitColumn: false)
            }
        case .exportPDFReport:
            selectedTab = .profile
            splitSelection = .profile
            profileViewModel.presentPDFReport()

        case .navigateStudio:
            selectedTab = .studio
            splitSelection = .studio
        case .navigateFocus:
            selectedTab = .focus
            splitSelection = .focus
        case .navigateProfile:
            selectedTab = .profile
            splitSelection = .profile
        case .openVisualizer:
            splitSelection = .visualizer
        case .openSoundscapeCompare:
            splitSelection = .compareAB
        case .openSoundDesignLab:
            splitSelection = .soundDesign
            if activeChrome == .floatingDock {
                selectedTab = .studio
                studioViewModel.presentSoundDesignStudio()
            }
        case .openAchievements:
            selectedTab = .profile
            splitSelection = .achievements
            if activeChrome == .floatingDock {
                profileViewModel.presentAchievementGallery()
            }
        case .openThemeCenter:
            selectedTab = .profile
            splitSelection = .themeCenter
            if activeChrome == .floatingDock {
                profileViewModel.presentThemeCenter()
            }
        case .openSoundscapeMarket:
            selectedTab = .explore
            if activeChrome == .splitSidebar {
                splitSelection = .soundscapeMarket
            } else {
                exploreViewModel.openSoundscapeMarket(prefersSplitColumn: false)
            }
        case .importSoundscapeShareCode:
            selectedTab = .studio
            splitSelection = .studio
            studioViewModel.presentImportShareCodeSheet(
                isEnglish: container.languageManager.selectedLanguage.effectiveLanguage() == .en
            )
        case .openFocusGrowth:
            selectedTab = .profile
            if activeChrome == .splitSidebar {
                splitSelection = .focusGrowth
            } else {
                profileViewModel.presentFocusGrowth()
            }
        case .openWeeklyInsight:
            selectedTab = .profile
            splitSelection = .profile
            profileViewModel.presentWeeklyInsight(
                isEnglish: container.languageManager.selectedLanguage.effectiveLanguage() == .en
            )
        case .openSeasonalShowcase:
            selectedTab = .explore
            if activeChrome == .splitSidebar {
                splitSelection = .seasonal
            } else {
                exploreViewModel.openSeasonalShowcase(prefersSplitColumn: false)
            }
        case .openYearInReview:
            selectedTab = .profile
            if activeChrome == .splitSidebar {
                splitSelection = .yearInReview
            } else {
                profileViewModel.presentYearInReview()
            }
        case .openHelpCenter:
            selectedTab = .profile
            if activeChrome == .splitSidebar {
                splitSelection = .helpCenter
            } else {
                profileViewModel.presentHelpCenter(anchor: nil)
            }
        case .openSettings:
            selectedTab = .profile
            splitSelection = .settings
            if activeChrome == .floatingDock {
                profileViewModel.isSettingsPresented = true
            }
        case .showShortcutsCheatSheet:
            isShortcutsSheetPresented.toggle()
        }
    }

    /// 【业务意图】：执行 macOS 8 栏菜单栏发起的扩展级联动作（切换声景、切换声层、主题/语言直换、新开窗、导入导出与 Mac 帮助指南）。
    /// 【边界条件】：所有音频、备份或窗口调度均在 `@MainActor` 下平滑衔接，不影响后台播放。
    /// 【副作用】：调度对应业务模块或开启独立窗口/弹窗。
    private func handleMacMenuAction(_ action: MacMenuAction) async {
        dismissOnboarding(persistIfNeeded: true)
        switch action {
        case .selectSoundscape(let id):
            if let preset = BuiltInSoundscapeCatalog.expandedPreset(id: id)
                ?? studioViewModel.soundscapes.first(where: { $0.id == id }) {
                await studioViewModel.selectSoundscape(preset, autoPlay: true)
            }
        case .toggleLayer(let kind):
            await studioViewModel.toggleLayer(kind)
        case .selectTheme(let themeID):
            _ = await container.themeManager.selectTheme(id: themeID.rawValue, syncAppIcon: false)
        case .selectLanguage(let appLang):
            await container.languageManager.selectLanguage(appLang)
        case .openNewWorkspaceWindow(let dest):
            openWindow(
                id: HushWindowSceneID.workspace,
                value: HushWindowLaunchPayload(
                    destinationRawValue: dest.rawValue,
                    focusedSoundscapeID: studioViewModel.activeSoundscapeID,
                    focusedSoundscapeName: studioViewModel.activeSoundscapeTitle,
                    autoPlaySoundscape: false
                )
            )
        case .exportAudioMix:
            selectedTab = .studio
            splitSelection = .studio
            studioViewModel.presentMixExportSheet()
        case .exportBackupArchive:
            selectedTab = .profile
            splitSelection = .settings
            profileViewModel.presentDataManagement()
            await profileViewModel.activeDataManagementViewModel?.prepareFullBackupExport(
                isEnglish: container.languageManager.selectedLanguage.effectiveLanguage() == .en
            )
        case .importBackupArchive:
            selectedTab = .profile
            splitSelection = .settings
            profileViewModel.presentDataManagement()
            profileViewModel.activeDataManagementViewModel?.isFileImporterPresented = true
        case .exportCSVHistory:
            selectedTab = .profile
            splitSelection = .settings
            profileViewModel.presentDataManagement()
        case .openExplore:
            selectedTab = .explore
            splitSelection = .explore
        case .openStories:
            selectedTab = .explore
            splitSelection = .stories
        case .openUserGuide:
            isMacGuidePresented = true
        case .openPrivacyPolicy:
            selectedTab = .profile
            splitSelection = .settings
        }
        syncMacMenuContextAndNowPlaying()
    }

    private func currentWindowTitleSnapshot() -> MacWindowTitleSnapshot {
        let focusText = focusTimerViewModel.isFocusSessionActive ? focusTimerViewModel.formattedRemainingTime : nil
        let sleepText = container.sleepTimerController.isRunning ? container.sleepTimerController.formattedRemainingTime : nil
        return MacWindowTitleFormatter.format(
            soundscapeTitle: studioViewModel.activeSoundscapeTitle,
            isPlaying: studioViewModel.engineState == .playing,
            activeLayerCount: studioViewModel.activeLayerCount,
            focusRemainingText: focusText,
            sleepRemainingText: sleepText,
            destination: splitSelection,
            language: container.languageManager.selectedLanguage
        )
    }

    private func syncMacMenuContextAndNowPlaying() {
        let lang = container.languageManager.selectedLanguage
        let soundscapesList = BuiltInSoundscapeCatalog.allExpandedPresets.map { preset in
            MacMenuContextSnapshot.SoundscapeSummary(
                id: preset.id,
                title: HushBilingualContentCatalog.soundscapeTitle(for: preset, language: lang)
            )
        }
        let layersList = studioViewModel.layers.map { layer in
            MacMenuContextSnapshot.LayerSummary(
                kind: layer.kind,
                title: HushBilingualContentCatalog.soundDisplayName(for: layer.kind, language: lang),
                isActive: !layer.isMuted,
                volumePercent: Int((layer.volume * 100).rounded())
            )
        }
        let snapshot = MacMenuContextSnapshot(
            isPlaying: studioViewModel.engineState == .playing,
            masterVolume: studioViewModel.masterVolume,
            activeSoundscapeID: studioViewModel.activeSoundscapeID,
            activeSoundscapeName: studioViewModel.activeSoundscapeTitle,
            availableSoundscapes: soundscapesList,
            layers: layersList,
            isFocusActive: focusTimerViewModel.isFocusSessionActive,
            isFocusPaused: focusTimerViewModel.phase == .paused,
            isSleepTimerRunning: container.sleepTimerController.isRunning,
            currentThemeID: container.themeManager.currentTheme.themeID,
            currentLanguage: lang,
            activeDestination: splitSelection,
            hasRecordedSessions: focusTimerViewModel.recordedSessionsCount > 0
                || profileViewModel.overview.completedFocusCount > 0
                || profileViewModel.overview.completedSleepCount > 0
        )
        container.menuContextState.updateSnapshot(snapshot)

        let titleSnap = currentWindowTitleSnapshot()
        container.mediaRemoteController.updateNowPlaying(
            MediaRemoteNowPlayingMetadata(
                title: studioViewModel.activeSoundscapeTitle,
                artistOrSubtitle: titleSnap.subtitle,
                isPlaying: studioViewModel.engineState == .playing
            )
        )
    }

    /// 【业务意图】：随应用前后台生命周期切换及时刷新共享容器快照，并消费后台期间入队的扩展命令与重算智能通知。
    /// 【边界条件】：后台切换时主动通知 WidgetKit 刷新时间线及同步连胜提醒。
    /// 【副作用】：同步 App Groups 快照与本地通知队列。
    private func handleScenePhaseChange(_ phase: ScenePhase) async {
        switch phase {
        case .active:
            await drainPendingExtensionCommands()
            await container.widgetSnapshotSynchronizer.syncNow(reloadTimelines: false)
            await container.smartNotificationCoordinator.refreshSchedules()
        case .inactive:
            await container.audioEngine.setSpectrumAnalysisEnabled(false)
            metronomeViewModel.handleSceneEnteredBackground()
        case .background:
            await container.audioEngine.setSpectrumAnalysisEnabled(false)
            metronomeViewModel.handleSceneEnteredBackground()
            persistWindowStateSnapshot()
            await container.widgetSnapshotSynchronizer.syncNow(reloadTimelines: true)
            await container.smartNotificationCoordinator.refreshSchedules()
            await container.backupService.performICloudBackupIfDue(force: false)
        default:
            break
        }
    }

    /// 【业务意图】：解析来自 WidgetKit、锁屏小组件、灵动岛与 Universal Links (`https://hush.soundscape.app/...`) 的统一路由并直达对应页面与工作区。
    /// 【边界条件】：非法或未知 URL 静默忽略；在紧致 Dock 与 iPad 三栏模式下均完成精确落点。
    /// 【副作用】：切换页签/分栏目的地、切换声景或拉起呼吸/成就/主题/数据管理弹窗。
    private func handleDeepLink(_ url: URL) async {
        guard let route = HushDeepLink.parse(url) else { return }
        dismissOnboarding(persistIfNeeded: true)
        switch route {
        case .soundscape(let id, let autoPlay):
            selectedTab = .studio
            splitSelection = .studio
            await studioViewModel.selectSoundscape(byID: id, autoPlay: autoPlay)
            await container.widgetSnapshotSynchronizer.syncNow(reloadTimelines: true)
        case .focus:
            focusTimerViewModel.selectMode(.focus)
            selectedTab = .focus
            splitSelection = .focus
        case .sleep:
            focusTimerViewModel.selectMode(.sleep)
            selectedTab = .focus
            splitSelection = .focus
        case .profile:
            selectedTab = .profile
            splitSelection = .profile
            splitProfileSection = .allDashboard
        case .breathing:
            selectedTab = .focus
            splitSelection = .focus
            focusTimerViewModel.selectMode(.focus)
            focusTimerViewModel.presentBreathingStudio()
        case .achievements:
            selectedTab = .profile
            splitSelection = .achievements
            if activeChrome == .floatingDock {
                profileViewModel.presentAchievementGallery()
            }
        case .themes:
            selectedTab = .profile
            splitSelection = .themeCenter
            if activeChrome == .floatingDock {
                profileViewModel.presentThemeCenter()
            }
        case .stats:
            selectedTab = .profile
            splitSelection = .profile
            splitProfileSection = .trendAnalytics
        case .randomSoundscape(let autoPlay):
            selectedTab = .studio
            splitSelection = .studio
            await studioViewModel.loadInitialState()
            let pool = studioViewModel.soundscapes
            if let picked = pool.randomElement() {
                await studioViewModel.selectSoundscape(byID: picked.id, autoPlay: autoPlay)
                await container.widgetSnapshotSynchronizer.syncNow(reloadTimelines: true)
            }
        case .dataManagement:
            selectedTab = .profile
            splitSelection = .settings
            profileViewModel.presentDataManagement()
        case .explore:
            selectedTab = .explore
            splitSelection = .explore
        case .story(let storyID):
            selectedTab = .explore
            splitSelection = .stories
            if let storyID, let targetStory = container.contentPackRegistry.catalog.storyItem(id: storyID) {
                exploreViewModel.openStory(targetStory)
            } else {
                exploreViewModel.selectSegment(.stories)
                splitSelection = .stories
            }
        }
        persistWindowStateSnapshot()
    }

    private func currentRestorationState() -> HushWindowRestorationState {
        HushWindowRestorationState(
            windowID: windowID,
            selectedTabRawValue: selectedTab.rawValue,
            splitDestinationRawValue: splitSelection.rawValue,
            profileSectionRawValue: splitProfileSection.rawValue,
            focusedSoundscapeID: studioViewModel.activeSoundscapeID,
            focusedSoundscapeName: studioViewModel.activeSoundscapeTitle,
            savedAt: Date()
        )
    }

    private func persistWindowStateSnapshot() {
        let state = currentRestorationState()
        restorationData = HushWindowStateCodec.encode(state)
        container.windowRegistry.registerOrUpdate(state)
    }

    private func applyInitialWindowStateIfNeeded() async {
        guard !hasAppliedWindowRestoration else { return }
        hasAppliedWindowRestoration = true

        if let launchPayload {
            if let dest = IPadWorkspaceDestination(rawValue: launchPayload.destinationRawValue) {
                splitSelection = dest
                selectedTab = dest.correspondingAppTab
            }
            if let targetID = launchPayload.focusedSoundscapeID {
                await studioViewModel.selectSoundscape(byID: targetID, autoPlay: launchPayload.autoPlaySoundscape)
            }
        } else if let data = restorationData, let restored = HushWindowStateCodec.decode(data) {
            windowID = restored.windowID
            await applyRestorationState(restored)
        }
        persistWindowStateSnapshot()
    }

    private func applyRestorationState(_ restored: HushWindowRestorationState) async {
        if let tab = AppTab(rawValue: restored.selectedTabRawValue) {
            selectedTab = tab
        }
        if let dest = IPadWorkspaceDestination(rawValue: restored.splitDestinationRawValue) {
            splitSelection = dest
        }
        if let section = IPadProfileSection(rawValue: restored.profileSectionRawValue) {
            splitProfileSection = section
        }
        if let soundID = restored.focusedSoundscapeID {
            await studioViewModel.selectSoundscape(byID: soundID, autoPlay: false)
        }
    }

    /// 【业务意图】：清空并顺序执行来自共享命令队列的所有挂起扩展指令。
    /// 【边界条件】：队列为空时快速返回。
    /// 【副作用】：逐条执行命令并刷新小组件快照。
    private func drainPendingExtensionCommands() async {
        let pending = container.sharedStore.dequeueAllCommands()
        guard !pending.isEmpty else { return }
        for command in pending {
            await executeExtensionCommand(command)
        }
    }

    /// 【业务意图】：统一分发执行来自 Live Activity 按钮或 Siri 快捷指令的控制命令。
    /// 【边界条件】：保证专注、伴眠与工作室状态协同一致。
    /// 【副作用】：操作计时器、音频引擎与 UI 路由状态。
    private func executeExtensionCommand(_ command: SharedExtensionCommand) async {
        dismissOnboarding(persistIfNeeded: true)
        switch command {
        case .togglePauseResume:
            await focusTimerViewModel.togglePauseOrResumeFromExternal()

        case .stopActiveSession:
            if focusTimerViewModel.isFocusSessionActive {
                await focusTimerViewModel.stopFromExternal()
            } else if container.sleepTimerController.isRunning {
                await container.sleepTimerController.cancel()
            } else {
                await container.audioEngine.stop()
            }

        case .stopPlayback:
            if focusTimerViewModel.isFocusSessionActive {
                await focusTimerViewModel.stopFromExternal()
            } else if container.sleepTimerController.isRunning {
                await container.sleepTimerController.cancel()
            } else {
                await container.audioEngine.stop()
            }

        case .startFocus(let minutes, let soundscapeName):
            selectedTab = .focus
            focusTimerViewModel.selectMode(.focus)
            if let soundscapeName {
                _ = await studioViewModel.selectSoundscape(matchingName: soundscapeName, autoPlay: false)
                await focusTimerViewModel.loadInitialState()
            }
            if let minutes {
                focusTimerViewModel.selectFocusMinutes(minutes)
            }
            await focusTimerViewModel.startFocus()

        case .startSleep(let minutes):
            selectedTab = .focus
            focusTimerViewModel.selectMode(.sleep)
            if let minutes {
                container.sleepTimerController.selectDurationMinutes(minutes)
            }
            await container.sleepTimerController.start(
                minutes: minutes ?? container.sleepTimerController.selectedMinutes,
                soundscapeID: studioViewModel.activeSoundscapeID,
                soundscapeName: studioViewModel.activeSoundscapeTitle,
                fallbackLayers: studioViewModel.layers
            )
        }

        await container.widgetSnapshotSynchronizer.syncNow(reloadTimelines: true)
    }

    /// 【业务意图】：构建手机侧当前进行中计时器的精确镜像快照，供手表同步显示与实时推算剩余进度。
    /// 【边界条件】：专注计时优先于伴眠定时映射；空闲时安全返回 `nil`。
    /// 【副作用】：纯只读构建。
    private func currentWatchActiveSessionSnapshot() -> WatchActiveSessionState? {
        if focusTimerViewModel.phase == .focusing || focusTimerViewModel.phase == .paused {
            let phase: WatchTimerPhase = focusTimerViewModel.phase == .paused ? .paused : .focusing
            let rem = focusTimerViewModel.remainingSeconds
            return WatchActiveSessionState(
                kind: .focus,
                phase: phase,
                origin: .phone,
                totalSeconds: focusTimerViewModel.plannedSeconds,
                remainingSeconds: rem,
                targetEndDate: phase == .focusing ? Date().addingTimeInterval(TimeInterval(rem)) : nil,
                soundscapeID: focusTimerViewModel.boundSoundscapeID,
                soundscapeName: focusTimerViewModel.boundSoundscapeName
            )
        }
        if container.sleepTimerController.isRunning {
            let phase: WatchTimerPhase = container.sleepTimerController.phase == .fadingOut ? .fadingOut : .sleeping
            let rem = container.sleepTimerController.remainingSeconds
            return WatchActiveSessionState(
                kind: .sleep,
                phase: phase,
                origin: .phone,
                totalSeconds: container.sleepTimerController.totalSeconds,
                remainingSeconds: rem,
                targetEndDate: Date().addingTimeInterval(TimeInterval(rem)),
                soundscapeID: container.sleepTimerController.activeSoundscapeID,
                soundscapeName: container.sleepTimerController.activeSoundscapeName
            )
        }
        return nil
    }

    /// 【业务意图】：执行来自 Apple Watch 的实时或离线队列遥控动作（切换播控/切声景/调音量/启停专注或伴眠）。
    /// 【边界条件】：手表启动专注或伴眠时同步联动带起手机声景工作室或睡眠控制器。
    /// 【副作用】：调度工作室音频、专注计时器与睡眠控制器。
    private func executeWatchRemoteCommand(_ command: WatchRemoteCommand) async {
        dismissOnboarding(persistIfNeeded: true)
        switch command {
        case .togglePhonePlayback:
            await studioViewModel.toggleMasterPlayback()

        case .playSoundscape(let id, let name):
            selectedTab = .studio
            let found = await studioViewModel.selectSoundscape(matchingName: name, autoPlay: true)
            if !found {
                await studioViewModel.selectSoundscape(byID: id, autoPlay: true)
            }

        case .stopPhonePlayback:
            await studioViewModel.stopPlayback()

        case .setPhoneMasterVolume(let volume):
            await studioViewModel.setMasterVolume(volume)

        case .startFocus(let minutes, let soundscapeID, let soundscapeName):
            selectedTab = .focus
            focusTimerViewModel.selectMode(.focus)
            if let soundscapeID {
                await studioViewModel.selectSoundscape(byID: soundscapeID, autoPlay: false)
            } else if let soundscapeName {
                _ = await studioViewModel.selectSoundscape(matchingName: soundscapeName, autoPlay: false)
            }
            await focusTimerViewModel.loadInitialState()
            focusTimerViewModel.selectFocusMinutes(minutes)
            await focusTimerViewModel.startFocus()

        case .pauseFocus:
            if focusTimerViewModel.phase == .focusing {
                await focusTimerViewModel.pauseFocus()
            }

        case .resumeFocus:
            if focusTimerViewModel.phase == .paused {
                await focusTimerViewModel.resumeFocus()
            }

        case .stopFocus:
            if focusTimerViewModel.isFocusSessionActive {
                await focusTimerViewModel.stopFromExternal()
            }

        case .startSleep(let minutes, let soundscapeID, let soundscapeName):
            selectedTab = .focus
            focusTimerViewModel.selectMode(.sleep)
            if let soundscapeID {
                await studioViewModel.selectSoundscape(byID: soundscapeID, autoPlay: true)
            } else if let soundscapeName {
                _ = await studioViewModel.selectSoundscape(matchingName: soundscapeName, autoPlay: true)
            }
            container.sleepTimerController.selectDurationMinutes(minutes)
            await container.sleepTimerController.start(
                minutes: minutes,
                soundscapeID: studioViewModel.activeSoundscapeID,
                soundscapeName: studioViewModel.activeSoundscapeTitle,
                fallbackLayers: studioViewModel.layers
            )

        case .stopSleep:
            if container.sleepTimerController.isRunning {
                await container.sleepTimerController.cancel()
            }

        case .requestFullStateSync, .reportWatchCompletedSession:
            break
        }
        await container.widgetSnapshotSynchronizer.syncNow(reloadTimelines: true)
    }

    /// 【业务意图】：关闭首次启动引导浮层并无缝衔接已预载默认声景的工作室主界面。
    /// 【边界条件】：通过 Deep Link 或 Siri 快捷指令直达时自动写入已完成标记；尊重系统 Reduce Motion 设置。
    /// 【副作用】：更新 `isOnboardingPresented` 并在需要时写入偏好存储。
    private func dismissOnboarding(persistIfNeeded: Bool) {
        if persistIfNeeded {
            var prefs = container.preferencesRepository.load()
            if !prefs.hasCompletedOnboarding {
                prefs.hasCompletedOnboarding = true
                container.preferencesRepository.save(prefs)
            }
        }
        guard isOnboardingPresented else { return }
        if reduceMotion {
            isOnboardingPresented = false
        } else {
            withAnimation(.easeOut(duration: 0.28)) {
                isOnboardingPresented = false
            }
        }
    }
}

/// 【职责说明】：辅助容器视图，在 `.measureHushAdaptiveLayout()` 作用域内部读取实测 `HushLayoutMetrics` 并回传给主外壳切换逻辑。
/// 【设计模式】：环境桥接容器（Environment Reader Bridge View）。
/// 【设计原则】：遵循单一职责原则(SRP)。
private struct AdaptiveRootShellContainer<Content: View>: View {
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    private let content: (HushLayoutMetrics) -> Content

    init(@ViewBuilder content: @escaping (HushLayoutMetrics) -> Content) {
        self.content = content
    }

    var body: some View {
        content(layoutMetrics)
    }
}

private extension Notification.Name {
    static let hushOpenMetronomeSplitDestination = Notification.Name("com.hush.openMetronomeSplitDestination")
    static let hushOpenRadioSplitDestination = Notification.Name("com.hush.openRadioSplitDestination")
    static let hushOpenSoundBathSplitDestination = Notification.Name("com.hush.openSoundBathSplitDestination")
    static let hushOpenMarketSplitDestination = Notification.Name("com.hush.openMarketSplitDestination")
    static let hushOpenFocusGrowthSplitDestination = Notification.Name("com.hush.openFocusGrowthSplitDestination")
    static let hushOpenSeasonalSplitDestination = Notification.Name("com.hush.openSeasonalSplitDestination")
}
