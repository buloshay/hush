import Foundation
import Observation

/// 【职责说明】：节拍器与读谱节奏训练核心视图模型，统筹独立/声景叠加播控、Tap Tempo、变速爬坡日程、麦克风起音/按键评分及统计档案持久化。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 状态与策略协调者（Coordinator）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与迪米特法则(LoD)。
@MainActor
@Observable
public final class MetronomeViewModel {
    private let audioEngine: AudioEngineControlling
    private let sessionRepository: FocusSessionRepository
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let eventPublisher: DomainEventPublishing?
    private let onsetDetector: RhythmOnsetDetecting
    private let studioSoundscapeProvider: () -> (id: UUID?, name: String)

    // MARK: - 节拍器核心运行状态

    /// 是否正在播放节拍脉冲
    public private(set) var isRunning: Bool = false
    /// 基准速度 BPM（30.0 ~ 308.0）
    public var bpm: Double = 100.0
    /// 若开启变速爬坡日程，当前实时生效的 BPM
    public private(set) var currentEffectiveBPM: Double = 100.0
    /// 拍号配置（2/4、3/4、4/4、5/4、6/8、7/8 等）
    public private(set) var timeSignature: TimeSignature = .fourFour
    /// 拍内细分等级（四分 / 八分 / 三连音 / 十六分）
    public private(set) var subdivision: BeatSubdivision = .quarter
    /// 每拍重音等级配置数组
    public private(set) var beatAccents: [BeatAccentLevel] = TimeSignature.fourFour.defaultAccents
    /// 细分声音量比例（0.0 ~ 1.0）
    public var subdivisionVolume: Double = 0.55
    /// 当前合成策略音色
    public private(set) var timbre: MetronomeTimbre = .mechanicalTick
    /// 节拍器独立总线音量（0.0 ~ 1.0）
    public var metronomeVolume: Double = 0.80
    /// 是否启用逐拍触觉脉冲反馈
    public var hapticsEnabled: Bool = true
    /// 声景联动闪避开关（当存在声景底噪时每拍自动轻微压低背景音量）
    public var soundscapeDuckingEnabled: Bool = true
    /// 声景闪避压低深度（0.0 ~ 0.75）
    public var soundscapeDuckingDepth: Double = 0.35

    /// 变速渐进日程配置
    public var rampSchedule: TempoRampSchedule = .disabled
    /// 变速渐进总完成进度（0.0 ~ 1.0）
    public private(set) var rampProgress: Double = 0.0
    /// 变速渐进是否已抵达目标速度
    public private(set) var isRampCompleted: Bool = false

    // MARK: - 实时小节与拍点视觉光标

    public private(set) var currentBarIndex: Int = 0
    public private(set) var currentBeatIndex: Int = 0
    public private(set) var currentSubdivisionIndex: Int = 0
    /// 每次主拍或细分触发递增的视觉脉冲标识
    public private(set) var beatPulseToken: UInt64 = 0
    /// 最近一次触发的重音强度等级（用于 UI 高亮色区）
    public private(set) var lastPulseAccent: BeatAccentLevel = .accent

    // MARK: - Tap Tempo 手动测速状态

    private var tapCalculator = TapTempoCalculator()
    public private(set) var tapTempoCount: Int = 0
    public private(set) var tapConfidence: Double = 0.0

    // MARK: - 读谱节奏训练与跟练评分状态

    /// 是否展开读谱训练模式（否则展示标准节拍器+声景联动视图）
    public var isTrainingMode: Bool = false
    /// 是否正在运行一轮读谱跟练评分计时
    public private(set) var isTrainingActive: Bool = false
    /// 当前选中的读谱训练课程
    public private(set) var selectedLesson: RhythmTrainingLesson = BuiltInRhythmLessonCatalog.allLessons[0]
    /// 当前练习小节内的步进光标
    public private(set) var trainingStepIndexInBar: Int = 0
    /// 已完成的跟练小节序号
    public private(set) var trainingCompletedBars: Int = 0
    /// 当前输入采集方式（按键敲击垫 / 本地麦克风起音）
    public private(set) var inputSourceMode: RhythmInputSourceMode = .tapPad
    /// 麦克风权限实时状态
    public private(set) var micPermissionStatus: MicrophonePermissionStatus
    /// 麦克风实时输入归一化电平（0.0 ~ 1.0）
    public private(set) var micInputLevel: Float = 0.0
    /// 麦克风起音检测灵敏度（0.1 ~ 1.0）
    public var micSensitivity: Double = 0.65

