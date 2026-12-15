import Foundation

/// 【职责说明】：定义三种内置呼吸训练方法枚举，并承载各自原创生理节律原理说明与周期节奏步进序列。
/// 【设计模式】：策略描述符枚举（Breathing Technique Strategy Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public enum BreathingTechnique: String, CaseIterable, Codable, Identifiable, Sendable {
    /// 箱式呼吸（4秒吸气 - 4秒屏息 - 4秒呼气 - 4秒屏息）
    case box4444
    /// 4-7-8 深松弛呼吸（4秒吸气 - 7秒屏息 - 8秒呼气）
    case relax478
    /// 相干心率共振呼吸（5秒吸气 - 5秒呼气）
    case coherent55

    public var id: String { rawValue }

    /// 【业务意图】：返回中文呼吸法名称。
    /// 【边界条件】：覆盖全部分支。
    /// 【副作用】：纯只读。
    public var title: String {
        switch self {
        case .box4444:
            return "箱式稳心呼吸"
        case .relax478:
            return "4-7-8 降噪呼吸"
        case .coherent55:
            return "5-5 心率相干呼吸"
        }
    }

    /// 【业务意图】：返回节拍数值徽标文案。
    /// 【边界条件】：覆盖全部分支。
    /// 【副作用】：纯只读。
    public var cadenceBadge: String {
        switch self {
        case .box4444:
            return "4 · 4 · 4 · 4 秒"
        case .relax478:
            return "4 · 7 · 8 秒"
        case .coherent55:
            return "5 · 5 秒"
        }
    }

    /// 【业务意图】：提供一句话核心功效定位。
    /// 【边界条件】：覆盖全部分支。
    /// 【副作用】：纯只读。
    public var subtitle: String {
        switch self {
        case .box4444:
            return "等时四相锚定注意力，迅速抚平临场高压与思绪散乱"
        case .relax478:
            return "延长呼气触发迷走神经制动，为入睡与焦虑平复铺垫"
        case .coherent55:
            return "每分钟六次黄金共振节拍，同步心率变异性与平缓脑波"
        }
    }

    /// 【业务意图】：提供完全原创的生理机理、适用时机及执行提示文案。
    /// 【边界条件】：不含任何第三方复制内容，仅传递安全舒缓的引导建议。
    /// 【副作用】：纯只读。
    public var guidanceDescription: String {
        switch self {
        case .box4444:
            return "想象沿一座温润玄武岩方匣的四条边均匀行进：四秒鼻吸充盈下腹，四秒温和悬停让气流在胸腔静止，再用四秒匀缓呼空，并在空肺处静停四秒。每组 16 秒形成稳固节拍，最适合高压工作切换与深度专注前校零思绪。"
        case .relax478:
            return "先以四秒轻吸空气，再在七秒内保持肩颈松弛地温柔屏息，使二氧化碳与血氧完成充分交换；随后顺畅地用八秒将浊气徐徐吐净。两倍于吸气的呼出弧线会柔和唤醒副交感神经系统，常用于睡前降噪或情绪过载时快速降温。"
        case .coherent55:
            return "舍去屏息停留，在吸气五秒与呼气五秒之间划出一道毫无断点的正弦潮汐。每分钟恰好六个完整周期（0.1 Hz 自主神经谐振频率），能够温和拉齐呼吸窦性心律与肺部通气效率，令身心滑入持久平稳的清醒宁静。"
        }
    }

    /// 【业务意图】：生成单轮完整周期所包含的顺序呼吸相位序列。
    /// 【边界条件】：每个相位时长严格大于 0 秒。
    /// 【副作用】：纯值构造。
    public var phaseSteps: [BreathingPhaseStep] {
        switch self {
        case .box4444:
            return [
                BreathingPhaseStep(kind: .inhale, durationSeconds: 4.0),
                BreathingPhaseStep(kind: .holdAfterInhale, durationSeconds: 4.0),
                BreathingPhaseStep(kind: .exhale, durationSeconds: 4.0),
                BreathingPhaseStep(kind: .holdAfterExhale, durationSeconds: 4.0)
            ]
        case .relax478:
            return [
                BreathingPhaseStep(kind: .inhale, durationSeconds: 4.0),
                BreathingPhaseStep(kind: .holdAfterInhale, durationSeconds: 7.0),
                BreathingPhaseStep(kind: .exhale, durationSeconds: 8.0)
            ]
        case .coherent55:
            return [
                BreathingPhaseStep(kind: .inhale, durationSeconds: 5.0),
                BreathingPhaseStep(kind: .exhale, durationSeconds: 5.0)
            ]
        }
    }

    /// 单轮周期总秒数
    public var cycleDurationSeconds: Double {
        phaseSteps.reduce(0.0) { $0 + $1.durationSeconds }
    }

    /// 推荐默认训练轮数
    public var recommendedCycles: Int {
        switch self {
        case .box4444:
            return 8
        case .relax478:
            return 6
        case .coherent55:
            return 12
        }
    }

    /// 推荐周期详情说明
    public var cycleExplanation: String {
        switch self {
        case .box4444:
            return "单轮 16 秒 · 建议 8 轮（约 2 分 08 秒）即可让呼吸重心自然下沉。"
        case .relax478:
            return "单轮 19 秒 · 建议 4~8 轮，全程鼻吸嘴/鼻轻呼，切勿刻意憋气。"
        case .coherent55:
            return "单轮 10 秒 · 建议 12~18 轮，吸呼衔接如浪潮涨落般连续不停。"
        }
    }
}

