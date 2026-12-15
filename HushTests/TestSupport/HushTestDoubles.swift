import Foundation
import os
@testable import Hush

/// 【职责说明】：全工程共享的程序化音频引擎测试替身，完整记录启停、混音应用、主音量、淡出、混响、节拍器与频谱抽取调用轨迹。
/// 【设计模式】：测试间谍（Test Spy），隔离底层硬件渲染图以便高频单元测试。
/// 【设计原则】：遵循依赖倒置原则(DIP)与 Swift 6 `actor` 无数据竞争并发安全原则。
public actor SharedTestAudioEngineSpy: AudioEngineControlling {
    public private(set) var startCallCount: Int = 0
    public private(set) var pauseCallCount: Int = 0
    public private(set) var stopCallCount: Int = 0
    public private(set) var completionChimeCount: Int = 0
    public private(set) var fadeOutDurations: [Int] = []
    public private(set) var appliedLayersHistory: [[SoundLayer]] = []
    public private(set) var reverbConfigs: [ReverbBusConfig] = []
    public private(set) var appliedMetronomeConfigs: [MetronomeKernelConfig] = []
    public private(set) var metronomeStartCount: Int = 0
    public private(set) var metronomeStopCount: Int = 0
    public private(set) var spectrumEnabledHistory: [Bool] = []
    public var shouldThrowOnStart: Bool = false

    private var lifecycleState: AudioEngineLifecycleState = .idle
    private var masterVolumeValue: Double = 0.85
    private var activeLayersCountValue: Int = 0
    private var continuations: [UUID: AsyncStream<AudioEngineSnapshot>.Continuation] = [:]

    private let telemetryLock = OSAllocatedUnfairLock<MetronomeBeatTelemetry>(initialState: .initial)
    private let spectrumLock = OSAllocatedUnfairLock<AudioSpectrumFrame>(initialState: .silent)

    public init() {}

    public func setStartFailure(_ shouldFail: Bool) {
        shouldThrowOnStart = shouldFail
    }

    public func start() async throws {
        startCallCount += 1
        if shouldThrowOnStart {
            throw HushError.audioEngineUnavailable("SharedTestAudioEngineSpy 模拟启动失败")
        }
        lifecycleState = .playing
        broadcastSnapshot()
    }

    public func pause() async {
        pauseCallCount += 1
        if lifecycleState == .playing || lifecycleState == .fadingOut {
            lifecycleState = .paused
            broadcastSnapshot()
        }
    }

    public func stop() async {
        stopCallCount += 1
        lifecycleState = .idle
        broadcastSnapshot()
    }

    public func applyLayers(_ layers: [SoundLayer]) async {
        appliedLayersHistory.append(layers)
        activeLayersCountValue = layers.filter { !$0.isMuted }.count
        broadcastSnapshot()
    }

    public func setMasterVolume(_ volume: Double) async {
        masterVolumeValue = min(max(volume, 0.0), 1.0)
        broadcastSnapshot()
    }

    public func fadeOutAndStop(durationSeconds: Int) async {
        fadeOutDurations.append(durationSeconds)
        lifecycleState = durationSeconds <= 0 ? .idle : .fadingOut
        broadcastSnapshot()
        if durationSeconds > 0 {
            lifecycleState = .idle
            broadcastSnapshot()
        }
    }

    public func playCompletionChime() async {
        completionChimeCount += 1
    }

    public func setReverbConfig(_ config: ReverbBusConfig) async {
        reverbConfigs.append(config)
    }

    public func applyMetronomeConfig(_ config: MetronomeKernelConfig) async {
        appliedMetronomeConfigs.append(config)
    }

    public func startMetronome() async throws {
        metronomeStartCount += 1
        if shouldThrowOnStart {
            throw HushError.audioEngineUnavailable("节拍器总线模拟启动失败")
        }
    }

    public func stopMetronome() async {
        metronomeStopCount += 1
    }

    public nonisolated func updateStubTelemetry(_ telemetry: MetronomeBeatTelemetry) {
        telemetryLock.withLock { $0 = telemetry }
    }

    public nonisolated func latestMetronomeTelemetry() -> MetronomeBeatTelemetry {
        telemetryLock.withLock { $0 }
    }

    public func setSpectrumAnalysisEnabled(_ enabled: Bool) async {
        spectrumEnabledHistory.append(enabled)
    }

    public nonisolated func updateStubSpectrumFrame(_ frame: AudioSpectrumFrame) {
        spectrumLock.withLock { $0 = frame }
    }

    public nonisolated func captureSpectrumFrame(bandCount: Int) -> AudioSpectrumFrame {
        _ = bandCount
        return spectrumLock.withLock { $0 }
    }

    public func currentSnapshot() async -> AudioEngineSnapshot {
        AudioEngineSnapshot(
            state: lifecycleState,
            masterVolume: masterVolumeValue,
            activeLayerCount: activeLayersCountValue,
            sampleRate: 48_000
        )
    }

    public func snapshotStream() async -> AsyncStream<AudioEngineSnapshot> {
        let token = UUID()
        let current = await currentSnapshot()
        return AsyncStream { continuation in
            continuations[token] = continuation
            continuation.yield(current)
            continuation.onTermination = { [weak self] _ in
                Task {
                    await self?.removeContinuation(token: token)
                }
            }
        }
    }

    private func removeContinuation(token: UUID) {
        continuations.removeValue(forKey: token)
    }

    private func broadcastSnapshot() {
        let snapshot = AudioEngineSnapshot(
            state: lifecycleState,
            masterVolume: masterVolumeValue,
            activeLayerCount: activeLayersCountValue,
            sampleRate: 48_000
        )
        for continuation in continuations.values {
            continuation.yield(snapshot)
        }
    }
}

