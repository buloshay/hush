import Foundation
import Observation
#if canImport(UIKit)
import UIKit
#endif

/// 【职责说明】：分享码导入、校验预览与同 ID 冲突解决弹窗视图模型。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 策略协调器。
/// 【设计原则】：遵循单一职责原则(SRP)与先校验后写库零破坏原则。
@MainActor
@Observable
public final class SoundscapeImportSheetViewModel: Identifiable {
    public nonisolated let id = UUID()
    private let libraryService: SoundscapeLibraryManaging
    private let preferencesRepository: PreferencesRepository
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let onImported: ((Soundscape, Bool) async -> Void)?

    /// 用户输入或粘贴的原始口令文本
    public var rawInputText: String = "" {
        didSet {
            evaluateDraft()
        }
    }
    /// 用户选择的导入碰撞解决策略
    public var selectedStrategy: SoundscapeImportConflictStrategy = .keepBothAsNewCopy {
        didSet {
            evaluateDraft()
        }
    }
    /// 解码成功后的预览模型（若包含同 ID 冲突检测结论）
    public private(set) var decodedSoundscape: Soundscape?
    /// 模拟冲突裁决结论预览
    public private(set) var previewResolution: SoundscapeImportResolutionResult?
    /// 错误提示（例如前缀错误、CRC-32 篡改、未来高版本）
    public private(set) var diagnosticError: String?
    /// 操作反馈条
    public private(set) var statusMessage: String?

    private var cachedExistingSoundscapes: [Soundscape] = []
    private var preferredEnglish: Bool = false

    /// 【业务意图】：组装分享码导入视图模型。
    /// 【边界条件】：解码错误即时暴露精准诊断；写库由用户主动点击导入确认执行。
    /// 【副作用】：初始化异步加载现有声景列表用于同 ID 冲突扫描。
    public init(
        libraryService: SoundscapeLibraryManaging,
        preferencesRepository: PreferencesRepository,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        isEnglish: Bool = false,
        initialText: String = "",
        onImported: ((Soundscape, Bool) async -> Void)? = nil
    ) {
        self.libraryService = libraryService
        self.preferencesRepository = preferencesRepository
        self.sensoryFeedback = sensoryFeedback
        self.preferredEnglish = isEnglish
        self.rawInputText = initialText
        self.onImported = onImported
        if !initialText.isEmpty {
            evaluateDraft()
        }
    }

    public func refreshExistingCatalog(isEnglish: Bool) async {
        self.preferredEnglish = isEnglish
        cachedExistingSoundscapes = (try? await libraryService.fetchAllSoundscapes()) ?? []
        evaluateDraft()
    }

    /// 从系统剪贴板读取候选口令文本
    public func pasteFromClipboard() {
        #if canImport(UIKit)
        if let str = UIPasteboard.general.string {
            rawInputText = str
        }
        #endif
        sensoryFeedback?.trigger(.layerToggle)
    }

    /// 实时对当前输入框文本跑二进制解码与同 ID 冲突预检
    public func evaluateDraft() {
        let trimmed = rawInputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            decodedSoundscape = nil
            previewResolution = nil
            diagnosticError = nil
            return
        }

        do {
            let decoded = try SoundscapeShareCodeCodec.decode(from: trimmed)
            decodedSoundscape = decoded
            diagnosticError = nil
            previewResolution = SoundscapeImportConflictResolver.resolve(
                incoming: decoded,
                existingSoundscapes: cachedExistingSoundscapes,
                strategy: selectedStrategy
            )
        } catch let err as SoundscapeShareCodeError {
            decodedSoundscape = nil
            previewResolution = nil
            diagnosticError = err.localizedDescription(isEnglish: preferredEnglish)
        } catch {
            decodedSoundscape = nil
            previewResolution = nil
            diagnosticError = error.localizedDescription
        }
    }

    /// 将解码后的声景正式落盘至本地声景库并可选立即播放
    @discardableResult
    public func confirmImport(autoPlay: Bool) async -> Soundscape? {
        if cachedExistingSoundscapes.isEmpty {
            cachedExistingSoundscapes = (try? await libraryService.fetchAllSoundscapes()) ?? []
        }
        guard let decoded = decodedSoundscape else {
            evaluateDraft()
            return nil
        }

        let resolution = SoundscapeImportConflictResolver.resolve(
            incoming: decoded,
            existingSoundscapes: cachedExistingSoundscapes,
            strategy: selectedStrategy
        )
        do {
            let saved = try await libraryService.saveImportedSoundscape(resolution.resolvedSoundscape)
            cachedExistingSoundscapes = (try? await libraryService.fetchAllSoundscapes()) ?? []
            sensoryFeedback?.trigger(.sessionBoundary)
            statusMessage = preferredEnglish
                ? "Imported “\(saved.name)”"
                : "已导入声景「\(saved.name)」"
            await onImported?(saved, autoPlay)
            return saved
        } catch {
            diagnosticError = error.localizedDescription
            return nil
        }
    }
}
