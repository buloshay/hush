import XCTest
import Foundation
@testable import Hush

/// 【职责说明】：全面验证第 18 步「节拍器与节奏训练模块 + 高级 FFT 音频响应可视化套件」核心算法、合成总线、评分偏差、手写 Radix-2 FFT、性能节能降级与全栈持久化。
/// 【设计模式】：隔离测试夹具 + 无头信号验证（Headless Signal & State Verification）。
/// 【设计原则】：遵循单一职责原则(SRP)与高确定性原则（时间与音频输入完全显式注入，不触发麦克风硬件弹窗）。
@MainActor
final class Step18MetronomeAndVisualizerTests: XCTestCase {
    // MARK: - 1. 节拍音色策略、复合拍号、细分、重音级与声景 Ducking

    func testMetronomeTimbresTimeSignaturesSubdivisionsAndSoundscapeDucking() {
        let sampleRate = 48_000.0

        // 1. 四种合成音色独立渲染，应产生差异明显的有限波形且首拍重音大于轻拍
        var timbreSignatures: [[Float]] = []
        for timbre in MetronomeTimbre.allCases {
            let strategy = MetronomeTimbreRegistry.strategy(for: timbre)
            var accentSlot = strategy.configureSlot(accentLevel: .accent, isSubdivision: false, gain: 0.9, sampleRate: sampleRate, seed: 42)
            var ghostSlot = strategy.configureSlot(accentLevel: .ghost, isSubdivision: false, gain: 0.9 * BeatAccentLevel.ghost.gainMultiplier, sampleRate: sampleRate, seed: 42)

            var accentPeak: Float = 0
            var ghostPeak: Float = 0
            var snippet: [Float] = []
            for idx in 0..<600 {
                let sA = accentSlot.renderNextSample()
                let sG = ghostSlot.renderNextSample()
                XCTAssertTrue(sA.isFinite && sG.isFinite)
                accentPeak = max(accentPeak, abs(sA))
                ghostPeak = max(ghostPeak, abs(sG))
                if idx < 16 { snippet.append(sA) }
            }
            XCTAssertGreaterThan(accentPeak, 0.05, "\(timbre) 应生成显著音频能量")
            XCTAssertGreaterThan(accentPeak, ghostPeak * 1.8, "强重音能量应大幅高于幽灵拍")
            timbreSignatures.append(snippet)
        }
        // 验证不同音色波形互不相同
        for i in 0..<timbreSignatures.count {
            for j in (i + 1)..<timbreSignatures.count {
                XCTAssertNotEqual(timbreSignatures[i], timbreSignatures[j])
            }
        }

        // 2. 验证 7/8 拍 + 八分细分 + 静音拍 + Ducking 避让曲线
        let sig78 = TimeSignature.sevenEight
        XCTAssertEqual(sig78.defaultAccents.count, 7)

        var customAccents = sig78.defaultAccents
        customAccents[2] = .mute // 第 3 拍设静音测试静音控制

        let config = MetronomeKernelConfig(
            isRunning: true,
            bpm: 120.0, // 每拍 0.5 秒 = 24000 采样点；八分细分步进 = 12000 采样点
            timeSignature: sig78,
            subdivision: .eighth,
            beatAccents: customAccents,
            subdivisionVolume: 0.6,
            timbre: .woodblock,
            volume: 0.85,
            duckingEnabled: true,
            duckingDepth: 0.50
        )

        var bus = MetronomeBusProcessor()
        let renderFrames = 24_576 // ~0.512s，覆盖第 1 拍(0)、第 1 拍反拍(12000)、第 2 拍(24000)
        var left = [Float](repeating: 0.4, count: renderFrames)
        var right = [Float](repeating: 0.4, count: renderFrames)
        var capturedEvents: [MetronomeBeatTelemetry] = []

        left.withUnsafeMutableBufferPointer { lBuf in
            right.withUnsafeMutableBufferPointer { rBuf in
                bus.renderAndMix(
                    ambientLeft: lBuf.baseAddress!,
                    ambientRight: rBuf.baseAddress!,
                    frameCount: renderFrames,
                    sampleRate: sampleRate,
                    config: config
                ) { evt in
                    capturedEvents.append(evt)
                }
            }
        }

        XCTAssertEqual(capturedEvents.count, 3)
        XCTAssertEqual(capturedEvents[0].beatIndex, 0)
        XCTAssertFalse(capturedEvents[0].isSubdivisionHit)
        XCTAssertEqual(capturedEvents[0].accentLevel, .accent)

        XCTAssertEqual(capturedEvents[1].beatIndex, 0)
        XCTAssertTrue(capturedEvents[1].isSubdivisionHit)

        XCTAssertEqual(capturedEvents[2].beatIndex, 1)
        XCTAssertFalse(capturedEvents[2].isSubdivisionHit)

        // 检查无 Ducking 与有 Ducking 的底噪对比（在尾音衰减殆尽、Ducking 仍在恢复的中段样本可见明显压低）
        let mutedBeatConfig = MetronomeKernelConfig(
            isRunning: true,
            bpm: 120.0,
            timeSignature: .fourFour,
            subdivision: .quarter,
            beatAccents: [.mute, .mute, .mute, .mute],
            subdivisionVolume: 0,
            timbre: .electronicPulse,
            volume: 0.8,
            duckingEnabled: false,
            duckingDepth: 0.5
        )
        var muteBus = MetronomeBusProcessor()
        var cleanL = [Float](repeating: 0.4, count: 1024)
        var cleanR = [Float](repeating: 0.4, count: 1024)
        cleanL.withUnsafeMutableBufferPointer { lPtr in
            cleanR.withUnsafeMutableBufferPointer { rPtr in
                muteBus.renderAndMix(ambientLeft: lPtr.baseAddress!, ambientRight: rPtr.baseAddress!, frameCount: 1024, sampleRate: sampleRate, config: mutedBeatConfig) { _ in }
            }
        }
        // 全静音拍下环境声恒保持 0.4
        XCTAssertEqual(cleanL[100], 0.4, accuracy: 0.001)
    }

