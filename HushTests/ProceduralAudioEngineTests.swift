import XCTest
import os
@testable import Hush

/// 【职责说明】：全面验证第 2 步程序化音频引擎的 9 种声源合成算法、耐听随机性、多轨混音限幅及打断恢复状态机。
/// 【设计模式】：隔离测试夹具（Headless Audio Graph + Mock Audio Session），确保无声卡环境下稳定高速执行。
/// 【设计原则】：遵循单一职责原则(SRP)与可重复确定性测试原则。
final class ProceduralAudioEngineTests: XCTestCase {
    /// 【业务意图】：验证全部 9 种内置声源策略均可生成有限、非削波、真实可听且具有立体声宽度的音频信号。
    /// 【边界条件】：每种声源渲染 1.5 秒（72,000 帧 @ 48kHz）确保风铃与远雷等事件型声源均至少触发一次。
    /// 【副作用】：纯内存浮点缓冲区演算，不访问硬件音频设备。
    func testAllNineSynthesizersProduceAudibleFiniteStereoAudio() async {
        let registry = SoundSynthesizerRegistry()
        let kinds = await registry.registeredKinds()
        XCTAssertEqual(kinds.count, SoundKind.allCases.count)
        XCTAssertGreaterThanOrEqual(kinds.count, 20)
        XCTAssertTrue(kinds.contains(.wind))

        let sampleRate = 48_000.0
        let totalFrames = 72_000
        let chunkSize = 2_048

        var left = [Float](repeating: 0.0, count: chunkSize)
        var right = [Float](repeating: 0.0, count: chunkSize)

        for kind in SoundKind.allCases {
            guard let strategy = await registry.strategy(for: kind) else {
                XCTFail("缺少声源策略: \(kind.rawValue)")
                continue
            }

            let generator = strategy.makeGenerator(sampleRate: sampleRate, seed: 0x1234_5678_9ABC_DEF0)
            let params = strategy.defaultParameters()

            var sumSquaresL: Double = 0.0
            var sumSquaresR: Double = 0.0
            var maxAbs: Float = 0.0
            var maxStereoDiff: Float = 0.0

            var rendered = 0
            while rendered < totalFrames {
                let n = min(chunkSize, totalFrames - rendered)
                left.withUnsafeMutableBufferPointer { lBuf in
                    right.withUnsafeMutableBufferPointer { rBuf in
                        guard let lPtr = lBuf.baseAddress, let rPtr = rBuf.baseAddress else { return }
                        generator.renderStereo(
                            left: lPtr,
                            right: rPtr,
                            frameCount: n,
                            sampleRate: sampleRate,
                            parameters: params
                        )
                    }
                }

                for i in 0..<n {
                    let l = left[i]
                    let r = right[i]
                    XCTAssertTrue(l.isFinite && r.isFinite, "\(kind.rawValue) 产生非有限浮点值")
                    maxAbs = max(maxAbs, max(abs(l), abs(r)))
                    maxStereoDiff = max(maxStereoDiff, abs(l - r))
                    sumSquaresL += Double(l * l)
                    sumSquaresR += Double(r * r)
                }
                rendered += n
            }

            let rmsL = sqrt(sumSquaresL / Double(totalFrames))
            let rmsR = sqrt(sumSquaresR / Double(totalFrames))
            XCTAssertGreaterThan(rmsL, 0.001, "\(kind.rawValue) 左声道应存在明显可听能量")
            XCTAssertGreaterThan(rmsR, 0.001, "\(kind.rawValue) 右声道应存在明显可听能量")
            XCTAssertLessThanOrEqual(maxAbs, 1.35, "\(kind.rawValue) 峰值应保持合理动态范围")
            XCTAssertGreaterThan(maxStereoDiff, 0.0005, "\(kind.rawValue) 应呈现真实立体声差异而非单声道复制")
        }
    }