    /// 实时最近一次敲击评判结果与毫秒偏差
    public private(set) var liveLastJudgment: RhythmHitJudgment?
    public private(set) var liveLastOffsetMs: Double?
    public private(set) var liveCombo: Int = 0
    /// 当前课程进行中已判定的步进徽章映射
    public private(set) var liveStepJudgments: [Int: RhythmHitJudgment] = [:]
    /// 课程结束后的完整结算成绩单
    public private(set) var completedScoreSummary: RhythmSessionScoreSummary?
    /// 轻提示文案
    public private(set) var toastMessage: String?

    private var telemetryTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var lastTelemetrySequence: UInt64 = 0
    private var lastAppliedRampBar: Int = -1
    private var trainingStartedAt: Date = Date()
    private var expectedHitTimestamps: [TimeInterval] = []
    private var expectedHitStepIndices: [Int] = []
    private var actualTapTimestamps: [TimeInterval] = []
    private var trainingGlobalStepCounter: Int = 0
    private var hasHandledTrainingFinish: Bool = false

    /// 【业务意图】：构建节拍器与节奏训练工作室视图模型。
    /// 【边界条件】：麦克风检测器通过协议注入，测试可替换为零硬件模拟替身；未开始播控前绝不主动触碰系统音频图或权限弹窗。
    /// 【副作用】：初始化读取当前麦克风权限状态（仅只读查询）。
    public init(
        audioEngine: AudioEngineControlling,
        sessionRepository: FocusSessionRepository,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        eventPublisher: DomainEventPublishing? = nil,
        onsetDetector: RhythmOnsetDetecting = AVAudioEngineMicrophoneOnsetDetector(),
        studioSoundscapeProvider: @escaping () -> (id: UUID?, name: String) = { (nil, "自由练习") }
    ) {
        self.audioEngine = audioEngine
        self.sessionRepository = sessionRepository
        self.sensoryFeedback = sensoryFeedback
        self.eventPublisher = eventPublisher
        self.onsetDetector = onsetDetector
        self.studioSoundscapeProvider = studioSoundscapeProvider
        self.micPermissionStatus = onsetDetector.currentPermissionStatus()
    }

    // MARK: - 播控与配置下发

    /// 【业务意图】：一键切换节拍器启动/暂停（支持键盘空格快捷键直接触发）。
    /// 【边界条件】：若正在进行读谱跟练，同步启停训练循环并关闭麦克风占用。
    /// 【副作用】：调度底层节拍器音频总线并同步触觉与视觉遥测流。
    public func togglePlayback() async {
        if isRunning {
            await stop()
        } else {
            await start()
        }
    }

    /// 【业务意图】：启动独立节拍器音频总线并开启实时拍点视觉同步。
    /// 【边界条件】：若启用变速爬坡且当前从头起拍，则以日程 `startBPM` 校准速度；不影响同时播放的背景声景。
    /// 【副作用】：激活引擎节拍总线并开启高频轻量 UI 遥测任务。
    public func start() async {
        if rampSchedule.mode != .off {
            currentEffectiveBPM = rampSchedule.startBPM
            bpm = rampSchedule.startBPM
        } else {
            currentEffectiveBPM = bpm
        }
        currentBarIndex = 0
        currentBeatIndex = 0
        currentSubdivisionIndex = 0
        lastAppliedRampBar = -1
        rampProgress = 0
        isRampCompleted = false
        lastTelemetrySequence = audioEngine.latestMetronomeTelemetry().sequenceNumber

        await pushKernelConfig(isRunning: true, targetBPM: currentEffectiveBPM)
        do {
            try await audioEngine.startMetronome()
            isRunning = true
            startTelemetryPollingLoop()
        } catch {
            isRunning = false
            showToast(zh: "音频引擎暂时不可用", en: "Audio engine unavailable")
        }
    }

