import Foundation
import SwiftUI
import UniformTypeIdentifiers

public extension UTType {
    /// 「Hush · 声屿」完整可移植备份档案专有类型（扩展名 `.hushbackup`）
    static let hushBackup = UTType(exportedAs: "com.hush.backup", conformingTo: .json)
}

/// 【职责说明】：描述全量备份文件格式的版本契约，支撑前向兼容校验与 v1 到 v2 的平滑无损迁移。
/// 【设计模式】：版本规范常量表（Archive Format Schema Version）。
/// 【设计原则】：遵循开闭原则(OCP)。
public enum HushBackupFormatVersion {
    /// 最早兼容读取的旧版本格式
    public static let minimumSupported: Int = 1
    /// 当前写出的最新标准备份格式版本
    public static let current: Int = 2
    /// 档案魔数标识
    public static let magicHeader: String = "HUSH_ARCHIVE"
    /// 摘要算法标识
    public static let checksumAlgorithm: String = "SHA-256"
}

/// 【职责说明】：记录内购创作者权益的校验参考凭证摘要（用于迁移换机时核对与提醒，真正权益始终需经由 App Store 收据或 StoreKit 2 核销恢复）。
/// 【设计模式】：不可变值对象（Entitlement Proof DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与 App Store 安全规范（禁止通过明文备份绕过 StoreKit 收据校验）。
public struct HushBackupEntitlementProof: Codable, Equatable, Sendable {
    public let tierRawValue: String
    public let ownedProductIDs: [String]
    public let lastVerifiedAt: Date
    public let receiptFingerprintNote: String

    public init(
        tierRawValue: String,
        ownedProductIDs: [String],
        lastVerifiedAt: Date,
        receiptFingerprintNote: String = "requires-appstore-revalidation"
    ) {
        self.tierRawValue = tierRawValue
        self.ownedProductIDs = ownedProductIDs
        self.lastVerifiedAt = lastVerifiedAt
        self.receiptFingerprintNote = receiptFingerprintNote
    }

    public init(from snapshot: HushEntitlementSnapshot) {
        self.init(
            tierRawValue: snapshot.tier.rawValue,
            ownedProductIDs: snapshot.ownedProductIDs.map(\.rawValue),
            lastVerifiedAt: snapshot.lastVerifiedAt
        )
    }
}

/// 【职责说明】：囊括应用 7 大核心业务域（声景、专注/睡眠/呼吸会话、自定义声音、疗愈计划、成就、应用偏好与内购凭证摘要）的完整可移植载荷实体。
/// 【设计模式】：可序列化领域快照聚合 DTO（Portable Archive Payload）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 `Sendable` 并发安全原则。
public struct HushBackupPayload: Codable, Equatable, Sendable {
    public let soundscapes: [Soundscape]
    public let sessions: [FocusSession]
    public let customSounds: [CustomSound]
    public let programEnrollments: [ProgramEnrollmentRecord]
    public let achievementUnlocks: [AchievementUnlockRecord]
    public let preferences: AppPreferences
    public let entitlementProof: HushBackupEntitlementProof?

    private enum CodingKeys: String, CodingKey {
        case soundscapes
        case sessions
        case customSounds
        case programEnrollments
        case achievementUnlocks
        case preferences
        case entitlementProof
    }

    public init(
        soundscapes: [Soundscape],
        sessions: [FocusSession],
        customSounds: [CustomSound],
        programEnrollments: [ProgramEnrollmentRecord],
        achievementUnlocks: [AchievementUnlockRecord],
        preferences: AppPreferences,
        entitlementProof: HushBackupEntitlementProof?
    ) {
        self.soundscapes = soundscapes
        self.sessions = sessions
        self.customSounds = customSounds
        self.programEnrollments = programEnrollments
        self.achievementUnlocks = achievementUnlocks
        self.preferences = preferences
        self.entitlementProof = entitlementProof
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            soundscapes: try c.decodeIfPresent([Soundscape].self, forKey: .soundscapes) ?? [],
            sessions: try c.decodeIfPresent([FocusSession].self, forKey: .sessions) ?? [],
            customSounds: try c.decodeIfPresent([CustomSound].self, forKey: .customSounds) ?? [],
            programEnrollments: try c.decodeIfPresent([ProgramEnrollmentRecord].self, forKey: .programEnrollments) ?? [],
            achievementUnlocks: try c.decodeIfPresent([AchievementUnlockRecord].self, forKey: .achievementUnlocks) ?? [],
            preferences: try c.decodeIfPresent(AppPreferences.self, forKey: .preferences) ?? .default,
            entitlementProof: try c.decodeIfPresent(HushBackupEntitlementProof.self, forKey: .entitlementProof)
        )
    }
}

/// 【职责说明】：外层带版本号、元信息与 SHA-256 完整性防篡改摘要的 `.hushbackup` 自定封装信封。
/// 【设计模式】：带密码学校验信封（Checksummed Archive Envelope）。
/// 【设计原则】：遵循单一职责原则(SRP)与高可靠性数据完整性保障原则。
public struct HushBackupArchiveEnvelope: Codable, Equatable, Sendable {
    public let magic: String
    public let formatVersion: Int
    public let appVersion: String
    public let createdAt: Date
    public let deviceName: String
    public let checksumAlgorithm: String
    public let payloadSHA256: String
    public let payloadJSONData: Data

