import AVFoundation
import Foundation
import os

/// 【职责说明】：基于 Apple 原生 `AVAudioEngine` 与立体声 `AVAudioSourceNode` 的生产级音频输出宿主实现。
/// 【设计模式】：适配器模式（Adapter Pattern）。
/// 【设计原则】：遵循单一职责原则(SRP)、里氏替换原则(LSP)与实时音频线程无阻塞安全原则。
public final class AVAudioEngineGraphHost: AudioGraphHosting, @unchecked Sendable {
    /// 【职责说明】：包装非 `Sendable` 系统音频对象以便在互斥锁内部安全交接所有权。
    /// 【设计模式】：所有权包装盒（Ownership Transfer Box）。
    /// 【设计原则】：遵循 Swift 6 严格并发隔离要求。
    private struct UncheckedBox<Value>: @unchecked Sendable {
        let value: Value
    }

    private struct GraphState: Sendable {
        var engine: UncheckedBox<AVAudioEngine>?
        var sourceNode: UncheckedBox<AVAudioSourceNode>?
        var sampleRate: Double = 48_000.0
        var continuations: [UUID: AsyncStream<Void>.Continuation] = [:]
        var configObserver: UncheckedBox<NSObjectProtocol>?
    }

    private let lock = OSAllocatedUnfairLock(initialState: GraphState())

    /// 【业务意图】：读取当前音频输出图所使用的采样率（Hz）。
    /// 【边界条件】：未启动时返回标准默认值 `48_000.0` Hz。
    /// 【副作用】：只读加锁查询。
    public var currentSampleRate: Double {
        lock.withLock { $0.sampleRate }
    }

    /// 【业务意图】：初始化基于 `AVAudioEngine` 的音频输出图宿主。
    /// 【边界条件】：惰性创建底层 `AVAudioEngine`，未调用 `start` 前不触发硬件启动。
    /// 【副作用】：无副作用。
    public init() {}

    deinit {
        let observer = lock.withLock { state -> UncheckedBox<NSObjectProtocol>? in
            let obs = state.configObserver
            state.configObserver = nil
            state.engine?.value.stop()
            state.engine = nil
            state.sourceNode = nil
            return obs
        }
        if let observer {
            NotificationCenter.default.removeObserver(observer.value)
        }
    }

    /// 【业务意图】：构造 `AVAudioSourceNode -> mainMixerNode -> outputNode` 立体声非交错渲染拓扑并启动音频流。
    /// 【边界条件】：若底层硬件输出采样率为 0（部分模拟器特殊场景），自动回退标准 `48_000 Hz` 立体声格式；启动失败映射为 `HushError.audioEngineUnavailable`。
    /// 【副作用】：分配并启动系统级音频渲染线程。
    public func start(renderKernel: AudioMixerKernel) throws {
        // 若引擎实例已存在且已准备好节点图，直接尝试恢复启动
        let existingEngine: UncheckedBox<AVAudioEngine>? = lock.withLock { state in
            if let engine = state.engine, state.sourceNode != nil {
                return engine
            }
            return nil
        }

        if let engineBox = existingEngine {
            let engine = engineBox.value
            if !engine.isRunning {
                do {
                    engine.prepare()
                    try engine.start()
                } catch {
                    throw HushError.audioEngineUnavailable(error.localizedDescription)
                }
            }
            return
        }

        let engine = AVAudioEngine()
        let outputFormat = engine.outputNode.outputFormat(forBus: 0)
        let resolvedSR = outputFormat.sampleRate > 0 ? outputFormat.sampleRate : 48_000.0

        guard let stereoFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: resolvedSR,
            channels: 2,
            interleaved: false
        ) else {
            throw HushError.audioEngineUnavailable("无法创建立体声 Float32 音频格式")
        }