    /// 【业务意图】：验证白/粉/棕噪具有严格递增的低频权重（过零率 White > Pink > Brown），且 `tone` 参数显著改变频谱明暗。
    /// 【边界条件】：基于 48kHz 下 1 秒统计窗口，过滤随机微小涨落。
    /// 【副作用】：纯内存信号分析。
    func testSynthesizersHaveDistinctAcousticSignatures() async throws {
        let registry = SoundSynthesizerRegistry()
        let sampleRate = 48_000.0
        let frameCount = 48_000

        let whiteZCR = try await measureZeroCrossingRate(kind: .whiteNoise, tone: 0.55, registry: registry, frameCount: frameCount, sampleRate: sampleRate)
        let pinkZCR = try await measureZeroCrossingRate(kind: .pinkNoise, tone: 0.55, registry: registry, frameCount: frameCount, sampleRate: sampleRate)
        let brownZCR = try await measureZeroCrossingRate(kind: .brownNoise, tone: 0.55, registry: registry, frameCount: frameCount, sampleRate: sampleRate)

        XCTAssertGreaterThan(whiteZCR, pinkZCR * 1.4, "白噪音高频过零率应明显高于粉红噪音")
        XCTAssertGreaterThan(pinkZCR, brownZCR * 1.4, "粉红噪音高频过零率应明显高于深棕噪音")

        // 验证 tone 音色调节真实可感
        let darkRainZCR = try await measureZeroCrossingRate(kind: .rain, tone: 0.1, registry: registry, frameCount: frameCount, sampleRate: sampleRate)
        let brightRainZCR = try await measureZeroCrossingRate(kind: .rain, tone: 0.9, registry: registry, frameCount: frameCount, sampleRate: sampleRate)
        XCTAssertGreaterThan(brightRainZCR, darkRainZCR * 1.25, "调亮夜雨 tone 应提升高频过零率")
    }

    /// 【业务意图】：验证雨声、篝火、风铃、远雷等事件型声源具备受控随机性，不形成机械重复波形。
    /// 【边界条件】：对比同生成器相邻两个 0.8s 窗口以及不同随机种子的输出序列。
    /// 【副作用】：纯内存演算。
    func testEventBasedSynthesizersExhibitControlledRandomness() async throws {
        let registry = SoundSynthesizerRegistry()
        let sampleRate = 48_000.0
        let windowFrames = 38_400

        for kind in [SoundKind.rain, .campfire, .windChimes, .thunder] {
            let fetchedStrategy = await registry.strategy(for: kind)
            let strategy = try XCTUnwrap(fetchedStrategy)
            let gen1 = strategy.makeGenerator(sampleRate: sampleRate, seed: 1001)
            let gen2 = strategy.makeGenerator(sampleRate: sampleRate, seed: 9009)
            let params = strategy.defaultParameters()

            let firstWindow = renderMonoAverage(generator: gen1, frameCount: windowFrames, sampleRate: sampleRate, parameters: params)
            let secondWindow = renderMonoAverage(generator: gen1, frameCount: windowFrames, sampleRate: sampleRate, parameters: params)
            let alternateSeedWindow = renderMonoAverage(generator: gen2, frameCount: windowFrames, sampleRate: sampleRate, parameters: params)

            let diffBetweenWindows = zip(firstWindow, secondWindow).reduce(0.0) { $0 + Double(abs($1.0 - $1.1)) } / Double(windowFrames)
            let diffBetweenSeeds = zip(firstWindow, alternateSeedWindow).reduce(0.0) { $0 + Double(abs($1.0 - $1.1)) } / Double(windowFrames)

            XCTAssertGreaterThan(diffBetweenWindows, 0.0005, "\(kind.rawValue) 连续时间窗口不应机械重复")
            XCTAssertGreaterThan(diffBetweenSeeds, 0.0005, "\(kind.rawValue) 不同种子应生成非一致演化波形")
        }
    }

