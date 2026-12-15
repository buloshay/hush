import AVFoundation
import Foundation
import XCTest
@testable import Hush

/// 【职责说明】：全面检验第 9 步交付的高级通道 DSP 链（EQ/压缩/噪声门/双耳空间化）、全局 Schroeder 混响总线、自定义声音与声景混响持久化及离线混音导出渲染管线。
/// 【设计模式】：声学信号数学验证测试夹具（Deterministic DSP Signal & Storage Verification Suite）。
/// 【设计原则】：遵循单一职责原则(SRP)与可重复确定性断言规范，零随机盲目断言，真信号直测。
final class AdvancedDSPAndSoundDesignTests: XCTestCase {
    // MARK: - 1. 三段参数化均衡器与旁路验证

    /// 【业务意图】：验证三段参数化均衡器在低架提升、中频参量陷波、高架提升上的真实频响增益与软旁路无损透传。
    /// 【边界条件】：先跑过 3,000 样本让系数平滑与滤波器稳态建立，再采样测量稳态 RMS 增益（dB）。
    /// 【副作用】：纯内存浮点信号演算，无外部 I/O。
    func testParametricEQFrequencyResponseAndBypass() {
        let sampleRate = 48_000.0
        let settleFrames = 4_096
        let measureFrames = 4_096

        // 1) LowShelf +9 dB @ 160 Hz 应显著提升 80 Hz 正弦分量
        let boostLowConfig = ChannelEQConfig(
            isBypassed: false,
            lowShelfFreqHz: 160.0,
            lowShelfGainDB: 9.0,
            midPeakFreqHz: 1_000.0,
            midPeakGainDB: 0.0,
            midPeakQ: 1.4,
            highShelfFreqHz: 5_000.0,
            highShelfGainDB: 0.0
        )
        let lowGainAt80Hz = measureEQGainDB(
            frequencyHz: 80.0,
            sampleRate: sampleRate,
            settleFrames: settleFrames,
            measureFrames: measureFrames,
            config: boostLowConfig,
            channelBypassed: false
        )
        XCTAssertGreaterThan(lowGainAt80Hz, 6.0, "低频搁架 +9dB 应在 80Hz 产生大于 +6dB 增益")

        // 2) MidPeak -10 dB @ 1000 Hz, Q = 2.0 应显著衰减 1000 Hz 而几乎不影响 120 Hz
        let notchMidConfig = ChannelEQConfig(
            isBypassed: false,
            lowShelfFreqHz: 100.0,
            lowShelfGainDB: 0.0,
            midPeakFreqHz: 1_000.0,
            midPeakGainDB: -10.0,
            midPeakQ: 2.0,
            highShelfFreqHz: 6_000.0,
            highShelfGainDB: 0.0
        )
        let midCutAt1k = measureEQGainDB(
            frequencyHz: 1_000.0,
            sampleRate: sampleRate,
            settleFrames: settleFrames,
            measureFrames: measureFrames,
            config: notchMidConfig,
            channelBypassed: false
        )
        let midLeakAt120 = measureEQGainDB(
            frequencyHz: 120.0,
            sampleRate: sampleRate,
            settleFrames: settleFrames,
            measureFrames: measureFrames,
            config: notchMidConfig,
            channelBypassed: false
        )
        XCTAssertLessThan(midCutAt1k, -7.5, "中频参量 -10dB 应在 1kHz 产生明显衰减")
        XCTAssertGreaterThan(midLeakAt120, -1.0, "中频窄 Q 衰减不应严重波及 120Hz")

        // 3) HighShelf +8 dB @ 4000 Hz 应显著提升 8 kHz 高频
        let boostHighConfig = ChannelEQConfig(
            isBypassed: false,
            lowShelfFreqHz: 120.0,
            lowShelfGainDB: 0.0,
            midPeakFreqHz: 1_000.0,
            midPeakGainDB: 0.0,
            midPeakQ: 1.2,
            highShelfFreqHz: 4_000.0,
            highShelfGainDB: 8.0
        )
        let highGainAt8k = measureEQGainDB(
            frequencyHz: 8_000.0,
            sampleRate: sampleRate,
            settleFrames: settleFrames,
            measureFrames: measureFrames,
            config: boostHighConfig,
            channelBypassed: false
        )
        XCTAssertGreaterThan(highGainAt8k, 5.0, "高频搁架 +8dB 应在 8kHz 产生明显提升")

        // 4) 旁路关闭后增益应恢复 0 dB 附近（无损直通）
        let bypassedGain = measureEQGainDB(
            frequencyHz: 80.0,
            sampleRate: sampleRate,
            settleFrames: settleFrames,
            measureFrames: measureFrames,
            config: boostLowConfig,
            channelBypassed: true
        )
        XCTAssertEqual(bypassedGain, 0.0, accuracy: 0.05, "旁路模式下均衡器必须保持 0dB 直通")
    }