/// 【职责说明】：枚举呼吸引导中的四个原子呼吸相位，定义各自视觉伸缩方向、触觉波形及声景联动倍率函数。
/// 【设计模式】：相位策略枚举（Phase Semantics Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum BreathingPhaseKind: String, Codable, Sendable {
    /// 吸气扩张
    case inhale
    /// 满肺屏息
    case holdAfterInhale
    /// 呼气收缩
    case exhale
    /// 空肺静息屏息
    case holdAfterExhale

    /// 【业务意图】：返回大字呼吸提示语。
    /// 【边界条件】：覆盖全部 4 相位。
    /// 【副作用】：纯只读。
    public var cueTitle: String {
        switch self {
        case .inhale:
            return "缓缓吸气"
        case .holdAfterInhale:
            return "温和屏息"
        case .exhale:
            return "匀长呼气"
        case .holdAfterExhale:
            return "静息悬停"
        }
    }

    /// 【业务意图】：提供辅助身体动作暗示语。
    /// 【边界条件】：覆盖全部 4 相位。
    /// 【副作用】：纯只读。
    public var cueSubtitle: String {
        switch self {
        case .inhale:
            return "感受胸肋与腹部如声波般向外舒展"
        case .holdAfterInhale:
            return "肩颈放松下沉，让宁静在胸腔停留"
        case .exhale:
            return "任由余压随气息缓缓流淌消散"
        case .holdAfterExhale:
            return "等待下一次吸气自然涌起"
        }
    }

    /// 【业务意图】：映射到精确的触觉节拍事件。
    /// 【边界条件】：每次相位切入时触发一次。
    /// 【副作用】：纯只读。
    public var tactileEvent: TactileEvent {
        switch self {
        case .inhale:
            return .breathingInhale
        case .holdAfterInhale, .holdAfterExhale:
            return .breathingHold
        case .exhale:
            return .breathingExhale
        }
    }

    /// 【业务意图】：根据当前相位内归一化进度（`0.0...1.0`）计算光晕缩放尺度（`0.42...1.0`）。
    /// 【边界条件】：使用平滑余弦缓动函数消除起止生硬折角。
    /// 【副作用】：纯数学映射。
    public func haloExpansion(phaseProgress: Double) -> Double {
        let p = min(max(phaseProgress.isFinite ? phaseProgress : 0.0, 0.0), 1.0)
        let eased = 0.5 - 0.5 * cos(Double.pi * p)
        switch self {
        case .inhale:
            return 0.42 + eased * 0.58
        case .holdAfterInhale:
            return 1.0
        case .exhale:
            return 1.0 - eased * 0.58
        case .holdAfterExhale:
            return 0.42
        }
    }

    /// 【业务意图】：当用户开启「声景呼吸潮汐联动」时，计算主音量的微幅动态倍率（`0.84...1.12`）。
    /// 【边界条件】：幅度克制在 `-16% ~ +12%`，防止声场忽大忽小造成惊扰；由调用端再叠加基准主音量钳位到 `0...1`。
    /// 【副作用】：纯数学映射。
    public func soundscapeVolumeMultiplier(phaseProgress: Double) -> Double {
        let p = min(max(phaseProgress.isFinite ? phaseProgress : 0.0, 0.0), 1.0)
        let eased = 0.5 - 0.5 * cos(Double.pi * p)
        switch self {
        case .inhale:
            return 0.84 + eased * 0.28
        case .holdAfterInhale:
            return 1.12
        case .exhale:
            return 1.12 - eased * 0.28
        case .holdAfterExhale:
            return 0.84
        }
    }
}

