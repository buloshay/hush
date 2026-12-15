import AVFoundation
import Foundation
import Observation
import os

/// 【职责说明】：watchOS 端本机声景音频引擎控制抽象协议，屏蔽底层 `AVAudioEngine` 与音频会话以便业务层和单元测试解耦。
/// 【设计模式】：门面控制契约（Audio Engine Port）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与接口隔离原则(ISP)。
@MainActor
public protocol WatchAudioEngineProtocol: AnyObject {
    /// 当前是否正在播放本机音频
    var isPlaying: Bool { get }
    /// 当前活跃声景 ID
    var activeSoundscapeID: UUID? { get }
    /// 当前主音量（0.0 ~ 1.0）
    var masterVolume: Double { get }
    /// 当前正在混合的声层清单
    var currentLayers: [WatchSoundscapeLayerPreset] { get }

    /// 【业务意图】：加载指定声景配方并按当前活跃状态同步混音内核。
    /// 【边界条件】：未激活声层在静音零增益状态下保持可秒启热备。
    /// 【副作用】：配置内核混音槽位。
    func loadSoundscape(_ soundscape: WatchSoundscapePresetDTO, autoPlay: Bool) async

    /// 【业务意图】：启动或恢复本机手表扬声器/蓝牙耳机发声。
    /// 【边界条件】：无任何启用声层时自动点亮首个声层避免“静音启动困惑”。
    /// 【副作用】：配置 `AVAudioSession` 并启动 `AVAudioEngine`。
    func startPlayback() async

    /// 【业务意图】：即时停止本机音频输出与释放实时节点，节省腕上电量。
    /// 【边界条件】：可重复安全调用。
    /// 【副作用】：停止 `AVAudioEngine` 并取消渐弱任务。
    func stopPlayback() async

    /// 【业务意图】：实时切换单层声音开关状态，立即反映在本机耳机/扬声器中。
    /// 【边界条件】：允许全部关闭（保持零增益输出）。
    /// 【副作用】：更新 `currentLayers` 与无锁混音槽位。
    func toggleLayer(id: UUID)

    /// 【业务意图】：平滑调节主输出音量（配合数字表冠微调）。
    /// 【边界条件】：严格钳位在 `0.0 ... 1.0`。
    /// 【副作用】：更新 `masterVolume` 与混音增益。
    func setMasterVolume(_ volume: Double)

    /// 【业务意图】：启动渐弱伴眠淡出序列并在末刻优雅停机，防止突兀中断惊醒浅睡用户。
    /// 【边界条件】：淡出时长至少 1 秒；若期间手动取消或重启播放则立刻终止淡出协程。
    /// 【副作用】：周期性线性/余弦衰减输出并在结束后调用 `stopPlayback()`。
    func fadeOutAndStop(durationSeconds: TimeInterval) async
}

/// 【职责说明】：watchOS 实时音频线程混音内核，通过 `OSAllocatedUnfairLock` 实现控制线程下发声层与音频渲染线程零分配读取的安全隔离。
/// 【设计模式】：无阻塞混音器内核（Lock-Guarded Real-Time Mixer Kernel）。
/// 【设计原则】：遵循单一职责原则(SRP)与实时音频线程无堆分配原则。
public final class WatchMixerKernel: @unchecked Sendable {
    private struct Slot {
        var box: WatchVoiceSynthesizerBox
        var targetGain: Float
        var currentGain: Float
    }

    private struct SharedState {
        var slots: [Slot] = []
        var masterVolume: Float = 0.72
        var fadeMultiplier: Float = 1.0
    }

    private let stateLock = OSAllocatedUnfairLock<SharedState>(initialState: SharedState())

    /// 【业务意图】：初始化空白混音器内核。
    /// 【边界条件】：无硬件依赖，可直接运行于无头测试中。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：从控制线程重新注入活跃声层配方列表并平滑过渡音量目标。
    /// 【边界条件】：最多支持 8 轨并发防止小核超载。
    /// 【副作用】：替换内部合成器槽位集合。
    public func applyLayers(_ layers: [WatchSoundscapeLayerPreset], sampleRate: Float) {
        let limited = Array(layers.prefix(8))
        let newSlots: [Slot] = limited.enumerated().map { idx, layer in
            let watchKind = WatchSoundKind.mapFromPhoneKey(layer.soundKindKey)
            let box = WatchVoiceSynthesizerBox(
                kind: watchKind,
                seed: 0x1029_3847 ^ UInt64(idx &* 997),
                sampleRate: sampleRate
            )
            let target = layer.isEnabled ? Float(layer.volume) : 0.0
            return Slot(box: box, targetGain: target, currentGain: target)
        }
        stateLock.withLock { state in
            state.slots = newSlots
        }
    }

