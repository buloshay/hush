import Foundation
#if canImport(HealthKit)
import HealthKit
#endif

/// 【职责说明】：watchOS 端健康数据授权状态枚举，清晰区分不可用、未申请、已启用及已拒绝/降级状态。
/// 【设计模式】：状态枚举（Authorization State Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum WatchHealthAuthState: String, Codable, Equatable, Sendable {
    /// 硬件不支持健康数据
    case unavailable
    /// 尚未请求读写权限
    case notDetermined
    /// 用户已完成授权引导，可直接静默写入正念与卧床记录
    case authorized
    /// 用户拒绝权限或主动停用（功能保持正常运行，仅跳过健康写入）
    case denied
}

/// 【职责说明】：封装待写入 Apple Health 的脱敏单次手表健康样本描述值对象，彻底隔离具体 `HKCategorySample` 以利单元测试断言。
/// 【设计模式】：数据传输值对象（DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与值语义并发安全原则。
public struct WatchHealthSamplePayload: Equatable, Sendable {
    /// 写入健康类型区分（正念 / 卧床）
    public enum Kind: String, Equatable, Sendable {
        case mindfulSession
        case sleepInBed
    }

    public let externalUUID: UUID
    public let kind: Kind
    public let startedAt: Date
    public let endedAt: Date

    /// 样本持续秒数
    public var durationSeconds: TimeInterval {
        max(0, endedAt.timeIntervalSince(startedAt))
    }

    /// 【业务意图】：构造一条已映射好的健康样本载荷。
    /// 【边界条件】：保证 `endedAt >= startedAt`。
    /// 【副作用】：纯值构造。
    public init(externalUUID: UUID, kind: Kind, startedAt: Date, endedAt: Date) {
        self.externalUUID = externalUUID
        self.kind = kind
        self.startedAt = startedAt
        self.endedAt = max(startedAt, endedAt)
    }

    /// 【业务意图】：按与主应用一致的业务规则，将腕上 `WatchSessionRecordSummary` 纯函数映射为 HealthKit 样本载荷；不足 60 秒短试水过滤丢弃。
    /// 【边界条件】：专注/呼吸映射 `.mindfulSession`，伴眠映射 `.sleepInBed`；小于 60s 返回 `nil`。
    /// 【副作用】：纯映射函数，无任何持久化操作。
    public static func map(from record: WatchSessionRecordSummary) -> WatchHealthSamplePayload? {
        guard record.durationSeconds >= 60 else { return nil }
        let start = record.startedAt
        let end = max(start.addingTimeInterval(TimeInterval(record.durationSeconds)), record.endedAt)
        let mappedKind: Kind = switch record.kind {
        case .focus, .breathing: .mindfulSession
        case .sleep: .sleepInBed
        }
        return WatchHealthSamplePayload(
            externalUUID: record.id,
            kind: mappedKind,
            startedAt: start,
            endedAt: end
        )
    }
}

/// 【职责说明】：watchOS 端直写 Apple Health 的服务抽象协议（完全脱离 iPhone 独立直写）。
/// 【设计模式】：依赖倒置端口协议（HealthKit Port Protocol）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与接口隔离原则(ISP)。
public protocol WatchHealthKitProtocol: Sendable {
    /// 当前运行设备是否支持 HealthKit
    func isHealthDataAvailable() -> Bool
    /// 当前是否已申请或处于已授权态
    func currentAuthorizationState() async -> WatchHealthAuthState
    /// 触发系统 watchOS HealthKit 读写授权面板
    func requestAuthorization() async -> WatchHealthAuthState
    /// 将已映射的样本直接持久化至手表端健康存储（以 `externalUUID` 防重）
    func saveSample(_ sample: WatchHealthSamplePayload) async throws
}

/// 【职责说明】：基于 `HealthKit.HKHealthStore` 的 watchOS 原生直写适配器，支持手腕端脱离手机直接写入 `.mindfulSession` 与 `.sleepAnalysis(.inBed)`。
/// 【设计模式】：硬件适配器模式（Adapter Pattern）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 异步桥接安全原则。
public final class AppleWatchHealthKitAdapter: WatchHealthKitProtocol, @unchecked Sendable {
    private let userDefaults: UserDefaults
    private let promptFlagKey = "com.hush.watch.healthPrompted.v1"

    /// 【业务意图】：构造 watchOS 原生 HealthKit 适配器。
    /// 【边界条件】：可注入隔离 `UserDefaults` 测试提示标记。
    /// 【副作用】：无副作用。
    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    public func isHealthDataAvailable() -> Bool {
        #if canImport(HealthKit)
        return HKHealthStore.isHealthDataAvailable()
        #else
        return false
        #endif
    }