    /// 【业务意图】：验证全 9 轨声源以最大音量同时混叠输出时，主总线限幅器能将输出绝对安全钳位在 0.985 以内，绝不削波爆音。
    /// 【边界条件】：9 路声层全开 `volume = 1.0` 且 `masterVolume = 1.0`。
    /// 【副作用】：测试 `AudioMixerKernel` 极限多轨压力。
    func testMixerMultiLayerSummingNeverClipsWithMasterLimiter() async {
        let registry = SoundSynthesizerRegistry()
        let strategies = await registry.allStrategies()
        let kernel = AudioMixerKernel()

        let layers = SoundKind.allCases.enumerated().map { index, kind in
            SoundLayer(kind: kind, volume: 1.0, pan: 0.0, tone: 0.65, isMuted: false, sortOrder: index)
        }

        kernel.syncLayers(layers, strategies: strategies, sampleRate: 48_000, seedBase: 0xABCD)
        kernel.setMasterVolume(1.0)
        kernel.setMasterOutputGate(active: true, fadeDurationSeconds: 0.02)

        let totalFrames = 48_000
        let chunk = 1_024
        var left = [Float](repeating: 0.0, count: chunk)
        var right = [Float](repeating: 0.0, count: chunk)

        var peak: Float = 0.0
        var sumSq: Double = 0.0
        var rendered = 0

        while rendered < totalFrames {
            let n = min(chunk, totalFrames - rendered)
            left.withUnsafeMutableBufferPointer { lBuf in
                right.withUnsafeMutableBufferPointer { rBuf in
                    guard let lPtr = lBuf.baseAddress, let rPtr = rBuf.baseAddress else { return }
                    kernel.render(left: lPtr, right: rPtr, frameCount: n, sampleRate: 48_000)
                }
            }
            for i in 0..<n {
                let l = left[i]
                let r = right[i]
                XCTAssertTrue(l.isFinite && r.isFinite)
                peak = max(peak, max(abs(l), abs(r)))
                sumSq += Double(l * l + r * r)
            }
            rendered += n
        }

        let rms = sqrt(sumSq / Double(totalFrames * 2))
        XCTAssertLessThanOrEqual(peak, 0.985, "主总线软限幅器必须将多轨叠加峰值严格限制在安全上限以内")
        XCTAssertGreaterThan(rms, 0.05, "全轨混音输出应具备饱满可听音量")
    }

    /// 【业务意图】：验证单层极左/极右声像分离与独立启停静音淡出平滑归零特性。
    /// 【边界条件】：先稳态渲染至声像确立，再切换静音并持续渲染至平滑门控衰减归零。
    /// 【副作用】：纯内存混音验证。
    func testMixerPerLayerFadeInOutAndStereoPan() async {
        let registry = SoundSynthesizerRegistry()
        let strategies = await registry.allStrategies()
        let kernel = AudioMixerKernel()

        let layerID = UUID()
        let hardLeft = [
            SoundLayer(id: layerID, kind: .pinkNoise, volume: 0.8, pan: -1.0, tone: 0.5, isMuted: false, sortOrder: 0)
        ]

        kernel.syncLayers(hardLeft, strategies: strategies, sampleRate: 48_000, seedBase: 42)
        kernel.setMasterVolume(1.0)
        kernel.setMasterOutputGate(active: true, fadeDurationSeconds: 0.02)

        // 先预热 12,000 帧（0.25s）让平滑门控与声像完全建立
        _ = renderKernelChunks(kernel: kernel, totalFrames: 12_000, sampleRate: 48_000)
        let leftOnly = renderKernelChunks(kernel: kernel, totalFrames: 8_192, sampleRate: 48_000)

        let leftEnergy = rms(of: leftOnly.left)
        let rightEnergy = rms(of: leftOnly.right)
        XCTAssertGreaterThan(leftEnergy, 0.02)
        XCTAssertLessThan(rightEnergy, leftEnergy * 0.05, "pan = -1.0 时右声道应近乎彻底消隐")

        // 独立静音该声层，等待 ~0.4s 平滑淡出后应回落至接近静默
        let muted = [
            SoundLayer(id: layerID, kind: .pinkNoise, volume: 0.8, pan: -1.0, tone: 0.5, isMuted: true, sortOrder: 0)
        ]
        kernel.syncLayers(muted, strategies: strategies, sampleRate: 48_000, seedBase: 42)
        _ = renderKernelChunks(kernel: kernel, totalFrames: 20_000, sampleRate: 48_000)
        let tail = renderKernelChunks(kernel: kernel, totalFrames: 4_096, sampleRate: 48_000)
        XCTAssertLessThan(rms(of: tail.left), 0.002, "静音后声层应平滑淡出归零")
    }