    /// 更新主音量
    public func setMasterVolume(_ volume: Double) {
        let clamped = Float(min(1.0, max(0.0, volume)))
        stateLock.withLock { state in
            state.masterVolume = clamped
        }
    }

    /// 设置伴眠淡出系数（1.0 -> 0.0）
    public func setFadeMultiplier(_ multiplier: Float) {
        let clamped = min(1.0, max(0.0, multiplier))
        stateLock.withLock { state in
            state.fadeMultiplier = clamped
        }
    }

    /// 【业务意图】：由实时音频线程调用，批量写入立体声缓冲（包含斜坡平滑与防削波 `tanh` 限幅）。
    /// 【边界条件】：若内部未锁住则不长时间阻塞；单帧渲染耗时极低。
    /// 【副作用】：推进所有活跃声源合成器状态并写入输出指针。
    public func render(frameCount: Int, sampleRate: Float, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        guard frameCount > 0 else { return }
        nonisolated(unsafe) let lPtr = left
        nonisolated(unsafe) let rPtr = right
        stateLock.withLock { state in
            let slotCount = state.slots.count
            let master = state.masterVolume * state.fadeMultiplier
            let normalization: Float = slotCount > 1 ? 1.0 / sqrtf(Float(slotCount)) : 1.0

            for frame in 0..<frameCount {
                var sumL: Float = 0
                var sumR: Float = 0
                for idx in 0..<slotCount {
                    state.slots[idx].currentGain += (state.slots[idx].targetGain - state.slots[idx].currentGain) * 0.015
                    let gain = state.slots[idx].currentGain
                    if gain > 0.0005 {
                        let (sL, sR) = state.slots[idx].box.renderNextStereo(sampleRate: sampleRate)
                        sumL += sL * gain
                        sumR += sR * gain
                    }
                }
                let outL = tanhf(sumL * normalization * master * 1.15)
                let outR = tanhf(sumR * normalization * master * 1.15)
                lPtr[frame] = outL.isFinite ? outL : 0
                rPtr[frame] = outR.isFinite ? outR : 0
            }
        }
    }

    /// 【业务意图】：无头渲染指定帧数用于单元测试验证各路合成器电声活跃度与淡出衰减。
    /// 【边界条件】：不依赖系统音频硬件或 `AVAudioEngine`。
    /// 【副作用】：推进内部合成状态并返回立体声样本对数组。
    public func renderOfflineFrames(count: Int, sampleRate: Float = 48_000) -> [(Float, Float)] {
        guard count > 0 else { return [] }
        var left = [Float](repeating: 0, count: count)
        var right = [Float](repeating: 0, count: count)
        left.withUnsafeMutableBufferPointer { lBuf in
            right.withUnsafeMutableBufferPointer { rBuf in
                guard let lBase = lBuf.baseAddress, let rBase = rBuf.baseAddress else { return }
                render(frameCount: count, sampleRate: sampleRate, left: lBase, right: rBase)
            }
        }
        return zip(left, right).map { ($0, $1) }
    }
}

/// 【职责说明】：watchOS 真实程序化声景播放引擎，支持 `AVAudioEngine` + `AVAudioSourceNode` 本机合成播放、扬声器/蓝牙耳机热切换与渐弱伴眠淡出。
/// 【设计模式】：门面控制器 + 状态机（Audio Engine Facade）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 并发隔离原则。
@MainActor
@Observable
public final class WatchProceduralAudioEngine: WatchAudioEngineProtocol {
    /// 供单元测试直接采样校验的混音内核
    public let kernel: WatchMixerKernel

    public private(set) var isPlaying: Bool = false
    public private(set) var activeSoundscapeID: UUID?
    public private(set) var masterVolume: Double = 0.72
    public private(set) var currentLayers: [WatchSoundscapeLayerPreset] = []

    private var avEngine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private var fadeTask: Task<Void, Never>?
    private var sampleRate: Float = 44_100
    private let enableHardwareOutput: Bool

    /// 【业务意图】：构造 watchOS 本机音频引擎；单测环境可设 `enableHardwareOutput = false` 避开无声卡阻塞。
    /// 【边界条件】：默认开启硬件输出并内置默认「深林雨夜」热备声层。
    /// 【副作用】：初始化混音内核与初始声层配方。
    public init(kernel: WatchMixerKernel = WatchMixerKernel(), enableHardwareOutput: Bool = true) {
        self.kernel = kernel
        self.enableHardwareOutput = enableHardwareOutput
        if let first = WatchSoundscapeCatalog.builtInPresets.first {
            self.activeSoundscapeID = first.id
            self.currentLayers = first.layers
            kernel.applyLayers(first.layers, sampleRate: sampleRate)
        }
    }

