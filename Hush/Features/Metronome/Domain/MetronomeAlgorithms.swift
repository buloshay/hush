import Foundation

// MARK: - Tap Tempo 手动测速算法

/// 【职责说明】：承载每次 Tap Tempo 点击后的实时测速估值、有效样本数与置信度。
/// 【设计模式】：不可变测速输出值对象（Tap Tempo Estimation DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 并发安全原则(`Sendable`)。
public struct TapTempoResult: Equatable, Sendable {
    /// 经过中位数离群值剔除并钳位在 `30...308` 后的目标速度（BPM）
    public let bpm: Double
    /// 参与当前窗口计算的点击次数
    public let tapCount: Int
    /// 基于点击间隔一致性的测速置信度（`0.0...1.0`）
    public let confidence: Double
    /// 本次点击是否因超时重启了新测速窗口
    public let didResetWindow: Bool

    public init(bpm: Double, tapCount: Int, confidence: Double, didResetWindow: Bool) {
        self.bpm = bpm
        self.tapCount = max(1, tapCount)
        self.confidence = min(max(confidence, 0.0), 1.0)
        self.didResetWindow = didResetWindow
    }
}

/// 【职责说明】：具备超时重置与中位数抗干扰离群剔除能力的 Tap Tempo 测速计算器。
/// 【设计模式】：滑动窗口状态估值器（Sliding-Window Estimator）。
/// 【设计原则】：遵循单一职责原则(SRP)与确定性可测试原则（时间戳完全显式注入）。
public struct TapTempoCalculator: Sendable {
    /// 最多保留的最近点击时间戳个数
    public let windowSize: Int
    /// 两次点击超过该秒数后自动清零重算，避免隔久误平均
    public let resetTimeoutSeconds: TimeInterval
    /// 相对中位数允许偏差比例，超过则判为偶发双击/漏击离群值
    public let outlierToleranceRatio: Double

    private var timestamps: [TimeInterval] = []

    /// 【业务意图】：构建自定义窗口参数的手点测速计算器。
    /// 【边界条件】：默认采用 8 拍滑动窗口、2.5 秒超时清零、35% 离群剔除容差。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        windowSize: Int = 8,
        resetTimeoutSeconds: TimeInterval = 2.5,
        outlierToleranceRatio: Double = 0.35
    ) {
        self.windowSize = min(max(windowSize, 3), 16)
        self.resetTimeoutSeconds = max(0.8, resetTimeoutSeconds)
        self.outlierToleranceRatio = min(max(outlierToleranceRatio, 0.1), 0.8)
    }

    /// 【业务意图】：清空当前累积的手点测速历史窗口。
    /// 【边界条件】：可安全多次调用。
    /// 【副作用】：清空时间戳队列。
    public mutating func reset() {
        timestamps.removeAll(keepingCapacity: true)
    }

    /// 【业务意图】：登记一次点击时间戳并尝试计算最新精确 BPM；首次点击返回 `nil`，第 2 次起产出实时估计。
    /// 【边界条件】：若距上次点击超过 `resetTimeoutSeconds` 或出现时间倒流，则自动重置新窗口；输出 BPM 严格钳位 `30.0...308.0`。
    /// 【副作用】：推进内部滑动时间戳缓冲。
    public mutating func registerTap(at timestamp: TimeInterval) -> TapTempoResult? {
        guard timestamp.isFinite else { return nil }

        var didReset = false
        if let last = timestamps.last {
            let delta = timestamp - last
            if delta <= 0.0 || delta > resetTimeoutSeconds {
                timestamps.removeAll(keepingCapacity: true)
                didReset = true
            }
        }

        timestamps.append(timestamp)
        if timestamps.count > windowSize {
            timestamps.removeFirst(timestamps.count - windowSize)
        }

        guard timestamps.count >= 2 else {
            return nil
        }

        var rawIntervals: [TimeInterval] = []
        rawIntervals.reserveCapacity(timestamps.count - 1)
        for i in 1..<timestamps.count {
            let dt = timestamps[i] - timestamps[i - 1]
            if dt > 0.05 && dt < resetTimeoutSeconds {
                rawIntervals.append(dt)
            }
        }
        guard !rawIntervals.isEmpty else { return nil }

        let sorted = rawIntervals.sorted()
        let median = sorted[sorted.count / 2]

        // 剔除相对中位数偏离过大的偶发异常间隔
        let filtered = rawIntervals.filter { interval in
            abs(interval - median) <= median * outlierToleranceRatio
        }
        let validIntervals = filtered.isEmpty ? rawIntervals : filtered

        // 采用近因线性加权平均（近期几拍权重略高于早拍）
        var weightedSum: Double = 0.0
        var totalWeight: Double = 0.0
        for (idx, dt) in validIntervals.enumerated() {
            let weight = Double(idx + 1)
            weightedSum += dt * weight
            totalWeight += weight
        }
        let avgInterval = max(0.05, weightedSum / max(1.0, totalWeight))
        let rawBPM = 60.0 / avgInterval
        let clampedBPM = min(max(rawBPM, MetronomeKernelConfig.minBPM), MetronomeKernelConfig.maxBPM)

        // 根据方差计算一致性置信度
        let mean = validIntervals.reduce(0, +) / Double(validIntervals.count)
        let variance = validIntervals.reduce(0.0) { acc, dt in
            let diff = dt - mean
            return acc + diff * diff
        } / Double(validIntervals.count)
        let cv = sqrt(variance) / max(0.001, mean)
        let sampleFactor = min(1.0, Double(timestamps.count - 1) / 4.0)
        let confidence = max(0.15, min(1.0, (1.0 - cv * 2.5) * sampleFactor))

        return TapTempoResult(
            bpm: (clampedBPM * 10.0).rounded() / 10.0,
            tapCount: timestamps.count,
            confidence: confidence,
            didResetWindow: didReset
        )
    }
}

