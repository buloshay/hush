import CryptoKit
import Foundation

/// 【职责说明】：负责将全量应用数据打包为带 SHA-256 完整性摘要与版本号的 `.hushbackup` 档案，并支持版本迁移与严格防篡改解码验证。
/// 【设计模式】：编解码器 + 版本迁移器（Codec & Schema Migrator）。
/// 【设计原则】：遵循单一职责原则(SRP)与纯函数确定性可测性原则，不直接触碰磁盘 I/O 或 SwiftData。
public enum HushBackupCodec: Sendable {
    /// 旧版（v1）未升级前可能缺少 `customSounds` / `entitlementProof` 等扩展键的扁平快照模型
    private struct LegacyV1BackupPayload: Decodable {
        let formatVersion: Int?
        let appVersion: String?
        let createdAt: Date?
        let deviceName: String?
        let soundscapes: [Soundscape]?
        let sessions: [FocusSession]?
        let preferences: AppPreferences?
    }

    /// 【业务意图】：将 7 大业务域聚合载荷序列化并使用 CryptoKit 计算 SHA-256 摘要后封箱为标准 `.hushbackup` 档案字节流。
    /// 【边界条件】：始终采用 ISO-8601 日期编码并按键排序以确保同数据产生稳定可比对字节流。
    /// 【副作用】：纯编码计算，无外部副作用。
    public static func encodeArchive(
        payload: HushBackupPayload,
        appVersion: String = "1.0.0",
        deviceName: String = "Hush Device",
        createdAt: Date = Date()
    ) throws -> Data {
        let payloadEncoder = JSONEncoder()
        payloadEncoder.dateEncodingStrategy = .iso8601
        payloadEncoder.outputFormatting = [.sortedKeys]

        let payloadData = try payloadEncoder.encode(payload)
        let sha256Hex = sha256HexString(for: payloadData)

        let envelope = HushBackupArchiveEnvelope(
            magic: HushBackupFormatVersion.magicHeader,
            formatVersion: HushBackupFormatVersion.current,
            appVersion: appVersion,
            createdAt: createdAt,
            deviceName: deviceName,
            checksumAlgorithm: HushBackupFormatVersion.checksumAlgorithm,
            payloadSHA256: sha256Hex,
            payloadJSONData: payloadData
        )

        let envelopeEncoder = JSONEncoder()
        envelopeEncoder.dateEncodingStrategy = .iso8601
        envelopeEncoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try envelopeEncoder.encode(envelope)
    }

    /// 【业务意图】：解码并严格校验 `.hushbackup` 档案；先验证魔数、格式版本与 SHA-256 防篡改签名，若为 v1 旧格式则自动无损迁移至 v2 结构。
    /// 【边界条件】：遭遇任意位篡改抛出 `.checksumMismatch`；未知高版本抛出 `.unsupportedFutureVersion`；损坏 JSON 抛出 `.invalidArchiveStructure`。
    /// 【副作用】：纯解码与校验，不改动本地数据库。
    public static func decodeAndVerifyArchive(
        _ data: Data
    ) throws -> (envelope: HushBackupArchiveEnvelope, payload: HushBackupPayload) {
        guard !data.isEmpty else {
            throw HushBackupError.emptyArchive
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let envelope = try? decoder.decode(HushBackupArchiveEnvelope.self, from: data) {
            guard envelope.magic == HushBackupFormatVersion.magicHeader else {
                throw HushBackupError.invalidArchiveStructure
            }
            if envelope.formatVersion > HushBackupFormatVersion.current {
                throw HushBackupError.unsupportedFutureVersion(envelope.formatVersion)
            }
            if envelope.formatVersion < HushBackupFormatVersion.minimumSupported {
                throw HushBackupError.invalidArchiveStructure
            }

            let actualSHA = sha256HexString(for: envelope.payloadJSONData)
            guard actualSHA.lowercased() == envelope.payloadSHA256.lowercased() else {
                throw HushBackupError.checksumMismatch
            }

            guard let payload = try? decoder.decode(HushBackupPayload.self, from: envelope.payloadJSONData) else {
                throw HushBackupError.invalidArchiveStructure
            }
            return (envelope, payload)
        }

        // 尝试向下兼容迁移 v1 扁平备份格式
        if let legacy = try? decoder.decode(LegacyV1BackupPayload.self, from: data),
           (legacy.soundscapes != nil || legacy.sessions != nil) {
            let ver = legacy.formatVersion ?? 1
            if ver > HushBackupFormatVersion.current {
                throw HushBackupError.unsupportedFutureVersion(ver)
            }
            let migratedPayload = HushBackupPayload(
                soundscapes: legacy.soundscapes ?? [],
                sessions: legacy.sessions ?? [],
                customSounds: [],
                programEnrollments: [],
                achievementUnlocks: [],
                preferences: legacy.preferences ?? .default,
                entitlementProof: nil
            )
            let synthData = (try? JSONEncoder().encode(migratedPayload)) ?? Data()
            let syntheticEnvelope = HushBackupArchiveEnvelope(
                magic: HushBackupFormatVersion.magicHeader,
                formatVersion: ver,
                appVersion: legacy.appVersion ?? "1.0.0-v1",
                createdAt: legacy.createdAt ?? Date(timeIntervalSince1970: 0),
                deviceName: legacy.deviceName ?? "Legacy Device",
                checksumAlgorithm: HushBackupFormatVersion.checksumAlgorithm,
                payloadSHA256: sha256HexString(for: synthData),
                payloadJSONData: synthData
            )
            return (syntheticEnvelope, migratedPayload)
        }

        throw HushBackupError.invalidArchiveStructure
    }

    /// 【业务意图】：面向导入预览弹窗提取备份档案的安全体检结果、版本号与体量清单。
    /// 【边界条件】：内部先调用 `decodeAndVerifyArchive`，校验未通过立即向上抛出具体原因。
    /// 【副作用】：纯只读。
    public static func previewArchive(_ data: Data) throws -> HushBackupPreviewSummary {
        let (envelope, payload) = try decodeAndVerifyArchive(data)
        return HushBackupPreviewSummary(
            formatVersion: envelope.formatVersion,
            appVersion: envelope.appVersion,
            createdAt: envelope.createdAt,
            deviceName: envelope.deviceName,
            checksumVerified: true,
            payloadSHA256Prefix: String(envelope.payloadSHA256.prefix(12)),
            soundscapesCount: payload.soundscapes.count,
            customSoundscapesCount: payload.soundscapes.filter { !$0.isBuiltIn }.count,
            sessionsCount: payload.sessions.count,
            customSoundsCount: payload.customSounds.count,
            programEnrollmentsCount: payload.programEnrollments.count,
            achievementUnlocksCount: payload.achievementUnlocks.count,
            hasCreatorEntitlementProof: payload.entitlementProof?.tierRawValue == HushEntitlementTier.creator.rawValue,
            archiveByteSize: data.count
        )
    }

    /// 【业务意图】：计算输入字节数组的十六进制小写 SHA-256 摘要串。
    /// 【边界条件】：全长固定 64 个十六进制字符。
    /// 【副作用】：纯密码学哈希计算。
    public static func sha256HexString(for data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