/// 【职责说明】：全内存声景持久化仓储测试替身，支持预设种子、故障注入与全操作幂等性验证。
/// 【设计模式】：内存仓储替身（In-Memory Repository Double）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与接口隔离原则(ISP)。
public actor SharedTestSoundscapeRepository: SoundscapeRepository {
    private var storage: [UUID: Soundscape] = [:]
    public var shouldFailOperations: Bool = false

    public init(initial: [Soundscape] = []) {
        for item in initial {
            storage[item.id] = item
        }
    }

    public func setShouldFail(_ fail: Bool) {
        shouldFailOperations = fail
    }

    public func fetchAll() async throws -> [Soundscape] {
        if shouldFailOperations { throw HushError.persistenceFailure("声景读取失败") }
        return storage.values.sorted { $0.createdAt < $1.createdAt }
    }

    public func fetch(id: UUID) async throws -> Soundscape? {
        if shouldFailOperations { throw HushError.persistenceFailure("声景查询失败") }
        return storage[id]
    }

    public func save(_ soundscape: Soundscape) async throws {
        if shouldFailOperations { throw HushError.persistenceFailure("声景写入失败") }
        storage[soundscape.id] = soundscape
    }

    public func delete(id: UUID) async throws {
        if shouldFailOperations { throw HushError.persistenceFailure("声景删除失败") }
        storage.removeValue(forKey: id)
    }
}

/// 【职责说明】：全内存专注/睡眠/呼吸/声浴/节奏会话仓储测试替身，用于快速归档与备份还原测试。
/// 【设计模式】：内存仓储替身（In-Memory Repository Double）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 并发安全原则。
public actor SharedTestFocusSessionRepository: FocusSessionRepository {
    private var storage: [UUID: FocusSession] = [:]
    public var shouldFailWrites: Bool = false

    public init(initial: [FocusSession] = []) {
        for s in initial {
            storage[s.id] = s
        }
    }

    public func setShouldFailWrites(_ fail: Bool) {
        shouldFailWrites = fail
    }

    public func fetchRecent(limit: Int) async throws -> [FocusSession] {
        guard limit > 0 else { return [] }
        let sorted = try await fetchAll()
        return Array(sorted.prefix(limit))
    }

    public func fetchAll() async throws -> [FocusSession] {
        storage.values.sorted { $0.startedAt > $1.startedAt }
    }

    public func save(_ session: FocusSession) async throws {
        if shouldFailWrites { throw HushError.persistenceFailure("会话保存异常") }
        storage[session.id] = session
    }

    public func delete(id: UUID) async throws {
        storage.removeValue(forKey: id)
    }

    public func deleteAll() async throws {
        storage.removeAll()
    }
}

