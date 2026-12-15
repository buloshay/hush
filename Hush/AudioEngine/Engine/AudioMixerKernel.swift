import Foundation
import os

/// 【职责说明】：实时无锁多声层音频混音内核，负责在音频渲染线程零分配合成、平滑淡入淡出、等功率声像混音与主总线限幅保护。
/// 【设计模式】：双端并发桥接内核（Lock-Free Try-Lock Producer/Consumer Kernel）。
/// 【设计原则】：遵循单一职责原则(SRP)与核心音频线程零堆分配、零阻塞原则。
public final class AudioMixerKernel: @unchecked Sendable {
    /// 单次安全分片渲染的最大采样帧数（规避栈/堆动态扩容）
    public static let maxChunkFrames = 4_096
    /// 混音台并发声层上限（支持全套 20 路与后续扩展槽位余量）
    public static let maxLayerSlots = 32

    /// 【职责说明】：所有权单向移交包装盒，仅用于在控制线程与音频线程之间安全传递生成器实例，绝不并发共享。
    /// 【设计模式】：所有权转移包装器（Ownership Transfer Box）。
    /// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 严格并发安全边界规范。
    private struct GeneratorBox: @unchecked Sendable {
        let value: any ProceduralSoundGenerator
    }

    /// 【职责说明】：所有权单向移交包装盒，用于在控制线程向音频线程安全移交预分配的 `ChannelDSPChain`。
    /// 【设计模式】：所有权转移包装器（Ownership Transfer Box）。
    /// 【设计原则】：遵循单一职责原则(SRP)与实时线程零堆分配原则。
    private struct DSPChainBox: @unchecked Sendable {
        let value: ChannelDSPChain
    }

    /// 【职责说明】：控制线程向内核提交的新增声层构建载荷（已在控制线程完成堆分配与种子注入）。
    /// 【设计模式】：消息载荷值类型（Transfer Payload）。
    /// 【设计原则】：遵循单一职责原则(SRP)。
    private struct PendingLayerAddition: Sendable {
        let id: UUID
        let kind: SoundKind
        let generator: GeneratorBox
        let dspChain: DSPChainBox
        let parameters: SynthesisParameters
    }

    /// 【职责说明】：从微锁同步区一次性取出的控制面更新快照。
    /// 【设计模式】：不可变同步载荷（Sync Snapshot Payload）。
    /// 【设计原则】：遵循最小锁粒度与值传递原则。
    private struct ControlUpdatePayload: Sendable {
        let changed: Bool
        let revision: UInt64
        let masterVol: Double
        let gateActive: Bool
        let gateFade: Double
        let timedActive: Bool
        let timedDuration: Double
        let reverbConfig: ReverbBusConfig
        let metronomeConfig: MetronomeKernelConfig
        let desired: [DesiredLayerSpec]
        let additions: [PendingLayerAddition]
    }

    /// 【职责说明】：跨线程同步的目标声层参数摘要。
    /// 【设计模式】：不可变参数快照。
    /// 【设计原则】：遵循值语义原则。
    private struct DesiredLayerSpec: Sendable {
        let id: UUID
        let kind: SoundKind
        let parameters: SynthesisParameters
    }

    /// 【职责说明】：音频线程独享的活跃混音通道槽位，包含预分配生成器与多维度平滑器。
    /// 【设计模式】：预分配通道槽（Pre-allocated Channel Slot）。
    /// 【设计原则】：遵循实时线程零分配原则。
    private struct RenderSlot {
        let id: UUID
        let kind: SoundKind
        let generator: any ProceduralSoundGenerator
        let dspChain: ChannelDSPChain
        var parameters: SynthesisParameters
        var smoothVolume: SmoothParameter
        var smoothPan: SmoothParameter
        var smoothGate: SmoothParameter
        var smoothReverbSend: SmoothParameter
        var markedForRemoval: Bool = false
    }

