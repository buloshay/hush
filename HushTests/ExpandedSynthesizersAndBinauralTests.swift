import XCTest
@testable import Hush

/// 【职责说明】：全面验证第 8 步扩容的 11 种程序化合成器（10 种环境/物理/身心声源 + 双耳节拍发生器）、双耳频差精确度、双耳参数 SwiftData 持久化、20 轨并发限幅及 12 套内置声景预设。
/// 【设计模式】：隔离测试夹具（Headless 浮点缓冲区演算 + Goertzel 频谱峰值检验 + SwiftData 内存容器）。
/// 【设计原则】：遵循单一职责原则(SRP)与高速可重复确定性测试原则。
final class ExpandedSynthesizersAndBinauralTests: XCTestCase {
    private static let expandedKinds: [SoundKind] = [
        .morningBirds,
        .nightCrickets,
        .brookStream,
        .cafeAmbience,
        .steamTrain,
        .airplaneCabin,
        .vintageClock,
        .heartbeat,
        .spaceDrone,
        .singingBowl,
        .binauralBeats
    ]

    /// 【业务意图】：验证全部 11 种新增声源均可输出有限、非削波、能量充足且具备真实立体声差别的音频波形。
    /// 【边界条件】：每种声源渲染 2.0 秒（96,000 帧 @ 48 kHz），覆盖低频节律与稀疏鸣叫/敲击事件。
    /// 【副作用】：纯内存浮点缓冲区计算。
    func testAllElevenExpandedSynthesizersProduceAudibleFiniteStereoAudio() async {
        let registry = SoundSynthesizerRegistry()
        let sampleRate = 48_000.0
        let totalFrames = 96_000
        let chunkSize = 2_048

        var left = [Float](repeating: 0.0, count: chunkSize)
        var right = [Float](repeating: 0.0, count: chunkSize)

        for kind in Self.expandedKinds {
            guard let strategy = await registry.strategy(for: kind) else {
                XCTFail("注册表缺失扩容声源: \(kind.rawValue)")
                continue
            }

            let generator = strategy.makeGenerator(sampleRate: sampleRate, seed: 0xBEEF_1357_2468_ABCD)
            let params = strategy.defaultParameters()

            var sumSquaresL = 0.0
            var sumSquaresR = 0.0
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
                    XCTAssertTrue(l.isFinite && r.isFinite, "\(kind.rawValue) 存在 NaN 或无穷大样本")
                    maxAbs = max(maxAbs, max(abs(l), abs(r)))
                    maxStereoDiff = max(maxStereoDiff, abs(l - r))
                    sumSquaresL += Double(l * l)
                    sumSquaresR += Double(r * r)
                }
                rendered += n
            }

