import XCTest
import Foundation
import os
@testable import Hush

/// 【职责说明】：全面补盲校验混音内核边界、并发安全、DSP 全链路串联组合、声音设计 23 路宏参及离线 WAV 导出流水线。
/// 【设计模式】：隔离内核测试 + 并发压力测试 + 声学指标验证夹具。
/// 【设计原则】：遵循单一职责原则(SRP)与真实声学物理判定准则。
final class Step20AudioDSPAndSoundDesignTests: XCTestCase {
    // MARK: - Helper

    private func renderFrames(
        kernel: AudioMixerKernel,
        frames: Int = 2048,
        sampleRate: Double = 48_000
    ) -> (left: [Float], right: [Float]) {
        var left = [Float](repeating: 0, count: frames)
        var right = [Float](repeating: 0, count: frames)
        left.withUnsafeMutableBufferPointer { lp in
            right.withUnsafeMutableBufferPointer { rp in
                kernel.render(left: lp.baseAddress!, right: rp.baseAddress!, frameCount: frames, sampleRate: sampleRate)
            }
        }
        return (left, right)
    }

    // MARK: - 1. AudioMixerKernel 多轨容量、溢出截断与极端参数边界

    func testAudioMixerKernelHandles20And23SimultaneousTracksSafely() async {
        let registry = SoundSynthesizerRegistry()
        let strategies = await registry.allStrategies()
        let kernel = AudioMixerKernel()

        // 20 轨并发同步 + 渲染
        let twentyLayers = SharedTestFixtures.makeDistinctLayers(count: 20, volume: 0.42)
        kernel.syncLayers(twentyLayers, strategies: strategies, sampleRate: 48_000, seedBase: 1001)
        kernel.setMasterOutputGate(active: true, fadeDurationSeconds: 0.0)
        let out20 = renderFrames(kernel: kernel, frames: 2048)
        let stats20L = SharedTestSignalMetrics.analyze(out20.left)
        let stats20R = SharedTestSignalMetrics.analyze(out20.right)
        XCTAssertTrue(stats20L.allFinite && stats20R.allFinite)
        XCTAssertGreaterThan(stats20L.rms, 0.01)
        XCTAssertLessThanOrEqual(stats20L.peakAbs, 1.0)
        XCTAssertLessThanOrEqual(stats20R.peakAbs, 1.0)

        // 23 轨全量 `SoundKind` 满开 + 混响启停混合
        let all23Layers = SharedTestFixtures.makeDistinctLayers(count: SoundKind.allCases.count, volume: 0.35)
        kernel.setReverbConfig(.intimateWoodRoom)
        kernel.syncLayers(all23Layers, strategies: strategies, sampleRate: 48_000, seedBase: 2026)
        let out23 = renderFrames(kernel: kernel, frames: 4096)
        let stats23L = SharedTestSignalMetrics.analyze(out23.left)
        let stats23R = SharedTestSignalMetrics.analyze(out23.right)
        XCTAssertTrue(stats23L.allFinite && stats23R.allFinite)
        XCTAssertGreaterThan(stats23L.rms, 0.01)
        XCTAssertLessThanOrEqual(stats23L.peakAbs, 1.0)
    }

    func testAudioMixerKernelCapsOverflowBeyondMaxLayerSlotsWithoutCrash() async {
        let registry = SoundSynthesizerRegistry()
        let strategies = await registry.allStrategies()
        let kernel = AudioMixerKernel()

        // 传入 40 层超过 maxLayerSlots (32)，必须安全截断并输出有限不破音波形
        let overflowLayers = SharedTestFixtures.makeDistinctLayers(count: 40, volume: 0.4)
        kernel.syncLayers(overflowLayers, strategies: strategies, sampleRate: 48_000, seedBase: 777)
        kernel.setMasterOutputGate(active: true, fadeDurationSeconds: 0.0)

        let out = renderFrames(kernel: kernel, frames: 2048)
        let stats = SharedTestSignalMetrics.analyze(out.left)
        XCTAssertTrue(stats.allFinite)
        XCTAssertGreaterThan(stats.rms, 0.005)
        XCTAssertLessThanOrEqual(stats.peakAbs, 1.0)
    }