/// 【职责说明】：全内存自定义声音配方仓储测试替身。
/// 【设计模式】：内存仓储替身（In-Memory Repository Double）。
/// 【设计原则】：遵循依赖倒置原则(DIP)。
public actor SharedTestCustomSoundRepository: CustomSoundRepository {
    private var storage: [UUID: CustomSound] = [:]

    public init(initial: [CustomSound] = []) {
        for item in initial {
            storage[item.id] = item
        }
    }

    public func fetchAll() async throws -> [CustomSound] {
        storage.values.sorted { $0.updatedAt > $1.updatedAt }
    }

    public func fetch(id: UUID) async throws -> CustomSound? {
        storage[id]
    }

    public func save(_ sound: CustomSound) async throws {
        storage[sound.id] = sound
    }

    public func delete(id: UUID) async throws {
        storage.removeValue(forKey: id)
    }
}

/// 【职责说明】：全内存多日疗愈计划进度仓储测试替身。
/// 【设计模式】：内存仓储替身（In-Memory Repository Double）。
/// 【设计原则】：遵循依赖倒置原则(DIP)。
public actor SharedTestHealingProgramRepository: HealingProgramProgressRepository {
    private var storage: [String: ProgramEnrollmentRecord] = [:]

    public init(initial: [ProgramEnrollmentRecord] = []) {
        for rec in initial {
            storage[rec.programID] = rec
        }
    }

    public func fetchAll() async throws -> [ProgramEnrollmentRecord] {
        storage.values.sorted { $0.startedAt > $1.startedAt }
    }

    public func fetch(programID: String) async throws -> ProgramEnrollmentRecord? {
        storage[programID]
    }

    public func save(_ record: ProgramEnrollmentRecord) async throws {
        storage[record.programID] = record
    }

    public func delete(programID: String) async throws {
        storage.removeValue(forKey: programID)
    }
}

/// 【职责说明】：全内存成就解锁档案仓储测试替身，保持首次解锁时间幂等语义。
/// 【设计模式】：内存仓储替身（In-Memory Repository Double）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public actor SharedTestAchievementRepository: AchievementRepository {
    private var storage: [AchievementID: AchievementUnlockRecord] = [:]

    public init(initial: [AchievementUnlockRecord] = []) {
        for rec in initial {
            storage[rec.achievementID] = rec
        }
    }

    public func fetchAllUnlocks() async throws -> [AchievementUnlockRecord] {
        storage.values.sorted { $0.unlockedAt > $1.unlockedAt }
    }

    public func saveUnlock(_ record: AchievementUnlockRecord) async throws {
        if storage[record.achievementID] == nil {
            storage[record.achievementID] = record
        }
    }

    public func markCelebrated(id: AchievementID) async throws {
        guard var existing = storage[id] else { return }
        existing.hasBeenCelebrated = true
        storage[id] = existing
    }

    public func deleteAll() async throws {
        storage.removeAll()
    }
}

/// 【职责说明】：线程安全内存偏好设置仓储测试替身。
/// 【设计模式】：内存仓储替身（In-Memory Preferences Double）。
/// 【设计原则】：遵循依赖倒置原则(DIP)。
public final class SharedTestPreferencesRepository: PreferencesRepository, @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<AppPreferences>(initialState: .default)
    public private(set) var saveCount: Int = 0

    public init(initial: AppPreferences = .default) {
        lock.withLock { $0 = initial }
    }

    public func load() -> AppPreferences {
        lock.withLock { $0 }
    }

    public func save(_ preferences: AppPreferences) {
        lock.withLock { $0 = preferences }
        saveCount += 1
    }
}

