import Foundation

/// 【职责说明】：watchOS 端呼吸引导方法枚举，支持离线独立运行的箱式（4-4-4-4）、4-7-8 放松与相干（5-5）三种经典呼吸法。
/// 【设计模式】：策略描述符枚举（Breathing Technique Strategy Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public enum WatchBreathingTechnique: String, CaseIterable, Codable, Identifiable, Sendable {
    /// 箱式稳心呼吸（4 · 4 · 4 · 4）
    case box4444
    /// 4-7-8 深放松呼吸（4 · 7 · 8）
    case relax478
    /// 心率相干呼吸（5 · 5）
    case coherent55

    public var id: String { rawValue }

    /// 单轮各生理相位节奏配置
    public var cycleSteps: [(phase: WatchBreathingPhase, seconds: Double)] {
        switch self {
        case .box4444:
            return [(.inhale, 4), (.holdAfterInhale, 4), (.exhale, 4), (.holdAfterExhale, 4)]
        case .relax478:
            return [(.inhale, 4), (.holdAfterInhale, 7), (.exhale, 8)]
        case .coherent55:
            return [(.inhale, 5), (.exhale, 5)]
        }
    }

    /// 单个呼吸完整轮次总耗时（秒）
    public var cycleDurationSeconds: Double {
        cycleSteps.reduce(0) { $0 + $1.seconds }
    }

    /// 默认建议训练轮数
    public var defaultCycles: Int {
        switch self {
        case .box4444: return 6
        case .relax478: return 4
        case .coherent55: return 6
        }
    }

    /// 中英文标题
    public func localizedTitle(isEnglish: Bool) -> String {
        if isEnglish {
            switch self {
            case .box4444: return "Box 4-4-4-4"
            case .relax478: return "4-7-8 Relax"
            case .coherent55: return "Coherent 5-5"
            }
        } else {
            switch self {
            case .box4444: return "箱式 4-4-4-4"
            case .relax478: return "放松 4-7-8"
            case .coherent55: return "相干 5-5"
            }
        }
    }

    /// 节拍简述标签
    public var cadenceTag: String {
        switch self {
        case .box4444: return "4 · 4 · 4 · 4"
        case .relax478: return "4 · 7 · 8"
        case .coherent55: return "5 · 5"
        }
    }
}

/// 【职责说明】：呼吸循环生理阶段，映射到腕上渐扩圆环进度与精准 Taptic 节拍图案。
/// 【设计模式】：状态值枚举（Breathing Phase Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum WatchBreathingPhase: String, Equatable, Sendable {
    case inhale
    case holdAfterInhale
    case exhale
    case holdAfterExhale

    /// 对应视觉本地化标题键
    public var localizationKey: WatchStringKey {
        switch self {
        case .inhale: return .breathPhaseInhale
        case .holdAfterInhale, .holdAfterExhale: return .breathPhaseHold
        case .exhale: return .breathPhaseExhale
        }
    }

    /// 对应 Taptic Engine 语义脉冲图谱
    public var hapticPattern: WatchHapticPattern {
        switch self {
        case .inhale: return .breathInhale
        case .holdAfterInhale, .holdAfterExhale: return .breathHold
        case .exhale: return .breathExhale
        }
    }
}

/// 【职责说明】：watchOS 呼吸节律推算帧，描述任意时刻的阶段、当期进度、肺腔缩放系数（0.25 ~ 1.0）及已完成状态。
/// 【设计模式】：不可变值对象快照（Breathing Evaluation Frame）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct WatchBreathingEvaluation: Equatable, Sendable {
    public let phase: WatchBreathingPhase
    public let phaseProgress: Double
    public let phaseRemainingSeconds: Int
    public let expansionFactor: Double
    public let currentCycle: Int
    public let totalCycles: Int
    public let isCompleted: Bool

    public init(
        phase: WatchBreathingPhase,
        phaseProgress: Double,
        phaseRemainingSeconds: Int,
        expansionFactor: Double,
        currentCycle: Int,
        totalCycles: Int,
        isCompleted: Bool
    ) {
        self.phase = phase
        self.phaseProgress = phaseProgress
        self.phaseRemainingSeconds = phaseRemainingSeconds
        self.expansionFactor = expansionFactor
        self.currentCycle = currentCycle
        self.totalCycles = totalCycles
        self.isCompleted = isCompleted
    }
}

/// 【职责说明】：纯确定性无状态呼吸引导状态机，支持通过单测验证每一毫秒的相位跳转、正弦缓动扩张与总轮次结束判定。
/// 【设计模式】：无状态纯函数评估引擎（Pure Functional State Machine）。
/// 【设计原则】：遵循单一职责原则(SRP)与纯函数可测试性原则。
public enum WatchBreathingStateMachine {
    /// 【业务意图】：根据选定呼吸法、总轮数与累计经过秒数，确定性求解当前相位、倒计时秒数及渐扩环尺寸因子。
    /// 【边界条件】：经过时间为负归零；超过总计划时长锁定 `.isCompleted = true`。
    /// 【副作用】：纯计算，无任何外部依赖。
    public static func evaluate(
        technique: WatchBreathingTechnique,
        totalCycles: Int,
        elapsedSeconds: TimeInterval
    ) -> WatchBreathingEvaluation {
        let safeCycles = max(1, totalCycles)
        let cycleDuration = technique.cycleDurationSeconds
        let totalPlanned = cycleDuration * Double(safeCycles)
        let clampedElapsed = max(0, elapsedSeconds)

        if clampedElapsed >= totalPlanned {
            let lastPhase = technique.cycleSteps.last?.phase ?? .exhale
            return WatchBreathingEvaluation(
                phase: lastPhase,
                phaseProgress: 1.0,
                phaseRemainingSeconds: 0,
                expansionFactor: 0.30,
                currentCycle: safeCycles,
                totalCycles: safeCycles,
                isCompleted: true
            )
        }

        let cycleIndexZeroBased = Int(clampedElapsed / cycleDuration)
        let currentCycle = min(safeCycles, cycleIndexZeroBased + 1)
        var offsetInCycle = clampedElapsed - Double(cycleIndexZeroBased) * cycleDuration

        for step in technique.cycleSteps {
            if offsetInCycle < step.seconds {
                let progress = min(1.0, max(0.0, offsetInCycle / step.seconds))
                let rem = max(1, Int(ceil(step.seconds - offsetInCycle)))
                let smoothed = 0.5 - 0.5 * cos(Double.pi * progress)
                let expansion: Double = switch step.phase {
                case .inhale:
                    0.30 + 0.70 * smoothed
                case .holdAfterInhale:
                    1.0
                case .exhale:
                    1.0 - 0.70 * smoothed
                case .holdAfterExhale:
                    0.30
                }
                return WatchBreathingEvaluation(
                    phase: step.phase,
                    phaseProgress: progress,
                    phaseRemainingSeconds: rem,
                    expansionFactor: expansion,
                    currentCycle: currentCycle,
                    totalCycles: safeCycles,
                    isCompleted: false
                )
            }
            offsetInCycle -= step.seconds
        }

        return WatchBreathingEvaluation(
            phase: .inhale,
            phaseProgress: 0,
            phaseRemainingSeconds: 4,
            expansionFactor: 0.30,
            currentCycle: currentCycle,
            totalCycles: safeCycles,
            isCompleted: false
        )
    }
}