    public init(
        magic: String = HushBackupFormatVersion.magicHeader,
        formatVersion: Int = HushBackupFormatVersion.current,
        appVersion: String,
        createdAt: Date,
        deviceName: String,
        checksumAlgorithm: String = HushBackupFormatVersion.checksumAlgorithm,
        payloadSHA256: String,
        payloadJSONData: Data
    ) {
        self.magic = magic
        self.formatVersion = formatVersion
        self.appVersion = appVersion
        self.createdAt = createdAt
        self.deviceName = deviceName
        self.checksumAlgorithm = checksumAlgorithm
        self.payloadSHA256 = payloadSHA256
        self.payloadJSONData = payloadJSONData
    }
}

/// 【职责说明】：向导入确认弹窗呈现的待恢复档案安全体检与体量预览摘要。
/// 【设计模式】：只读预览 DTO（Backup Preview Summary）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct HushBackupPreviewSummary: Equatable, Sendable {
    public let formatVersion: Int
    public let appVersion: String
    public let createdAt: Date
    public let deviceName: String
    public let checksumVerified: Bool
    public let payloadSHA256Prefix: String
    public let soundscapesCount: Int
    public let customSoundscapesCount: Int
    public let sessionsCount: Int
    public let customSoundsCount: Int
    public let programEnrollmentsCount: Int
    public let achievementUnlocksCount: Int
    public let hasCreatorEntitlementProof: Bool
    public let archiveByteSize: Int

    public var isLegacyMigratedFromV1: Bool {
        formatVersion < HushBackupFormatVersion.current
    }
}

/// 【职责说明】：统计本机 7 大持久化数据域的条目计数与近似存储体积，供「数据管理中心」直观透明展示。
/// 【设计模式】：数据体量统计值对象（Storage Telemetry DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct HushDataDomainStatistics: Equatable, Sendable {
    public let soundscapesCount: Int
    public let customSoundscapesCount: Int
    public let sessionsCount: Int
    public let customSoundsCount: Int
    public let programEnrollmentsCount: Int
    public let achievementUnlocksCount: Int
    public let estimatedArchiveBytes: Int
    public let capturedAt: Date

    public static let empty = HushDataDomainStatistics(
        soundscapesCount: 0,
        customSoundscapesCount: 0,
        sessionsCount: 0,
        customSoundsCount: 0,
        programEnrollmentsCount: 0,
        achievementUnlocksCount: 0,
        estimatedArchiveBytes: 0,
        capturedAt: Date()
    )
}

/// 【职责说明】：定义导入备份档案遭遇相同 ID 或已有数据时执行的冲突解决策略。
/// 【设计模式】：策略枚举（Restore Conflict Resolution Strategy）。
/// 【设计原则】：遵循开闭原则(OCP)。
public enum HushRestoreConflictStrategy: String, CaseIterable, Identifiable, Sendable {
    /// 智能合并：保留双方不重复记录，并按时间戳/进度取更新与最全集合
    case merge
    /// 完整覆写：清空当前设备业务数据后严格以备份档案内容全量还原
    case overwrite

    public var id: String { rawValue }
}

/// 【职责说明】：描述单次备份恢复执行结果明细，向用户准确反馈合并、新增与保留条目统计。
/// 【设计模式】：执行报告值对象（Restore Report DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct HushRestoreReport: Equatable, Sendable {
    public let strategy: HushRestoreConflictStrategy
    public let restoredSoundscapes: Int
    public let restoredSessions: Int
    public let restoredCustomSounds: Int
    public let restoredPrograms: Int
    public let restoredAchievements: Int
    public let hadCreatorEntitlementProof: Bool
    public let executedAt: Date
}

/// 【职责说明】：备份编码、校验和核对及导入恢复流程的结构化错误契约。
/// 【设计模式】：领域错误枚举（Backup Domain Error）。
/// 【设计原则】：遵循单一职责原则(SRP)与安全失败兜底准则。
public enum HushBackupError: LocalizedError, Equatable, Sendable {
    case invalidArchiveStructure
    case unsupportedFutureVersion(Int)
    case checksumMismatch
    case emptyArchive
    case iCloudUnavailable
    case cloudFileNotFound(String)
    case persistenceWriteFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidArchiveStructure:
            return "备份文件格式不受支持或已损坏"
        case .unsupportedFutureVersion(let ver):
            return "此备份由更新版本格式（v\(ver)）生成，请先升级 App 后再恢复"
        case .checksumMismatch:
            return "SHA-256 完整性校验失败：备份文件内容可能被修改或传输截断"
        case .emptyArchive:
            return "备份档案内容为空"
        case .iCloudUnavailable:
            return "当前设备尚未登录或未启用 iCloud Drive"
        case .cloudFileNotFound(let name):
            return "无法在 iCloud Drive 中找到备份「\(name)」"
        case .persistenceWriteFailed(let reason):
            return "恢复数据写入本地库失败：\(reason)"
        }
    }
}

/// 【职责说明】：兼容 SwiftUI `.fileExporter` / `.fileImporter` 的可携带 `.hushbackup` 二进制文件包装文档。
/// 【设计模式】：SwiftUI `FileDocument` 适配器。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct HushBackupDocument: FileDocument, Sendable {
    public static var readableContentTypes: [UTType] { [.hushBackup, .json] }

    public var data: Data

    public init(data: Data = Data()) {
        self.data = data
    }

    public init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else {
            throw HushBackupError.emptyArchive
        }
        self.data = contents
    }

    public func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
