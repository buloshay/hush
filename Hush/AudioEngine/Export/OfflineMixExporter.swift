import AVFoundation
import Foundation

/// 【职责说明】：离线混音导出文件格式枚举（支持无损 WAV 母带与高压缩比 M4A AAC）。
/// 【设计模式】：策略描述符枚举（Format Descriptor Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public enum AudioExportFormat: String, CaseIterable, Codable, Sendable, Identifiable {
    /// Apple 生态高兼容性 AAC M4A 音频格式
    case m4a
    /// 32-bit Float 标准非压缩 WAV 无损母带格式
    case wav

    public var id: String { rawValue }

    /// 【业务意图】：提供面向用户的中文格式名称。
    /// 【边界条件】：覆盖全部枚举分支。
    /// 【副作用】：纯只读。
    public var displayTitle: String {
        switch self {
        case .m4a:
            return "M4A · 高效分享"
        case .wav:
            return "WAV · 无损母带"
        }
    }

    /// 【业务意图】：提供导出文件标准扩展名。
    /// 【边界条件】：小写扩展名。
    /// 【副作用】：纯只读。
    public var fileExtension: String { rawValue }
}

/// 【职责说明】：离线导出常用时长预设枚举。
/// 【设计模式】：快捷配置枚举（Duration Preset Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum AudioExportDurationPreset: Int, CaseIterable, Sendable, Identifiable {
    case seconds15 = 15
    case seconds30 = 30
    case minute1 = 60
    case minute3 = 180
    case minute5 = 300
    case minute10 = 600

    public var id: Int { rawValue }

    /// 【业务意图】：生成面向界面的可读时长标签。
    /// 【边界条件】：覆盖秒与分钟单位。
    /// 【副作用】：纯只读。
    public var label: String {
        if rawValue < 60 {
            return "\(rawValue) 秒"
        }
        return "\(rawValue / 60) 分钟"
    }
}

/// 【职责说明】：封装一次离线混音渲染导出的完整输入规格（声层拓扑、混响总线、格式、采样率与淡入淡出）。
/// 【设计模式】：请求参数对象（Export Request DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与值语义并发安全(`Sendable`)。
public struct MixExportRequest: Sendable, Equatable {
    /// 导出文件基础标题
    public let title: String
    /// 需要渲染的声层集合
    public let layers: [SoundLayer]
    /// 随声景附带的全局 Schroeder 混响总线配置
    public let reverbConfig: ReverbBusConfig
    /// 主输出增益（0.0 ~ 1.0）
    public let masterVolume: Double
    /// 目标导出总时长（秒，钳位至 `1...1800`）
    public let durationSeconds: Int
    /// 输出音频编码格式
    public let format: AudioExportFormat
    /// 渲染采样率（Hz，默认 `48_000`）
    public let sampleRate: Double
    /// 开头平滑淡入秒数
    public let fadeInSeconds: Double
    /// 结尾平滑淡出秒数
    public let fadeOutSeconds: Double

    /// 【业务意图】：构造离线混音导出任务请求。
    /// 【边界条件】：自动钳位时长、音量与采样率至安全有效区间。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        title: String,
        layers: [SoundLayer],
        reverbConfig: ReverbBusConfig = .off,
        masterVolume: Double = 0.85,
        durationSeconds: Int = 60,
        format: AudioExportFormat = .m4a,
        sampleRate: Double = 48_000.0,
        fadeInSeconds: Double = 0.25,
        fadeOutSeconds: Double = 1.5
    ) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.title = trimmed.isEmpty ? "Hush_Soundscape" : trimmed
        self.layers = layers
        self.reverbConfig = reverbConfig
        self.masterVolume = min(max(masterVolume.isFinite ? masterVolume : 0.85, 0.0), 1.0)
        self.durationSeconds = min(max(1, durationSeconds), 1_800)
        self.format = format
        self.sampleRate = min(max(sampleRate.isFinite ? sampleRate : 48_000.0, 22_050.0), 96_000.0)
        self.fadeInSeconds = max(0.0, fadeInSeconds)
        self.fadeOutSeconds = max(0.0, fadeOutSeconds)
    }
}

