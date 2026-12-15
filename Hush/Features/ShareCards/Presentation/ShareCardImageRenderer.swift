import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 【职责说明】：基于 SwiftUI 原生 `ImageRenderer` 的高分辨率分享长图 PNG 渲染与沙盒临时导出服务。
/// 【设计模式】：离屏渲染导出器（MainActor Offscreen Image Renderer）。
/// 【设计原则】：遵循单一职责原则(SRP)与零第三方图形依赖规范。
@MainActor
public enum ShareCardImageRenderer {
    /// 【业务意图】：把任意纯声明式分享卡片视图渲染为 3x Retina PNG 写入沙盒临时目录并返回可接管系统 `ShareLink` 的文件 URL。
    /// 【边界条件】：强制显式指定 `scale` 与文件安全命名，渲染失败返回 `HushError.invalidParameter`。
    /// 【副作用】：向系统临时文件夹 `HushShareCards/` 写入 PNG 图片文件。
    public static func renderPNG<Content: View>(
        view: Content,
        fileNamePrefix: String,
        scale: CGFloat = 3.0,
        outputDirectory: URL? = nil
    ) throws -> URL {
        let dir = outputDirectory
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("HushShareCards", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let renderer = ImageRenderer(content: view)
        renderer.scale = max(1.0, scale)

        #if canImport(UIKit)
        guard let image = renderer.uiImage,
              let pngData = image.pngData(),
              !pngData.isEmpty else {
            throw HushError.invalidParameter("无法将当前海报渲染为 PNG 图像")
        }
        #else
        throw HushError.invalidParameter("当前平台不支持 UIImage 导出")
        #endif

        let safePrefix = fileNamePrefix
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let base = safePrefix.isEmpty ? "HushCard" : safePrefix
        let fileURL = dir.appendingPathComponent("\(base)_\(UUID().uuidString.prefix(8)).png")
        try pngData.write(to: fileURL, options: [.atomic])
        return fileURL
    }
}