    /// 【业务意图】：平滑停止节拍器并取消 UI 轮询与麦克风采集。
    /// 【边界条件】：幂等安全；若背景下仍有声景播放中，绝不停止背景声景。
    /// 【副作用】：停止节拍总线、卸载麦克风监听并复位游标。
    public func stop() async {
        telemetryTask?.cancel()
        telemetryTask = nil
        onsetDetector.stopListening()
        micInputLevel = 0.0
        isRunning = false
        isTrainingActive = false
        await audioEngine.stopMetronome()
    }

    /// 【业务意图】：响应应用进入后台或锁屏，强制停用麦克风采集与无效 UI 轮询省电，同时按需维持系统节拍后台节律。
    /// 【边界条件】：若未处于课程评分中且进入后台，关闭麦克风节省能源。
    /// 【副作用】：停止 `onsetDetector` 本地捕获流。
    public func handleSceneEnteredBackground() {
        onsetDetector.stopListening()
        micInputLevel = 0.0
        if inputSourceMode == .microphone && isTrainingActive {
            inputSourceMode = .tapPad
            isTrainingActive = false
        }
    }

    // MARK: - 速度、拍号、细分、音色与声景闪避调节

    /// 【业务意图】：按指定增减步长微调 BPM（供方向键、旋转拨盘及加减按钮复用），立即同步运行中总线。
    /// 【边界条件】：自动钳位 `30.0...308.0`；微调后自动脱离变速覆盖态直接生效。
    /// 【副作用】：更新 `bpm` 并下发至混音内核。
    public func adjustBPM(delta: Double) async {
        let clamped = min(max(bpm + delta, MetronomeKernelConfig.minBPM), MetronomeKernelConfig.maxBPM)
        let rounded = (clamped * 2.0).rounded() / 2.0
        bpm = rounded
        currentEffectiveBPM = rounded
        sensoryFeedback?.trigger(.sliderDetent)
        if isRunning {
            await pushKernelConfig(isRunning: true, targetBPM: rounded)
        }
    }

    /// 【业务意图】：直接设定目标 BPM 值。
    /// 【边界条件】：钳位至 `30...308`。
    /// 【副作用】：同步引擎配置。
    public func setBPM(_ nextBPM: Double) async {
        let clamped = min(max(nextBPM, MetronomeKernelConfig.minBPM), MetronomeKernelConfig.maxBPM)
        bpm = clamped
        currentEffectiveBPM = clamped
        if isRunning {
            await pushKernelConfig(isRunning: true, targetBPM: clamped)
        }
    }

    /// 【业务意图】：记录一次手动 Tap Tempo 点击并在达到 2 拍以上时平滑锁定速度。
    /// 【边界条件】：使用 `Date.timeIntervalSinceReferenceDate` 或单元测试显式注入时间戳。
    /// 【副作用】：更新 BPM、触觉脉冲与置信度反馈。
    public func registerTapTempo(at timestamp: TimeInterval = Date.timeIntervalSinceReferenceDate) async {
        sensoryFeedback?.trigger(.metronomeBeat)
        if let result = tapCalculator.registerTap(at: timestamp) {
            tapTempoCount = result.tapCount
            tapConfidence = result.confidence
            await setBPM(result.bpm)
        } else {
            tapTempoCount = 1
            tapConfidence = 0.25
        }
    }

    /// 【业务意图】：切换拍号预设并自动加载符合该拍号乐理分组规律的默认重音分布。
    /// 【边界条件】：保证 `beatAccents.count == signature.beatsPerBar`。
    /// 【副作用】：立即同步至音频总线。
    public func selectTimeSignature(_ signature: TimeSignature) async {
        timeSignature = signature
        beatAccents = signature.defaultAccents
        currentBeatIndex = 0
        currentSubdivisionIndex = 0
        sensoryFeedback?.trigger(.layerToggle)
        await syncRunningConfigIfActive()
    }