    public func loadSoundscape(_ soundscape: WatchSoundscapePresetDTO, autoPlay: Bool) async {
        fadeTask?.cancel()
        fadeTask = nil
        kernel.setFadeMultiplier(1.0)

        activeSoundscapeID = soundscape.id
        var normalized = soundscape.layers
        if !normalized.isEmpty && !normalized.contains(where: \.isEnabled) {
            let first = normalized[0]
            normalized[0] = WatchSoundscapeLayerPreset(
                id: first.id,
                soundKindKey: first.soundKindKey,
                volume: max(0.6, first.volume),
                isEnabled: true
            )
        }
        currentLayers = normalized
        kernel.applyLayers(normalized, sampleRate: sampleRate)

        if autoPlay {
            await startPlayback()
        }
    }

    public func startPlayback() async {
        fadeTask?.cancel()
        fadeTask = nil
        kernel.setFadeMultiplier(1.0)

        if !currentLayers.isEmpty && !currentLayers.contains(where: \.isEnabled) {
            let first = currentLayers[0]
            currentLayers[0] = WatchSoundscapeLayerPreset(
                id: first.id,
                soundKindKey: first.soundKindKey,
                volume: max(0.6, first.volume),
                isEnabled: true
            )
            kernel.applyLayers(currentLayers, sampleRate: sampleRate)
        }

        if enableHardwareOutput {
            startSystemAudioPipeline()
        }
        isPlaying = true
    }

    public func stopPlayback() async {
        fadeTask?.cancel()
        fadeTask = nil
        kernel.setFadeMultiplier(1.0)

        if enableHardwareOutput {
            avEngine?.stop()
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        isPlaying = false
    }

    public func toggleLayer(id: UUID) {
        guard let idx = currentLayers.firstIndex(where: { $0.id == id }) else { return }
        let existing = currentLayers[idx]
        currentLayers[idx] = WatchSoundscapeLayerPreset(
            id: existing.id,
            soundKindKey: existing.soundKindKey,
            volume: existing.volume > 0 ? existing.volume : 0.65,
            isEnabled: !existing.isEnabled
        )
        kernel.applyLayers(currentLayers, sampleRate: sampleRate)
    }

    public func setMasterVolume(_ volume: Double) {
        let clamped = min(1.0, max(0.0, volume))
        masterVolume = clamped
        kernel.setMasterVolume(clamped)
    }

    public func fadeOutAndStop(durationSeconds: TimeInterval) async {
        fadeTask?.cancel()
        guard isPlaying else { return }
        let safeDuration = max(1.0, durationSeconds)
        let steps = 20
        let stepNs = UInt64((safeDuration / Double(steps)) * 1_000_000_000)

        fadeTask = Task { @MainActor [weak self] in
            guard let self else { return }
            for step in 1...steps {
                guard !Task.isCancelled else { return }
                let fraction = Double(step) / Double(steps)
                // 余弦平滑淡出曲线，尾音自然消失无硬切
                let multiplier = Float(0.5 * (1.0 + cos(Double.pi * fraction)))
                self.kernel.setFadeMultiplier(multiplier)
                try? await Task.sleep(nanoseconds: stepNs)
            }
            guard !Task.isCancelled else { return }
            await self.stopPlayback()
        }
        await fadeTask?.value
    }

    private func startSystemAudioPipeline() {
        #if os(watchOS)
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            // 模拟器或被其它音频抢占时不崩溃
        }
        #endif

        if avEngine == nil {
            let engine = AVAudioEngine()
            let outputFormat = engine.outputNode.outputFormat(forBus: 0)
            let targetRate = outputFormat.sampleRate > 0 ? outputFormat.sampleRate : 44_100
            self.sampleRate = Float(targetRate)
            kernel.applyLayers(currentLayers, sampleRate: self.sampleRate)

            let renderFormat = AVAudioFormat(standardFormatWithSampleRate: targetRate, channels: 2)!
            let mixerKernel = self.kernel
            let srFloat = Float(targetRate)

            let node = AVAudioSourceNode(format: renderFormat) { _, _, frameCount, audioBufferList -> OSStatus in
                let ablPointer = UnsafeMutableAudioBufferListPointer(audioBufferList)
                guard ablPointer.count >= 2,
                      let leftPtr = ablPointer[0].mData?.assumingMemoryBound(to: Float.self),
                      let rightPtr = ablPointer[1].mData?.assumingMemoryBound(to: Float.self) else {
                    return noErr
                }
                mixerKernel.render(frameCount: Int(frameCount), sampleRate: srFloat, left: leftPtr, right: rightPtr)
                return noErr
            }

            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: renderFormat)
            self.avEngine = engine
            self.sourceNode = node
        }

        if let avEngine, !avEngine.isRunning {
            try? avEngine.start()
        }
    }
}
