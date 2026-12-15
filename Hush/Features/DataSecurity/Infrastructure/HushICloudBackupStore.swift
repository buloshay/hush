import Foundation

/// 【职责说明】：反映当前设备 iCloud Drive 云端容器的可用状态，保证未登录 iCloud 或沙盒环境安全降级提示。
/// 【设计模式】：状态枚举（Availability State Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum HushICloudAvailabilityState: Equatable, Sendable {
    /// iCloud Drive 容器可正常读写
    case available
    /// 未登录 Apple ID、关闭了 iCloud Drive 或运行于无容器测试环境
    case unavailable
}

/// 【职责说明】：表示存放在 iCloud Drive 备份目录中的单份归档摘要条，供用户浏览时间与体积后决定是否一键恢复。
/// 【设计模式】：不可变文件摘要 DTO（Cloud Backup Entry）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct HushCloudBackupEntry: Identifiable, Equatable, Sendable {
    public var id: String { fileName }
    public let fileName: String
    public let fileURL: URL
    public let createdAt: Date
    public let sizeBytes: Int

    public init(fileName: String, fileURL: URL, createdAt: Date, sizeBytes: Int) {
        self.fileName = fileName
        self.fileURL = fileURL
        self.createdAt = createdAt
        self.sizeBytes = max(0, sizeBytes)
    }
}

/// 【职责说明】：抽象 iCloud Drive 自动备份读写存储操作，彻底解耦 `FileManager.url(forUbiquityContainerIdentifier:)` 便于在单元测试中精准检验离线降级及滚动保留策略。
/// 【设计模式】：依赖倒置端口协议（Cloud Storage Port）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与接口隔离原则(ISP)。
public protocol HushCloudBackupStoring: Sendable {
    /// 查询 iCloud Drive 可用状态
    func availabilityState() async -> HushICloudAvailabilityState
    /// 将 `.hushbackup` 归档字节安全写入云盘备份目录并执行旧档滚动清理
    func saveBackupData(_ data: Data, fileName: String) async throws -> HushCloudBackupEntry
    /// 列出云端目录下按最新时间倒序排列的全量备份档案
    func listBackups() async -> [HushCloudBackupEntry]
    /// 读取指定云盘归档文件的完整字节流
    func loadBackupData(fileName: String) async throws -> Data
    /// 从云端目录安全移除指定归档
    func deleteBackup(fileName: String) async throws
}