    /// 【业务意图】：点击第 `beatIndex` 拍柱格时循环切换其重音音量等级（普通/次重音/强重音/静音/轻拍）。
    /// 【边界条件】：越界索引安全忽略。
    /// 【副作用】：刷新数组状态与音频总线重音表现。
    public func cycleAccent(at beatIndex: Int) async {
        guard beatIndex >= 0, beatIndex < beatAccents.count else { return }
        beatAccents[beatIndex] = beatAccents[beatIndex].nextLevel()
        sensoryFeedback?.trigger(.sliderDetent)
        await syncRunningConfigIfActive()
    }

    /// 【业务意图】：切换拍内细分节奏型（四分 / 八分 / 三连音 / 十六分）。
    /// 【边界条件】：零分配瞬切，不中断当前主拍脉络。
    /// 【副作用】：同步更新音频总线步进时间。
    public func selectSubdivision(_ next: BeatSubdivision) async {
        subdivision = next
        currentSubdivisionIndex = 0
        sensoryFeedback?.trigger(.layerToggle)
        await syncRunningConfigIfActive()
    }

    /// 【业务意图】：切换节拍器程序化音色（机械滴答 / 木鱼 / 电子脉冲 / 铃铛）。
    /// 【边界条件】：无缝热切换策略实现。
    /// 【副作用】：下发新音色并轻震提示。
    public func selectTimbre(_ next: MetronomeTimbre) async {
        timbre = next
        sensoryFeedback?.trigger(.layerToggle)
        await syncRunningConfigIfActive()
    }

    /// 【业务意图】：更新变速渐进训练模式并对齐当前速率参数。
    /// 【边界条件】：切换 `.off` 时保持当前 BPM；启用渐快/渐慢/金字塔时立即构建日程。
    /// 【副作用】：更新 `rampSchedule` 并在播放态重新校准速度。
    public func configureRampMode(
        _ mode: TempoRampMode,
        startBPM: Double? = nil,
        targetBPM: Double? = nil,
        stepBPM: Double = 5.0,
        barsPerStep: Int = 4
    ) async {
        let sBPM = startBPM ?? bpm
        let tBPM: Double = targetBPM ?? {
            switch mode {
            case .off: return sBPM
            case .accelerando, .pyramid: return min(MetronomeKernelConfig.maxBPM, sBPM + 25.0)
            case .ritardando: return max(MetronomeKernelConfig.minBPM, sBPM - 20.0)
            }
        }()
        rampSchedule = TempoRampSchedule(
            mode: mode,
            startBPM: sBPM,
            targetBPM: tBPM,
            stepBPM: stepBPM,
            barsPerStep: barsPerStep,
            holdPeakBars: 4
        )
        rampProgress = 0
        isRampCompleted = false
        lastAppliedRampBar = -1
        if mode != .off {
            currentEffectiveBPM = rampSchedule.startBPM
            if !isRunning {
                bpm = rampSchedule.startBPM
            }
        }
        await syncRunningConfigIfActive()
    }

    /// 【业务意图】：同步节拍器独立音量、细分音量或声景闪避深度变化。
    /// 【边界条件】：任意值自动由 `MetronomeKernelConfig` 安全钳位。
    /// 【副作用】：下发总线配置。
    public func syncRunningConfigIfActive() async {
        await pushKernelConfig(isRunning: isRunning, targetBPM: currentEffectiveBPM)
    }

    // MARK: - 读谱式节奏训练与麦克风 / 按键评分