// MARK: - 变速渐进训练日程引擎

/// 【职责说明】：定义变速渐进练习的演变方向策略。
/// 【设计模式】：策略模式标识枚举（Ramp Curve Mode Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与并发安全(`Sendable`)。
public enum TempoRampMode: String, CaseIterable, Identifiable, Codable, Sendable {
    /// 关闭自动变速（恒定速度）
    case off
    /// 渐快训练（Accelerando）：从起始慢速逐级阶梯爬坡到目标高速
    case accelerando
    /// 渐慢训练（Ritardando）：从较快速度逐步下降训练稳拍控制力
    case ritardando
    /// 金字塔练习（Pyramid）：先逐级加速至峰值保持若干小节，再逐级回落
    case pyramid

    public var id: String { rawValue }

    /// 【业务意图】：返回双语标题文案。
    /// 【边界条件】：覆盖全枚举。
    /// 【副作用】：纯只读。
    public func displayName(isEnglish: Bool) -> String {
        switch self {
        case .off: return isEnglish ? "Steady" : "恒定速度"
        case .accelerando: return isEnglish ? "Accelerando" : "阶梯渐快"
        case .ritardando: return isEnglish ? "Ritardando" : "控制渐慢"
        case .pyramid: return isEnglish ? "Pyramid" : "金字塔往返"
        }
    }

    /// 【业务意图】：返回语义 SF Symbol。
    /// 【边界条件】：全分支覆盖。
    /// 【副作用】：纯只读。
    public var symbolName: String {
        switch self {
        case .off: return "equal.circle"
        case .accelerando: return "arrow.up.right.circle.fill"
        case .ritardando: return "arrow.down.right.circle.fill"
        case .pyramid: return "mountain.2.fill"
        }
    }
}

/// 【职责说明】：描述一套完整阶梯式变速训练计划的参数值对象。
/// 【设计模式】：不可变配置值对象（Schedule Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct TempoRampSchedule: Equatable, Codable, Sendable {
    public let mode: TempoRampMode
    public let startBPM: Double
    public let targetBPM: Double
    public let stepBPM: Double
    public let barsPerStep: Int
    public let holdPeakBars: Int

    /// 默认关闭变速配置
    public static let disabled = TempoRampSchedule(
        mode: .off,
        startBPM: 80.0,
        targetBPM: 120.0,
        stepBPM: 5.0,
        barsPerStep: 4,
        holdPeakBars: 4
    )

    /// 【业务意图】：构建参数受物理安全区保护的变速练习计划。
    /// 【边界条件】：`startBPM` / `targetBPM` 钳位在 `30...308`，`stepBPM` >= `1.0`，`barsPerStep` >= `1`。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        mode: TempoRampMode,
        startBPM: Double,
        targetBPM: Double,
        stepBPM: Double = 5.0,
        barsPerStep: Int = 4,
        holdPeakBars: Int = 4
    ) {
        self.mode = mode
        self.startBPM = min(max(startBPM, MetronomeKernelConfig.minBPM), MetronomeKernelConfig.maxBPM)
        self.targetBPM = min(max(targetBPM, MetronomeKernelConfig.minBPM), MetronomeKernelConfig.maxBPM)
        self.stepBPM = min(max(abs(stepBPM), 1.0), 40.0)
        self.barsPerStep = max(1, barsPerStep)
        self.holdPeakBars = max(0, holdPeakBars)
    }
}