/// 【职责说明】：描述单一步骤的相位种类与持续秒数。
/// 【设计模式】：不可变值对象（Step Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct BreathingPhaseStep: Equatable, Hashable, Sendable {
    public let kind: BreathingPhaseKind
    public let durationSeconds: Double

    public init(kind: BreathingPhaseKind, durationSeconds: Double) {
        self.kind = kind
        self.durationSeconds = max(0.5, durationSeconds)
    }
}

/// 【职责说明】：描述呼吸引擎状态机的当前运行态。
/// 【设计模式】：状态机枚举（State Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum BreathingSessionState: String, Codable, Equatable, Sendable {
    /// 待机未启动
    case idle
    /// 正在引导运行
    case running
    /// 用户主动暂停
    case paused
    /// 顺利完成全部目标轮数
    case completed
}

/// 【职责说明】：记录呼吸状态机单步推进后的变迁事件结果，便于 ViewModel 精准调度触觉脉冲与结束落库。
/// 【设计模式】：事件反馈结果值（Step Transition Result）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct BreathingAdvanceResult: Equatable, Sendable {
    /// 是否刚刚切入了新的相位（为真时 `enteredPhase` 非空，应立即发出触觉节拍）
    public let enteredPhase: BreathingPhaseKind?
    /// 是否在本次推进中刚刚完整结束一轮呼吸
    public let completedCyclesIncrement: Int
    /// 是否在本次推进中完成了全部目标轮数
    public let didCompleteSession: Bool

    public static let none = BreathingAdvanceResult(
        enteredPhase: nil,
        completedCyclesIncrement: 0,
        didCompleteSession: false
    )
}

/// 【职责说明】：纯确定性呼吸引导状态机，支持任意步长推进、跨相位累进、暂停/恢复与完成检测，零定时器与 UI 耦合。
/// 【设计模式】：有限状态机（Finite State Machine）。
/// 【设计原则】：遵循单一职责原则(SRP)与纯计算可测试性原则。
public struct BreathingStateMachine: Equatable, Sendable {
    public private(set) var state: BreathingSessionState = .idle
    public private(set) var technique: BreathingTechnique = .box4444
    public private(set) var targetCycles: Int = 8
    public private(set) var currentCycleIndex: Int = 0
    public private(set) var currentPhaseIndex: Int = 0
    public private(set) var phaseElapsedSeconds: Double = 0.0
    public private(set) var totalElapsedSeconds: Double = 0.0
    public private(set) var completedCycles: Int = 0

    public init() {}

    /// 当前所处相位步骤
    public var currentStep: BreathingPhaseStep {
        let steps = technique.phaseSteps
        let safeIdx = min(max(0, currentPhaseIndex), steps.count - 1)
        return steps[safeIdx]
    }

    /// 当前相位归一化进度（0.0 ~ 1.0）
    public var phaseProgress: Double {
        guard currentStep.durationSeconds > 0 else { return 0.0 }
        return min(max(phaseElapsedSeconds / currentStep.durationSeconds, 0.0), 1.0)
    }

    /// 当前相位剩余秒数（向上取整供等宽倒计时呈现）
    public var phaseRemainingSecondsInt: Int {
        max(1, Int(ceil(max(0.0, currentStep.durationSeconds - phaseElapsedSeconds))))
    }

    /// 整体课程完成比例（0.0 ~ 1.0）
    public var overallProgress: Double {
        let totalPlanned = technique.cycleDurationSeconds * Double(max(1, targetCycles))
        guard totalPlanned > 0 else { return 0.0 }
        return min(max(totalElapsedSeconds / totalPlanned, 0.0), 1.0)
    }

    /// 当前光晕缩放系数（待机时保持静谧 0.56 中位尺度）
    public var haloExpansion: Double {
        switch state {
        case .idle:
            return 0.56
        case .completed:
            return 0.72
        case .running, .paused:
            return currentStep.kind.haloExpansion(phaseProgress: phaseProgress)
        }
    }

