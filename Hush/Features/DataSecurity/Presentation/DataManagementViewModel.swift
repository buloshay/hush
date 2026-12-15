import Foundation
import Observation

/// 【职责说明】：数据安全与备份中心视图模型，协调 7 大数据域体量盘点、一键可移植全量备份导出、导入预览与冲突恢复、iCloud Drive 自动/手动备份以及 CSV / 清空操作入口。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 依赖注入（DI）。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)，所有底层文件打包/密码学校验归属于 `HushBackupService`。
@MainActor
@Observable
public final class DataManagementViewModel {
    private let backupService: HushBackupService
    private let preferencesRepository: PreferencesRepository
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let onCSVRequested: (() -> URL?)?
    private let onClearAllSessionsRequested: (() async -> Void)?

    /// 本机 7 大业务域当前体量统计
    public private(set) var domainStats: HushDataDomainStatistics = .empty
    /// iCloud Drive 当前可用状态
    public private(set) var iCloudState: HushICloudAvailabilityState = .unavailable
    /// 是否开启 iCloud Drive 自动云备份
    public private(set) var isICloudAutoBackupEnabled: Bool = false
    /// 最近一次自动/手动 iCloud 备份时间
    public private(set) var lastICloudBackupAt: Date?
    /// 已存储在 iCloud Drive 中的 `.hushbackup` 档案列表
    public private(set) var cloudBackups: [HushCloudBackupEntry] = []
    /// 当前是否正在处理耗时备份或恢复
    public private(set) var isWorking: Bool = false
    /// 供 SwiftUI `.fileExporter` 挂载的导出文档包装
    public var exportedDocument: HushBackupDocument?
    /// 是否唤起 `.fileExporter`
    public var isFileExporterPresented: Bool = false
    /// 是否唤起 `.fileImporter`
    public var isFileImporterPresented: Bool = false
    /// 可供系统 `ShareLink` 直接分享的临时 `.hushbackup` 文件地址
    public private(set) var shareableBackupURL: URL?
    /// 等待用户确认的待导入备份数据（校验通过后填充）
    public var pendingImportData: Data?
    /// 待导入备份的体检与条数预览
    public var pendingImportPreview: HushBackupPreviewSummary?
    /// 导入冲突解决策略（默认智能合并）
    public var selectedStrategy: HushRestoreConflictStrategy = .merge
    /// 是否展示确认导入恢复弹窗
    public var isImportPreviewPresented: Bool = false
    /// 是否弹出清空历史二次确认弹窗
    public var isClearConfirmationPresented: Bool = false
    /// 最近一次恢复完成报告
    public private(set) var lastRestoreReport: HushRestoreReport?
    /// 错误或状态轻提示文本
    public private(set) var statusBanner: String?
    /// 是否为错误提示态
    public private(set) var statusIsError: Bool = false

    /// 【业务意图】：构建数据管理中心视图模型，从持久化偏好加载自动备份配置。
    /// 【边界条件】：允许通过可选回调衔接既有的 CSV 导出与历史清理能力。
    /// 【副作用】：读取 `PreferencesRepository`。
    public init(
        backupService: HushBackupService,
        preferencesRepository: PreferencesRepository,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        onCSVRequested: (() -> URL?)? = nil,
        onClearAllSessionsRequested: (() async -> Void)? = nil
    ) {
        self.backupService = backupService
        self.preferencesRepository = preferencesRepository
        self.sensoryFeedback = sensoryFeedback
        self.onCSVRequested = onCSVRequested
        self.onClearAllSessionsRequested = onClearAllSessionsRequested

        let prefs = preferencesRepository.load()
        self.isICloudAutoBackupEnabled = prefs.iCloudAutoBackupEnabled
        self.lastICloudBackupAt = prefs.lastAutoBackupAt
    }

    /// 获取可分享的 CSV 地址
    public var csvExportURL: URL? {
        onCSVRequested?()
    }

    /// 【业务意图】：刷新本机数据域统计、iCloud Drive 可用状态与云端存档目录。
    /// 【边界条件】：未登录 iCloud 时平滑刷新本地统计，绝不阻塞页面渲染。
    /// 【副作用】：触发异步仓储聚合与 iCloud 容器列表查询。
    public func refreshAll() async {
        isWorking = true
        defer { isWorking = false }

        domainStats = await backupService.computeDomainStatistics()
        iCloudState = await backupService.iCloudAvailability()
        if iCloudState == .available {
            cloudBackups = await backupService.listICloudBackups()
        } else {
            cloudBackups = []
        }

        let prefs = preferencesRepository.load()
        isICloudAutoBackupEnabled = prefs.iCloudAutoBackupEnabled
        lastICloudBackupAt = prefs.lastAutoBackupAt
    }

    /// 【业务意图】：一键打包全部 7 个核心数据域生成带 SHA-256 摘要的 `.hushbackup` 归档文档与临时分享链接。
    /// 【边界条件】：出错时呈现友好错误提示。
    /// 【副作用】：生成归档字节流、写出临时分享文件并触发 `.fileExporter`。
    public func prepareFullBackupExport(isEnglish: Bool) async {
        isWorking = true
        defer { isWorking = false }

        do {
            let data = try await backupService.exportFullBackupData()
            exportedDocument = HushBackupDocument(data: data)
            shareableBackupURL = writeTemporaryBackupFile(data: data)
            if !HushLaunchConfiguration.current.isUITestMode {
                isFileExporterPresented = true
            }
            sensoryFeedback?.trigger(.sessionBoundary)
            setBanner(
                isEnglish ? "Archive sealed with SHA-256 checksum." : "已生成带 SHA-256 完整性校验的备份文件",
                isError: false
            )
        } catch {
            setBanner(error.localizedDescription, isError: true)
        }
    }