/// 【职责说明】：记录离线渲染导出完成后在本地磁盘生成的成品文件元数据。
/// 【设计模式】：结果值对象（Export Result DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct MixExportResult: Equatable, Sendable {
    /// 生成音频文件的本地完整路径 URL
    public let fileURL: URL
    /// 实际导出的容器格式
    public let format: AudioExportFormat
    /// 目标渲染秒数
    public let durationSeconds: Int
    /// 文件磁盘字节大小
    public let fileSizeBytes: Int64
    /// 实际渲染采样总帧数
    public let renderedFrames: Int

    /// 【业务意图】：构造离线导出结果对象。
    /// 【边界条件】：文件字节数非负。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        fileURL: URL,
        format: AudioExportFormat,
        durationSeconds: Int,
        fileSizeBytes: Int64,
        renderedFrames: Int
    ) {
        self.fileURL = fileURL
        self.format = format
        self.durationSeconds = durationSeconds
        self.fileSizeBytes = max(0, fileSizeBytes)
        self.renderedFrames = max(0, renderedFrames)
    }
}

/// 【职责说明】：离线混音音频导出服务协议，抽象后台离屏渲染流程，便于测试注入或扩展格式。
/// 【设计模式】：服务协议抽象（Exporter Service Protocol）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与接口隔离原则(ISP)。
public protocol MixExporting: Sendable {
    /// 【业务意图】：异步离屏渲染声景或自定义混音为可分享的音频文件，期间通过闭包上报 `0.0...1.0` 渲染进度。
    /// 【边界条件】：绝不阻塞主线程与正在播放的实时硬件音频图；支持协作式 `Task` 取消与异常清理临时文件。
    /// 【副作用】：向系统临时导出目录写入 `.wav` 或 `.m4a` 音频文件。
    func export(
        request: MixExportRequest,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> MixExportResult
}

/// 【职责说明】：基于 Apple 原生 `AVAudioEngine` 离线手动渲染模式（Manual Rendering Mode）与独立 `AudioMixerKernel` 的离屏混音渲染导出器。
/// 【设计模式】：后台隔离管线（Isolated Offline Audio Renderer）。
/// 【设计原则】：遵循单一职责原则(SRP)与零 UI 阻塞原则，所有文件编解码均使用原生 `AVFoundation`。
public final class OfflineMixExporter: MixExporting, Sendable {
    private let registry: SoundSynthesizerRegistry
    private let outputDirectory: URL

    /// 【业务意图】：注入声源合成器注册表与目标导出临时文件夹（默认为系统临时目录下的 `HushExports`）。
    /// 【边界条件】：不会干扰运行中的主应用音频硬件引擎。
    /// 【副作用】：保存只读依赖配置。
    public init(
        registry: SoundSynthesizerRegistry,
        outputDirectory: URL? = nil
    ) {
        self.registry = registry
        self.outputDirectory = outputDirectory
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("HushExports", isDirectory: true)
    }