    // MARK: - 2. 通道压缩器与噪声门验证

    /// 【业务意图】：验证通道动态处理器的软拐点压缩限幅能力与低电平噪声门衰减特性。
    /// 【边界条件】：先跑过启动时间常数建立包络后再统计后半段稳态 RMS。
    /// 【副作用】：纯内存信号演算。
    func testChannelCompressorThresholdRatioAndNoiseGateBehavior() {
        let sampleRate = 48_000.0
        let totalFrames = 12_000
        let tailOffset = 6_000

        // 高电平信号（峰值 0.85 ≈ -1.4 dBFS），压缩阈值 -18 dBFS，4:1 压缩比
        var compConfig = ChannelDynamicsConfig(
            isBypassed: false,
            compressorThresholdDB: -18.0,
            compressorRatio: 4.0,
            attackMs: 5.0,
            releaseMs: 80.0,
            gateEnabled: false,
            gateThresholdDB: -50.0
        )
        var loudLeft = [Float](repeating: 0, count: totalFrames)
        var loudRight = [Float](repeating: 0, count: totalFrames)
        for i in 0..<totalFrames {
            let s = Float(0.85 * sin(2.0 * Double.pi * 440.0 * Double(i) / sampleRate))
            loudLeft[i] = s
            loudRight[i] = s
        }
        let dryLoudRMS = rms(Array(loudLeft[tailOffset..<totalFrames]))

        var compProcessor = ChannelDynamicsProcessor()
        loudLeft.withUnsafeMutableBufferPointer { lPtr in
            loudRight.withUnsafeMutableBufferPointer { rPtr in
                compProcessor.process(
                    left: lPtr.baseAddress!,
                    right: rPtr.baseAddress!,
                    frameCount: totalFrames,
                    sampleRate: sampleRate,
                    config: compConfig,
                    channelBypassed: false
                )
            }
        }
        let compressedRMS = rms(Array(loudLeft[tailOffset..<totalFrames]))
        let gainReductionDB = 20.0 * log10(max(1e-6, compressedRMS) / max(1e-6, dryLoudRMS))
        XCTAssertLessThan(gainReductionDB, -6.0, "高于阈值 -18dB 的 0.85 信号经 4:1 压缩后应被显著压缩衰减")

        // 低电平噪声底（0.002 ≈ -54 dBFS），开启 -30 dBFS 噪声门对比关闭噪声门
        compConfig.gateEnabled = true
        compConfig.gateThresholdDB = -30.0
        var floorLeft = [Float](repeating: 0, count: totalFrames)
        var floorRight = [Float](repeating: 0, count: totalFrames)
        for i in 0..<totalFrames {
            let s = Float(0.002 * sin(2.0 * Double.pi * 220.0 * Double(i) / sampleRate))
            floorLeft[i] = s
            floorRight[i] = s
        }
        let dryFloorRMS = rms(Array(floorLeft[tailOffset..<totalFrames]))

        var gateProcessor = ChannelDynamicsProcessor()
        floorLeft.withUnsafeMutableBufferPointer { lPtr in
            floorRight.withUnsafeMutableBufferPointer { rPtr in
                gateProcessor.process(
                    left: lPtr.baseAddress!,
                    right: rPtr.baseAddress!,
                    frameCount: totalFrames,
                    sampleRate: sampleRate,
                    config: compConfig,
                    channelBypassed: false
                )
            }
        }
        let gatedFloorRMS = rms(Array(floorLeft[tailOffset..<totalFrames]))
        XCTAssertLessThan(gatedFloorRMS, dryFloorRMS * 0.25, "低于 -30dB 门限的极低本底信号必须被噪声门强力压低")
    }