/// 【职责说明】：基于 Apple 原生 `FileManager` Ubiquity 容器的 iCloud Drive 备份读写适配器，默认保留最近 5 份 `.hushbackup` 档案防占满云空间，并在未登录 iCloud 时安全降级而不抛出未捕获崩溃。
/// 【设计模式】：文件系统适配器（Adapter Pattern）。
/// 【设计原则】：遵循单一职责原则(SRP)与优雅降级原则。
public actor AppleICloudDriveBackupStore: HushCloudBackupStoring {
    private let containerIdentifier: String?
    private let folderName: String
    private let maxRetainedBackups: Int

    /// 【业务意图】：初始化 iCloud Drive 备份存储适配器。
    /// 【边界条件】：默认传入 `nil` 自动匹配首个 Ubiquity 容器；最大保留份数至少 1 份。
    /// 【副作用】：无磁盘读写副作用。
    public init(
        containerIdentifier: String? = "iCloud.com.hush.soundscape",
        folderName: String = "HushBackups",
        maxRetainedBackups: Int = 5
    ) {
        self.containerIdentifier = containerIdentifier
        self.folderName = folderName
        self.maxRetainedBackups = max(1, maxRetainedBackups)
    }

    public func availabilityState() async -> HushICloudAvailabilityState {
        guard FileManager.default.ubiquityIdentityToken != nil,
              resolvedDirectoryURL(createIfNeeded: false) != nil else {
            return .unavailable
        }
        return .available
    }

    public func saveBackupData(_ data: Data, fileName: String) async throws -> HushCloudBackupEntry {
        guard await availabilityState() == .available,
              let directoryURL = resolvedDirectoryURL(createIfNeeded: true) else {
            throw HushBackupError.iCloudUnavailable
        }

        let targetURL = directoryURL.appendingPathComponent(fileName)
        do {
            try coordinateWrite(data: data, to: targetURL)
            pruneOldBackupsIfNeeded(in: directoryURL)
            let attrs = (try? FileManager.default.attributesOfItem(atPath: targetURL.path)) ?? [:]
            let created = (attrs[.creationDate] as? Date) ?? Date()
            return HushCloudBackupEntry(
                fileName: fileName,
                fileURL: targetURL,
                createdAt: created,
                sizeBytes: data.count
            )
        } catch let backupErr as HushBackupError {
            throw backupErr
        } catch {
            throw HushBackupError.persistenceWriteFailed(error.localizedDescription)
        }
    }

    public func listBackups() async -> [HushCloudBackupEntry] {
        guard await availabilityState() == .available,
              let directoryURL = resolvedDirectoryURL(createIfNeeded: false) else {
            return []
        }

        let keys: [URLResourceKey] = [.creationDateKey, .contentModificationDateKey, .fileSizeKey]
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        let entries: [HushCloudBackupEntry] = urls
            .filter { $0.pathExtension.lowercased() == "hushbackup" }
            .compactMap { url in
                let values = try? url.resourceValues(forKeys: Set(keys))
                let date = values?.contentModificationDate ?? values?.creationDate ?? Date.distantPast
                let size = values?.fileSize ?? 0
                return HushCloudBackupEntry(
                    fileName: url.lastPathComponent,
                    fileURL: url,
                    createdAt: date,
                    sizeBytes: size
                )
            }
            .sorted { $0.createdAt > $1.createdAt }

        return entries
    }

    public func loadBackupData(fileName: String) async throws -> Data {
        guard await availabilityState() == .available,
              let directoryURL = resolvedDirectoryURL(createIfNeeded: false) else {
            throw HushBackupError.iCloudUnavailable
        }
        let targetURL = directoryURL.appendingPathComponent(fileName)
        guard FileManager.default.fileExists(atPath: targetURL.path) else {
            throw HushBackupError.cloudFileNotFound(fileName)
        }
        return try Data(contentsOf: targetURL)
    }

    public func deleteBackup(fileName: String) async throws {
        guard await availabilityState() == .available,
              let directoryURL = resolvedDirectoryURL(createIfNeeded: false) else {
            throw HushBackupError.iCloudUnavailable
        }
        let targetURL = directoryURL.appendingPathComponent(fileName)
        if FileManager.default.fileExists(atPath: targetURL.path) {
            try FileManager.default.removeItem(at: targetURL)
        }
    }

    private func resolvedDirectoryURL(createIfNeeded: Bool) -> URL? {
        guard let root = FileManager.default.url(forUbiquityContainerIdentifier: containerIdentifier)
            ?? FileManager.default.url(forUbiquityContainerIdentifier: nil) else {
            return nil
        }
        let docsURL = root.appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent(folderName, isDirectory: true)
        if createIfNeeded && !FileManager.default.fileExists(atPath: docsURL.path) {
            try? FileManager.default.createDirectory(at: docsURL, withIntermediateDirectories: true)
        }
        return docsURL
    }

    private func coordinateWrite(data: Data, to url: URL) throws {
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordinationError: NSError?
        var writeError: Error?
        coordinator.coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError) { safeURL in
            do {
                try data.write(to: safeURL, options: [.atomic])
            } catch {
                writeError = error
            }
        }
        if let coordinationError {
            throw coordinationError
        }
        if let writeError {
            throw writeError
        }
    }

    private func pruneOldBackupsIfNeeded(in directoryURL: URL) {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .creationDateKey]
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else {
            return
        }
        let sorted = urls
            .filter { $0.pathExtension.lowercased() == "hushbackup" }
            .sorted { lhs, rhs in
                let lDate = (try? lhs.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast
                let rDate = (try? rhs.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast
                return lDate > rDate
            }
        if sorted.count > maxRetainedBackups {
            for obsolete in sorted.dropFirst(maxRetainedBackups) {
                try? FileManager.default.removeItem(at: obsolete)
            }
        }
    }
}