    /// 【职责说明】：仅用于控制面与音频面交接的微锁共享区（纳秒级拷贝，不执行任何算法或 I/O）。
    /// 【设计模式】：受控共享状态结构体。
    /// 【设计原则】：最小锁粒度原则。
    private struct SharedControlState {
        var revision: UInt64 = 0
        var masterVolume: Double = 0.85
        var outputGateActive: Bool = false
        var gateFadeSeconds: Double = 0.08
        var timedFadeActive: Bool = false
        var timedFadeDurationSeconds: Double = 0.0
        var timedFadeCompleted: Bool = false
        var reverbConfig: ReverbBusConfig = .off
        var metronomeConfig: MetronomeKernelConfig = .stoppedDefault
        var latestMetronomeTelemetry: MetronomeBeatTelemetry = .initial
        var desiredLayers: [DesiredLayerSpec] = []
        var pendingAdditions: [PendingLayerAddition] = []
        var retiredGenerators: [GeneratorBox] = []
        var retiredDSPChains: [DSPChainBox] = []
        var chimeTriggerCounter: UInt64 = 0
    }

    private let lock = OSAllocatedUnfairLock(initialState: SharedControlState())

    // 以下状态仅由音频渲染线程独享访问，无需加锁
    private var renderSlots: [RenderSlot] = []
    private var appliedRevision: UInt64 = 0
    private var scratchLeft: UnsafeMutablePointer<Float>
    private var scratchRight: UnsafeMutablePointer<Float>
    private var reverbSendLeft: UnsafeMutablePointer<Float>
    private var reverbSendRight: UnsafeMutablePointer<Float>
    private var reverbOutLeft: UnsafeMutablePointer<Float>
    private var reverbOutRight: UnsafeMutablePointer<Float>
    private var reverbProcessor = SchroederReverbProcessor()
    private var activeReverbConfig: ReverbBusConfig = .off
    private var smoothMasterVolume = SmoothParameter(initialValue: 0.85)
    private var smoothMasterGate = SmoothParameter(initialValue: 0.0)
    private var timedFadeRemainingSamples: Int = 0
    private var timedFadeTotalSamples: Int = 0
    private var isExecutingTimedFade: Bool = false
    private var dynamicsProcessor = MasterDynamicsProcessor()
    private var configuredSampleRate: Double = 0.0
    private var chimeSynthesizer = CompletionChimeSynthesizer()
    private var appliedChimeCounter: UInt64 = 0
    private var metronomeProcessor = MetronomeBusProcessor()
    private var activeMetronomeConfig: MetronomeKernelConfig = .stoppedDefault

    /// 挂载于主输出末端的零堆分配无锁环形 PCM 采样与实时手写 FFT 分析抽头
    public let pcmAnalysisTap = AudioPCMAnalysisTap()

    /// 【业务意图】：初始化混音内核并预先分配固定长度的非交错立体声临时缓冲区及混响总线缓冲区。
    /// 【边界条件】：音频运行期绝不再额外申请任何堆内存。
    /// 【副作用】：一次性分配固定长度实时切片及混响发送工作区。
    public init() {
        self.scratchLeft = .allocate(capacity: Self.maxChunkFrames)
        self.scratchRight = .allocate(capacity: Self.maxChunkFrames)
        self.reverbSendLeft = .allocate(capacity: Self.maxChunkFrames)
        self.reverbSendRight = .allocate(capacity: Self.maxChunkFrames)
        self.reverbOutLeft = .allocate(capacity: Self.maxChunkFrames)
        self.reverbOutRight = .allocate(capacity: Self.maxChunkFrames)
        self.scratchLeft.initialize(repeating: 0.0, count: Self.maxChunkFrames)
        self.scratchRight.initialize(repeating: 0.0, count: Self.maxChunkFrames)
        self.reverbSendLeft.initialize(repeating: 0.0, count: Self.maxChunkFrames)
        self.reverbSendRight.initialize(repeating: 0.0, count: Self.maxChunkFrames)
        self.reverbOutLeft.initialize(repeating: 0.0, count: Self.maxChunkFrames)
        self.reverbOutRight.initialize(repeating: 0.0, count: Self.maxChunkFrames)
        self.renderSlots.reserveCapacity(Self.maxLayerSlots)
    }