    /// 【业务意图】：使用独立 `AVAudioEngine` 离线手动渲染并写出高质量立体声 WAV / M4A 文件。
    /// 【边界条件】：若输入全部声层均静音仍拒绝无效空渲染或按当前拓扑完整合成；取消任务会自动删掉残缺临时文件。
    /// 【副作用】：创建输出目录并写入最终音频文件。
    public func export(
        request: MixExportRequest,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> MixExportResult {
        let activeLayers = request.layers.filter { !$0.isMuted && $0.volume > 0.001 }
        guard !activeLayers.isEmpty else {
            throw HushError.invalidParameter("请至少开启一个声层后再导出音频")
        }

        let strategies = await registry.allStrategies()
        guard !strategies.isEmpty else {
            throw HushError.audioEngineUnavailable("合成策略注册表未就绪")
        }

        let directory = outputDirectory
        return try await Task.detached(priority: .userInitiated) {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

            let fileName = Self.sanitizedFileName(title: request.title, ext: request.format.fileExtension)
            let fileURL = directory.appendingPathComponent(fileName)
            if FileManager.default.fileExists(atPath: fileURL.path) {
                try? FileManager.default.removeItem(at: fileURL)
            }

            let sampleRate = request.sampleRate
            let chunkSize: AVAudioFrameCount = 2_048
            guard let stereoFormat = AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: sampleRate,
                channels: 2,
                interleaved: false
            ) else {
                throw HushError.audioEngineUnavailable("无法创建离线渲染 PCM 立体声格式")
            }

            // 建立完全隔离的离线混音内核（含全部通道 DSP 与 Schroeder 混响总线）
            let offlineKernel = AudioMixerKernel()
            offlineKernel.syncLayers(
                activeLayers,
                strategies: strategies,
                sampleRate: sampleRate,
                seedBase: UInt64(Date().timeIntervalSince1970) ^ 0xA5A5_5A5A_1234_9876
            )
            offlineKernel.setMasterVolume(request.masterVolume)
            offlineKernel.setReverbConfig(request.reverbConfig)
            offlineKernel.setMasterOutputGate(active: true, fadeDurationSeconds: 0.015)

            // 装配独立 AVAudioEngine 离线手动渲染管线
            let offlineEngine = AVAudioEngine()
            let sourceNode = AVAudioSourceNode(format: stereoFormat) { [offlineKernel] _, _, frameCount, audioBufferList -> OSStatus in
                let numBuffers = Int(audioBufferList.pointee.mNumberBuffers)
                let buffersOffset = MemoryLayout<AudioBufferList>.offset(of: \.mBuffers) ?? 8
                let buffers = UnsafeBufferPointer(
                    start: UnsafeRawPointer(audioBufferList).advanced(by: buffersOffset).assumingMemoryBound(to: AudioBuffer.self),
                    count: numBuffers
                )
                let count = Int(frameCount)
                guard count > 0, buffers.count >= 2,
                      let leftPtr = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                      let rightPtr = buffers[1].mData?.assumingMemoryBound(to: Float.self) else {
                    return noErr
                }
                offlineKernel.render(left: leftPtr, right: rightPtr, frameCount: count, sampleRate: sampleRate)
                return noErr
            }

            offlineEngine.attach(sourceNode)
            offlineEngine.connect(sourceNode, to: offlineEngine.mainMixerNode, format: stereoFormat)

            do {
                try offlineEngine.enableManualRenderingMode(
                    .offline,
                    format: stereoFormat,
                    maximumFrameCount: chunkSize
                )
                offlineEngine.prepare()
                try offlineEngine.start()
            } catch {
                throw HushError.audioEngineUnavailable("离线渲染引擎初始化失败: \(error.localizedDescription)")
            }
            defer {
                offlineEngine.stop()
            }

            guard let renderBuffer = AVAudioPCMBuffer(pcmFormat: offlineEngine.manualRenderingFormat, frameCapacity: chunkSize) else {
                throw HushError.audioEngineUnavailable("无法分配离线 PCM 缓冲区")
            }

            let outputSettings = Self.makeOutputSettings(format: request.format, sampleRate: sampleRate)
            let outputFile: AVAudioFile
            do {
                outputFile = try AVAudioFile(
                    forWriting: fileURL,
                    settings: outputSettings,
                    commonFormat: .pcmFormatFloat32,
                    interleaved: false
                )
            } catch {
                throw HushError.persistenceFailure("无法创建导出音频文件: \(error.localizedDescription)")
            }

            let totalFrames = max(1, Int((Double(request.durationSeconds) * sampleRate).rounded()))
            let fadeInFrames = min(totalFrames / 4, Int((request.fadeInSeconds * sampleRate).rounded()))
            let fadeOutFrames = min(totalFrames / 2, Int((request.fadeOutSeconds * sampleRate).rounded()))

            var framesRendered = 0
            do {
                while framesRendered < totalFrames {
                    try Task.checkCancellation()

                    let remaining = totalFrames - framesRendered
                    let targetCount = AVAudioFrameCount(min(Int(chunkSize), remaining))
                    let status = try offlineEngine.renderOffline(targetCount, to: renderBuffer)

                    switch status {
                    case .success:
                        Self.applyExportEnvelope(
                            buffer: renderBuffer,
                            startFrameIndex: framesRendered,
                            totalFrames: totalFrames,
                            fadeInFrames: fadeInFrames,
                            fadeOutFrames: fadeOutFrames
                        )
                        try outputFile.write(from: renderBuffer)
                        framesRendered += Int(renderBuffer.frameLength)
                        onProgress(min(1.0, Double(framesRendered) / Double(totalFrames)))
                    case .insufficientDataFromInputNode:
                        continue
                    case .cannotDoInCurrentContext:
                        try? await Task.sleep(for: .milliseconds(5))
                    case .error:
                        throw HushError.audioEngineUnavailable("离线音频渲染中断")
                    @unknown default:
                        throw HushError.audioEngineUnavailable("未知离线渲染状态")
                    }
                }
            } catch {
                try? FileManager.default.removeItem(at: fileURL)
                throw error
            }

            onProgress(1.0)

            let fileSize: Int64
            if let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
               let bytes = attrs[.size] as? NSNumber {
                fileSize = bytes.int64Value
            } else {
                fileSize = 0
            }

            return MixExportResult(
                fileURL: fileURL,
                format: request.format,
                durationSeconds: request.durationSeconds,
                fileSizeBytes: fileSize,
                renderedFrames: framesRendered
            )
        }.value
    }

