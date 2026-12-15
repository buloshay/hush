import Foundation
#if canImport(HealthKit) && !targetEnvironment(macCatalyst)
import HealthKit

/// 【职责说明】：基于 Apple 原生 `HKHealthStore` 的健康数据读写适配器，处理正念时段（Mindful Session）、卧床准备休息时段（Sleep InBed）写入及当月正念分钟数聚合查询。
/// 【设计模式】：系统框架适配器（HealthKit Infrastructure Adapter）。
/// 【设计原则】：遵循单一职责原则(SRP)、里氏替换原则(LSP)与拒权后优雅降级原则。
public final class AppleHealthKitAdapter: HealthKitClientProtocol, @unchecked Sendable {
    private let healthStore: HKHealthStore?

    public init() {
        if HKHealthStore.isHealthDataAvailable() {
            self.healthStore = HKHealthStore()
        } else {
            self.healthStore = nil
        }
    }

    public func isHealthDataAvailable() -> Bool {
        healthStore != nil && HKHealthStore.isHealthDataAvailable()
    }

    public func currentAuthorizationState() async -> HealthAuthorizationState {
        guard let store = healthStore,
              let mindfulType = HKObjectType.categoryType(forIdentifier: .mindfulSession),
              let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            return .unavailable
        }

        let mindfulStatus = store.authorizationStatus(for: mindfulType)
        let sleepStatus = store.authorizationStatus(for: sleepType)

        if mindfulStatus == .sharingAuthorized || sleepStatus == .sharingAuthorized {
            return .authorized
        }
        if mindfulStatus == .notDetermined && sleepStatus == .notDetermined {
            return .notDetermined
        }
        return .denied
    }

    public func requestAuthorization() async -> HealthAuthorizationState {
        guard let store = healthStore,
              let mindfulType = HKObjectType.categoryType(forIdentifier: .mindfulSession),
              let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            return .unavailable
        }

        let shareTypes: Set<HKSampleType> = [mindfulType, sleepType]
        let readTypes: Set<HKObjectType> = [mindfulType, sleepType]

        do {
            try await store.requestAuthorization(toShare: shareTypes, read: readTypes)
            return await currentAuthorizationState()
        } catch {
            return .denied
        }
    }

    public func saveSample(_ sample: HealthSampleDescriptor) async throws {
        guard let store = healthStore else {
            return
        }

        let metadata: [String: Any] = [
            HKMetadataKeyExternalUUID: sample.externalUUID.uuidString,
            "HushSourceApp": sample.sourceTag,
            "HushSoundscape": sample.soundscapeName
        ]

        let hkSample: HKCategorySample
        switch sample.kind {
        case .mindfulSession:
            guard let type = HKObjectType.categoryType(forIdentifier: .mindfulSession) else { return }
            hkSample = HKCategorySample(
                type: type,
                value: HKCategoryValue.notApplicable.rawValue,
                start: sample.startDate,
                end: sample.endDate,
                metadata: metadata
            )
        case .sleepInBed:
            guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return }
            hkSample = HKCategorySample(
                type: type,
                value: HKCategoryValueSleepAnalysis.inBed.rawValue,
                start: sample.startDate,
                end: sample.endDate,
                metadata: metadata
            )
        }

        try await store.save(hkSample)
    }

    public func fetchMonthlySummary(
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) async throws -> HealthMonthlySummary {
        guard let store = healthStore,
              let mindfulType = HKObjectType.categoryType(forIdentifier: .mindfulSession),
              let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            return .empty
        }

        let comps = calendar.dateComponents([.year, .month], from: referenceDate)
        let monthStart = calendar.date(from: comps) ?? referenceDate
        let monthEnd = calendar.date(byAdding: .month, value: 1, to: monthStart) ?? referenceDate

        async let mindfulSeconds = sumCategorySeconds(
            store: store,
            type: mindfulType,
            filterValue: nil,
            start: monthStart,
            end: monthEnd
        )
        async let inBedSeconds = sumCategorySeconds(
            store: store,
            type: sleepType,
            filterValue: HKCategoryValueSleepAnalysis.inBed.rawValue,
            start: monthStart,
            end: monthEnd
        )

        let totalMindful = try await mindfulSeconds
        let totalInBed = try await inBedSeconds

        return HealthMonthlySummary(
            mindfulMinutesThisMonth: Int((totalMindful / 60.0).rounded()),
            inBedMinutesThisMonth: Int((totalInBed / 60.0).rounded()),
            refreshedAt: referenceDate
        )
    }

    private func sumCategorySeconds(
        store: HKHealthStore,
        type: HKCategoryType,
        filterValue: Int?,
        start: Date,
        end: Date
    ) async throws -> TimeInterval {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: type,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: nil
            ) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let categorySamples = (samples as? [HKCategorySample]) ?? []
                let filtered = filterValue == nil
                    ? categorySamples
                    : categorySamples.filter { $0.value == filterValue }
                let total = filtered.reduce(0.0) { $0 + max(0, $1.endDate.timeIntervalSince($1.startDate)) }
                continuation.resume(returning: total)
            }
            store.execute(query)
        }
    }
}
#else
/// 【职责说明】：Mac Catalyst 平台下的 HealthKit 优雅降级适配器（macOS 不提供原生系统健康数据写入端口）。
/// 【设计模式】：系统框架空对象/降级适配器（Null / Fallback Adapter）。
/// 【设计原则】：遵循里氏替换原则(LSP)与能力边界显式声明原则。
public final class AppleHealthKitAdapter: HealthKitClientProtocol, @unchecked Sendable {
    public init() {}

    public func isHealthDataAvailable() -> Bool { false }
    public func currentAuthorizationState() async -> HealthAuthorizationState { .unavailable }
    public func requestAuthorization() async -> HealthAuthorizationState { .unavailable }
    public func saveSample(_ sample: HealthSampleDescriptor) async throws {}
    public func fetchMonthlySummary(
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) async throws -> HealthMonthlySummary {
        .empty
    }
}
#endif