    deinit {
        scratchLeft.deinitialize(count: Self.maxChunkFrames)
        scratchLeft.deallocate()
        scratchRight.deinitialize(count: Self.maxChunkFrames)
        scratchRight.deallocate()
        reverbSendLeft.deinitialize(count: Self.maxChunkFrames)
        reverbSendLeft.deallocate()
        reverbSendRight.deinitialize(count: Self.maxChunkFrames)
        reverbSendRight.deallocate()
        reverbOutLeft.deinitialize(count: Self.maxChunkFrames)
        reverbOutLeft.deallocate()
        reverbOutRight.deinitialize(count: Self.maxChunkFrames)
        reverbOutRight.deallocate()
    }

    /// 【业务意图】：在控制线程根据最新声景图层列表构造缺失的合成器并平滑下发到混音内核。
    /// 【边界条件】：最多接纳 `maxLayerSlots`（32）路激活声层；同时顺带回收音频线程已淡出退出的旧生成器。
    /// 【副作用】：在控制线程构造新生成器、释放已退役生成器并递增版本号。
    public func syncLayers(
        _ layers: [SoundLayer],
        strategies: [SoundKind: any AudioSynthesisStrategyProtocol],
        sampleRate: Double,
        seedBase: UInt64
    ) {
        let clampedLayers = Array(layers.prefix(Self.maxLayerSlots))
        let existingMap: [UUID: SoundKind] = lock.withLock { state in
            Dictionary(uniqueKeysWithValues: state.desiredLayers.map { ($0.id, $0.kind) })
        }

        var newAdditions: [PendingLayerAddition] = []
        var specs: [DesiredLayerSpec] = []
        specs.reserveCapacity(clampedLayers.count)

        for (index, layer) in clampedLayers.enumerated() {
            let binaural = layer.resolvedBinauralConfig
            let params = SynthesisParameters(
                volume: layer.volume,
                pan: layer.pan,
                tone: layer.tone,
                isMuted: layer.isMuted,
                carrierFrequencyHz: binaural.carrierFrequencyHz,
                beatFrequencyHz: binaural.beatFrequencyHz,
                designParams: layer.resolvedDesignParams,
                dspConfig: layer.resolvedDSPConfig
            )
            specs.append(DesiredLayerSpec(id: layer.id, kind: layer.kind, parameters: params))

            // 仅当层 ID 为新增或声源类型变更时才在控制线程新建生成器与通道 DSP 链
            if existingMap[layer.id] != layer.kind, let strategy = strategies[layer.kind] {
                let seed = seedBase ^ UInt64(index &+ 1) &* 0x9E37_79B9_7F4A_7C15 ^ UInt64(layer.id.hashValue & 0xFFFF_FFFF)
                let generator = strategy.makeGenerator(sampleRate: sampleRate, seed: seed)
                let dspChain = ChannelDSPChain()
                newAdditions.append(
                    PendingLayerAddition(
                        id: layer.id,
                        kind: layer.kind,
                        generator: GeneratorBox(value: generator),
                        dspChain: DSPChainBox(value: dspChain),
                        parameters: params
                    )
                )
            }
        }

        let additionsSnapshot = newAdditions
        let specsSnapshot = specs
        let (retiredGens, retiredChains): ([GeneratorBox], [DSPChainBox]) = lock.withLock { state in
            state.desiredLayers = specsSnapshot
            state.pendingAdditions.append(contentsOf: additionsSnapshot)
            state.revision &+= 1
            let drainedGens = state.retiredGenerators
            let drainedChains = state.retiredDSPChains
            state.retiredGenerators.removeAll(keepingCapacity: true)
            state.retiredDSPChains.removeAll(keepingCapacity: true)
            return (drainedGens, drainedChains)
        }
        _ = retiredGens // 在控制线程作用域自然释放 ARC 引用
        _ = retiredChains
    }