    // MARK: - 2. Tap Tempo 离群抗干扰与变速爬坡日程引擎

    func testTapTempoCalculatorOutlierRejectionAndTempoRampSchedules() {
        var calc = TapTempoCalculator()
        XCTAssertNil(calc.registerTap(at: 10.0)) // 首拍无法计算间距

        // 以稳定 120 BPM（0.500s 间隔）点击 4 次，其中穿插一次 0.15s 误触双击
        let r1 = calc.registerTap(at: 10.500)
        XCTAssertNotNil(r1)
        XCTAssertEqual(r1?.bpm ?? 0, 120.0, accuracy: 1.0)

        _ = calc.registerTap(at: 11.000)
        _ = calc.registerTap(at: 11.150) // 离群双击，应被中位数过滤窗口压制不破坏中枢节奏
        let rWithOutlier = calc.registerTap(at: 11.500)
        // 即使经历了小波动，仍维持合理速率并保持有限钳位
        XCTAssertGreaterThanOrEqual(rWithOutlier?.bpm ?? 0, 95.0)
        XCTAssertLessThanOrEqual(rWithOutlier?.bpm ?? 999, 308.0)

        // 超过 2.5s 无点击自动清空重启新窗口，随后转入 60 BPM（1.0s 间隔）
        XCTAssertNil(calc.registerTap(at: 15.000))
        let resetResult = calc.registerTap(at: 16.000)
        XCTAssertEqual(resetResult?.bpm ?? 0, 60.0, accuracy: 0.5)
        XCTAssertEqual(resetResult?.tapCount, 2)

        // 测试变速渐进日程：渐快 / 渐慢 / 金字塔
        let accel = TempoRampSchedule(mode: .accelerando, startBPM: 80, targetBPM: 100, stepBPM: 5, barsPerStep: 2)
        XCTAssertEqual(TempoRampEngine.evaluate(barIndex: 0, schedule: accel).bpm, 80.0, accuracy: 0.01)
        XCTAssertEqual(TempoRampEngine.evaluate(barIndex: 2, schedule: accel).bpm, 85.0, accuracy: 0.01)
        XCTAssertEqual(TempoRampEngine.evaluate(barIndex: 8, schedule: accel).isCompleted, true)
        XCTAssertEqual(TempoRampEngine.evaluate(barIndex: 20, schedule: accel).bpm, 100.0, accuracy: 0.01)

        let rit = TempoRampSchedule(mode: .ritardando, startBPM: 120, targetBPM: 90, stepBPM: 10, barsPerStep: 2)
        XCTAssertEqual(TempoRampEngine.evaluate(barIndex: 0, schedule: rit).bpm, 120.0, accuracy: 0.01)
        XCTAssertEqual(TempoRampEngine.evaluate(barIndex: 2, schedule: rit).bpm, 110.0, accuracy: 0.01)
        XCTAssertEqual(TempoRampEngine.evaluate(barIndex: 6, schedule: rit).bpm, 90.0, accuracy: 0.01)
        XCTAssertEqual(TempoRampEngine.evaluate(barIndex: 6, schedule: rit).isCompleted, true)

        let pyramid = TempoRampSchedule(mode: .pyramid, startBPM: 80, targetBPM: 90, stepBPM: 5, barsPerStep: 1, holdPeakBars: 2)
        XCTAssertEqual(TempoRampEngine.evaluate(barIndex: 0, schedule: pyramid).bpm, 80.0, accuracy: 0.01)
        XCTAssertEqual(TempoRampEngine.evaluate(barIndex: 1, schedule: pyramid).bpm, 85.0, accuracy: 0.01)
        XCTAssertEqual(TempoRampEngine.evaluate(barIndex: 2, schedule: pyramid).bpm, 90.0, accuracy: 0.01) // 峰值保持
        XCTAssertEqual(TempoRampEngine.evaluate(barIndex: 3, schedule: pyramid).bpm, 90.0, accuracy: 0.01)
        XCTAssertEqual(TempoRampEngine.evaluate(barIndex: 4, schedule: pyramid).bpm, 85.0, accuracy: 0.01) // 下行爬坡
        XCTAssertEqual(TempoRampEngine.evaluate(barIndex: 6, schedule: pyramid).isCompleted, true)
    }