    /// 【业务意图】：重置并以指定呼吸法与目标轮数立即启动呼吸状态机。
    /// 【边界条件】：`targetCycles` 钳位在 `1...30`；返回首个入相的触觉引导相位。
    /// 【副作用】：更新状态机为 `.running`。
    @discardableResult
    public mutating func start(technique: BreathingTechnique, targetCycles: Int) -> BreathingPhaseKind {
        self.technique = technique
        self.targetCycles = min(max(1, targetCycles), 30)
        self.currentCycleIndex = 1
        self.currentPhaseIndex = 0
        self.phaseElapsedSeconds = 0.0
        self.totalElapsedSeconds = 0.0
        self.completedCycles = 0
        self.state = .running
        return currentStep.kind
    }

    /// 【业务意图】：暂停当前呼吸节律推送。
    /// 【边界条件】：仅在 `.running` 时转移为 `.paused`。
    /// 【副作用】：更新 `state`。
    public mutating func pause() {
        guard state == .running else { return }
        state = .paused
    }

    /// 【业务意图】：从暂停位平滑恢复继续运行。
    /// 【边界条件】：仅在 `.paused` 时恢复为 `.running`。
    /// 【副作用】：更新 `state`。
    public mutating func resume() {
        guard state == .paused else { return }
        state = .running
    }

    /// 【业务意图】：归零状态机返回待机。
    /// 【边界条件】：任何状态可调用。
    /// 【副作用】：清空进度并切换至 `.idle`。
    public mutating func reset() {
        state = .idle
        currentCycleIndex = 0
        currentPhaseIndex = 0
        phaseElapsedSeconds = 0.0
        totalElapsedSeconds = 0.0
        completedCycles = 0
    }

    /// 【业务意图】：以精确时间步长推进状态机（支持大跨度 delta 自动跨接多个相位），实时检测新相位切换与全课程结束。
    /// 【边界条件】：仅当 `state == .running` 且 `deltaSeconds > 0` 时推进；多相位跨越保留时间余数以零累积误差运行。
    /// 【副作用】：推进计时并可能在收尾时置为 `.completed`。
    @discardableResult
    public mutating func advance(deltaSeconds: Double) -> BreathingAdvanceResult {
        guard state == .running, deltaSeconds.isFinite, deltaSeconds > 0 else {
            return .none
        }

        let steps = technique.phaseSteps
        var remainingDelta = deltaSeconds
        var lastEnteredPhase: BreathingPhaseKind?
        var cycleIncrements = 0
        var finishedNow = false

        while remainingDelta > 0 && state == .running {
            let stepDuration = steps[currentPhaseIndex].durationSeconds
            let timeToStepEnd = max(0.0, stepDuration - phaseElapsedSeconds)

            if remainingDelta + 1e-9 < timeToStepEnd {
                phaseElapsedSeconds += remainingDelta
                totalElapsedSeconds += remainingDelta
                remainingDelta = 0
            } else {
                totalElapsedSeconds += timeToStepEnd
                remainingDelta = max(0.0, remainingDelta - timeToStepEnd)
                phaseElapsedSeconds = 0.0

                let nextPhaseIndex = currentPhaseIndex + 1
                if nextPhaseIndex < steps.count {
                    currentPhaseIndex = nextPhaseIndex
                    lastEnteredPhase = steps[currentPhaseIndex].kind
                } else {
                    completedCycles += 1
                    cycleIncrements += 1
                    if completedCycles >= targetCycles {
                        state = .completed
                        finishedNow = true
                        remainingDelta = 0
                    } else {
                        currentCycleIndex = completedCycles + 1
                        currentPhaseIndex = 0
                        lastEnteredPhase = steps[0].kind
                    }
                }
            }
        }

        return BreathingAdvanceResult(
            enteredPhase: lastEnteredPhase,
            completedCyclesIncrement: cycleIncrements,
            didCompleteSession: finishedNow
        )
    }
}

/// 【职责说明】：总结一次完整呼吸训练的结果摘要。
/// 【设计模式】：不可变值对象（Completion Summary DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct BreathingSessionSummary: Equatable, Sendable {
    public let technique: BreathingTechnique
    public let completedCycles: Int
    public let durationSeconds: Int
    public let syncedWithSoundscape: Bool
    public let completedAt: Date

    public init(
        technique: BreathingTechnique,
        completedCycles: Int,
        durationSeconds: Int,
        syncedWithSoundscape: Bool,
        completedAt: Date = Date()
    ) {
        self.technique = technique
        self.completedCycles = max(0, completedCycles)
        self.durationSeconds = max(0, durationSeconds)
        self.syncedWithSoundscape = syncedWithSoundscape
        self.completedAt = completedAt
    }
}