    public func currentAuthorizationState() async -> WatchHealthAuthState {
        #if canImport(HealthKit)
        guard HKHealthStore.isHealthDataAvailable(),
              let mindful = HKObjectType.categoryType(forIdentifier: .mindfulSession),
              let sleep = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            return .unavailable
        }
        let store = HKHealthStore()
        let statusM = store.authorizationStatus(for: mindful)
        let statusS = store.authorizationStatus(for: sleep)
        if statusM == .sharingAuthorized || statusS == .sharingAuthorized {
            return .authorized
        }
        if statusM == .notDetermined && statusS == .notDetermined && !userDefaults.bool(forKey: promptFlagKey) {
            return .notDetermined
        }
        return .denied
        #else
        return .unavailable
        #endif
    }

    public func requestAuthorization() async -> WatchHealthAuthState {
        #if canImport(HealthKit)
        guard HKHealthStore.isHealthDataAvailable(),
              let mindful = HKObjectType.categoryType(forIdentifier: .mindfulSession),
              let sleep = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            return .unavailable
        }
        let store = HKHealthStore()
        let types: Set<HKSampleType> = [mindful, sleep]
        let granted: Bool = await withCheckedContinuation { continuation in
            store.requestAuthorization(toShare: types, read: types) { success, _ in
                continuation.resume(returning: success)
            }
        }
        userDefaults.set(true, forKey: promptFlagKey)
        if !granted {
            return .denied
        }
        return await currentAuthorizationState()
        #else
        return .unavailable
        #endif
    }

    public func saveSample(_ sample: WatchHealthSamplePayload) async throws {
        #if canImport(HealthKit)
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let store = HKHealthStore()
        let metadata: [String: Any] = [
            HKMetadataKeyExternalUUID: sample.externalUUID.uuidString,
            "HushSourceDevice": "AppleWatch"
        ]

        let categorySample: HKCategorySample?
        switch sample.kind {
        case .mindfulSession:
            guard let type = HKObjectType.categoryType(forIdentifier: .mindfulSession) else { return }
            categorySample = HKCategorySample(
                type: type,
                value: HKCategoryValue.notApplicable.rawValue,
                start: sample.startedAt,
                end: sample.endedAt,
                metadata: metadata
            )
        case .sleepInBed:
            guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return }
            categorySample = HKCategorySample(
                type: type,
                value: HKCategoryValueSleepAnalysis.inBed.rawValue,
                start: sample.startedAt,
                end: sample.endedAt,
                metadata: metadata
            )
        }

        guard let hkSample = categorySample else { return }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            store.save(hkSample) { _, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
        #endif
    }
}

/// 【职责说明】：统筹手表端完成会话时的 HealthKit 直写授权门控、短样本过滤及静默容错调度器。
/// 【设计模式】：应用服务协调器（Coordinator Service）。
/// 【设计原则】：遵循单一职责原则(SRP)与优雅降级原则（健康写入失败不破坏计时体验）。
@MainActor
@Observable
public final class WatchHealthWriteCoordinator {
    private let client: WatchHealthKitProtocol
    private let userDefaults: UserDefaults
    private static let enabledKey = "com.hush.watch.healthSyncEnabled.v1"

    public private(set) var authState: WatchHealthAuthState = .notDetermined
    public private(set) var isSyncEnabled: Bool
    public private(set) var writtenSampleUUIDs: Set<UUID> = []

    /// 【业务意图】：构造手表端 HealthKit 直写协调器。
    /// 【边界条件】：默认采用本地 `UserDefaults` 存储开关偏好；单测支持传入隔离 `UserDefaults`。
    /// 【副作用】：读取本地开关状态。
    public init(client: WatchHealthKitProtocol, userDefaults: UserDefaults = .standard) {
        self.client = client
        self.userDefaults = userDefaults
        self.isSyncEnabled = userDefaults.bool(forKey: Self.enabledKey)
    }

    /// 检查设备支持与最新授权态
    public func refreshState() async {
        guard client.isHealthDataAvailable() else {
            authState = .unavailable
            return
        }
        authState = await client.currentAuthorizationState()
        if authState == .authorized && !userDefaults.bool(forKey: Self.enabledKey) {
            // 首次检测到已授权时默认激活
            isSyncEnabled = true
            userDefaults.set(true, forKey: Self.enabledKey)
        }
    }

    /// 请求手表端 HealthKit 读写授权并启用直写
    @discardableResult
    public func authorizeAndEnable() async -> WatchHealthAuthState {
        let result = await client.requestAuthorization()
        authState = result
        let enabled = (result == .authorized)
        isSyncEnabled = enabled
        userDefaults.set(enabled, forKey: Self.enabledKey)
        return result
    }

    /// 【业务意图】：在手表本机独立完成一次专注、呼吸或伴眠会话后，不经由 iPhone 直接写入手表 Apple Health 存储。
    /// 【边界条件】：未启用、未授权、时长不足 60 秒或同一 `id` 已写入过时幂等跳过；发生错误静默兜底。
    /// 【副作用】：调用 HealthKit 写样本接口并登记已写 `UUID`。
    @discardableResult
    public func writeIfEligible(record: WatchSessionRecordSummary) async -> Bool {
        guard isSyncEnabled, client.isHealthDataAvailable() else { return false }
        guard !writtenSampleUUIDs.contains(record.id) else { return false }
        guard let payload = WatchHealthSamplePayload.map(from: record) else { return false }

        do {
            try await client.saveSample(payload)
            writtenSampleUUIDs.insert(record.id)
            return true
        } catch {
            return false
        }
    }
}