    // MARK: - 3. 双耳空间化 ITD / ILD 与全通去相关验证

    /// 【业务意图】：验证基于 HRTF 原理的双耳空间化在极左/极右声像下的头影 ILD 电平差、ITD 互相关延时与居中宽广去相关度。
    /// 【边界条件】：使用宽带可定位声波，待平滑参数收束后在稳态段统计左右能量比与延迟互相关。
    /// 【副作用】：纯内存信号演算。
    func testBinauralSpatializerAzimuthITDILDAndDecorrelation() {
        let sampleRate = 48_000.0
        let totalFrames = 12_000
        let settleOffset = 4_800

        // 构造双耳完全相同的单声道测试信号（多频率叠加确保互相关峰值唯一）
        var baseMono = [Float](repeating: 0, count: totalFrames)
        for i in 0..<totalFrames {
            let t = Double(i) / sampleRate
            let s = 0.45 * sin(2.0 * Double.pi * 620.0 * t)
                + 0.30 * sin(2.0 * Double.pi * 1_900.0 * t)
                + 0.20 * sin(2.0 * Double.pi * 4_200.0 * t)
            baseMono[i] = Float(s)
        }

        // 1) 极左声像 (azimuth = -0.9) -> 左耳能量显著高于右耳且右耳滞后
        let leftSpatializer = BinauralSpatializerProcessor()
        var panLeftL = baseMono
        var panLeftR = baseMono
        let leftConfig = ChannelSpatialConfig(
            isBypassed: false,
            azimuth: -0.9,
            stereoWidth: 1.0,
            binauralDecorrelation: 0.0
        )
        panLeftL.withUnsafeMutableBufferPointer { lPtr in
            panLeftR.withUnsafeMutableBufferPointer { rPtr in
                leftSpatializer.process(
                    left: lPtr.baseAddress!,
                    right: rPtr.baseAddress!,
                    frameCount: totalFrames,
                    sampleRate: sampleRate,
                    config: leftConfig,
                    channelBypassed: false
                )
            }
        }
        let leftPanRMS_L = rms(Array(panLeftL[settleOffset..<totalFrames]))
        let leftPanRMS_R = rms(Array(panLeftR[settleOffset..<totalFrames]))
        XCTAssertGreaterThan(leftPanRMS_L, leftPanRMS_R * 1.4, "声像偏左 -0.9 时左耳能量与高频保留必须高于对侧右耳 ILD")

        let lagSamples = bestLagSamples(
            lead: Array(panLeftL[settleOffset..<totalFrames]),
            follow: Array(panLeftR[settleOffset..<totalFrames]),
            maxLag: 40
        )
        XCTAssertGreaterThan(lagSamples, 10, "极左声像下右耳应相对左耳存在正的 ITD 物理声程延迟 (> 0.2ms)")

        // 2) 极右声像 (azimuth = +0.9) -> 右耳能量显著高于左耳
        let rightSpatializer = BinauralSpatializerProcessor()
        var panRightL = baseMono
        var panRightR = baseMono
        let rightConfig = ChannelSpatialConfig(
            isBypassed: false,
            azimuth: 0.9,
            stereoWidth: 1.0,
            binauralDecorrelation: 0.0
        )
        panRightL.withUnsafeMutableBufferPointer { lPtr in
            panRightR.withUnsafeMutableBufferPointer { rPtr in
                rightSpatializer.process(
                    left: lPtr.baseAddress!,
                    right: rPtr.baseAddress!,
                    frameCount: totalFrames,
                    sampleRate: sampleRate,
                    config: rightConfig,
                    channelBypassed: false
                )
            }
        }
        let rightPanRMS_L = rms(Array(panRightL[settleOffset..<totalFrames]))
        let rightPanRMS_R = rms(Array(panRightR[settleOffset..<totalFrames]))
        XCTAssertGreaterThan(rightPanRMS_R, rightPanRMS_L * 1.4, "声像偏右 +0.9 时右耳能量必须高于对侧左耳")

        // 3) 正中宽广双耳去相关 (binauralDecorrelation = 0.95) -> 原来完全相同的 L/R 变为显著去相关
        let decorrSpatializer = BinauralSpatializerProcessor()
        var decorrL = baseMono
        var decorrR = baseMono
        let decorrConfig = ChannelSpatialConfig(
            isBypassed: false,
            azimuth: 0.0,
            stereoWidth: 1.35,
            binauralDecorrelation: 0.95
        )
        decorrL.withUnsafeMutableBufferPointer { lPtr in
            decorrR.withUnsafeMutableBufferPointer { rPtr in
                decorrSpatializer.process(
                    left: lPtr.baseAddress!,
                    right: rPtr.baseAddress!,
                    frameCount: totalFrames,
                    sampleRate: sampleRate,
                    config: decorrConfig,
                    channelBypassed: false
                )
            }
        }
        let correlation = abs(pearsonCorrelation(
            Array(decorrL[settleOffset..<totalFrames]),
            Array(decorrR[settleOffset..<totalFrames])
        ))
        XCTAssertLessThan(correlation, 0.85, "开启强双耳全通去相关后左右声道相关性必须明显低于单声道 1.0")
    }