    /// 【业务意图】：完整测试 `ProceduralAudioEngine` 的启动、暂停、来电打断、自动恢复、拔耳机暂停及定时平滑淡出到 `.idle` 全状态机闭环。
    /// 【边界条件】：使用 `MockAudioSessionManager` 与 `HeadlessAudioGraphHost` 模拟系统事件与音频驱动泵。
    /// 【副作用】：启动并清理异步监听任务。
    func testProceduralAudioEngineLifecycleFadeOutAndInterruptionRecovery() async throws {
        let sessionMock = MockAudioSessionManager()
        let graphStub = HeadlessAudioGraphHost()
        let registry = SoundSynthesizerRegistry()
        let engine = ProceduralAudioEngine(
            sessionManager: sessionMock,
            registry: registry,
            graphHost: graphStub
        )

        let initial = await engine.currentSnapshot()
        XCTAssertEqual(initial.state, .idle)

        await engine.applyLayers([
            SoundLayer(kind: .rain, volume: 0.7, isMuted: false, sortOrder: 0),
            SoundLayer(kind: .thunder, volume: 0.5, isMuted: true, sortOrder: 1)
        ])

        try await engine.start()
        let playing = await engine.currentSnapshot()
        XCTAssertEqual(playing.state, .playing)
        XCTAssertEqual(playing.activeLayerCount, 1)
        XCTAssertEqual(sessionMock.configureCallCount, 1)

        // 暂停与恢复
        await engine.pause()
        let pausedState = await engine.currentSnapshot().state
        XCTAssertEqual(pausedState, .paused)

        try await engine.start()
        let resumedFromPauseState = await engine.currentSnapshot().state
        XCTAssertEqual(resumedFromPauseState, .playing)

        // 来电打断 -> 自动切至 .interrupted -> 允许恢复 -> 自动回到 .playing
        sessionMock.send(.interruptionBegan)
        try await waitUntilState(engine: engine, equals: .interrupted)

        sessionMock.send(.interruptionEnded(shouldResume: true))
        try await waitUntilState(engine: engine, equals: .playing)

        // 耳机拔出 -> 自动安全暂停至 .paused
        sessionMock.send(.routeChangedHardwareUnavailable)
        try await waitUntilState(engine: engine, equals: .paused)

        // 再次播放后触发 1 秒睡眠平滑淡出，泵动无头音频内核跑完淡出后自动归位 .idle
        try await engine.start()
        let beforeFadeState = await engine.currentSnapshot().state
        XCTAssertEqual(beforeFadeState, .playing)

        await engine.fadeOutAndStop(durationSeconds: 1)
        let fadingState = await engine.currentSnapshot().state
        XCTAssertEqual(fadingState, .fadingOut)

        // 模拟硬件回调泵出 1.2 秒（57,600 帧）让内核完成淡出
        graphStub.pumpFrames(57_600)
        try await waitUntilState(engine: engine, equals: .idle)
    }

    // MARK: - 辅助信号统计工具

    /// 【业务意图】：统计单通道过零率（ZCR）作为频谱明暗度客观指标。
    /// 【边界条件】：跳过前 2000 帧滤波器瞬态建立期。
    /// 【副作用】：纯内存计算。
    private func measureZeroCrossingRate(
        kind: SoundKind,
        tone: Double,
        registry: SoundSynthesizerRegistry,
        frameCount: Int,
        sampleRate: Double
    ) async throws -> Double {
        let fetchedStrategy = await registry.strategy(for: kind)
        let strategy = try XCTUnwrap(fetchedStrategy)
        let generator = strategy.makeGenerator(sampleRate: sampleRate, seed: 777)
        let params = SynthesisParameters(volume: 0.7, pan: 0.0, tone: tone, isMuted: false)
        let samples = renderMonoAverage(generator: generator, frameCount: frameCount, sampleRate: sampleRate, parameters: params)
        guard samples.count > 2_000 else { return 0.0 }

        var crossings = 0
        for i in 2_001..<samples.count {
            if (samples[i - 1] < 0 && samples[i] >= 0) || (samples[i - 1] >= 0 && samples[i] < 0) {
                crossings += 1
            }
        }
        return Double(crossings) / Double(samples.count - 2_001)
    }