/// 【职责说明】：确定性步进测试时钟，避免计时器单测依赖真实挂钟休眠导致的抖动与慢测。
/// 【设计模式】：确定性虚拟时钟（Deterministic Virtual Clock）。
/// 【设计原则】：遵循单一职责原则(SRP)与里氏替换原则(LSP)。
public final class SharedTestClock: TimerClockProtocol, @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<Date>(initialState: Date(timeIntervalSince1970: 1_760_000_000))
    private let historyLock = OSAllocatedUnfairLock<[Double]>(initialState: [])

    public init(initialDate: Date = Date(timeIntervalSince1970: 1_760_000_000)) {
        lock.withLock { $0 = initialDate }
    }

    public func now() -> Date {
        lock.withLock { $0 }
    }

    public func advance(seconds: Double) {
        lock.withLock { $0 = $0.addingTimeInterval(seconds) }
    }

    public func sleep(seconds: Double) async throws {
        try Task.checkCancellation()
        historyLock.withLock { $0.append(seconds) }
        advance(seconds: seconds)
    }

    public var recordedSleepIntervals: [Double] {
        historyLock.withLock { $0 }
    }
}

/// 【职责说明】：本地通知调度间谍，记录分类注册、授权配置与待触发排程列表。
/// 【设计模式】：测试间谍（Test Spy）。
/// 【设计原则】：遵循依赖倒置原则(DIP)。
public actor SharedTestNotificationScheduler: NotificationCenterScheduling {
    public private(set) var registerCategoriesCount: Int = 0
    public private(set) var requestAuthCount: Int = 0
    public private(set) var scheduledPlans: [ScheduledNotificationPlan] = []
    public var permissionStatus: NotificationPermissionStatus
    public var authorizationGrantedResult: Bool
    public var shouldThrowOnReplace: Bool = false

    public init(
        permissionStatus: NotificationPermissionStatus = .authorized,
        authorizationGrantedResult: Bool = true
    ) {
        self.permissionStatus = permissionStatus
        self.authorizationGrantedResult = authorizationGrantedResult
    }

    public func setPermission(_ status: NotificationPermissionStatus, grantResult: Bool = true) {
        self.permissionStatus = status
        self.authorizationGrantedResult = grantResult
    }

    public func registerCategories() async {
        registerCategoriesCount += 1
    }

    public func authorizationStatus() async -> NotificationPermissionStatus {
        permissionStatus
    }

    public func requestAuthorization() async -> Bool {
        requestAuthCount += 1
        permissionStatus = authorizationGrantedResult ? .authorized : .denied
        return authorizationGrantedResult
    }

    public func replaceScheduledReminders(with plans: [ScheduledNotificationPlan]) async throws {
        if shouldThrowOnReplace {
            throw HushError.persistenceFailure("通知队列刷新模拟失败")
        }
        scheduledPlans = plans
    }

    public func removeAllReminders() async {
        scheduledPlans.removeAll()
    }

    public func pendingReminderCount() async -> Int {
        scheduledPlans.count
    }
}

/// 【职责说明】：触觉反馈采集桩，供主线程单测精确核对交互与呼吸引导震动序列。
/// 【设计模式】：测试间谍（Test Spy）。
/// 【设计原则】：遵循单一职责原则(SRP)。
@MainActor
public final class SharedTestSensoryFeedback: SensoryFeedbackProviding {
    public private(set) var events: [TactileEvent] = []

    public init() {}

    public func trigger(_ event: TactileEvent) {
        events.append(event)
    }

    public func reset() {
        events.removeAll()
    }
}