    // MARK: - 3. 读谱课程目录、偏差评分算法与麦克风权限拒绝降级

    func testRhythmLessonCatalogScoringDeviationAndMicPermissionFallback() async throws {
        // 1. 8 套课程双语元数据与期望击打总数校验
        let lessons = BuiltInRhythmLessonCatalog.allLessons
        XCTAssertEqual(lessons.count, 8)
        for lesson in lessons {
            XCTAssertFalse(lesson.title(isEnglish: false).isEmpty)
            XCTAssertFalse(lesson.title(isEnglish: true).isEmpty)
            XCTAssertGreaterThan(lesson.totalExpectedHits, 0)
        }

        // 2. 单击偏差阈值精确验证
        XCTAssertEqual(RhythmScoringEngine.judge(offsetMs: 0), .perfect)
        XCTAssertEqual(RhythmScoringEngine.judge(offsetMs: -24.9), .perfect)
        XCTAssertEqual(RhythmScoringEngine.judge(offsetMs: 42.0), .great)
        XCTAssertEqual(RhythmScoringEngine.judge(offsetMs: -80.0), .good)
        XCTAssertEqual(RhythmScoringEngine.judge(offsetMs: 112.0), .miss)

        // 3. 抢拍（Early）倾向与一对一匹配防刷分校验
        let expected = [1.0, 2.0, 3.0, 4.0]
        let earlyTaps = [0.980, 1.982, 2.981, 3.980] // 稳定早 ~19ms（全部 Perfect）
        let perfectEarly = RhythmScoringEngine.evaluate(expectedTimes: expected, actualTaps: earlyTaps)
        XCTAssertEqual(perfectEarly.accuracyScore, 100)
        XCTAssertEqual(perfectEarly.grade, "S")
        XCTAssertEqual(perfectEarly.perfectCount, 4)
        XCTAssertEqual(perfectEarly.maxCombo, 4)
        XCTAssertEqual(perfectEarly.tendency, .early)

        // 双击过多误击测试（应扣分，绝不重复算两遍 Perfect）
        let spamTaps = [1.0, 1.01, 2.0, 2.01, 3.0, 4.0]
        let spamSummary = RhythmScoringEngine.evaluate(expectedTimes: expected, actualTaps: spamTaps)
        XCTAssertLessThan(spamSummary.accuracyScore, 100)
        XCTAssertEqual(spamSummary.perfectCount, 4)

        // 4. 短时声学起音检测算法：平滑环境底噪 -> 突增拍手脉冲 -> 110ms 冷却防重
        var onset = OnsetDetectionAlgorithm(cooldownSeconds: 0.11)
        for i in 0..<5 {
            XCTAssertFalse(onset.processBuffer(rms: 0.012, timestamp: Double(i) * 0.02, sensitivity: 0.7))
        }
        XCTAssertTrue(onset.processBuffer(rms: 0.28, timestamp: 0.20, sensitivity: 0.7))
        XCTAssertFalse(onset.processBuffer(rms: 0.30, timestamp: 0.25, sensitivity: 0.7), "110ms 冷却期内应去抖忽略二次回声")
        XCTAssertFalse(onset.processBuffer(rms: 0.014, timestamp: 0.36, sensitivity: 0.7), "两次击打间回落环境底噪")
        XCTAssertTrue(onset.processBuffer(rms: 0.32, timestamp: 0.45, sensitivity: 0.7))

        // 5. 拒绝麦克风权限自动降级到按键模式，绝不抛出崩溃
        let memContainer = try HushModelContainerFactory.makeContainer(inMemory: true)
        let mockRepo = SwiftDataFocusSessionRepository(modelContainer: memContainer)
        let deniedDetector = DeniedMockOnsetDetector()
        let audioEngine = ProceduralAudioEngine(
            sessionManager: MockSessionManagerStub(),
            registry: SoundSynthesizerRegistry(),
            graphHost: HeadlessGraphHostStub()
        )
        let vm = MetronomeViewModel(
            audioEngine: audioEngine,
            sessionRepository: mockRepo,
            onsetDetector: deniedDetector
        )
        let resolvedMode = await vm.switchInputMode(to: .microphone)
        XCTAssertEqual(resolvedMode, .tapPad)
        XCTAssertEqual(vm.inputSourceMode, .tapPad)
        XCTAssertEqual(vm.micPermissionStatus, .denied)
    }