    /// 【业务意图】：分片渲染生成器并计算左右和声均值序列供单测比对。
    /// 【边界条件】：`frameCount > 0`。
    /// 【副作用】：推进 `generator` 状态。
    private func renderMonoAverage(
        generator: any ProceduralSoundGenerator,
        frameCount: Int,
        sampleRate: Double,
        parameters: SynthesisParameters
    ) -> [Float] {
        var left = [Float](repeating: 0.0, count: frameCount)
        var right = [Float](repeating: 0.0, count: frameCount)
        left.withUnsafeMutableBufferPointer { lBuf in
            right.withUnsafeMutableBufferPointer { rBuf in
                guard let lPtr = lBuf.baseAddress, let rPtr = rBuf.baseAddress else { return }
                generator.renderStereo(
                    left: lPtr,
                    right: rPtr,
                    frameCount: frameCount,
                    sampleRate: sampleRate,
                    parameters: parameters
                )
            }
        }
        return zip(left, right).map { ($0 + $1) * 0.5 }
    }

    /// 【业务意图】：驱动 `AudioMixerKernel` 渲染指定采样帧数并返回立体声数组。
    /// 【边界条件】：自动按 1024 帧切片渲染。
    /// 【副作用】：推进 `kernel` 状态。
    private func renderKernelChunks(
        kernel: AudioMixerKernel,
        totalFrames: Int,
        sampleRate: Double
    ) -> (left: [Float], right: [Float]) {
        var outL = [Float](repeating: 0.0, count: totalFrames)
        var outR = [Float](repeating: 0.0, count: totalFrames)
        let chunk = 1_024
        var offset = 0
        while offset < totalFrames {
            let n = min(chunk, totalFrames - offset)
            outL.withUnsafeMutableBufferPointer { lBuf in
                outR.withUnsafeMutableBufferPointer { rBuf in
                    guard let lPtr = lBuf.baseAddress?.advanced(by: offset),
                          let rPtr = rBuf.baseAddress?.advanced(by: offset) else { return }
                    kernel.render(left: lPtr, right: rPtr, frameCount: n, sampleRate: sampleRate)
                }
            }
            offset += n
        }
        return (outL, outR)
    }

    /// 【业务意图】：计算单精度浮点数组的均方根（RMS）能量。
    /// 【边界条件】：空数组返回 0。
    /// 【副作用】：纯运算。
    private func rms(of buffer: [Float]) -> Double {
        guard !buffer.isEmpty else { return 0.0 }
        let sumSq = buffer.reduce(0.0) { $0 + Double($1 * $1) }
        return sqrt(sumSq / Double(buffer.count))
    }

    /// 【业务意图】：轮询等待异步引擎迁移至预期状态，超时失败报错。
    /// 【边界条件】：最长等待 2 秒。
    /// 【副作用】：短暂让出主测试协程。
    private func waitUntilState(
        engine: ProceduralAudioEngine,
        equals expected: AudioEngineLifecycleState
    ) async throws {
        let deadline = ContinuousClock.now + .seconds(2)
        while ContinuousClock.now < deadline {
            let current = await engine.currentSnapshot().state
            if current == expected { return }
            try await Task.sleep(for: .milliseconds(25))
        }
        let finalState = await engine.currentSnapshot().state
        XCTFail("引擎未能如期迁移至 \(expected.rawValue)，当前仍为 \(finalState.rawValue)")
    }
}

// MARK: - 测试专用替身（Mocks & Stubs）

/// 【职责说明】：可编程发送中断与路由断开事件的可控音频会话管理器替身。
/// 【设计模式】：测试替身（Mock）。
/// 【设计原则】：遵循里氏替换原则(LSP)，实现全部 `AudioSessionManaging` 契约。
private final class MockAudioSessionManager: AudioSessionManaging, @unchecked Sendable {
    private struct State {
        var configureCount: Int = 0
        var deactivateCount: Int = 0
        var continuations: [UUID: AsyncStream<AudioSessionEvent>.Continuation] = [:]
    }

    private let lock = OSAllocatedUnfairLock(initialState: State())

    /// 已成功配置后台会话次数
    var configureCallCount: Int {
        lock.withLock { $0.configureCount }
    }