            let rmsL = sqrt(sumSquaresL / Double(totalFrames))
            let rmsR = sqrt(sumSquaresR / Double(totalFrames))
            XCTAssertGreaterThan(rmsL, 0.001, "\(kind.rawValue) 左声道应有清晰可听能量")
            XCTAssertGreaterThan(rmsR, 0.001, "\(kind.rawValue) 右声道应有清晰可听能量")
            XCTAssertLessThanOrEqual(maxAbs, 1.35, "\(kind.rawValue) 峰值应处于健康动态余量内")
            XCTAssertGreaterThan(maxStereoDiff, 0.0005, "\(kind.rawValue) 应具备真实立体声分离度")
        }
    }

    /// 【业务意图】：验证新增声源在频域（过零率）与包络动态（波峰因数 Crest Factor）上拥有清晰可辨的声学特征区分。
    /// 【边界条件】：验证高频虫鸣 ZCR >> 心跳 ZCR；脉冲时钟波峰因数 >> 稳态机舱；调节 `tone` 显著提升溪流亮度。
    /// 【副作用】：纯内存信号统计分析。
    func testExpandedSynthesizersHaveDistinctAcousticSignatures() async throws {
        let registry = SoundSynthesizerRegistry()
        let sampleRate = 48_000.0
        let frameCount = 72_000

        let cricketZCR = try await measureZeroCrossingRate(kind: .nightCrickets, tone: 0.55, registry: registry, frameCount: frameCount, sampleRate: sampleRate)
        let heartZCR = try await measureZeroCrossingRate(kind: .heartbeat, tone: 0.45, registry: registry, frameCount: frameCount, sampleRate: sampleRate)
        XCTAssertGreaterThan(cricketZCR, heartZCR * 4.0, "夏夜虫鸣高频过零率应远高于低沉心跳")

        let cabinCrest = try await measureCrestFactor(kind: .airplaneCabin, registry: registry, frameCount: frameCount, sampleRate: sampleRate)
        let clockCrest = try await measureCrestFactor(kind: .vintageClock, registry: registry, frameCount: frameCount, sampleRate: sampleRate)
        XCTAssertGreaterThan(clockCrest, cabinCrest * 1.8, "复古时钟脉冲波峰因数应显著高于稳态万米机舱")

        let darkBrookZCR = try await measureZeroCrossingRate(kind: .brookStream, tone: 0.10, registry: registry, frameCount: 48_000, sampleRate: sampleRate)
        let brightBrookZCR = try await measureZeroCrossingRate(kind: .brookStream, tone: 0.90, registry: registry, frameCount: 48_000, sampleRate: sampleRate)
        XCTAssertGreaterThan(brightBrookZCR, darkBrookZCR * 1.25, "提高溪流 tone 参数应明显增强水花高频含量")
    }

    /// 【业务意图】：验证新增事件驱动与有机调制声源（鸟鸣、虫鸣、溪流、咖啡馆、蒸汽火车、颂钵）长期演进不机械重复。
    /// 【边界条件】：比较同一生成器的相邻 0.9s 窗口以及不同随机种子的输出序列差异。
    /// 【副作用】：纯内存信号演算。
    func testNewEventDrivenSynthesizersExhibitControlledRandomness() async throws {
        let registry = SoundSynthesizerRegistry()
        let sampleRate = 48_000.0
        let windowFrames = 43_200

        let stochasticKinds: [SoundKind] = [
            .morningBirds,
            .nightCrickets,
            .brookStream,
            .cafeAmbience,
            .steamTrain,
            .singingBowl
        ]

        for kind in stochasticKinds {
            let fetched = await registry.strategy(for: kind)
            let strategy = try XCTUnwrap(fetched)
            let genA = strategy.makeGenerator(sampleRate: sampleRate, seed: 2025)
            let genB = strategy.makeGenerator(sampleRate: sampleRate, seed: 8087)
            let params = strategy.defaultParameters()

            let win1 = renderMonoAverage(generator: genA, frameCount: windowFrames, sampleRate: sampleRate, parameters: params)
            let win2 = renderMonoAverage(generator: genA, frameCount: windowFrames, sampleRate: sampleRate, parameters: params)
            let winOtherSeed = renderMonoAverage(generator: genB, frameCount: windowFrames, sampleRate: sampleRate, parameters: params)

            let diffWindows = zip(win1, win2).reduce(0.0) { $0 + Double(abs($1.0 - $1.1)) } / Double(windowFrames)
            let diffSeeds = zip(win1, winOtherSeed).reduce(0.0) { $0 + Double(abs($1.0 - $1.1)) } / Double(windowFrames)

            XCTAssertGreaterThan(diffWindows, 0.0005, "\(kind.rawValue) 连续窗口演化不应机械循环")
            XCTAssertGreaterThan(diffSeeds, 0.0005, "\(kind.rawValue) 不同种子应生成独特时间演化")
        }
    }

    /// 【业务意图】：利用高精度 Goertzel 单频谱检波算法验证双耳节拍发生器在 Delta / Theta / Alpha / Beta 四大频段下的左右耳真实振荡频率精准匹配 $f_c \mp \Delta f / 2$。
    /// 【边界条件】：扫描 $\pm 15\text{Hz}$ 邻域内每隔 $0.25\text{Hz}$ 频率幅度峰值，误差容限严格控制在 $\pm 0.5\text{Hz}$ 内。
    /// 【副作用】：纯内存离散频谱分析。
    func testBinauralBeatsExactLeftRightFrequenciesAcrossAllFourBands() async throws {
        let registry = SoundSynthesizerRegistry()
        let fetchedStrategy = await registry.strategy(for: .binauralBeats)
        let strategy = try XCTUnwrap(fetchedStrategy)
        let sampleRate = 48_000.0

        let cases: [(band: BinauralBrainwaveBand, carrierHz: Double, beatHz: Double)] = [
            (.delta, 160.0, 2.5),
            (.theta, 180.0, 6.0),
            (.alpha, 200.0, 10.0),
            (.beta,  240.0, 16.0)
        ]

        for testCase in cases {
            let config = BinauralBeatConfig(carrierFrequencyHz: testCase.carrierHz, beatFrequencyHz: testCase.beatHz)
            XCTAssertEqual(config.brainwaveBand, testCase.band)

            let generator = strategy.makeGenerator(sampleRate: sampleRate, seed: 42)
            let params = SynthesisParameters(
                volume: 0.60,
                pan: 0.0,
                tone: 0.30,
                isMuted: false,
                carrierFrequencyHz: testCase.carrierHz,
                beatFrequencyHz: testCase.beatHz
            )

            // 跳过初始 7200 帧 (0.15s)，截取随后 48000 帧 (1.0s) 做高分辨率频谱检波
            let warmupFrames = 7_200
            let analysisFrames = 48_000
            let total = warmupFrames + analysisFrames
            var left = [Float](repeating: 0.0, count: total)
            var right = [Float](repeating: 0.0, count: total)

            left.withUnsafeMutableBufferPointer { lBuf in
                right.withUnsafeMutableBufferPointer { rBuf in
                    guard let lPtr = lBuf.baseAddress, let rPtr = rBuf.baseAddress else { return }
                    generator.renderStereo(left: lPtr, right: rPtr, frameCount: total, sampleRate: sampleRate, parameters: params)
                }
            }

            let leftSlice = Array(left[warmupFrames..<total])
            let rightSlice = Array(right[warmupFrames..<total])

            let measuredLeft = findPeakFrequency(
                samples: leftSlice,
                sampleRate: sampleRate,
                centerHz: testCase.carrierHz,
                spanHz: 24.0
            )
            let measuredRight = findPeakFrequency(
                samples: rightSlice,
                sampleRate: sampleRate,
                centerHz: testCase.carrierHz,
                spanHz: 24.0
            )

            let expectedLeft = testCase.carrierHz - testCase.beatHz * 0.5
            let expectedRight = testCase.carrierHz + testCase.beatHz * 0.5

            XCTAssertEqual(measuredLeft, expectedLeft, accuracy: 0.5, "\(testCase.band.shortLabel) 左声道应准确处于 \(expectedLeft)Hz")
            XCTAssertEqual(measuredRight, expectedRight, accuracy: 0.5, "\(testCase.band.shortLabel) 右声道应准确处于 \(expectedRight)Hz")
            XCTAssertEqual(abs(measuredRight - measuredLeft), testCase.beatHz, accuracy: 0.5, "双耳差频必须严格匹配目标脑波频差")
        }
    }

    /// 【业务意图】：验证含双耳节拍自定义参数的声景通过 SwiftData 落库与读取完整保真，且全部 20 路声源在 `AudioMixerKernel` 中可并发混叠而不被截断或削波。
    /// 【边界条件】：验证 `maxLayerSlots >= 20` 且主限幅输出绝不超过 `0.985`。
    /// 【副作用】：写入内存 SwiftData 容器与混音内核压测。
    func testBinauralLayerPersistenceAndTwentyChannelMixerHeadroom() async throws {
        // 1. SwiftData 持久化双耳参数保真测试
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let repo = SwiftDataSoundscapeRepository(modelContainer: container)
        let id = UUID()
        let custom = Soundscape(
            id: id,
            name: "双耳 Theta 实验",
            subtitle: "验证双耳频率持久化",
            layers: [
                SoundLayer(
                    kind: .binauralBeats,
                    volume: 0.48,
                    pan: 0.0,
                    tone: 0.30,
                    isMuted: false,
                    sortOrder: 0,
                    binauralCarrierHz: 185.0,
                    binauralBeatHz: 6.5
                )
            ]
        )
        try await repo.save(custom)
        let fetched = try await repo.fetch(id: id)
        let restoredLayer = try XCTUnwrap(fetched?.layers.first)
        XCTAssertEqual(restoredLayer.binauralCarrierHz, 185.0)
        XCTAssertEqual(restoredLayer.binauralBeatHz, 6.5)

        // 2. 20 路声源全部满开混音不截断、不削波验证
        let registry = SoundSynthesizerRegistry()
        let strategies = await registry.allStrategies()
        XCTAssertGreaterThanOrEqual(AudioMixerKernel.maxLayerSlots, SoundKind.allCases.count)

        let kernel = AudioMixerKernel()
        let allTwentyLayers = SoundKind.allCases.enumerated().map { idx, kind in
            SoundLayer(
                kind: kind,
                volume: 0.90,
                pan: 0.0,
                tone: 0.55,
                isMuted: false,
                sortOrder: idx,
                binauralCarrierHz: kind == .binauralBeats ? 210.0 : nil,
                binauralBeatHz: kind == .binauralBeats ? 10.0 : nil
            )
        }
        kernel.syncLayers(allTwentyLayers, strategies: strategies, sampleRate: 48_000, seedBase: 0xFACE)
        kernel.setMasterVolume(1.0)
        kernel.setMasterOutputGate(active: true, fadeDurationSeconds: 0.02)

        let totalFrames = 48_000
        var outL = [Float](repeating: 0.0, count: totalFrames)
        var outR = [Float](repeating: 0.0, count: totalFrames)
        outL.withUnsafeMutableBufferPointer { lBuf in
            outR.withUnsafeMutableBufferPointer { rBuf in
                guard let lPtr = lBuf.baseAddress, let rPtr = rBuf.baseAddress else { return }
                kernel.render(left: lPtr, right: rPtr, frameCount: totalFrames, sampleRate: 48_000)
            }
        }

        var peak: Float = 0.0
        var sumSq = 0.0
        for i in 0..<totalFrames {
            let l = outL[i]
            let r = outR[i]
            XCTAssertTrue(l.isFinite && r.isFinite)
            peak = max(peak, max(abs(l), abs(r)))
            sumSq += Double(l * l + r * r)
        }
        let rms = sqrt(sumSq / Double(totalFrames * 2))
        XCTAssertGreaterThan(rms, 0.05)
        XCTAssertLessThanOrEqual(peak, 0.985, "20 轨满开混叠经限幅后绝不允许超过 0.985 削波线")
    }

    /// 【业务意图】：验证全套 12 个内置精选声景预设 ID 唯一、各自至少含 3 轨有效声层且完整覆盖全部 11 种新声源。
    /// 【边界条件】：覆盖全部新增内置预设。
    /// 【副作用】：纯只读校验。
    func testExpandedBuiltInPresetsIntegrityAndCoverage() {
        let presets = BuiltInSoundscapeCatalog.presets
        XCTAssertEqual(presets.count, 12)
        XCTAssertEqual(Set(presets.map(\.id)).count, 12, "内置声景 ID 必须全部唯一")

        for preset in presets {
            XCTAssertTrue(preset.isBuiltIn)
            let activeLayers = preset.layers.filter { !$0.isMuted && $0.volume > 0.01 }
            XCTAssertGreaterThanOrEqual(activeLayers.count, 3, "内置预设「\(preset.name)」应至少包含 3 轨活跃声层")
        }

        let coveredKinds = Set(presets.flatMap { $0.layers.filter { !$0.isMuted }.map(\.kind) })
        for kind in Self.expandedKinds {
            XCTAssertTrue(coveredKinds.contains(kind), "新增内置声景预设集必须覆盖 \(kind.rawValue)")
        }
    }

    // MARK: - 信号处理与频谱辅助工具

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
                generator.renderStereo(left: lPtr, right: rPtr, frameCount: frameCount, sampleRate: sampleRate, parameters: parameters)
            }
        }
        return zip(left, right).map { ($0 + $1) * 0.5 }
    }

    private func measureZeroCrossingRate(
        kind: SoundKind,
        tone: Double,
        registry: SoundSynthesizerRegistry,
        frameCount: Int,
        sampleRate: Double
    ) async throws -> Double {
        let fetched = await registry.strategy(for: kind)
        let strategy = try XCTUnwrap(fetched)
        let gen = strategy.makeGenerator(sampleRate: sampleRate, seed: 0x777)
        let params = SynthesisParameters(volume: 0.75, pan: 0.0, tone: tone, isMuted: false)
        let mono = renderMonoAverage(generator: gen, frameCount: frameCount, sampleRate: sampleRate, parameters: params)
        var crossings = 0
        for i in 1..<mono.count {
            if (mono[i - 1] < 0 && mono[i] >= 0) || (mono[i - 1] >= 0 && mono[i] < 0) {
                crossings += 1
            }
        }
        return Double(crossings) / (Double(frameCount) / sampleRate)
    }

    private func measureCrestFactor(
        kind: SoundKind,
        registry: SoundSynthesizerRegistry,
        frameCount: Int,
        sampleRate: Double
    ) async throws -> Double {
        let fetched = await registry.strategy(for: kind)
        let strategy = try XCTUnwrap(fetched)
        let gen = strategy.makeGenerator(sampleRate: sampleRate, seed: 0x888)
        let params = strategy.defaultParameters()
        let mono = renderMonoAverage(generator: gen, frameCount: frameCount, sampleRate: sampleRate, parameters: params)
        var peak = 0.0
        var sumSq = 0.0
        for sample in mono {
            let v = Double(sample)
            peak = max(peak, abs(v))
            sumSq += v * v
        }
        let rms = sqrt(sumSq / Double(max(1, mono.count)))
        return peak / max(1e-9, rms)
    }

    private func findPeakFrequency(
        samples: [Float],
        sampleRate: Double,
        centerHz: Double,
        spanHz: Double
    ) -> Double {
        var bestFreq = centerHz
        var bestMag = -1.0
        let start = centerHz - spanHz
        let end = centerHz + spanHz
        let step = 0.25

        var f = start
        while f <= end {
            let mag = goertzelMagnitude(samples: samples, targetHz: f, sampleRate: sampleRate)
            if mag > bestMag {
                bestMag = mag
                bestFreq = f
            }
            f += step
        }
        return bestFreq
    }

    private func goertzelMagnitude(samples: [Float], targetHz: Double, sampleRate: Double) -> Double {
        let omega = 2.0 * Double.pi * targetHz / sampleRate
        let coeff = 2.0 * cos(omega)
        var q1 = 0.0
        var q2 = 0.0
        for s in samples {
            let q0 = coeff * q1 - q2 + Double(s)
            q2 = q1
            q1 = q0
        }
        return sqrt(max(0.0, q1 * q1 + q2 * q2 - q1 * q2 * coeff))
    }
}