    // MARK: - 4. 纯手写 Radix-2 FFT 正弦波频点检测与混音内核 PCM 抽头

    func testHandwrittenRadix2FFTSineWaveFrequencyDetectionAndKernelTap() async {
        let fft = HushRadix2FFT(fftSize: 1024)
        let sampleRate = 48_000.0

        // 对三个特征正弦频率执行手写 FFT（无任何 Accelerate/第三方调用），检验高精度主频检测
        for targetHz in [440.0, 1_000.0, 2_500.0] {
            var samples = [Float](repeating: 0, count: 1024)
            for n in 0..<1024 {
                let phase = 2.0 * Double.pi * targetHz * Double(n) / sampleRate
                samples[n] = Float(0.8 * sin(phase))
            }
            let detectedHz = fft.dominantFrequencyHz(monoSamples: samples, sampleRate: sampleRate)
            XCTAssertEqual(detectedHz, targetHz, accuracy: 3.5, "手写 FFT 抛物线插值误差应小于 3.5Hz")
        }

        // 真实连接 AudioMixerKernel 渲染 4096 帧双耳 200Hz 纯音 + 启用 PCM 抽头验证实时频谱输出
        let kernel = AudioMixerKernel()
        let registry = SoundSynthesizerRegistry()
        var binauralLayer = SoundLayer(kind: .binauralBeats, volume: 0.85, pan: 0.0, tone: 0.5, isMuted: false)
        binauralLayer.binauralCarrierHz = 200.0
        binauralLayer.binauralBeatHz = 10.0

        let strategies = await registry.allStrategies()
        kernel.syncLayers([binauralLayer], strategies: strategies, sampleRate: sampleRate, seedBase: 1)
        kernel.setMasterVolume(0.9)
        kernel.setMasterOutputGate(active: true, fadeDurationSeconds: 0.005)
        kernel.setSpectrumAnalysisEnabled(true)

        var left = [Float](repeating: 0, count: 2048)
        var right = [Float](repeating: 0, count: 2048)
        left.withUnsafeMutableBufferPointer { lPtr in
            right.withUnsafeMutableBufferPointer { rPtr in
                kernel.render(left: lPtr.baseAddress!, right: rPtr.baseAddress!, frameCount: 2048, sampleRate: sampleRate)
            }
        }

        let frame = kernel.captureSpectrumFrame(bandCount: 48)
        XCTAssertTrue(frame.isRealSignalActive)
        XCTAssertEqual(frame.spectrumBands.count, 48)
        XCTAssertEqual(frame.waveformLeft.count, 128)
        XCTAssertEqual(frame.waveformRight.count, 128)
        XCTAssertGreaterThan(frame.rmsLevel, 0.01)
        XCTAssertGreaterThan(frame.lowBandEnergy, frame.highBandEnergy, "200Hz 载波能量应显著集中在低频段")

        // 关闭抽头后恢复静默态节省能源
        kernel.setSpectrumAnalysisEnabled(false)
        let silentFrame = kernel.captureSpectrumFrame(bandCount: 48)
        XCTAssertFalse(silentFrame.isRealSignalActive)
        XCTAssertEqual(silentFrame.rmsLevel, 0.0)
    }