    /// 【业务意图】：设置全局 Schroeder 混响总线参数。
    /// 【边界条件】：参数由 `ReverbBusConfig` 提前保证数值安全性。
    /// 【副作用】：更新微锁内混响配置并递增版本号。
    public func setReverbConfig(_ config: ReverbBusConfig) {
        lock.withLock { state in
            state.reverbConfig = config
            state.revision &+= 1
        }
    }

    /// 【业务意图】：下发实时节拍器合成总线配置（支持独立发声与叠在声景之上并发鸭闪避）。
    /// 【边界条件】：参数由 `MetronomeKernelConfig` 自动钳位，在任意播放状态下平滑过渡。
    /// 【副作用】：更新微锁共享配置并递增版本号。
    public func setMetronomeConfig(_ config: MetronomeKernelConfig) {
        lock.withLock { state in
            state.metronomeConfig = config
            state.revision &+= 1
        }
    }

    /// 【业务意图】：读取音频线程最近一次触发节拍时的实时遥测状态（小节、拍点、细分、时间戳）。
    /// 【边界条件】：仅含轻量值语义读取，无分配、无异常。
    /// 【副作用】：微锁只读拷贝。
    public func latestMetronomeTelemetry() -> MetronomeBeatTelemetry {
        lock.withLock { $0.latestMetronomeTelemetry }
    }

    /// 【业务意图】：按需启停实时混音 PCM 采样与手写 FFT 抽头，在后台或未开可视化页面时零开销彻底关闭。
    /// 【边界条件】：幂等开关。
    /// 【副作用】：改变 `pcmAnalysisTap` 采样激活状态。
    public func setSpectrumAnalysisEnabled(_ enabled: Bool) {
        pcmAnalysisTap.setEnabled(enabled)
    }

    /// 【业务意图】：消费最新一段立体声混音 PCM 并通过手写 Radix-2 FFT 计算实时频谱与波峰快照。
    /// 【边界条件】：抽头未开启或尚无样本时返回 `.silent`。
    /// 【副作用】：消费端更新频谱视觉起落平滑包络。
    public func captureSpectrumFrame(bandCount: Int = 48) -> AudioSpectrumFrame {
        pcmAnalysisTap.captureLatestFrame(bandCount: bandCount)
    }

    /// 【业务意图】：设置全局主输出音量（0.0 ~ 1.0）。
    /// 【边界条件】：参数自动钳位，非有限值忽略。
    /// 【副作用】：更新受锁保护的主音量目标值。
    public func setMasterVolume(_ volume: Double) {
        guard volume.isFinite else { return }
        let clamped = min(max(volume, 0.0), 1.0)
        lock.withLock { state in
            state.masterVolume = clamped
            state.revision &+= 1
        }
    }

    /// 【业务意图】：控制主输出静音门控与淡入/淡出时间（用于启停与暂停防爆音）。
    /// 【边界条件】：`fadeDurationSeconds` 最小为 `0.005s`。
    /// 【副作用】：触发平滑主门控过渡并清除挂起的定时淡出标记。
    public func setMasterOutputGate(active: Bool, fadeDurationSeconds: Double = 0.08) {
        let safeFade = max(0.005, fadeDurationSeconds)
        lock.withLock { state in
            state.outputGateActive = active
            state.gateFadeSeconds = safeFade
            if active {
                state.timedFadeActive = false
                state.timedFadeCompleted = false
            }
            state.revision &+= 1
        }
    }