    // MARK: - 内部文件与包络辅助

    private static func makeOutputSettings(format: AudioExportFormat, sampleRate: Double) -> [String: Any] {
        switch format {
        case .wav:
            return [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: 2,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false
            ]
        case .m4a:
            return [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: 2,
                AVEncoderBitRateKey: 192_000,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ]
        }
    }

    private static func sanitizedFileName(title: String, ext: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let cleaned = title.components(separatedBy: invalid).joined(separator: "_").trimmingCharacters(in: .whitespacesAndNewlines)
        let base = cleaned.isEmpty ? "Hush_Soundscape" : cleaned
        let stamp = Int(Date().timeIntervalSince1970)
        return "\(base)_\(stamp).\(ext)"
    }

    private static func applyExportEnvelope(
        buffer: AVAudioPCMBuffer,
        startFrameIndex: Int,
        totalFrames: Int,
        fadeInFrames: Int,
        fadeOutFrames: Int
    ) {
        let count = Int(buffer.frameLength)
        guard count > 0,
              let channelData = buffer.floatChannelData,
              buffer.format.channelCount >= 2 else { return }

        let left = channelData[0]
        let right = channelData[1]

        for i in 0..<count {
            let globalIdx = startFrameIndex + i
            var gain: Float = 1.0

            if fadeInFrames > 0 && globalIdx < fadeInFrames {
                let u = Double(globalIdx) / Double(fadeInFrames)
                gain *= Float(0.5 - 0.5 * cos(u * Double.pi))
            }

            if fadeOutFrames > 0 {
                let tailStart = totalFrames - fadeOutFrames
                if globalIdx >= tailStart {
                    let rem = max(0, totalFrames - 1 - globalIdx)
                    let u = Double(rem) / Double(max(1, fadeOutFrames))
                    gain *= Float(0.5 - 0.5 * cos(u * Double.pi))
                }
            }

            left[i] *= gain
            right[i] *= gain
        }
    }
}