/// 【职责说明】：StoreKit 2 客户端全分支测试桩，支持模拟购买成功、待决、取消、验证失败及撤销事件流。
/// 【设计模式】：可控状态测试桩（Programmable StoreKit Stub）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与全分支可测性原则。
public actor SharedTestStoreKitClient: StoreKitClientProtocol {
    public var productsToReturn: [HushProductDescriptor]
    public var shouldThrowFetchError: Bool = false
    public var shouldThrowRestoreError: Bool = false
    public var nextPurchaseResult: HushPurchaseResult = .purchased(.creatorLifetime)
    public var verifiedEntitlements: Set<HushProductID> = []
    private var updateContinuations: [UUID: AsyncStream<Set<HushProductID>>.Continuation] = [:]

    public init(
        productsToReturn: [HushProductDescriptor] = HushProductID.allCases.map(\.fallbackDescriptor),
        verifiedEntitlements: Set<HushProductID> = []
    ) {
        self.productsToReturn = productsToReturn
        self.verifiedEntitlements = verifiedEntitlements
    }

    public func configureFetchFailure(_ fail: Bool) {
        shouldThrowFetchError = fail
    }

    public func configurePurchaseResult(_ result: HushPurchaseResult) {
        nextPurchaseResult = result
    }

    public func configureVerifiedEntitlements(_ entitlements: Set<HushProductID>) {
        verifiedEntitlements = entitlements
    }

    public func configureRestoreFailure(_ fail: Bool) {
        shouldThrowRestoreError = fail
    }

    public func pushEntitlementUpdate(_ newEntitlements: Set<HushProductID>) {
        verifiedEntitlements = newEntitlements
        for continuation in updateContinuations.values {
            continuation.yield(newEntitlements)
        }
    }

    public func fetchProducts(ids: [HushProductID]) async throws -> [HushProductDescriptor] {
        if shouldThrowFetchError {
            throw HushError.persistenceFailure("StoreKit 商品拉取网络错误")
        }
        return productsToReturn.filter { ids.contains($0.productID) }
    }

    public func purchase(productID: HushProductID) async throws -> HushPurchaseResult {
        switch nextPurchaseResult {
        case .purchased(let boughtID):
            verifiedEntitlements.insert(boughtID)
            return .purchased(boughtID)
        case .pending, .cancelled, .failed:
            return nextPurchaseResult
        }
    }

    public func restorePurchases() async throws -> Set<HushProductID> {
        if shouldThrowRestoreError {
            throw HushError.persistenceFailure("App Store 恢复购买失败")
        }
        return verifiedEntitlements
    }

    public func currentVerifiedEntitlements() async -> Set<HushProductID> {
        verifiedEntitlements
    }

    public nonisolated func entitlementUpdatesStream() -> AsyncStream<Set<HushProductID>> {
        let token = UUID()
        return AsyncStream { continuation in
            Task {
                await self.registerUpdateContinuation(token: token, continuation: continuation)
            }
            continuation.onTermination = { [weak self] _ in
                Task {
                    await self?.removeUpdateContinuation(token: token)
                }
            }
        }
    }

    private func registerUpdateContinuation(token: UUID, continuation: AsyncStream<Set<HushProductID>>.Continuation) {
        updateContinuations[token] = continuation
    }

    private func removeUpdateContinuation(token: UUID) {
        updateContinuations.removeValue(forKey: token)
    }
}

/// 【职责说明】：Apple HealthKit 客户端测试桩，精确覆盖未决定/已授权/已拒绝/设备不支持四态与去重样本写入。
/// 【设计模式】：可控健康服务测试桩（Programmable HealthKit Stub）。
/// 【设计原则】：遵循依赖倒置原则(DIP)。
public actor SharedTestHealthKitClient: HealthKitClientProtocol {
    public let availableFlag: Bool
    public var authState: HealthAuthorizationState
    public var requestResultState: HealthAuthorizationState
    public private(set) var savedSamples: [HealthSampleDescriptor] = []
    public var shouldFailSave: Bool = false
    public var summaryToReturn: HealthMonthlySummary = .empty

    public init(
        available: Bool = true,
        authState: HealthAuthorizationState = .authorized,
        requestResultState: HealthAuthorizationState = .authorized
    ) {
        self.availableFlag = available
        self.authState = authState
        self.requestResultState = requestResultState
    }

    public func setAuthState(_ state: HealthAuthorizationState, requestResult: HealthAuthorizationState? = nil) {
        self.authState = state
        if let requestResult {
            self.requestResultState = requestResult
        }
    }

    public func setShouldFailSave(_ fail: Bool) {
        shouldFailSave = fail
    }

    public func setSummary(_ summary: HealthMonthlySummary) {
        summaryToReturn = summary
    }

    public nonisolated func isHealthDataAvailable() -> Bool {
        availableFlag
    }

    public func currentAuthorizationState() async -> HealthAuthorizationState {
        availableFlag ? authState : .unavailable
    }

    public func requestAuthorization() async -> HealthAuthorizationState {
        guard availableFlag else { return .unavailable }
        authState = requestResultState
        return authState
    }

    public func saveSample(_ sample: HealthSampleDescriptor) async throws {
        if shouldFailSave {
            throw HushError.persistenceFailure("HealthKit 写入被拒绝")
        }
        if !savedSamples.contains(where: { $0.externalUUID == sample.externalUUID }) {
            savedSamples.append(sample)
        }
    }

    public func fetchMonthlySummary(referenceDate: Date, calendar: Calendar) async throws -> HealthMonthlySummary {
        _ = referenceDate
        _ = calendar
        return summaryToReturn
    }
}

