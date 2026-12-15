import Foundation
import Observation

/// 【职责说明】：管理离线混音导出面板的全部状态流转（来源选择、格式与时长配置、后台离屏进度跟踪、取消及结果元数据展示）。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 依赖注入（DI）。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)，仅依赖抽象 `MixExporting`。
@MainActor
@Observable
public final class MixExportViewModel {
    private let exporter: MixExporting
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let entitlementProvider: EntitlementProviding?
    /// 尝试导出受限格式或时长时唤起创作者包付费墙回调
    public var onRequestUpgrade: (() -> Void)?

    /// 导出目标标题
    public var exportTitle: String
    /// 供切换导出的声景列表
    public let availableSoundscapes: [Soundscape]
    /// 当前混音工作台实时活跃声层快照
    public let studioLayers: [SoundLayer]
    /// 当前工作台混响总线配置
    public let studioReverbConfig: ReverbBusConfig
    /// 当前工作台主音量
    public let studioMasterVolume: Double

    /// 选中的导出源ID（`nil` 代表导出当前实时混音台）
    public var selectedSoundscapeID: UUID?
    /// 选中的导出音频格式（M4A / WAV）
    public var selectedFormat: AudioExportFormat = .m4a
    /// 选中的导出时长（秒）
    public var selectedDurationSeconds: Int = AudioExportDurationPreset.minute1.rawValue

    /// 是否正在后台离线渲染
    public private(set) var isExporting: Bool = false
    /// 离线渲染进度（0.0 ~ 1.0）
    public private(set) var progress: Double = 0.0
    /// 导出成功后的本地成品文件信息
    public private(set) var exportResult: MixExportResult?
    /// 非致命错误提示文本
    public private(set) var errorMessage: String?

    private var exportTask: Task<Void, Never>?

    /// 【业务意图】：使用离线导出器、当前工作室状态与备选声景库构造导出视图模型。
    /// 【边界条件】：支持传入任意初始状态；若当前混音全静音则提示切换精选声景。
    /// 【副作用】：无初始化持久化或渲染副作用。
    public init(
        exporter: MixExporting,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        defaultTitle: String,
        studioLayers: [SoundLayer],
        studioReverbConfig: ReverbBusConfig,
        studioMasterVolume: Double,
        availableSoundscapes: [Soundscape],
        entitlementProvider: EntitlementProviding? = nil
    ) {
        self.exporter = exporter
        self.sensoryFeedback = sensoryFeedback
        self.entitlementProvider = entitlementProvider
        self.exportTitle = defaultTitle
        self.studioLayers = studioLayers
        self.studioReverbConfig = studioReverbConfig
        self.studioMasterVolume = studioMasterVolume
        self.availableSoundscapes = availableSoundscapes
    }

    /// 当前是否已拥有无限制长时导出与无损 WAV 导出资格（未注入门禁时默认解锁以兼容既有多端测试）
    public var isFullExportUnlocked: Bool {
        entitlementProvider?.isCreatorUnlocked ?? true
    }

    /// 判断目标导出时长是否允许直接导出（免费版上限 60 秒试听）
    public func isDurationUnlocked(_ durationSeconds: Int) -> Bool {
        isFullExportUnlocked || durationSeconds <= 60
    }

    /// 判断目标音频编码格式是否允许直接导出（免费版开放 AAC `.m4a`）
    public func isFormatUnlocked(_ format: AudioExportFormat) -> Bool {
        isFullExportUnlocked || format == .m4a
    }

    /// 【业务意图】：计算当前所选导出源对应的生效声层集合。
    /// 【边界条件】：自动过滤已静音声层。
    /// 【副作用】：纯只读计算。
    public var resolvedActiveLayers: [SoundLayer] {
        if let selectedSoundscapeID,
           let preset = availableSoundscapes.first(where: { $0.id == selectedSoundscapeID }) {
            return preset.layers.filter { !$0.isMuted && $0.volume > 0.001 }
        }
        return studioLayers.filter { !$0.isMuted && $0.volume > 0.001 }
    }