    /// 【业务意图】：记录激活请求次数，不触碰系统音频服务。
    /// 【边界条件】：无限制。
    /// 【副作用】：计数器加 1。
    func configureForAmbientPlayback() throws {
        lock.withLock { $0.configureCount += 1 }
    }

    /// 【业务意图】：记录停用请求次数。
    /// 【边界条件】：无限制。
    /// 【副作用】：计数器加 1。
    func deactivateIfNeeded() throws {
        lock.withLock { $0.deactivateCount += 1 }
    }

    /// 【业务意图】：返回可控系统音频事件流。
    /// 【边界条件】：流关闭时自动注销句柄。
    /// 【副作用】：记录流延续对象。
    func sessionEventStream() -> AsyncStream<AudioSessionEvent> {
        let token = UUID()
        return AsyncStream { continuation in
            lock.withLock { $0.continuations[token] = continuation }
            continuation.onTermination = { [weak self] _ in
                self?.lock.withLock { _ = $0.continuations.removeValue(forKey: token) }
            }
        }
    }

    /// 【业务意图】：在单元测试中主动注入模拟来电打断、恢复或拔耳机事件。
    /// 【边界条件】：向所有活跃订阅者广播。
    /// 【副作用】：推送事件值。
    func send(_ event: AudioSessionEvent) {
        let list = lock.withLock { Array($0.continuations.values) }
        for continuation in list {
            continuation.yield(event)
        }
    }
}

/// 【职责说明】：无声卡硬件依赖的测试用音频图宿主，允许测试代码精确泵动混音内核时钟。
/// 【设计模式】：测试替身（Headless Driver Stub）。
/// 【设计原则】：遵循里氏替换原则(LSP)，完整履行 `AudioGraphHosting` 契约。
private final class HeadlessAudioGraphHost: AudioGraphHosting, @unchecked Sendable {
    private struct State {
        var kernel: AudioMixerKernel?
        var isRunning: Bool = false
    }

    private let lock = OSAllocatedUnfairLock(initialState: State())
    let currentSampleRate: Double = 48_000.0

    /// 【业务意图】：绑定混音内核并标记宿主已运行。
    /// 【边界条件】：线程安全加锁存储引用。
    /// 【副作用】：记录 `renderKernel`。
    func start(renderKernel: AudioMixerKernel) throws {
        lock.withLock { state in
            state.kernel = renderKernel
            state.isRunning = true
        }
    }

    /// 【业务意图】：标记宿主打断暂停。
    /// 【边界条件】：无限制。
    /// 【副作用】：置 `isRunning` 为 `false`。
    func pause() {
        lock.withLock { $0.isRunning = false }
    }

    /// 【业务意图】：停止并清除内核引用。
    /// 【边界条件】：无限制。
    /// 【副作用】：置空 `kernel` 并标记停止。
    func stop() {
        lock.withLock { state in
            state.isRunning = false
            state.kernel = nil
        }
    }

    /// 【业务意图】：返回不自动发射事件的空闲配置流。
    /// 【边界条件】：立即保持挂起直至测试结束。
    /// 【副作用】：无副作用。
    func configurationChangeStream() -> AsyncStream<Void> {
        AsyncStream { _ in }
    }

    /// 【业务意图】：模拟音频硬件渲染线程泵动指定采样帧数，驱动内核完成淡出或平滑状态推进。
    /// 【边界条件】：仅在已绑定内核时执行渲染。
    /// 【副作用】：推进内核内全部包络与定时淡出倒计时。
    func pumpFrames(_ totalFrames: Int) {
        guard let kernel = lock.withLock({ $0.kernel }) else { return }
        let chunk = 1_024
        var left = [Float](repeating: 0.0, count: chunk)
        var right = [Float](repeating: 0.0, count: chunk)
        var offset = 0
        while offset < totalFrames {
            let n = min(chunk, totalFrames - offset)
            left.withUnsafeMutableBufferPointer { lBuf in
                right.withUnsafeMutableBufferPointer { rBuf in
                    guard let lPtr = lBuf.baseAddress, let rPtr = rBuf.baseAddress else { return }
                    kernel.render(left: lPtr, right: rPtr, frameCount: n, sampleRate: currentSampleRate)
                }
            }
            offset += n
        }
    }
}
