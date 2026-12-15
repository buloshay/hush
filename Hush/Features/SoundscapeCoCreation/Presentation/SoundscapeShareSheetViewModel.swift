import Foundation
import Observation
#if canImport(UIKit)
import UIKit
#endif

/// 【职责说明】：声景分享码生成与署名共创 Sheet 视图模型，负责编码任意声景为 `HUSH1-...` 紧凑分享码、剪贴板复制、系统分享文案拼装以及触发「复制为我的」Remix 入口。
/// 【设计模式】：MVVM 视图模型（ViewModel）。
/// 【设计原则】：遵循单一职责原则(SRP)与值语义零服务端边界原则。
@MainActor
@Observable
public final class SoundscapeShareSheetViewModel: Identifiable {
    public nonisolated var id: UUID { soundscape.id }

    public let soundscape: Soundscape
    public private(set) var shareCode: String = ""
    public private(set) var encodedByteCount: Int = 0
    public private(set) var errorMessage: String?
    public private(set) var statusBanner: String?

    private let sensoryFeedback: SensoryFeedbackProviding?
    private let onRequestRemix: ((Soundscape) async -> Void)?

    /// 【业务意图】：构建指定声景的分享码管理视图模型并立即同步计算 `HUSH1-...` 编码。
    /// 【边界条件】：若声景为空声层，优雅展示原因而不崩溃。
    /// 【副作用】：纯内存计算分享码字节。
    public init(
        soundscape: Soundscape,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        onRequestRemix: ((Soundscape) async -> Void)? = nil
    ) {
        self.soundscape = soundscape
        self.sensoryFeedback = sensoryFeedback
        self.onRequestRemix = onRequestRemix
        regenerateCode()
    }

    public func regenerateCode() {
        do {
            let code = try SoundscapeShareCodeCodec.encode(soundscape)
            self.shareCode = code
            self.encodedByteCount = code.utf8.count
            self.errorMessage = nil
        } catch let err as SoundscapeShareCodeError {
            self.shareCode = ""
            self.encodedByteCount = 0
            self.errorMessage = err.localizedDescription(isEnglish: false)
        } catch {
            self.shareCode = ""
            self.encodedByteCount = 0
            self.errorMessage = error.localizedDescription
        }
    }

    /// 构建适合发往聊天软件或系统的双语图文分享文案
    public func shareMessageText(isEnglish: Bool) -> String {
        SoundscapeShareCodeCodec.formattedShareText(for: soundscape, code: shareCode, isEnglish: isEnglish)
    }

    /// 一键复制纯粹的 `HUSH1-...` 分享码到剪贴板
    public func copyShareCode(isEnglish: Bool) {
        guard !shareCode.isEmpty else { return }
        #if canImport(UIKit)
        UIPasteboard.general.string = shareCode
        #endif
        sensoryFeedback?.trigger(.layerToggle)
        statusBanner = isEnglish ? "Share code copied to clipboard" : "已复制 HUSH1 分享码到剪贴板"
    }

    /// 将当前浏览声景派生为个人可自由微调的自定义 Remix
    public func remixAsCustom(isEnglish: Bool) async {
        sensoryFeedback?.trigger(.sessionBoundary)
        await onRequestRemix?(soundscape)
        statusBanner = isEnglish ? "Saved remix to Studio" : "已复制为我的自定义配方并加载"
    }
}