    /// 【业务意图】：启动指定秒数的线性/余弦平滑淡出，完成后通过 `hasTimedFadeCompleted` 通知控制面停机。
    /// 【边界条件】：`durationSeconds <= 0` 时立即将目标设为静音完成。
    /// 【副作用】：更新共享控制态启动淡出倒计时。
    public func beginTimedFadeOut(durationSeconds: Double) {
        let safeDuration = max(0.01, durationSeconds)
        lock.withLock { state in
            state.timedFadeActive = true
            state.timedFadeDurationSeconds = safeDuration
            state.timedFadeCompleted = false
            state.revision &+= 1
        }
    }

    /// 【业务意图】：向音频内核下发一次程序化完成提示音触发请求（线程安全无锁传递）。
    /// 【边界条件】：可与正在淡出或静音状态并发叠加，不会截断环境声淡出斜率。
    /// 【副作用】：递增提示音触发版本号。
    public func triggerCompletionChime() {
        lock.withLock { state in
            state.chimeTriggerCounter &+= 1
        }
    }

    /// 【业务意图】：查询定时淡出是否已在音频线程走完并彻底静音。
    /// 【边界条件】：原子只读查询。
    /// 【副作用】：无副作用。
    public func hasTimedFadeCompleted() -> Bool {
        lock.withLock { $0.timedFadeCompleted }
    }

    /// 【业务意图】：在音频线程之外安全回收并释放已淡出关闭的生成器实例。
    /// 【边界条件】：无任何活跃退出项时为空操作。
    /// 【副作用】：清空退役队列并在调用线程释放对象。
    public func drainRetiredGenerators() {
        let (drainedGens, drainedChains): ([GeneratorBox], [DSPChainBox]) = lock.withLock { state in
            let gens = state.retiredGenerators
            let chains = state.retiredDSPChains
            state.retiredGenerators.removeAll(keepingCapacity: true)
            state.retiredDSPChains.removeAll(keepingCapacity: true)
            return (gens, chains)
        }
        _ = drainedGens
        _ = drainedChains
    }

    /// 【业务意图】：音频渲染线程核心入口：分片合成所有活跃声层、应用平滑包络与声像，并过主总线动态限幅输出。
    /// 【边界条件】：支持任意正数 `frameCount`（超长请求自动按 `maxChunkFrames` 切片零分配处理）；非法长度或采样率直接静默返回。
    /// 【副作用】：覆写 `left[0..<frameCount]` 与 `right[0..<frameCount]`，全程无堆分配与阻塞锁等待。
    public func render(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double
    ) {
        guard frameCount > 0 else { return }
        let safeSR = sampleRate > 0 ? sampleRate : 48_000.0

        syncControlStateIfAvailable(sampleRate: safeSR)

        var offset = 0
        while offset < frameCount {
            let chunk = min(Self.maxChunkFrames, frameCount - offset)
            renderChunk(
                left: left.advanced(by: offset),
                right: right.advanced(by: offset),
                frameCount: chunk,
                sampleRate: safeSR
            )
            offset += chunk
        }
    }