    // MARK: - 4. 全局 Schroeder 混响总线稳定性、衰减、阻尼与预延时验证

    /// 【业务意图】：验证手写 Schroeder 混响网络的绝对稳定性（不发散爆音）、自然尾部衰减、Pre-Delay 物理时延与阻尼高频吸收效果。
    /// 【边界条件】：喂入短脉冲激励后追踪 1.5 秒尾音，核对无 NaN/Inf 且远期衰减趋势单调合理。
    /// 【副作用】：纯内存反馈延迟线演算。
    func testSchroederReverbStabilityDecayDampingAndPreDelay() {
        let sampleRate = 48_000.0
        let totalFrames = 72_000 // 1.5s

        // 测试 1：稳定性、自然衰减与 60ms Pre-Delay
        let longPreDelayConfig = ReverbBusConfig(
            isEnabled: true,
            wetMix: 0.85,
            roomSize: 0.72,
            preDelayMs: 60.0,
            damping: 0.35
        )
        let (outL_pd, outR_pd) = runReverbImpulse(
            totalFrames: totalFrames,
            sampleRate: sampleRate,
            config: longPreDelayConfig
        )

        // 全程不得存在非有限数或超幅爆音自激
        for idx in 0..<totalFrames {
            XCTAssertTrue(outL_pd[idx].isFinite && outR_pd[idx].isFinite, "Schroeder 混响不得产生 NaN 或 Inf")
            XCTAssertLessThan(max(abs(outL_pd[idx]), abs(outR_pd[idx])), 2.5, "反馈网不得自激发散")
        }

        // 60ms (~2880 samples) pre-delay 前半段应几乎静默，之后出现明显能量
        let preWindowRMS = rms(Array(outL_pd[200..<1_800]))
        let postPreDelayRMS = rms(Array(outL_pd[3_000..<8_000]))
        let lateTailRMS = rms(Array(outL_pd[48_000..<68_000]))
        XCTAssertLessThan(preWindowRMS, 0.005, "60ms 预延时窗口内湿声输出应当保持安静")
        XCTAssertGreaterThan(postPreDelayRMS, preWindowRMS * 5.0, "越过 60ms 预延时后必须出现丰富早/晚反射群")
        XCTAssertGreaterThan(postPreDelayRMS, lateTailRMS * 1.5, "远期 1.0~1.4s 混响尾音能量应当自然衰减")

        // 测试 2：高频阻尼（damping = 0.95 vs damping = 0.05）应明显减少尾音一阶差分高频能量比例
        let brightConfig = ReverbBusConfig(isEnabled: true, wetMix: 0.9, roomSize: 0.78, preDelayMs: 0.0, damping: 0.05)
        let dampedConfig = ReverbBusConfig(isEnabled: true, wetMix: 0.9, roomSize: 0.78, preDelayMs: 0.0, damping: 0.95)
        let (brightL, _) = runReverbImpulse(totalFrames: totalFrames, sampleRate: sampleRate, config: brightConfig)
        let (dampedL, _) = runReverbImpulse(totalFrames: totalFrames, sampleRate: sampleRate, config: dampedConfig)

        let brightHF = highFrequencyEnergyRatio(Array(brightL[12_000..<48_000]))
        let dampedHF = highFrequencyEnergyRatio(Array(dampedL[12_000..<48_000]))
        XCTAssertLessThan(dampedHF, brightHF * 0.75, "开启高阻尼时梳状反馈低通必须吸收更多高频亮部")
    }