    /// 【业务意图】：选择一套读谱练习课程并自动装载对应拍号、细分与推荐 BPM。
    /// 【边界条件】：切换课程会清除上轮评分成绩并关闭未结束的跟练。
    /// 【副作用】：重置训练网格状态并同步内核配置。
    public func selectLesson(_ lesson: RhythmTrainingLesson) async {
        selectedLesson = lesson
        timeSignature = lesson.timeSignature
        beatAccents = lesson.timeSignature.defaultAccents
        subdivision = lesson.subdivision
        bpm = lesson.recommendedBPM
        currentEffectiveBPM = lesson.recommendedBPM
        rampSchedule = .disabled
        resetTrainingProgressState()
        await syncRunningConfigIfActive()
    }

    /// 【业务意图】：切换跟练输入采集方式（按键敲击或麦克风）；若选择麦克风但未授权，自动发起权限请求并按拒绝结果降级。
    /// 【边界条件】：严格保证无权限时不启动录音流且自动切回 `.tapPad` 并给予双语说明。
    /// 【副作用】：更新 `inputSourceMode`、`micPermissionStatus` 与可选的采集启动。
    @discardableResult
    public func switchInputMode(to mode: RhythmInputSourceMode) async -> RhythmInputSourceMode {
        guard mode == .microphone else {
            onsetDetector.stopListening()
            micInputLevel = 0
            inputSourceMode = .tapPad
            return .tapPad
        }

        var status = onsetDetector.currentPermissionStatus()
        if status == .notDetermined {
            status = await onsetDetector.requestPermission()
        }
        micPermissionStatus = status

        guard status == .authorized else {
            onsetDetector.stopListening()
            micInputLevel = 0
            inputSourceMode = .tapPad
            showToast(
                zh: "未开启麦克风权限，已自动为您切换为按键敲击跟练模式",
                en: "Microphone denied — switched gracefully to Tap Pad mode"
            )
            return .tapPad
        }

        inputSourceMode = .microphone
        if isTrainingActive {
            startMicrophoneCaptureWithFallback()
        }
        return .microphone
    }

    /// 【业务意图】：正式开启一轮读谱式节奏跟练并自动倒数进入评分判定状态。
    /// 【边界条件】：自动载入当前所选课程的拍号与细分，清空历史击打，并根据输入模式按需激活麦克风起音流。
    /// 【副作用】：启动节拍器音频总线与采集定时器，并准备结果记录。
    public func startTrainingSession() async {
        isTrainingMode = true
        timeSignature = selectedLesson.timeSignature
        beatAccents = selectedLesson.timeSignature.defaultAccents
        subdivision = selectedLesson.subdivision
        rampSchedule = .disabled
        resetTrainingProgressState()
        isTrainingActive = true
        trainingStartedAt = Date()

        if inputSourceMode == .microphone {
            _ = await switchInputMode(to: .microphone)
            if inputSourceMode == .microphone {
                startMicrophoneCaptureWithFallback()
            }
        }
        await start()
    }

    /// 【业务意图】：主动提前结束当前节奏跟练并在拥有击打数据时给出即时评估。
    /// 【边界条件】：若未产生任何有效节拍样本则直接静默归位。
    /// 【副作用】：停止节拍与麦克风采集并视情况写库。
    public func finishTrainingEarly() async {
        let shouldEvaluate = isTrainingActive && !expectedHitTimestamps.isEmpty
        if shouldEvaluate {
            await finalizeTrainingSession()
        } else {
            await stop()
        }
    }

    /// 【业务意图】：登记一次用户的敲击时间点（按键点击、外接键盘 Return/J 或麦克风声学起音均统一汇聚至此），给出瞬时偏移反馈。
    /// 【边界条件】：仅在 `isTrainingActive == true` 时记录并实时比对最邻近期望拍点；单次偏差以毫秒正负表示抢/拖拍。
    /// 【副作用】：更新实时连击数、单步微章与偏移量仪表。
    public func registerUserRhythmHit(at timestamp: TimeInterval = Date.timeIntervalSinceReferenceDate) {
        guard isTrainingActive else { return }
        actualTapTimestamps.append(timestamp)
        sensoryFeedback?.trigger(.sliderDetent)

        guard let nearestIdx = nearestExpectedHitArrayIndex(to: timestamp) else {
            return
        }
        let targetTime = expectedHitTimestamps[nearestIdx]
        let offsetMs = (timestamp - targetTime) * 1000.0
        let judgment = RhythmScoringEngine.judge(offsetMs: offsetMs)
        let stepInBar = expectedHitStepIndices[nearestIdx]

        liveLastJudgment = judgment
        liveLastOffsetMs = (offsetMs * 10.0).rounded() / 10.0
        liveStepJudgments[stepInBar] = judgment
        if judgment == .miss {
            liveCombo = 0
        } else {
            liveCombo += 1
        }
    }