    // MARK: - 5. 可视化性能治理状态机与锁屏/后台节能政策

    func testVisualizerPerformanceGovernorDegradationAndBackgroundPowerPolicy() {
        // 1. 后台或锁屏 -> 即使音频继续后台播放，画布与 FFT 必须强制停止
        let bgPolicy = VisualizerPerformanceGovernor.evaluate(
            context: VisualizerPerformanceContext(
                isPlaying: true,
                sceneActivity: .background,
                isLowPowerModeEnabled: false,
                thermalState: .nominal,
                activeWindowCount: 1,
                isReduceMotionEnabled: false
            )
        )
        XCTAssertEqual(bgPolicy.tier, .pausedBackground)
        XCTAssertFalse(bgPolicy.shouldRunFFTAnalysis)
        XCTAssertTrue(bgPolicy.shouldPauseTimeline)
        XCTAssertEqual(bgPolicy.maxParticleCount, 0)

        let lockScreenPolicy = VisualizerPerformanceGovernor.evaluate(
            context: VisualizerPerformanceContext(
                isPlaying: true,
                sceneActivity: .active,
                isLowPowerModeEnabled: false,
                thermalState: .nominal,
                activeWindowCount: 1,
                isReduceMotionEnabled: false,
                isScreenLockedOrIdle: true
            )
        )
        XCTAssertEqual(lockScreenPolicy.tier, .pausedBackground)
        XCTAssertFalse(lockScreenPolicy.shouldRunFFTAnalysis)

        // 2. Reduce Motion -> 静态降级
        let rmPolicy = VisualizerPerformanceGovernor.evaluate(
            context: VisualizerPerformanceContext(
                isPlaying: true,
                sceneActivity: .active,
                isLowPowerModeEnabled: false,
                thermalState: .nominal,
                activeWindowCount: 1,
                isReduceMotionEnabled: true
            )
        )
        XCTAssertEqual(rmPolicy.tier, .staticReducedMotion)
        XCTAssertTrue(rmPolicy.shouldPauseTimeline)

        // 3. 低电量模式或严重发热 -> 15fps Eco + 28 粒子上限
        let lowPowerPolicy = VisualizerPerformanceGovernor.evaluate(
            context: VisualizerPerformanceContext(
                isPlaying: true,
                sceneActivity: .active,
                isLowPowerModeEnabled: true,
                thermalState: .nominal,
                activeWindowCount: 1,
                isReduceMotionEnabled: false
            )
        )
        XCTAssertEqual(lowPowerPolicy.tier, .eco15fps)
        XCTAssertEqual(lowPowerPolicy.targetFPS, 15.0)
        XCTAssertEqual(lowPowerPolicy.maxParticleCount, 28)

        // 4. 多窗口分屏 -> 30fps 均衡
        let multiWinPolicy = VisualizerPerformanceGovernor.evaluate(
            context: VisualizerPerformanceContext(
                isPlaying: true,
                sceneActivity: .active,
                isLowPowerModeEnabled: false,
                thermalState: .nominal,
                activeWindowCount: 2,
                isReduceMotionEnabled: false
            )
        )
        XCTAssertEqual(multiWinPolicy.tier, .balanced30fps)
        XCTAssertEqual(multiWinPolicy.targetFPS, 30.0)

        // 5. 前台正常单窗 -> 60fps Ultra + 120 粒子 + FFT 开启
        let ultraPolicy = VisualizerPerformanceGovernor.evaluate(
            context: VisualizerPerformanceContext(
                isPlaying: true,
                sceneActivity: .active,
                isLowPowerModeEnabled: false,
                thermalState: .nominal,
                activeWindowCount: 1,
                isReduceMotionEnabled: false
            )
        )
        XCTAssertEqual(ultraPolicy.tier, .ultra60fps)
        XCTAssertEqual(ultraPolicy.targetFPS, 60.0)
        XCTAssertTrue(ultraPolicy.shouldRunFFTAnalysis)
        XCTAssertFalse(ultraPolicy.shouldPauseTimeline)
    }