    // MARK: - 5. 自定义声音与声景混响 SwiftData 往返持久化验证

    /// 【业务意图】：验证 `CustomSoundRepository` 的全套增删改查以及自定义声音/混响配置随 `Soundscape` 保存和重新拉取的完整往返一致性。
    /// 【边界条件】：采用纯内存 SwiftData 容器与全非默认自定义 DSP 参数确保无静默丢字段。
    /// 【副作用】：仅读写内存 `ModelContainer`。
    func testCustomSoundPersistenceCRUDAndSoundscapeReverbRoundTrip() async throws {
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let customRepo = SwiftDataCustomSoundRepository(modelContainer: container)
        let soundscapeRepo = SwiftDataSoundscapeRepository(modelContainer: container)
        let libraryService = DefaultSoundscapeLibraryService(repository: soundscapeRepo)

        let customDSP = ChannelDSPConfig(
            isBypassed: false,
            eq: ChannelEQConfig(
                isBypassed: false,
                lowShelfFreqHz: 110.0,
                lowShelfGainDB: 3.5,
                midPeakFreqHz: 920.0,
                midPeakGainDB: -2.5,
                midPeakQ: 2.1,
                highShelfFreqHz: 6_400.0,
                highShelfGainDB: 4.0
            ),
            dynamics: ChannelDynamicsConfig(
                isBypassed: false,
                compressorThresholdDB: -16.0,
                compressorRatio: 3.5,
                attackMs: 10.0,
                releaseMs: 160.0,
                gateEnabled: true,
                gateThresholdDB: -54.0
            ),
            spatial: ChannelSpatialConfig(
                isBypassed: false,
                azimuth: -0.45,
                stereoWidth: 1.4,
                binauralDecorrelation: 0.65
            ),
            reverbSend: 0.55
        )
        let customParams = SoundDesignParameterSet(param0: 0.82, param1: 0.34, param2: 0.71, param3: 0.19)

        var sound = CustomSound(
            name: "夜雨古檐定制",
            notes: "强化雨滴脆响并置左前",
            baseKind: .rain,
            volume: 0.74,
            tone: 0.68,
            designParams: customParams,
            dspConfig: customDSP
        )
        try await customRepo.save(sound)

        let fetched = try await customRepo.fetch(id: sound.id)
        XCTAssertEqual(fetched?.name, "夜雨古檐定制")
        XCTAssertEqual(fetched?.designParams, customParams)
        XCTAssertEqual(fetched?.dspConfig, customDSP)

        // 更新改名并复查
        sound.name = "重命名檐雨"
        try await customRepo.save(sound)
        let listAfterRename = try await customRepo.fetchAll()
        XCTAssertEqual(listAfterRename.count, 1)
        XCTAssertEqual(listAfterRename.first?.name, "重命名檐雨")

        // 将自定义声音附带全局大教堂混响写入自定义声景并核对往返完整度
        let customLayer = sound.makeSoundLayer(sortOrder: 0)
        let savedSoundscape = try await libraryService.saveCustomSoundscape(
            name: "穹顶檐雨实验室",
            subtitle: "含完整 DSP 与 Schroeder 混响",
            layers: [customLayer],
            reverbConfig: .cathedralHall
        )

        let reloadedAll = try await libraryService.fetchAllSoundscapes()
        let reloaded = try XCTUnwrap(reloadedAll.first(where: { $0.id == savedSoundscape.id }))
        XCTAssertEqual(reloaded.resolvedReverbConfig, .cathedralHall)
        XCTAssertEqual(reloaded.layers.first?.customSoundID, sound.id)
        XCTAssertEqual(reloaded.layers.first?.customSoundName, "重命名檐雨")
        XCTAssertEqual(reloaded.layers.first?.resolvedDesignParams, customParams)
        XCTAssertEqual(reloaded.layers.first?.resolvedDSPConfig, customDSP)

        // 清理删除校验
        try await customRepo.delete(id: sound.id)
        let afterDelete = try await customRepo.fetchAll()
        XCTAssertTrue(afterDelete.isEmpty)
    }