    /// 【业务意图】：读取从系统文件选择器挑中的 `.hushbackup` 档案并先跑完整 SHA-256 防篡改与版本号校验，再弹出确认预览面板。
    /// 【边界条件】：对非本格式、高版本或已篡改字节即刻阻断并提示原因，确保在用户确认前零写库副作用。
    /// 【副作用】：安全访问安全作用域文件并填充预览状态。
    public func inspectImportedFile(url: URL) {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess { url.stopAccessingSecurityScopedResource() }
        }

        do {
            let data = try Data(contentsOf: url)
            try inspectImportedData(data)
        } catch {
            setBanner(error.localizedDescription, isError: true)
        }
    }

    /// 【业务意图】：校验并准备内存字节流（用于云端备份载入及单元测试直接触发）。
    /// 【边界条件】：校验失败立即报错阻断，不弹出确认浮层。
    /// 【副作用】：更新预览模型并弹起导入确认浮层。
    public func inspectImportedData(_ data: Data) throws {
        do {
            let preview = try backupService.previewBackup(data: data)
            pendingImportData = data
            pendingImportPreview = preview
            isImportPreviewPresented = true
            statusBanner = nil
            statusIsError = false
        } catch {
            setBanner(error.localizedDescription, isError: true)
            throw error
        }
    }

    /// 【业务意图】：在用户于预览弹窗确定「合并」或「覆盖」后正式执行全量数据还原，并刷新全部统计与云目录。
    /// 【边界条件】：无待处理数据时幂等忽略。
    /// 【副作用】：覆写或合并本地 SwiftData 仓库与偏好设置。
    public func confirmRestore(isEnglish: Bool) async {
        guard let data = pendingImportData else { return }
        isWorking = true
        defer { isWorking = false }

        do {
            let report = try await backupService.restoreBackup(data: data, strategy: selectedStrategy)
            lastRestoreReport = report
            isImportPreviewPresented = false
            pendingImportData = nil
            pendingImportPreview = nil
            domainStats = await backupService.computeDomainStatistics()
            sensoryFeedback?.trigger(.achievementUnlocked)
            let msg = isEnglish
                ? "Restored \(report.restoredSoundscapes) soundscapes & \(report.restoredSessions) sessions."
                : "已成功还原 \(report.restoredSoundscapes) 组声景与 \(report.restoredSessions) 条历史会话"
            setBanner(msg, isError: false)
        } catch {
            setBanner(error.localizedDescription, isError: true)
        }
    }

    /// 切换 iCloud Drive 周期自动备份开关
    public func setICloudAutoBackupEnabled(_ enabled: Bool, isEnglish: Bool) async {
        var prefs = preferencesRepository.load()
        prefs.iCloudAutoBackupEnabled = enabled
        preferencesRepository.save(prefs)
        isICloudAutoBackupEnabled = enabled
        sensoryFeedback?.trigger(.layerToggle)

        if enabled {
            _ = await triggerManualICloudBackup(isEnglish: isEnglish)
        }
    }

    /// 立即向 iCloud Drive 上传一份最新快照备份
    @discardableResult
    public func triggerManualICloudBackup(isEnglish: Bool) async -> Bool {
        isWorking = true
        defer { isWorking = false }

        let ok = await backupService.performICloudBackupIfDue(force: true)
        await refreshAll()
        if ok {
            sensoryFeedback?.trigger(.sessionBoundary)
            setBanner(
                isEnglish ? "Backed up to iCloud Drive." : "已成功备份至 iCloud Drive",
                isError: false
            )
        } else {
            setBanner(
                isEnglish ? "iCloud Drive is unavailable on this device." : "当前设备未启用 iCloud Drive，暂无法写入云端",
                isError: true
            )
        }
        return ok
    }

    /// 从 iCloud Drive 下载并预览指定备份以准备恢复
    public func previewICloudBackup(entry: HushCloudBackupEntry) async {
        isWorking = true
        defer { isWorking = false }

        do {
            let data = try await backupService.loadICloudBackupData(fileName: entry.fileName)
            try inspectImportedData(data)
        } catch {
            setBanner(error.localizedDescription, isError: true)
        }
    }

    /// 确认永久清空所有专注/呼吸/睡眠记录（保留内置声景与偏好）
    public func confirmClearAllSessions(isEnglish: Bool) async {
        isWorking = true
        defer { isWorking = false }

        await onClearAllSessionsRequested?()
        await refreshAll()
        setBanner(
            isEnglish ? "Cleared all session history." : "已清空全部历史会话记录",
            isError: false
        )
    }

    private func writeTemporaryBackupFile(data: Data) -> URL? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Hush-Backup-\(formatter.string(from: Date())).hushbackup")
        do {
            try data.write(to: url, options: [.atomic])
            return url
        } catch {
            return nil
        }
    }

    private func setBanner(_ message: String, isError: Bool) {
        statusBanner = message
        statusIsError = isError
    }
}