    /// 【业务意图】：渲染单个不超过 `maxChunkFrames` 的连续样本切片。
    /// 【边界条件】：内部只读写预分配的 `scratchLeft` / `scratchRight`。
    /// 【副作用】：更新输出缓冲与所有平滑器/动态处理器状态。
    private func renderChunk(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double
    ) {
        left.initialize(repeating: 0.0, count: frameCount)
        right.initialize(repeating: 0.0, count: frameCount)
        reverbSendLeft.initialize(repeating: 0.0, count: frameCount)
        reverbSendRight.initialize(repeating: 0.0, count: frameCount)

        for slotIndex in 0..<renderSlots.count {
            let isOff = renderSlots[slotIndex].markedForRemoval || renderSlots[slotIndex].parameters.isMuted
            renderSlots[slotIndex].smoothGate.setTarget(isOff ? 0.0 : 1.0)

            // 已经彻底淡出并静音的槽位直接跳过渲染，显著降低多音轨待机功耗
            if isOff && renderSlots[slotIndex].smoothGate.value < 0.0001 {
                continue
            }

            let params = renderSlots[slotIndex].parameters
            renderSlots[slotIndex].generator.renderStereo(
                left: scratchLeft,
                right: scratchRight,
                frameCount: frameCount,
                sampleRate: sampleRate,
                parameters: params
            )

            // 单通道独立 DSP 链（EQ -> 动态 -> 双耳空间化），全旁路时零计算直通
            renderSlots[slotIndex].dspChain.process(
                left: scratchLeft,
                right: scratchRight,
                frameCount: frameCount,
                sampleRate: sampleRate,
                config: params.dspConfig
            )

            for i in 0..<frameCount {
                let vol = renderSlots[slotIndex].smoothVolume.next()
                let gate = renderSlots[slotIndex].smoothGate.next()
                let pan = renderSlots[slotIndex].smoothPan.next()
                let send = renderSlots[slotIndex].smoothReverbSend.next()

                // 等功率立体声声像（pan -1 -> 全左, 0 -> 均衡, +1 -> 全右）
                let angle = Double((pan + 1.0) * 0.25) * Double.pi
                let panLeft = Float(cos(angle))
                let panRight = Float(sin(angle))
                let gain = vol * gate

                let chL = scratchLeft[i] * gain * panLeft
                let chR = scratchRight[i] * gain * panRight
                left[i] += chL
                right[i] += chR

                if send > 0.0005 {
                    reverbSendLeft[i] += chL * send
                    reverbSendRight[i] += chR * send
                }
            }
        }

        // 全局 Schroeder 混响总线湿声渲染（置于主音量门控前，使淡出与暂停自然带动混响收尾）
        reverbProcessor.process(
            sendLeft: reverbSendLeft,
            sendRight: reverbSendRight,
            outLeft: reverbOutLeft,
            outRight: reverbOutRight,
            frameCount: frameCount,
            sampleRate: sampleRate,
            config: activeReverbConfig
        )
        for i in 0..<frameCount {
            left[i] += reverbOutLeft[i]
            right[i] += reverbOutRight[i]
        }

        // 应用全局主音量、开关门控与定时睡眠淡出包络
        var completedFadeInChunk = false
        for i in 0..<frameCount {
            let masterVol = smoothMasterVolume.next()
            let masterGate = smoothMasterGate.next()
            var timedFactor: Float = 1.0

            if isExecutingTimedFade {
                if timedFadeRemainingSamples > 0 {
                    let ratio = Double(timedFadeRemainingSamples) / Double(max(1, timedFadeTotalSamples))
                    // 半余弦平滑斜率：听感自然均匀
                    timedFactor = Float(0.5 - 0.5 * cos(ratio * Double.pi))
                    timedFadeRemainingSamples -= 1
                } else {
                    timedFactor = 0.0
                    completedFadeInChunk = true
                }
            }

            let busGain = masterVol * masterGate * timedFactor
            left[i] *= busGain
            right[i] *= busGain
        }

        if completedFadeInChunk {
            isExecutingTimedFade = false
            smoothMasterGate.snap(to: 0.0)
            _ = lock.withLockIfAvailable { state in
                state.timedFadeActive = false
                state.timedFadeCompleted = true
                state.outputGateActive = false
            }
        }

        // 独立节拍器总线（带可选声景闪避 Ducking，位于环境声总线门控之后以兼顾独立练习与叠加模式）
        metronomeProcessor.renderAndMix(
            ambientLeft: left,
            ambientRight: right,
            frameCount: frameCount,
            sampleRate: sampleRate,
            config: activeMetronomeConfig
        ) { telemetry in
            _ = lock.withLockIfAvailable { state in
                state.latestMetronomeTelemetry = telemetry
            }
        }

        // 专注完成提示音位于环境声总线门控之后、限幅器之前，确保声景淡出归零时依然清晰通透
        chimeSynthesizer.renderAddStereo(
            left: left,
            right: right,
            frameCount: frameCount,
            sampleRate: sampleRate
        )

        // 主总线隔直 + 压缩 + 软饱和限幅保护
        dynamicsProcessor.process(
            left: left,
            right: right,
            frameCount: frameCount,
            sampleRate: sampleRate
        )

        // 主输出末端零堆分配环形 PCM 采样抽头（未开启可视化时直接跳过，耗时近似零）
        pcmAnalysisTap.writeFromAudioThread(
            left: left,
            right: right,
            frameCount: frameCount,
            sampleRate: sampleRate
        )

        // 若存在已经彻底淡出到零的淘汰槽位，尝试移交给控制线程清理队列
        pruneFinishedRemovalSlotsIfPossible()
    }

