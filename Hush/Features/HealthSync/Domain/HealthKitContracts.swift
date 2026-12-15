import Foundation

/// 【职责说明】：描述 Apple 健康授权状态，统一处理未请求、已允许、已拒绝及不支持（例如无健康传感器的 iPad/模拟器）四态。
/// 【设计模式】：状态枚举（Health Authorization Status）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum HealthAuthorizationState: String, Codable, Equatable, Sendable {
    /// 尚未弹出系统健康授权引导
    case notDetermined
    /// 已取得写入/读取正念及睡眠分析权限
    case authorized
    /// 用户显式拒绝（应用优雅降级，全部统计纯本地正常使用）
    case denied
    /// 当前设备不支持 HealthKit（例如部分模拟器或受限设备）
    case unavailable
}

/// 【职责说明】：区分 Hush 写入 Apple 健康的分类类型，避免将唤醒或专注混记成生理深睡。
/// 【设计模式】：映射目标枚举（Health Sample Kind）。
/// 【设计原则】：遵循单一职责原则(SRP)与医疗健康语义严谨原则：专注/呼吸归正念（Mindful Session），伴眠归卧床休息（Sleep InBed）。
public enum HealthSampleKind: String, Codable, Equatable, Sendable {
    /// 专注计时与呼吸引导 -> `HKCategoryType(.mindfulSession)`
    case mindfulSession
    /// 睡眠陪伴定时 -> `HKCategoryType(.sleepAnalysis)` (`inBed`)
    case sleepInBed
}

/// 【职责说明】：从 Hush `FocusSession` 转换出的去框架依赖、可供单元测试核验的待写入健康样本描述符。
/// 【设计模式】：数据传输值对象（Health Sample DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与并发安全(`Sendable`)。
public struct HealthSampleDescriptor: Equatable, Sendable {
    /// 关联的原始会话唯一 ID（用作 `HKMetadataKeyExternalUUID` 幂等去重）
    public let externalUUID: UUID
    /// 目标健康数据类型
    public let kind: HealthSampleKind
    /// 实际有效起始时间
    public let startDate: Date
    /// 实际有效结束时间
    public let endDate: Date
    /// 关联声景快照名称
    public let soundscapeName: String
    /// 来源展示标记（固定标注 `"Hush"`）
    public let sourceTag: String

    /// 持续秒数
    public var durationSeconds: TimeInterval {
        max(0, endDate.timeIntervalSince(startDate))
    }

    public init(
        externalUUID: UUID,
        kind: HealthSampleKind,
        startDate: Date,
        endDate: Date,
        soundscapeName: String,
        sourceTag: String = "Hush"
    ) {
        self.externalUUID = externalUUID
        self.kind = kind
        self.startDate = startDate
        self.endDate = max(startDate, endDate)
        self.soundscapeName = soundscapeName
        self.sourceTag = sourceTag
    }
}

/// 【职责说明】：月度 Apple 健康正念与助眠回顾汇总值对象，供「我的声屿」回显。
/// 【设计模式】：汇总 DTO（Monthly Health Summary DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct HealthMonthlySummary: Equatable, Sendable {
    /// 当月 Apple 健康中的正念总分钟数
    public let mindfulMinutesThisMonth: Int
    /// 当月 Apple 健康中的卧床休息总分钟数
    public let inBedMinutesThisMonth: Int
    /// 最近刷新时间
    public let refreshedAt: Date

    public static let empty = HealthMonthlySummary(
        mindfulMinutesThisMonth: 0,
        inBedMinutesThisMonth: 0,
        refreshedAt: Date(timeIntervalSince1970: 0)
    )

    public init(
        mindfulMinutesThisMonth: Int,
        inBedMinutesThisMonth: Int,
        refreshedAt: Date = Date()
    ) {
        self.mindfulMinutesThisMonth = max(0, mindfulMinutesThisMonth)
        self.inBedMinutesThisMonth = max(0, inBedMinutesThisMonth)
        self.refreshedAt = refreshedAt
    }
}

/// 【职责说明】：无状态纯函数会话-健康样本映射器，执行最短有效时长过滤、模式映射及起止时间对齐。
/// 【设计模式】：无状态映射器（Stateless Domain Mapper）。
/// 【设计原则】：遵循单一职责原则(SRP)与零脏数据写入苹果健康原则。
public enum HealthSessionMapper: Sendable {
    /// 最短计入 Apple 健康的连续会话秒数阈值（过滤低于 60 秒的误触）
    public static let minimumValidSeconds: Int = 60

    /// 【业务意图】：将一条已完成或达标会话映射为健康数据样本描述符。
    /// 【边界条件】：实际时长小于 60 秒返回 `nil`；专注/呼吸映射为 `.mindfulSession`，伴眠映射为 `.sleepInBed`；所有写入来源均标注 `"Hush"`。
    /// 【副作用】：纯值映射，无任何副作用。
    public static func map(session: FocusSession) -> HealthSampleDescriptor? {
        guard session.actualDurationSeconds >= minimumValidSeconds else {
            return nil
        }

        let start = session.startedAt
        let fallbackEnd = start.addingTimeInterval(TimeInterval(session.actualDurationSeconds))
        let end: Date
        if let recordedEnd = session.endedAt, recordedEnd > start {
            end = min(recordedEnd, fallbackEnd.addingTimeInterval(3600))
        } else {
            end = fallbackEnd
        }

        let targetKind: HealthSampleKind
        switch session.mode {
        case .focus, .breathing, .soundBath:
            targetKind = .mindfulSession
        case .sleep:
            targetKind = .sleepInBed
        case .rhythm:
            // 节奏与拍感训练属于乐器练耳修习，不写入苹果健康正念或卧床记录以保持健康档案纯净
            return nil
        }

        return HealthSampleDescriptor(
            externalUUID: session.id,
            kind: targetKind,
            startDate: start,
            endDate: end,
            soundscapeName: session.soundscapeName,
            sourceTag: "Hush"
        )
    }
}

/// 【职责说明】：抽象 Apple HealthKit 平台读写契约，隔离框架具体实现与单元测试替身。
/// 【设计模式】：基础设施端口协议（HealthKit Client Port）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与里氏替换原则(LSP)。
public protocol HealthKitClientProtocol: Sendable {
    /// 当前设备是否可用 HealthKit 服务
    func isHealthDataAvailable() -> Bool
    /// 获取当前聚合授权状态
    func currentAuthorizationState() async -> HealthAuthorizationState
    /// 弹出系统健康权限授权页面
    func requestAuthorization() async -> HealthAuthorizationState
    /// 将单条映射完成的样本写入 Apple 健康（使用 `externalUUID` 去重并标注 `"Hush"`）
    func saveSample(_ sample: HealthSampleDescriptor) async throws
    /// 读取指定月份起止区间内的正念与卧床总分钟数
    func fetchMonthlySummary(referenceDate: Date, calendar: Calendar) async throws -> HealthMonthlySummary
}