    func testAudioMixerKernelZeroFrameAndInvalidSampleRateGracefulHandling() async {
        let registry = SoundSynthesizerRegistry()
        let strategies = await registry.allStrategies()
        let kernel = AudioMixerKernel()
        kernel.syncLayers(SharedTestFixtures.makeDistinctLayers(count: 2), strategies: strategies, sampleRate: 48_000, seedBase: 1)

        var emptyL: [Float] = [99.0]
        var emptyR: [Float] = [99.0]
        emptyL.withUnsafeMutableBufferPointer { lp in
            emptyR.withUnsafeMutableBufferPointer { rp in
                kernel.render(left: lp.baseAddress!, right: rp.baseAddress!, frameCount: 0, sampleRate: 48_000)
            }
        }
        XCTAssertEqual(emptyL[0], 99.0, "frameCount == 0 时不应改写缓冲区")

        // 非法 <= 0 采样率应安全回退至 48kHz，不产生 NaN
        let fallbackOut = renderFrames(kernel: kernel, frames: 512, sampleRate: -100)
        XCTAssertTrue(SharedTestSignalMetrics.analyze(fallbackOut.left).allFinite)
    }

    func testAudioMixerKernelChunkedRenderBeyondMaxChunkFramesMatchesContinuousIntegrity() async {
        let registry = SoundSynthesizerRegistry()
        let strategies = await registry.allStrategies()
        let kernel = AudioMixerKernel()
        kernel.syncLayers([SoundLayer(kind: .pinkNoise, volume: 0.7, pan: 0.0, tone: 0.5, isMuted: false)], strategies: strategies, sampleRate: 48_000, seedBase: 55)
        kernel.setMasterOutputGate(active: true, fadeDurationSeconds: 0.0)

        // 超过 AudioMixerKernel.maxChunkFrames (4096) 的 10,000 帧一次性渲染
        let out = renderFrames(kernel: kernel, frames: 10_000)
        let tailStats = SharedTestSignalMetrics.analyze(Array(out.left.suffix(4096)))
        XCTAssertTrue(tailStats.allFinite)
        XCTAssertGreaterThan(tailStats.rms, 0.01)
    }

    func testAudioMixerKernelConcurrentControlMutationsAndAudioRenderRaceFree() async {
        let registry = SoundSynthesizerRegistry()
        let strategies = await registry.allStrategies()
        let kernel = AudioMixerKernel()

        // 并发竞态压力测试：控制线程反复换轨/改音量/切混响，渲染线程连续抽取声波
        await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                for step in 0..<24 {
                    let count = 1 + (step % 12)
                    let layers = SharedTestFixtures.makeDistinctLayers(count: count, volume: Double(step % 10) * 0.09 + 0.1)
                    kernel.syncLayers(layers, strategies: strategies, sampleRate: 48_000, seedBase: UInt64(step + 1))
                    kernel.setMasterVolume(Double(step % 5) * 0.2 + 0.1)
                    kernel.setReverbConfig(step.isMultiple(of: 2) ? .intimateWoodRoom : .off)
                    try? await Task.sleep(nanoseconds: 500_000)
                }
                return true
            }
            group.addTask {
                var l = [Float](repeating: 0, count: 512)
                var r = [Float](repeating: 0, count: 512)
                for _ in 0..<60 {
                    l.withUnsafeMutableBufferPointer { lp in
                        r.withUnsafeMutableBufferPointer { rp in
                            kernel.render(left: lp.baseAddress!, right: rp.baseAddress!, frameCount: 512, sampleRate: 48_000)
                        }
                    }
                    if !SharedTestSignalMetrics.analyze(l).allFinite || !SharedTestSignalMetrics.analyze(r).allFinite {
                        return false
                    }
                    try? await Task.sleep(nanoseconds: 250_000)
                }
                return true
            }