/// 【职责说明】：无状态纯函数式变速日程评估引擎，根据已走过的小节序号精准映射当前速度、总进度与完成状态。
/// 【设计模式】：纯函数领域服务（Stateless Deterministic Schedule Evaluator）。
/// 【设计原则】：遵循单一职责原则(SRP)与确定性原则。
public enum TempoRampEngine: Sendable {
    /// 【业务意图】：评估在给定 `barIndex`（从 0 开始）下节拍器应当执行的速度与日程进度。
    /// 【边界条件】：`mode == .off` 恒定返回 `(schedule.startBPM, 0.0, false)`；达到终点后保持目标速率并标注 `isCompleted = true`。
    /// 【副作用】：纯计算，无副作用。
    public static func evaluate(
        barIndex: Int,
        schedule: TempoRampSchedule
    ) -> (bpm: Double, progress: Double, isCompleted: Bool) {
        let safeBar = max(0, barIndex)
        guard schedule.mode != .off else {
            return (schedule.startBPM, 0.0, false)
        }

        let stepSize = max(1.0, schedule.stepBPM)
        let barsPerStep = max(1, schedule.barsPerStep)

        switch schedule.mode {
        case .off:
            return (schedule.startBPM, 0.0, false)

        case .accelerando:
            let low = min(schedule.startBPM, schedule.targetBPM)
            let high = max(schedule.startBPM, schedule.targetBPM)
            let totalDelta = max(0.0, high - low)
            guard totalDelta > 0.01 else {
                return (high, 1.0, true)
            }
            let totalSteps = Int(ceil(totalDelta / stepSize))
            let currentStep = safeBar / barsPerStep
            if currentStep >= totalSteps {
                return (high, 1.0, true)
            }
            let nextBPM = min(high, low + Double(currentStep) * stepSize)
            let progress = min(1.0, Double(currentStep) / Double(max(1, totalSteps)))
            return (nextBPM, progress, false)

        case .ritardando:
            let high = max(schedule.startBPM, schedule.targetBPM)
            let low = min(schedule.startBPM, schedule.targetBPM)
            let totalDelta = max(0.0, high - low)
            guard totalDelta > 0.01 else {
                return (low, 1.0, true)
            }
            let totalSteps = Int(ceil(totalDelta / stepSize))
            let currentStep = safeBar / barsPerStep
            if currentStep >= totalSteps {
                return (low, 1.0, true)
            }
            let nextBPM = max(low, high - Double(currentStep) * stepSize)
            let progress = min(1.0, Double(currentStep) / Double(max(1, totalSteps)))
            return (nextBPM, progress, false)

        case .pyramid:
            let base = min(schedule.startBPM, schedule.targetBPM)
            let peak = max(schedule.startBPM, schedule.targetBPM)
            let delta = max(0.0, peak - base)
            guard delta > 0.01 else {
                return (base, 1.0, true)
            }
            let climbSteps = Int(ceil(delta / stepSize))
            let climbBars = climbSteps * barsPerStep
            let holdBars = schedule.holdPeakBars
            let descentBars = climbSteps * barsPerStep
            let totalBars = max(1, climbBars + holdBars + descentBars)

            if safeBar < climbBars {
                let step = safeBar / barsPerStep
                let bpm = min(peak, base + Double(step) * stepSize)
                return (bpm, Double(safeBar) / Double(totalBars), false)
            } else if safeBar < climbBars + holdBars {
                return (peak, Double(safeBar) / Double(totalBars), false)
            } else if safeBar < totalBars {
                let downBar = safeBar - (climbBars + holdBars)
                let downStep = (downBar / barsPerStep) + 1
                let bpm = max(base, peak - Double(downStep) * stepSize)
                return (bpm, Double(safeBar) / Double(totalBars), false)
            } else {
                return (base, 1.0, true)
            }
        }
    }
}