    // MARK: - 6. 离线混音导出 WAV 与 M4A 及进度回报验证

    /// 【业务意图】：验证 `OfflineMixExporter` 通过独立 `AVAudioEngine` 离线手动渲染分别输出有效的 `.wav` 与 `.m4a` 文件，且产生单调收敛进度与真实非空音轨。
    /// 【边界条件】：在临时沙盒目录执行并于结束后统一清理临时导出目录。
    /// 【副作用】：写入与清理系统临时音频文件。
    func testOfflineMixExporterGeneratesValidWAVAndM4AWithProgress() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("HushExportTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let registry = SoundSynthesizerRegistry()
        let exporter = OfflineMixExporter(registry: registry, outputDirectory: tempDir)

        let layers: [SoundLayer] = [
            SoundLayer(
                kind: .rain,
                volume: 0.70,
                tone: 0.60,
                isMuted: false,
                designParams: SoundDesignParameterSet(param0: 0.72, param1: 0.55, param2: 0.64, param3: 0.45),
                dspConfig: ChannelDSPConfig(
                    isBypassed: false,
                    eq: ChannelEQConfig(isBypassed: false, lowShelfGainDB: 2.0),
                    spatial: ChannelSpatialConfig(isBypassed: false, azimuth: -0.25, stereoWidth: 1.25),
                    reverbSend: 0.35
                )
            ),
            SoundLayer(
                kind: .singingBowl,
                volume: 0.50,
                tone: 0.50,
                isMuted: false,
                dspConfig: ChannelDSPConfig(reverbSend: 0.60)
            )
        ]

        // 依次验证 WAV 无损母带与 M4A AAC 高效编码导出
        for format in [AudioExportFormat.wav, AudioExportFormat.m4a] {
            let progressCollector = ProgressCollector()
            let request = MixExportRequest(
                title: "测试导出_\(format.rawValue)",
                layers: layers,
                reverbConfig: .intimateWoodRoom,
                masterVolume: 0.85,
                durationSeconds: 2,
                format: format,
                sampleRate: 48_000.0,
                fadeInSeconds: 0.1,
                fadeOutSeconds: 0.25
            )

            let result = try await exporter.export(request: request) { progress in
                progressCollector.record(progress)
            }

            XCTAssertEqual(result.format, format)
            XCTAssertEqual(result.durationSeconds, 2)
            XCTAssertTrue(FileManager.default.fileExists(atPath: result.fileURL.path), "导出文件应当真实存在于磁盘: \(format.rawValue)")
            XCTAssertGreaterThan(result.fileSizeBytes, 1_000, "导出文件体积必须合理大于 1KB")

            let progressHistory = progressCollector.snapshot()
            XCTAssertFalse(progressHistory.isEmpty, "离线渲染应当回调进度")
            XCTAssertEqual(progressHistory.last ?? 0.0, 1.0, accuracy: 0.01, "完成时进度必须达到 1.0")
            for idx in 1..<progressHistory.count {
                XCTAssertGreaterThanOrEqual(progressHistory[idx], progressHistory[idx - 1], "导出进度必须单调非降")
            }

            // 通过原生 AVAudioFile 校验容器可读性与真实 PCM 非空信号
            let audioFile = try AVAudioFile(forReading: result.fileURL)
            XCTAssertEqual(audioFile.processingFormat.channelCount, 2, "导出音轨必须是立体声双通道")
            XCTAssertGreaterThan(audioFile.length, 48_000, "2 秒音频采样帧数应大于 48,000")

            let probeFrames = min(AVAudioFrameCount(audioFile.length), 16_384)
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: audioFile.processingFormat, frameCapacity: probeFrames))
            try audioFile.read(into: buffer, frameCount: probeFrames)
            if let ch0 = buffer.floatChannelData?[0] {
                let sampleSlice = Array(UnsafeBufferPointer(start: ch0, count: Int(buffer.frameLength)))
                let peak = sampleSlice.map { abs($0) }.max() ?? 0
                XCTAssertGreaterThan(peak, 0.005, "读取解码后的 PCM 样本峰值不得为零")
            } else {
                XCTFail("未能读取导出音频的 Float 声道数据")
            }
        }
    }

    // MARK: - 声学测算辅助函数

    private func measureEQGainDB(
        frequencyHz: Double,
        sampleRate: Double,
        settleFrames: Int,
        measureFrames: Int,
        config: ChannelEQConfig,
        channelBypassed: Bool
    ) -> Double {
        let total = settleFrames + measureFrames
        var left = [Float](repeating: 0, count: total)
        var right = [Float](repeating: 0, count: total)
        for i in 0..<total {
            let s = Float(0.25 * sin(2.0 * Double.pi * frequencyHz * Double(i) / sampleRate))
            left[i] = s
            right[i] = s
        }
        let dryRMS = rms(Array(left[settleOffset(settleFrames)..<total]))

        var processor = ParametricEQProcessor()
        left.withUnsafeMutableBufferPointer { lPtr in
            right.withUnsafeMutableBufferPointer { rPtr in
                processor.process(
                    left: lPtr.baseAddress!,
                    right: rPtr.baseAddress!,
                    frameCount: total,
                    sampleRate: sampleRate,
                    config: config,
                    channelBypassed: channelBypassed
                )
            }
        }
        let wetRMS = rms(Array(left[settleOffset(settleFrames)..<total]))
        return 20.0 * log10(max(1e-7, wetRMS) / max(1e-7, dryRMS))
    }

    private func settleOffset(_ n: Int) -> Int { n }

    private func runReverbImpulse(
        totalFrames: Int,
        sampleRate: Double,
        config: ReverbBusConfig
    ) -> ([Float], [Float]) {
        let reverb = SchroederReverbProcessor()
        var sendL = [Float](repeating: 0, count: totalFrames)
        var sendR = [Float](repeating: 0, count: totalFrames)
        // 喂入 256 采样宽带脉冲群激发混响网全部模态频率
        for i in 0..<256 {
            let env = Float(sin(Double.pi * Double(i) / 256.0))
            let tone = Float(sin(2.0 * Double.pi * 880.0 * Double(i) / sampleRate)
                + 0.7 * sin(2.0 * Double.pi * 3_500.0 * Double(i) / sampleRate)
                + 0.5 * sin(2.0 * Double.pi * 6_800.0 * Double(i) / sampleRate))
            sendL[i] = env * tone * 0.45
            sendR[i] = env * tone * 0.40
        }

        var outL = [Float](repeating: 0, count: totalFrames)
        var outR = [Float](repeating: 0, count: totalFrames)
        let blockSize = 512
        var offset = 0
        while offset < totalFrames {
            let count = min(blockSize, totalFrames - offset)
            sendL.withUnsafeBufferPointer { sLPtr in
                sendR.withUnsafeBufferPointer { sRPtr in
                    outL.withUnsafeMutableBufferPointer { oLPtr in
                        outR.withUnsafeMutableBufferPointer { oRPtr in
                            reverb.process(
                                sendLeft: sLPtr.baseAddress! + offset,
                                sendRight: sRPtr.baseAddress! + offset,
                                outLeft: oLPtr.baseAddress! + offset,
                                outRight: oRPtr.baseAddress! + offset,
                                frameCount: count,
                                sampleRate: sampleRate,
                                config: config
                            )
                        }
                    }
                }
            }
            offset += count
        }
        return (outL, outR)
    }

    private func rms(_ samples: [Float]) -> Double {
        guard !samples.isEmpty else { return 0.0 }
        var sumSq = 0.0
        for s in samples {
            sumSq += Double(s) * Double(s)
        }
        return sqrt(sumSq / Double(samples.count))
    }

    private func highFrequencyEnergyRatio(_ samples: [Float]) -> Double {
        guard samples.count > 2 else { return 0.0 }
        var diffSq = 0.0
        var totalSq = 1e-12
        for i in 1..<samples.count {
            let d = Double(samples[i] - samples[i - 1])
            diffSq += d * d
            totalSq += Double(samples[i]) * Double(samples[i])
        }
        return diffSq / totalSq
    }

    private func pearsonCorrelation(_ a: [Float], _ b: [Float]) -> Double {
        let n = min(a.count, b.count)
        guard n > 0 else { return 1.0 }
        var sumAB = 0.0
        var sumAA = 0.0
        var sumBB = 0.0
        for i in 0..<n {
            let x = Double(a[i])
            let y = Double(b[i])
            sumAB += x * y
            sumAA += x * x
            sumBB += y * y
        }
        let denom = sqrt(sumAA * sumBB)
        return denom > 1e-12 ? (sumAB / denom) : 0.0
    }

    private func bestLagSamples(lead: [Float], follow: [Float], maxLag: Int) -> Int {
        let count = min(lead.count, follow.count) - maxLag
        guard count > maxLag else { return 0 }
        var bestLag = 0
        var bestScore = -Double.infinity
        for lag in 0...maxLag {
            var score = 0.0
            for i in 0..<count {
                score += Double(lead[i]) * Double(follow[i + lag])
            }
            if score > bestScore {
                bestScore = score
                bestLag = lag
            }
        }
        return bestLag
    }
}

/// 【职责说明】：并发安全的导出进度采样收集器，供单元测试收集异步回调时序。
/// 【设计模式】：轻量锁保护收集器（Locked Recorder）。
/// 【设计原则】：遵循 Swift 6 `Sendable` 并发安全规范。
private final class ProgressCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Double] = []

    func record(_ value: Double) {
        lock.lock()
        values.append(value)
        lock.unlock()
    }

    func snapshot() -> [Double] {
        lock.lock()
        let copy = values
        lock.unlock()
        return copy
    }
}
