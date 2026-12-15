import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// 【职责说明】：将离线渲染完成的本地 WAV / M4A 音频文件包装为 `FileDocument`，在 macOS Catalyst / iPadOS 上呼出原生 `NSSavePanel` / 文件选择器进行直存。
/// 【设计模式】：文件文档适配器（SwiftUI FileDocument Adapter）。
/// 【设计原则】：遵循单一职责原则(SRP)与沙盒用户选定读写边界。
public struct HushAudioExportDocument: FileDocument, Sendable {
    public static var readableContentTypes: [UTType] { [.wav, .mpeg4Audio, .audio] }

    public let data: Data
    public let format: AudioExportFormat

    /// 【业务意图】：从离线导出引擎生成的临时文件 URL 装载音频字节封装为可导出文档。
    /// 【边界条件】：读取失败时返回安全零字节回退或捕获错误，避免崩溃。
    /// 【副作用】：读取本地临时文件。
    public init(fileURL: URL, format: AudioExportFormat) throws {
        self.data = try Data(contentsOf: fileURL)
        self.format = format
    }

    /// 【业务意图】：供单元测验或内存管道直接构造成品音频文档。
    /// 【边界条件】：支持任意 `AudioExportFormat`。
    /// 【副作用】：纯值构造。
    public init(data: Data, format: AudioExportFormat) {
        self.data = data
        self.format = format
    }

    public init(configuration: ReadConfiguration) throws {
        guard let regularData = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = regularData
        self.format = configuration.contentType == .wav ? .wav : .m4a
    }

    public func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }

    /// 对应格式的统一类型标识（确保 `.fileExporter` 附上正确扩展名）
    public var utType: UTType {
        switch format {
        case .wav: return .wav
        case .m4a: return .mpeg4Audio
        }
    }
}

/// 【职责说明】：将 RFC 4180 标准专注/睡眠/呼吸会话统计 CSV 文件封装为 `FileDocument`，支持在 macOS 呼出原生 `NSSavePanel` 落盘保存。
/// 【设计模式】：文件文档适配器（CSV FileDocument Adapter）。
/// 【设计原则】：遵循单一职责原则(SRP)与 `Sendable`。
public struct HushCSVExportDocument: FileDocument, Sendable {
    public static var readableContentTypes: [UTType] { [.commaSeparatedText] }

    public let csvData: Data

    /// 【业务意图】：从 UTF-8 字符串创建 CSV 导出文档（前置 UTF-8 BOM 保障 Excel / Numbers 在 macOS 直接识别中文）。
    /// 【边界条件】：自动去重 BOM，绝不重复叠加。
    /// 【副作用】：纯值构造。
    public init(csvContent: String, includeUTF8BOM: Bool = true) {
        var normalized = csvContent
        if includeUTF8BOM && !normalized.hasPrefix("\u{FEFF}") {
            normalized = "\u{FEFF}" + normalized
        }
        self.csvData = Data(normalized.utf8)
    }

    /// 从既有 CSV 临时文件 URL 读取并构造导出文档
    public init(fileURL: URL) throws {
        self.csvData = try Data(contentsOf: fileURL)
    }

    public init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.csvData = contents
    }

    public func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: csvData)
    }
}

/// 【职责说明】：验证从桌面 Finder / 访达拖拽入窗的备份文件 URL 与负载有效性，严格防守沙盒安全作用域访问与非法后缀或超大垃圾文件。
/// 【设计模式】：纯函数边界校验器（Drag-and-Drop File Validator）。
/// 【设计原则】：遵循单一职责原则(SRP)与输入防御原则。
public enum HushBackupDropValidator: Sendable {
    /// 支持拖拽导入的合法扩展名集合（不区分大小写）
    public static let supportedExtensions: Set<String> = ["hushbackup", "json"]
    /// 单个备份档案允许读取的最大安全体积上限（64 MB）
    public static let maxArchiveBytes: Int = 64 * 1024 * 1024

    public enum ValidationError: Error, Equatable, Sendable {
        case unsupportedFileExtension(String)
        case fileTooLarge(Int)
        case unreadableFile
    }

    /// 【业务意图】：校验文件 URL 后缀名是否属于受支持的 `.hushbackup` / `.json` 档案。
    /// 【边界条件】：对非文件 URL 或无扩展名链接返回 `false`。
    /// 【副作用】：纯校验计算。
    public static func isSupportedBackupFileURL(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return supportedExtensions.contains(ext)
    }

    /// 【业务意图】：安全申请沙盒 security-scoped 访问权（若需）并读取验证过的备份字节，供导入预览引擎体检。
    /// 【边界条件】：确保配对 `stopAccessingSecurityScopedResource()`，超出 64MB 或扩展名非法立即拦截拒绝。
    /// 【副作用】：读取本地选定只读文件。
    public static func readValidatedBackupData(from url: URL) throws -> Data {
        let ext = url.pathExtension.lowercased()
        guard supportedExtensions.contains(ext) else {
            throw ValidationError.unsupportedFileExtension(ext)
        }

        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        guard let data = try? Data(contentsOf: url) else {
            throw ValidationError.unreadableFile
        }
        guard data.count <= maxArchiveBytes else {
            throw ValidationError.fileTooLarge(data.count)
        }
        return data
    }
}