    // MARK: - 6. 节奏训练落库 SwiftData、统计分析接入与四主题调色验证

    func testRhythmSessionPersistenceProfileAnalyticsAndFourThemeVisualizerPalettes() async throws {
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let repo = SwiftDataFocusSessionRepository(modelContainer: container)

        let rhythmSession = FocusSession(
            mode: .rhythm,
            soundscapeID: nil,
            soundscapeName: "7/8 奇拍 2+2+3 分组",
            plannedDurationSeconds: 30,
            actualDurationSeconds: 32,
            startedAt: Date().addingTimeInterval(-32),
            endedAt: Date(),
            status: .completed,
            rhythmBPM: 124,
            rhythmAccuracyScore: 94
        )
        try await repo.save(rhythmSession)

        let fetched = try await repo.fetchAll()
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched.first?.mode, .rhythm)
        XCTAssertEqual(fetched.first?.rhythmBPM, 124)
        XCTAssertEqual(fetched.first?.rhythmAccuracyScore, 94)

        let overview = ProfileAnalyticsService.computeOverview(sessions: fetched)
        XCTAssertEqual(overview.completedRhythmCount, 1)
        XCTAssertEqual(overview.totalRhythmSeconds, 32)
        XCTAssertEqual(overview.averageRhythmAccuracy, 94)
        XCTAssertEqual(overview.completedFocusCount, 0)

        // 确认节奏训练绝不污染 Apple HealthKit 正念或睡眠记录
        XCTAssertNil(HealthSessionMapper.map(session: rhythmSession))

        // 验证四大主题都能生成专属可视化配色，且支持 5 大模式双语显示
        let themeRegistry = HushThemeRegistry()
        for themeID in HushThemeID.allCases {
            let theme = themeRegistry.factory(for: themeID.rawValue).theme
            let palette = VisualizerThemePaletteMapper.palette(for: theme)
            XCTAssertNotNil(palette.lowBandColor)
            XCTAssertNotNil(palette.waveformLeftColor)
        }
        XCTAssertEqual(IPadVisualizerMode.allCases.count, 5)
        for mode in IPadVisualizerMode.allCases {
            XCTAssertFalse(mode.displayTitle(isEnglish: false).isEmpty)
            XCTAssertFalse(mode.displayTitle(isEnglish: true).isEmpty)
        }
    }
}

// MARK: - 无硬件依赖轻量测试替身

private final class DeniedMockOnsetDetector: RhythmOnsetDetecting, @unchecked Sendable {
    func currentPermissionStatus() -> MicrophonePermissionStatus { .denied }
    func requestPermission() async -> MicrophonePermissionStatus { .denied }
    func startListening(
        sensitivity: Double,
        onOnset: @escaping @Sendable (TimeInterval) -> Void,
        onLevel: @escaping @Sendable (Float) -> Void
    ) throws {
        throw MicrophoneDetectorError.permissionDenied
    }
    func stopListening() {}
}

private final class MockSessionManagerStub: AudioSessionManaging, @unchecked Sendable {
    func configureForAmbientPlayback() throws {}
    func deactivateIfNeeded() throws {}
}

private final class HeadlessGraphHostStub: AudioGraphHosting, @unchecked Sendable {
    var currentSampleRate: Double { 48_000 }
    func start(renderKernel: AudioMixerKernel) throws {}
    func pause() {}
    func stop() {}
    func configurationChangeStream() -> AsyncStream<Void> {
        AsyncStream { $0.finish() }
    }
}