    /// 【业务意图】：接收底层音频总线推送的单步节拍遥测，推动 UI 脉冲、触觉反馈、变速爬坡以及跟练网格时钟游标。
    /// 【边界条件】：同时供高频轮询任务与确定性单元测试直接喂入模拟节拍遥测进行状态验证。
    /// 【副作用】：更新小节/拍点光标、按小节触发 Ramp 更新、并在达到课程总小节数后触发结算入库。
    public func processTelemetryEvent(_ telemetry: MetronomeBeatTelemetry) async {
        currentBarIndex = telemetry.barIndex
        currentBeatIndex = telemetry.beatIndex
        currentSubdivisionIndex = telemetry.subdivisionIndex
        lastPulseAccent = telemetry.accentLevel
        beatPulseToken &+= 1

        if hapticsEnabled && telemetry.accentLevel != .mute {
            if telemetry.isSubdivisionHit {
                sensoryFeedback?.trigger(.metronomeSubdivision)
            } else if telemetry.accentLevel == .accent {
                sensoryFeedback?.trigger(.metronomeAccent)
            } else {
                sensoryFeedback?.trigger(.metronomeBeat)
            }
        }

        // 变速渐进日程：仅在非跟练且开启爬坡模式下于每小节首步评估目标速并同步内核
        if !isTrainingActive && rampSchedule.mode != .off && telemetry.barIndex != lastAppliedRampBar {
            lastAppliedRampBar = telemetry.barIndex
            let eval = TempoRampEngine.evaluate(barIndex: telemetry.barIndex, schedule: rampSchedule)
            rampProgress = eval.progress
            isRampCompleted = eval.isCompleted
            if abs(eval.bpm - currentEffectiveBPM) >= 0.25 {
                currentEffectiveBPM = eval.bpm
                bpm = eval.bpm
                await pushKernelConfig(isRunning: isRunning, targetBPM: eval.bpm)
            }
        }

        // 读谱训练游标推进与期望击打时间戳采集
        if isTrainingActive && !hasHandledTrainingFinish {
            let stepsPerBar = max(1, selectedLesson.barPattern.count)
            let completedBarCount = trainingGlobalStepCounter / stepsPerBar
            let stepInBar = trainingGlobalStepCounter % stepsPerBar

            if completedBarCount >= selectedLesson.barsCount {
                hasHandledTrainingFinish = true
                trainingCompletedBars = selectedLesson.barsCount
                await finalizeTrainingSession()
                return
            }

            if stepInBar == 0 && completedBarCount > trainingCompletedBars {
                liveStepJudgments.removeAll()
            }
            trainingCompletedBars = completedBarCount
            trainingStepIndexInBar = stepInBar

            if stepInBar < selectedLesson.barPattern.count {
                let gridStep = selectedLesson.barPattern[stepInBar]
                if gridStep.expectsHit {
                    expectedHitTimestamps.append(telemetry.hostTimestampSeconds)
                    expectedHitStepIndices.append(stepInBar)
                }
            }
            trainingGlobalStepCounter += 1
        }
    }

    // MARK: - 内部私有辅助