        let sourceNode = AVAudioSourceNode(format: stereoFormat) { [renderKernel] _, _, frameCount, audioBufferList -> OSStatus in
            let numBuffers = Int(audioBufferList.pointee.mNumberBuffers)
            let buffersOffset = MemoryLayout<AudioBufferList>.offset(of: \.mBuffers) ?? 8
            let buffers = UnsafeBufferPointer(
                start: UnsafeRawPointer(audioBufferList).advanced(by: buffersOffset).assumingMemoryBound(to: AudioBuffer.self),
                count: numBuffers
            )
            let count = Int(frameCount)
            guard count > 0, buffers.count >= 2,
                  let leftData = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let rightData = buffers[1].mData?.assumingMemoryBound(to: Float.self) else {
                for buffer in buffers {
                    if let raw = buffer.mData {
                        memset(raw, 0, Int(buffer.mDataByteSize))
                    }
                }
                return noErr
            }

            renderKernel.render(
                left: leftData,
                right: rightData,
                frameCount: count,
                sampleRate: resolvedSR
            )
            return noErr
        }

        engine.attach(sourceNode)
        engine.connect(sourceNode, to: engine.mainMixerNode, format: stereoFormat)
        engine.mainMixerNode.outputVolume = 1.0

        let observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: nil
        ) { [weak self] _ in
            self?.emitConfigurationChange()
        }

        do {
            engine.prepare()
            try engine.start()
        } catch {
            NotificationCenter.default.removeObserver(observer)
            throw HushError.audioEngineUnavailable(error.localizedDescription)
        }

        let engineBox = UncheckedBox(value: engine)
        let sourceNodeBox = UncheckedBox(value: sourceNode)
        let observerBox = UncheckedBox(value: observer)
        lock.withLock { state in
            state.engine = engineBox
            state.sourceNode = sourceNodeBox
            state.sampleRate = resolvedSR
            state.configObserver = observerBox
        }
    }

    /// 【业务意图】：挂起音频输出图渲染，保留节点图以备秒级恢复播放。
    /// 【边界条件】：引擎未运行时安全忽略。
    /// 【副作用】：暂停 `AVAudioEngine`。
    public func pause() {
        let engine = lock.withLock { $0.engine }
        engine?.value.pause()
    }

    /// 【业务意图】：完全停止并拆解音频渲染图与配置变更监听。
    /// 【边界条件】：可重复幂等调用。
    /// 【副作用】：停止音频渲染线程并释放节点图。
    public func stop() {
        let removed: (UncheckedBox<AVAudioEngine>?, UncheckedBox<NSObjectProtocol>?) = lock.withLock { state in
            let eng = state.engine
            let obs = state.configObserver
            state.engine = nil
            state.sourceNode = nil
            state.configObserver = nil
            return (eng, obs)
        }
        if let observer = removed.1 {
            NotificationCenter.default.removeObserver(observer.value)
        }
        removed.0?.value.stop()
        removed.0?.value.reset()
    }

    /// 【业务意图】：订阅底层音频硬件配置变更（如插拔外接声卡或耳机）通知流。
    /// 【边界条件】：流终止时自动清理延续句柄。
    /// 【副作用】：在内部字典注册异步监听流。
    public func configurationChangeStream() -> AsyncStream<Void> {
        let token = UUID()
        return AsyncStream { continuation in
            lock.withLock { state in
                state.continuations[token] = continuation
            }
            continuation.onTermination = { [weak self] _ in
                self?.removeContinuation(for: token)
            }
        }
    }

    /// 【业务意图】：向全部订阅者广播配置变更信号。
    /// 【边界条件】：无订阅者时安全跳过。
    /// 【副作用】：向异步流推送空元组信号。
    private func emitConfigurationChange() {
        let list = lock.withLock { Array($0.continuations.values) }
        for continuation in list {
            continuation.yield(())
        }
    }

    /// 【业务意图】：清理已关闭的订阅句柄。
    /// 【边界条件】：幂等移除。
    /// 【副作用】：从字典删除对应 token。
    private func removeContinuation(for token: UUID) {
        lock.withLock { state in
            _ = state.continuations.removeValue(forKey: token)
        }
    }
}