    /// 【业务意图】：计算当前所选导出源对应的全局混响配置。
    /// 【边界条件】：选择预设声景时采用该声景自带混响；当前混音使用工作台全局混响。
    /// 【副作用】：纯只读计算。
    public var resolvedReverbConfig: ReverbBusConfig {
        if let selectedSoundscapeID,
           let preset = availableSoundscapes.first(where: { $0.id == selectedSoundscapeID }) {
            return preset.resolvedReverbConfig
        }
        return studioReverbConfig
    }

    /// 【业务意图】：切换导出源（实时工作台混音或某个指定声景）并同步更新默认导出文件名。
    /// 【边界条件】：切换时清除旧的错误与上一次导出卡片以避免混淆。
    /// 【副作用】：更新 `selectedSoundscapeID` 与 `exportTitle`。
    public func selectSource(soundscapeID: UUID?, studioTitle: String) {
        selectedSoundscapeID = soundscapeID
        if let soundscapeID,
           let preset = availableSoundscapes.first(where: { $0.id == soundscapeID }) {
            exportTitle = preset.name
        } else {
            exportTitle = studioTitle
        }
        exportResult = nil
        errorMessage = nil
        sensoryFeedback?.trigger(.dockSwitch)
    }

    /// 【业务意图】：启动后台离线音频渲染，实时回传渲染进度且全程不阻塞界面与实时音频播放。
    /// 【边界条件】：重复点击在渲染期间被安全忽略；全部声层静音时给出清晰报错提示。
    /// 【副作用】：在 `Task` 内驱动 `OfflineMixExporter` 并生成本地音频文件。
    public func startExport() {
        guard !isExporting else { return }
        let targetLayers = resolvedActiveLayers
        guard !targetLayers.isEmpty else {
            errorMessage = "当前源未开启任何有效声层，请先启用声层或选择一个预设声景"
            return
        }
        guard isFormatUnlocked(selectedFormat), isDurationUnlocked(selectedDurationSeconds) else {
            errorMessage = HushL10n.text(.exportCreatorGateNote)
            onRequestUpgrade?()
            return
        }

        errorMessage = nil
        exportResult = nil
        progress = 0.0
        isExporting = true
        sensoryFeedback?.trigger(.sessionBoundary)

        let request = MixExportRequest(
            title: exportTitle,
            layers: targetLayers,
            reverbConfig: resolvedReverbConfig,
            masterVolume: studioMasterVolume,
            durationSeconds: selectedDurationSeconds,
            format: selectedFormat
        )

        exportTask = Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await self.exporter.export(request: request) { value in
                    Task { @MainActor [weak self] in
                        self?.progress = min(max(value, 0.0), 1.0)
                    }
                }
                guard !Task.isCancelled else { return }
                self.progress = 1.0
                self.exportResult = result
                self.isExporting = false
                self.sensoryFeedback?.trigger(.sessionBoundary)
            } catch is CancellationError {
                self.isExporting = false
                self.progress = 0.0
            } catch {
                self.isExporting = false
                self.errorMessage = error.localizedDescription
            }
        }
    }

    /// 【业务意图】：取消正在进行的离线渲染任务并复位状态。
    /// 【边界条件】：未导出时为空操作。
    /// 【副作用】：取消后台导出任务，触发局部临时文件清理。
    public func cancelExport() {
        exportTask?.cancel()
        exportTask = nil
        isExporting = false
        progress = 0.0
    }

    /// 【业务意图】：格式化导出文件体积文本（如 `1.4 MB` / `320 KB`）。
    /// 【边界条件】：覆盖字节到兆字节区间。
    /// 【副作用】：纯字符串格式化。
    public static func formattedFileSize(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(0, bytes), countStyle: .file)
    }
}