    private func startTelemetryPollingLoop() {
        telemetryTask?.cancel()
        telemetryTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let latest = self.audioEngine.latestMetronomeTelemetry()
                if latest.sequenceNumber != self.lastTelemetrySequence && latest.sequenceNumber > 0 {
                    self.lastTelemetrySequence = latest.sequenceNumber
                    await self.processTelemetryEvent(latest)
                }
                try? await Task.sleep(for: .milliseconds(8))
            }
        }
    }

    private func startMicrophoneCaptureWithFallback() {
        do {
            try onsetDetector.startListening(
                sensitivity: micSensitivity,
                onOnset: { [weak self] onsetTimestamp in
                    Task { @MainActor in
                        self?.registerUserRhythmHit(at: onsetTimestamp)
                    }
                },
                onLevel: { [weak self] level in
                    Task { @MainActor in
                        self?.micInputLevel = level
                    }
                }
            )
        } catch {
            inputSourceMode = .tapPad
            micInputLevel = 0
            showToast(
                zh: "麦克风采集开启失败，已自动回落按键敲击模式",
                en: "Mic input unavailable — switched to Tap Pad mode"
            )
        }
    }

    private func finalizeTrainingSession() async {
        await stop()
        let summary = RhythmScoringEngine.evaluate(
            expectedTimes: expectedHitTimestamps,
            actualTaps: actualTapTimestamps
        )
        completedScoreSummary = summary

        let elapsedSeconds = max(5, Int(Date().timeIntervalSince(trainingStartedAt).rounded()))
        let plannedSeconds = max(elapsedSeconds, Int((Double(selectedLesson.barsCount * selectedLesson.timeSignature.beatsPerBar) * 60.0 / bpm).rounded()))
        let pairedSoundscape = studioSoundscapeProvider()

        let session = FocusSession(
            mode: .rhythm,
            soundscapeID: pairedSoundscape.id,
            soundscapeName: selectedLesson.titleZh,
            plannedDurationSeconds: plannedSeconds,
            actualDurationSeconds: elapsedSeconds,
            startedAt: trainingStartedAt,
            endedAt: Date(),
            status: .completed,
            rhythmBPM: Int(bpm.rounded()),
            rhythmAccuracyScore: summary.accuracyScore
        )
        try? await sessionRepository.save(session)
        await eventPublisher?.publish(.focusSessionCompleted(session.id))
    }

    private func resetTrainingProgressState() {
        expectedHitTimestamps.removeAll()
        expectedHitStepIndices.removeAll()
        actualTapTimestamps.removeAll()
        liveStepJudgments.removeAll()
        trainingGlobalStepCounter = 0
        trainingStepIndexInBar = 0
        trainingCompletedBars = 0
        liveLastJudgment = nil
        liveLastOffsetMs = nil
        liveCombo = 0
        completedScoreSummary = nil
        hasHandledTrainingFinish = false
    }

    private func nearestExpectedHitArrayIndex(to timestamp: TimeInterval) -> Int? {
        guard !expectedHitTimestamps.isEmpty else { return nil }
        var bestIdx: Int?
        var bestDiff: TimeInterval = 0.22 // 实时跟练高亮最宽容差窗口 220ms
        for (idx, target) in expectedHitTimestamps.enumerated() {
            let diff = abs(timestamp - target)
            if diff <= bestDiff {
                bestDiff = diff
                bestIdx = idx
            }
        }
        return bestIdx
    }

    private func pushKernelConfig(isRunning runningFlag: Bool, targetBPM: Double) async {
        let cfg = MetronomeKernelConfig(
            isRunning: runningFlag,
            bpm: targetBPM,
            timeSignature: timeSignature,
            subdivision: subdivision,
            beatAccents: beatAccents,
            subdivisionVolume: subdivisionVolume,
            timbre: timbre,
            volume: metronomeVolume,
            duckingEnabled: soundscapeDuckingEnabled,
            duckingDepth: soundscapeDuckingDepth
        )
        await audioEngine.applyMetronomeConfig(cfg)
    }

    private func showToast(zh: String, en: String) {
        let isEn = Locale.preferredLanguages.first?.lowercased().hasPrefix("en") == true
        let message = isEn ? en : zh
        toastMessage = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.8))
            if !Task.isCancelled {
                self?.toastMessage = nil
            }
        }
    }
}