    /// 【业务意图】：在音频线程尝试非阻塞获取微锁并同步控制面最新下发状态；若偶发锁竞争则跳过本帧等待下一帧，绝不阻塞音频线程。
    /// 【边界条件】：采样率变化时自动重配平滑器时间常数。
    /// 【副作用】：同步 `renderSlots` 与主输出门控目标。
    private func syncControlStateIfAvailable(sampleRate: Double) {
        if abs(sampleRate - configuredSampleRate) > 1.0 {
            configuredSampleRate = sampleRate
            smoothMasterVolume.configure(timeConstantSeconds: 0.035, sampleRate: sampleRate)
            smoothMasterGate.configure(timeConstantSeconds: 0.080, sampleRate: sampleRate)
            for idx in 0..<renderSlots.count {
                renderSlots[idx].smoothVolume.configure(timeConstantSeconds: 0.035, sampleRate: sampleRate)
                renderSlots[idx].smoothPan.configure(timeConstantSeconds: 0.035, sampleRate: sampleRate)
                renderSlots[idx].smoothGate.configure(timeConstantSeconds: 0.060, sampleRate: sampleRate)
                renderSlots[idx].smoothReverbSend.configure(timeConstantSeconds: 0.040, sampleRate: sampleRate)
            }
        }

        let chimeCounter = lock.withLockIfAvailable { $0.chimeTriggerCounter }
        if let chimeCounter, chimeCounter != appliedChimeCounter {
            appliedChimeCounter = chimeCounter
            chimeSynthesizer.trigger(sampleRate: sampleRate)
        }

        let captured: ControlUpdatePayload? = lock.withLockIfAvailable { state in
            guard state.revision != appliedRevision || !state.pendingAdditions.isEmpty else {
                return ControlUpdatePayload(
                    changed: false,
                    revision: appliedRevision,
                    masterVol: 0,
                    gateActive: false,
                    gateFade: 0.08,
                    timedActive: false,
                    timedDuration: 0,
                    reverbConfig: .off,
                    metronomeConfig: .stoppedDefault,
                    desired: [],
                    additions: []
                )
            }
            let additions = state.pendingAdditions
            state.pendingAdditions.removeAll(keepingCapacity: true)
            let desired = state.desiredLayers
            return ControlUpdatePayload(
                changed: true,
                revision: state.revision,
                masterVol: state.masterVolume,
                gateActive: state.outputGateActive,
                gateFade: state.gateFadeSeconds,
                timedActive: state.timedFadeActive,
                timedDuration: state.timedFadeDurationSeconds,
                reverbConfig: state.reverbConfig,
                metronomeConfig: state.metronomeConfig,
                desired: desired,
                additions: additions
            )
        }

        guard let update = captured, update.changed else { return }
        appliedRevision = update.revision

        smoothMasterVolume.setTarget(Float(update.masterVol))
        smoothMasterGate.configure(timeConstantSeconds: update.gateFade, sampleRate: sampleRate)
        smoothMasterGate.setTarget(update.gateActive ? 1.0 : 0.0)
        activeReverbConfig = update.reverbConfig
        activeMetronomeConfig = update.metronomeConfig

        if update.timedActive && !isExecutingTimedFade {
            let samples = max(1, Int(update.timedDuration * sampleRate))
            timedFadeTotalSamples = samples
            timedFadeRemainingSamples = samples
            isExecutingTimedFade = true
        } else if !update.timedActive {
            isExecutingTimedFade = false
        }

        // 先将待新增/替换的同 ID 旧槽位标为渐出退役
        for add in update.additions {
            for idx in 0..<renderSlots.count where renderSlots[idx].id == add.id {
                renderSlots[idx].markedForRemoval = true
                renderSlots[idx].smoothGate.setTarget(0.0)
            }

            if renderSlots.count < Self.maxLayerSlots {
                var volSmooth = SmoothParameter(initialValue: Float(add.parameters.volume))
                volSmooth.configure(timeConstantSeconds: 0.035, sampleRate: sampleRate)
                var panSmooth = SmoothParameter(initialValue: Float(add.parameters.pan))
                panSmooth.configure(timeConstantSeconds: 0.035, sampleRate: sampleRate)
                var gateSmooth = SmoothParameter(initialValue: 0.0)
                gateSmooth.configure(timeConstantSeconds: 0.060, sampleRate: sampleRate)
                gateSmooth.setTarget(add.parameters.isMuted ? 0.0 : 1.0)
                var sendSmooth = SmoothParameter(initialValue: Float(add.parameters.dspConfig.reverbSend))
                sendSmooth.configure(timeConstantSeconds: 0.040, sampleRate: sampleRate)

                renderSlots.append(
                    RenderSlot(
                        id: add.id,
                        kind: add.kind,
                        generator: add.generator.value,
                        dspChain: add.dspChain.value,
                        parameters: add.parameters,
                        smoothVolume: volSmooth,
                        smoothPan: panSmooth,
                        smoothGate: gateSmooth,
                        smoothReverbSend: sendSmooth,
                        markedForRemoval: false
                    )
                )
            }
        }

        // 同步现有存活槽位参数，并将不在 desired 列表中的槽位标为渐出移除
        for idx in 0..<renderSlots.count {
            let slotID = renderSlots[idx].id
            let slotKind = renderSlots[idx].kind
            if let matched = update.desired.first(where: { $0.id == slotID && $0.kind == slotKind }) {
                renderSlots[idx].parameters = matched.parameters
                renderSlots[idx].markedForRemoval = false
                renderSlots[idx].smoothVolume.setTarget(Float(matched.parameters.volume))
                renderSlots[idx].smoothPan.setTarget(Float(matched.parameters.pan))
                renderSlots[idx].smoothGate.setTarget(matched.parameters.isMuted ? 0.0 : 1.0)
                renderSlots[idx].smoothReverbSend.setTarget(Float(matched.parameters.dspConfig.reverbSend))
            } else {
                renderSlots[idx].markedForRemoval = true
                renderSlots[idx].smoothGate.setTarget(0.0)
            }
        }
    }

    /// 【业务意图】：将已完成静音淡出的淘汰槽位转移到控制线程回收队列，保持音频线程零 ARC 销毁开销。
    /// 【边界条件】：若微锁瞬时被占用则留待下次回调处理。
    /// 【副作用】：缩减 `renderSlots` 并将退役生成器与 DSP 链移入共享回收数组。
    private func pruneFinishedRemovalSlotsIfPossible() {
        let hasFinished = renderSlots.contains { $0.markedForRemoval && $0.smoothGate.value < 0.0005 }
        guard hasFinished else { return }

        _ = lock.withLockIfAvailable { state in
            var idx = renderSlots.count - 1
            while idx >= 0 {
                if renderSlots[idx].markedForRemoval && renderSlots[idx].smoothGate.value < 0.0005 {
                    let removed = renderSlots.remove(at: idx)
                    state.retiredGenerators.append(GeneratorBox(value: removed.generator))
                    state.retiredDSPChains.append(DSPChainBox(value: removed.dspChain))
                }
                idx -= 1
            }
        }
    }
}