/// 【职责说明】：内存级 iCloud Drive 备份存储替身，支持模拟离线与滚动保留策略验证。
/// 【设计模式】：内存云盘替身（In-Memory Cloud Backup Store）。
/// 【设计原则】：遵循依赖倒置原则(DIP)。
public actor SharedTestCloudBackupStore: HushCloudBackupStoring {
    public var state: HushICloudAvailabilityState = .available
    private var entries: [(entry: HushCloudBackupEntry, data: Data)] = []
    private let maxRetained: Int

    public init(state: HushICloudAvailabilityState = .available, maxRetained: Int = 5) {
        self.state = state
        self.maxRetained = max(1, maxRetained)
    }

    public func setAvailability(_ newState: HushICloudAvailabilityState) {
        self.state = newState
    }

    public func availabilityState() async -> HushICloudAvailabilityState {
        state
    }

    public func saveBackupData(_ data: Data, fileName: String) async throws -> HushCloudBackupEntry {
        guard state == .available else { throw HushBackupError.iCloudUnavailable }
        let entry = HushCloudBackupEntry(
            fileName: fileName,
            fileURL: URL(fileURLWithPath: "/tmp/\(fileName)"),
            createdAt: Date(),
            sizeBytes: data.count
        )
        entries.removeAll { $0.entry.fileName == fileName }
        entries.insert((entry, data), at: 0)
        if entries.count > maxRetained {
            entries = Array(entries.prefix(maxRetained))
        }
        return entry
    }

    public func listBackups() async -> [HushCloudBackupEntry] {
        guard state == .available else { return [] }
        return entries.map(\.entry)
    }

    public func loadBackupData(fileName: String) async throws -> Data {
        guard state == .available else { throw HushBackupError.iCloudUnavailable }
        guard let found = entries.first(where: { $0.entry.fileName == fileName }) else {
            throw HushBackupError.cloudFileNotFound(fileName)
        }
        return found.data
    }

    public func deleteBackup(fileName: String) async throws {
        entries.removeAll { $0.entry.fileName == fileName }
    }
}

/// 【职责说明】：跨模块领域事件总线间谍，既可完整转发事件流又可顺序断言所有发布事件。
/// 【设计模式】：观察者记录总线（Event Bus Spy）。
/// 【设计原则】：遵循依赖倒置原则(DIP)。
public actor SharedTestDomainEventBus: DomainEventBusProtocol {
    public private(set) var publishedEvents: [HushDomainEvent] = []
    private var continuations: [UUID: AsyncStream<HushDomainEvent>.Continuation] = [:]

    public init() {}

    public func publish(_ event: HushDomainEvent) async {
        publishedEvents.append(event)
        for c in continuations.values {
            c.yield(event)
        }
    }

    public func events() async -> AsyncStream<HushDomainEvent> {
        let token = UUID()
        return AsyncStream { continuation in
            continuations[token] = continuation
            continuation.onTermination = { [weak self] _ in
                Task { await self?.remove(token: token) }
            }
        }
    }

    private func remove(token: UUID) {
        continuations.removeValue(forKey: token)
    }
}