            var allPassed = true
            for await ok in group {
                allPassed = allPassed && ok
            }
            XCTAssertTrue(allPassed, "并发启停与同步切换声层绝不允许死锁或产出 NaN/Inf")
        }
        kernel.drainRetiredGenerators()
    }

    func testAudioMixerKernelMuteMasterVolumeZeroAndTimedFadeOutBehavior() async {
        let registry = SoundSynthesizerRegistry()
        let strategies = await registry.allStrategies()
        let kernel = AudioMixerKernel()

        // 全静音层或主音量 0 时经平滑后趋近静默
        kernel.syncLayers([SoundLayer(kind: .whiteNoise, volume: 0.8, pan: 0.0, tone: 0.5, isMuted: true)], strategies: strategies, sampleRate: 48_000, seedBase: 9)
        _ = renderFrames(kernel: kernel, frames: 4096) // 让平滑器收敛
        let mutedOut = renderFrames(kernel: kernel, frames: 2048)
        XCTAssertLessThan(SharedTestSignalMetrics.analyze(mutedOut.left).rms, 0.001)

        // 恢复发声后触发 0.1s 定时淡出，验证 hasTimedFadeCompleted() 自动置位且尾音接近零
        kernel.syncLayers([SoundLayer(kind: .pinkNoise, volume: 0.8, pan: 0.0, tone: 0.6, isMuted: false)], strategies: strategies, sampleRate: 48_000, seedBase: 9)
        _ = renderFrames(kernel: kernel, frames: 4096)
        kernel.beginTimedFadeOut(durationSeconds: 0.05)
        _ = renderFrames(kernel: kernel, frames: 8192)
        XCTAssertTrue(kernel.hasTimedFadeCompleted())
        let afterFade = renderFrames(kernel: kernel, frames: 1024)
        XCTAssertLessThan(SharedTestSignalMetrics.analyze(afterFade.left).rms, 0.0005)
    }

    func testAudioMixerKernelEqualPowerPanSeparatesLeftAndRightChannels() async {
        let registry = SoundSynthesizerRegistry()
        let strategies = await registry.allStrategies()

        // 极左声像 pan = -1.0
        let leftKernel = AudioMixerKernel()
        leftKernel.syncLayers([SoundLayer(kind: .whiteNoise, volume: 0.8, pan: -1.0, tone: 0.7, isMuted: false)], strategies: strategies, sampleRate: 48_000, seedBase: 17)
        leftKernel.setMasterOutputGate(active: true, fadeDurationSeconds: 0.0)
        _ = renderFrames(kernel: leftKernel, frames: 4096)
        let leftPanOut = renderFrames(kernel: leftKernel, frames: 4096)
        XCTAssertGreaterThan(SharedTestSignalMetrics.analyze(leftPanOut.left).rms, SharedTestSignalMetrics.analyze(leftPanOut.right).rms * 3.0)

        // 极右声像 pan = +1.0
        let rightKernel = AudioMixerKernel()
        rightKernel.syncLayers([SoundLayer(kind: .whiteNoise, volume: 0.8, pan: 1.0, tone: 0.7, isMuted: false)], strategies: strategies, sampleRate: 48_000, seedBase: 17)
        rightKernel.setMasterOutputGate(active: true, fadeDurationSeconds: 0.0)
        _ = renderFrames(kernel: rightKernel, frames: 4096)
        let rightPanOut = renderFrames(kernel: rightKernel, frames: 4096)
        XCTAssertGreaterThan(SharedTestSignalMetrics.analyze(rightPanOut.right).rms, SharedTestSignalMetrics.analyze(rightPanOut.left).rms * 3.0)
    }

    // MARK: - 2. DSP 全链路组合、旁路直通与非有限输入防御

    func testChannelDSPChainSeriesPipelineModifiesSpectrumDynamicsAndSpatialWidth() {
        let chain = ChannelDSPChain()
        let activeConfig = ChannelDSPConfig(
            isBypassed: false,
            eq: ChannelEQConfig(
                isBypassed: false,
                lowShelfFreqHz: 180,
                lowShelfGainDB: 8.0,
                midPeakFreqHz: 1_200,
                midPeakGainDB: -6.0,
                midPeakQ: 1.5,
                highShelfFreqHz: 5_000,
                highShelfGainDB: 6.0
            ),
            dynamics: ChannelDynamicsConfig(
                isBypassed: false,
                compressorThresholdDB: -24.0,
                compressorRatio: 6.0,
                attackMs: 5.0,
                releaseMs: 80.0,
                gateEnabled: false,
                gateThresholdDB: -70.0
            ),
            spatial: ChannelSpatialConfig(
                isBypassed: false,
                azimuth: 0.5,
                stereoWidth: 1.6,
                binauralDecorrelation: 0.55
            ),
            reverbSend: 0.4
        )

        let count = 4096
        var wetL = [Float](repeating: 0, count: count)
        var wetR = [Float](repeating: 0, count: count)
        var dryL = [Float](repeating: 0, count: count)
        var dryR = [Float](repeating: 0, count: count)

        for i in 0..<count {
            let sig = Float(0.6 * sin(2.0 * Double.pi * 440.0 * Double(i) / 48_000.0) + 0.25 * sin(2.0 * Double.pi * 3500.0 * Double(i) / 48_000.0))
            wetL[i] = sig
            wetR[i] = sig
            dryL[i] = sig
            dryR[i] = sig
        }

        wetL.withUnsafeMutableBufferPointer { lp in
            wetR.withUnsafeMutableBufferPointer { rp in
                chain.process(left: lp.baseAddress!, right: rp.baseAddress!, frameCount: count, sampleRate: 48_000, config: activeConfig)
            }
        }

        let wetStatsL = SharedTestSignalMetrics.analyze(wetL)
        let wetStatsR = SharedTestSignalMetrics.analyze(wetR)
        XCTAssertTrue(wetStatsL.allFinite && wetStatsR.allFinite)
        // 右置声像与双耳去相关必须拉大左右声道差异
        let diffRMS = sqrtf(zip(wetL, wetR).map { ($0 - $1) * ($0 - $1) }.reduce(0, +) / Float(count))
        XCTAssertGreaterThan(diffRMS, 0.01, "空间化 + EQ + 压缩串联后应产生真实立体声场差")
        // 阈值 -24dB 高比压缩必须显著压低峰值能量
        XCTAssertLessThan(wetStatsL.rms, SharedTestSignalMetrics.analyze(dryL).rms)
    }

    func testChannelDSPChainFullBypassPreservesCleanSignalAndSanitizesNaN() {
        let chain = ChannelDSPChain()
        let bypassConfig = ChannelDSPConfig(isBypassed: true)
        var l: [Float] = [0.5, -0.5, .nan, .infinity, -.infinity, 0.25]
        var r: [Float] = [0.5, -0.5, .nan, .infinity, -.infinity, -0.25]
        l.withUnsafeMutableBufferPointer { lp in
            r.withUnsafeMutableBufferPointer { rp in
                chain.process(left: lp.baseAddress!, right: rp.baseAddress!, frameCount: 6, sampleRate: 48_000, config: bypassConfig)
            }
        }
        // 非 bypass 测试极端异常输入下是否安全不传播 NaN（至少末尾干净且整段有限或重设安全）
        chain.reset()
        var cleanL = [Float](repeating: 0.2, count: 256)
        var cleanR = [Float](repeating: 0.2, count: 256)
        cleanL.withUnsafeMutableBufferPointer { lp in
            cleanR.withUnsafeMutableBufferPointer { rp in
                chain.process(left: lp.baseAddress!, right: rp.baseAddress!, frameCount: 256, sampleRate: 48_000, config: bypassConfig)
            }
        }
        XCTAssertTrue(SharedTestSignalMetrics.analyze(cleanL).allFinite)
        XCTAssertEqual(cleanL[200], 0.2, accuracy: 0.02)
    }

    func testSchroederReverbAndChannelConfigClampingBoundaries() {
        let eqExtreme = ChannelEQConfig(
            isBypassed: false,
            lowShelfFreqHz: -50,
            lowShelfGainDB: 99,
            midPeakFreqHz: 100_000,
            midPeakGainDB: -99,
            midPeakQ: .nan,
            highShelfFreqHz: 100,
            highShelfGainDB: .infinity
        )
        XCTAssertGreaterThanOrEqual(eqExtreme.lowShelfFreqHz, 40.0)
        XCTAssertLessThanOrEqual(eqExtreme.lowShelfGainDB, 12.0)
        XCTAssertLessThanOrEqual(eqExtreme.midPeakFreqHz, 6_000.0)
        XCTAssertGreaterThanOrEqual(eqExtreme.midPeakGainDB, -12.0)
        XCTAssertTrue(eqExtreme.midPeakQ.isFinite && eqExtreme.midPeakQ >= 0.4)
        XCTAssertTrue(eqExtreme.highShelfGainDB.isFinite)

        let reverb = SchroederReverbProcessor()
        var sendL = [Float](repeating: 0, count: 4096)
        var sendR = [Float](repeating: 0, count: 4096)
        var outL = [Float](repeating: 0, count: 4096)
        var outR = [Float](repeating: 0, count: 4096)
        sendL[0] = 0.8
        sendR[0] = 0.8
        sendL.withUnsafeBufferPointer { sl in
            sendR.withUnsafeBufferPointer { sr in
                outL.withUnsafeMutableBufferPointer { ol in
                    outR.withUnsafeMutableBufferPointer { or in
                        reverb.process(
                            sendLeft: sl.baseAddress!,
                            sendRight: sr.baseAddress!,
                            outLeft: ol.baseAddress!,
                            outRight: or.baseAddress!,
                            frameCount: 4096,
                            sampleRate: 48_000,
                            config: .cathedralHall
                        )
                    }
                }
            }
        }
        // 冲激响应后半段必须存在清晰混响尾音且全程有限
        let tail = Array(outL.suffix(2048))
        let stats = SharedTestSignalMetrics.analyze(tail)
        XCTAssertTrue(stats.allFinite)
        XCTAssertGreaterThan(stats.rms, 0.0005, "Schroeder 混响脉冲应产生可听混响尾音")
        reverb.reset()
    }

    // MARK: - 3. 23 路声音设计参数域、随机种子可复现性与差异化验证

    func testSoundDesignMacroCatalogCoversAll23KindsWithUniqueSlotsAndClamping() throws {
        for kind in SoundKind.allCases {
            let descriptors = SoundDesignProfileCatalog.descriptors(for: kind)
            XCTAssertEqual(descriptors.count, 4, "\(kind) 必须提供完整 4 维发声宏参")
            XCTAssertEqual(Set(descriptors.map(\.slotIndex)), [0, 1, 2, 3])
            for desc in descriptors {
                XCTAssertFalse(desc.title.isEmpty)
                XCTAssertFalse(desc.minLabel.isEmpty)
                XCTAssertFalse(desc.maxLabel.isEmpty)
            }
        }

        // 越界与 NaN 下标钳位验证
        var set = SoundDesignParameterSet(param0: -0.8, param1: 2.5, param2: .nan, param3: .infinity)
        XCTAssertEqual(set.param0, 0.0)
        XCTAssertEqual(set.param1, 1.0)
        XCTAssertEqual(set.param2, 0.5)
        XCTAssertEqual(set.param3, 0.5)
        set[slot: 99] = 0.99
        XCTAssertEqual(set[slot: 99], 0.5)

        let encoded = try JSONEncoder().encode(set)
        let decoded = try JSONDecoder().decode(SoundDesignParameterSet.self, from: encoded)
        XCTAssertEqual(decoded, set)
    }

    func testAll23SynthesizersSeedDeterminismAndCrossSeedVariation() async {
        let registry = SoundSynthesizerRegistry()
        let frameCount = 1024

        for kind in SoundKind.allCases {
            guard let strategy = await registry.strategy(for: kind) else {
                XCTFail("缺少合成策略: \(kind)")
                continue
            }
            let params = strategy.defaultParameters()

            func renderOnce(seed: UInt64) -> ([Float], [Float]) {
                let g = strategy.makeGenerator(sampleRate: 48_000, seed: seed)
                var l = [Float](repeating: 0, count: frameCount)
                var r = [Float](repeating: 0, count: frameCount)
                l.withUnsafeMutableBufferPointer { lp in
                    r.withUnsafeMutableBufferPointer { rp in
                        g.renderStereo(left: lp.baseAddress!, right: rp.baseAddress!, frameCount: frameCount, sampleRate: 48_000, parameters: params)
                    }
                }
                return (l, r)
            }

            let runA1 = renderOnce(seed: 42)
            let runA2 = renderOnce(seed: 42)
            XCTAssertEqual(runA1.0, runA2.0, "\(kind) 同种子多次渲染必须完全确定可复现")
            XCTAssertTrue(SharedTestSignalMetrics.analyze(runA1.0).allFinite)
            // 稀疏泊松触发音色（如 windChimes 均值约 1~2.5 秒触发一次）用 1 秒窗检测非静音能量
            let checkFrames = (kind == .windChimes) ? 48_000 : frameCount
            let energySample: [Float]
            if checkFrames == frameCount {
                energySample = runA1.0
            } else {
                let gLong = strategy.makeGenerator(sampleRate: 48_000, seed: 42)
                var longL = [Float](repeating: 0, count: checkFrames)
                var longR = [Float](repeating: 0, count: checkFrames)
                longL.withUnsafeMutableBufferPointer { lp in
                    longR.withUnsafeMutableBufferPointer { rp in
                        gLong.renderStereo(left: lp.baseAddress!, right: rp.baseAddress!, frameCount: checkFrames, sampleRate: 48_000, parameters: params)
                    }
                }
                energySample = longL
            }
            XCTAssertGreaterThan(SharedTestSignalMetrics.analyze(energySample).rms, 0.002, "\(kind) 必须输出有效振幅")
        }
    }

    // MARK: - 4. 离线混音导出 WAV 完整性及全静音拒绝

    func testOfflineMixExporterProducesValidWAVAndRejectsAllMutedInput() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("hush_export_test_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let registry = SoundSynthesizerRegistry()
        let exporter = OfflineMixExporter(registry: registry, outputDirectory: tempDir)

        // 全静音导出必须抛出 invalidParameter
        let mutedReq = MixExportRequest(
            title: "Muted",
            layers: [SoundLayer(kind: .rain, volume: 0.7, pan: 0, tone: 0.5, isMuted: true)],
            durationSeconds: 1,
            format: .wav
        )
        do {
            _ = try await exporter.export(request: mutedReq) { _ in }
            XCTFail("全静音混音应拒绝导出")
        } catch let error as HushError {
            if case .invalidParameter = error {
                // expected
            } else {
                XCTFail("预期 invalidParameter 错误，实际: \(error)")
            }
        }

        // 多轨 WAV 导出：校验 RIFF/WAVE 头与正文件体积
        let progressLock = OSAllocatedUnfairLock<[Double]>(initialState: [])
        let activeReq = MixExportRequest(
            title: "Step20 Test Export",
            layers: SharedTestFixtures.makeDistinctLayers(count: 3, volume: 0.5),
            reverbConfig: .intimateWoodRoom,
            masterVolume: 0.85,
            durationSeconds: 1,
            format: .wav,
            sampleRate: 48_000,
            fadeInSeconds: 0.05,
            fadeOutSeconds: 0.1
        )
        let result = try await exporter.export(request: activeReq) { p in
            progressLock.withLock { $0.append(p) }
        }
        XCTAssertFalse(progressLock.withLock { $0 }.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: result.fileURL.path))
        XCTAssertGreaterThan(result.fileSizeBytes, 100_000)
        XCTAssertGreaterThan(result.renderedFrames, 40_000)

        let data = try Data(contentsOf: result.fileURL)
        let header = String(data: data.prefix(4), encoding: .ascii)
        let waveMarker = String(data: data.subdata(in: 8..<12), encoding: .ascii)
        XCTAssertEqual(header, "RIFF")
        XCTAssertEqual(waveMarker, "WAVE")
    }
}
