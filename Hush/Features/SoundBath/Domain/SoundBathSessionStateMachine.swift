import Foundation

/// 【职责说明】：声浴会话状态机所处的外部运行生命态。
/// 【设计模式】：状态模式枚举（Lifecycle State Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 并发安全原则(`Sendable`)。
public enum SoundBathLifecycleStatus: String, Equatable, Sendable {
    case idle
    case active
    case paused
    case completed
}

/// 【职责说明】：纯值类型、确定性驱动的多阶段声浴会话编排状态机（支持步进、阶段跃迁、调音基准注入与进度计算）。
/// 【设计模式】：状态机模式（Deterministic State Machine Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)与零时钟依赖可测性原则。
public struct SoundBathSessionStateMachine: Equatable, Sendable {
    public let program: SoundBathProgram
    public let tuningReference: SoundBathTuningReference
    public private(set) var status: SoundBathLifecycleStatus = .idle
    public private(set) var currentStageIndex: Int = 0
    public private(set) var elapsedSecondsInStage: Int = 0
    public private(set) var totalElapsedSeconds: Int = 0

    public init(
        program: SoundBathProgram,
        tuningReference: SoundBathTuningReference? = nil
    ) {
        self.program = program
        self.tuningReference = tuningReference ?? program.defaultTuning
    }

    /// 当前正在执行或待启动的阶段配置
    public var currentStage: SoundBathStageSpec? {
        guard currentStageIndex >= 0, currentStageIndex < program.stages.count else { return nil }
        return program.stages[currentStageIndex]
    }

    /// 当前阶段剩余秒数
    public var remainingSecondsInCurrentStage: Int {
        guard let stage = currentStage else { return 0 }
        return max(0, stage.durationSeconds - elapsedSecondsInStage)
    }

    /// 整场声浴的综合完成比例（0.0...1.0）
    public var overallProgress: Double {
        let total = max(1, program.totalDurationSeconds)
        return min(1.0, Double(totalElapsedSeconds) / Double(total))
    }

    /// 整场剩余总秒数
    public var totalRemainingSeconds: Int {
        max(0, program.totalDurationSeconds - totalElapsedSeconds)
    }

    /// 【业务意图】：启动或重新启动声浴会话，从第 0 阶段起点进入 `.active`。
    /// 【边界条件】：处方无阶段时直接进入 `.completed`。
    /// 【副作用】：复位阶段游标与计时器。
    public mutating func start() {
        guard !program.stages.isEmpty else {
            status = .completed
            return
        }
        status = .active
        currentStageIndex = 0
        elapsedSecondsInStage = 0
        totalElapsedSeconds = 0
    }

    /// 暂停正在运行的声浴流程
    public mutating func pause() {
        guard status == .active else { return }
        status = .paused
    }

    /// 从暂停恢复声浴计时
    public mutating func resume() {
        guard status == .paused else { return }
        status = .active
    }

    /// 【业务意图】：推进指定秒数（默认 1 秒），在当前阶段耗尽时无缝跨越下一阶段，全部阶段结束时转入 `.completed`。
    /// 【边界条件】：非 `.active` 状态或 `deltaSeconds <= 0` 安全忽略；返回本步是否触发了跨阶段切换与是否刚刚完结。
    /// 【副作用】：更新已走秒数与阶段下标。
    @discardableResult
    public mutating func tick(deltaSeconds: Int = 1) -> (didAdvanceStage: Bool, didCompleteProgram: Bool) {
        guard status == .active, deltaSeconds > 0, let stage = currentStage else {
            return (false, false)
        }

        elapsedSecondsInStage += deltaSeconds
        totalElapsedSeconds += deltaSeconds

        if elapsedSecondsInStage >= stage.durationSeconds {
            let overflow = elapsedSecondsInStage - stage.durationSeconds
            if currentStageIndex + 1 < program.stages.count {
                currentStageIndex += 1
                elapsedSecondsInStage = min(overflow, currentStage?.durationSeconds ?? 0)
                return (true, false)
            } else {
                elapsedSecondsInStage = stage.durationSeconds
                totalElapsedSeconds = program.totalDurationSeconds
                status = .completed
                return (false, true)
            }
        }
        return (false, false)
    }

    /// 【业务意图】：手动跃迁到下一阶段（如用户想提前从调音入静切入深度声浴）；已在末阶段时直接触发 `.completed`。
    /// 【边界条件】：处于 `.idle` 时自动从第 0 阶段启动。
    /// 【副作用】：立即推进阶段下标并同步累计时长游标。
    @discardableResult
    public mutating func advanceToNextStage() -> Bool {
        if status == .idle {
            start()
            return true
        }
        guard status == .active || status == .paused else { return false }

        if currentStageIndex + 1 < program.stages.count {
            let skipped = max(0, (currentStage?.durationSeconds ?? 0) - elapsedSecondsInStage)
            totalElapsedSeconds += skipped
            currentStageIndex += 1
            elapsedSecondsInStage = 0
            return true
        } else {
            totalElapsedSeconds = program.totalDurationSeconds
            status = .completed
            return false
        }
    }

    /// 【业务意图】：为当前阶段的所有声层注入实时选择的调音基准频率（432 / 440 / 528Hz），确保调音叉与晶体垫音高严格一致。
    /// 【边界条件】：无活跃阶段时返回空数组。
    /// 【副作用】：纯计算映射。
    public func resolvedLayersForCurrentStage() -> [SoundLayer] {
        guard let stage = currentStage else { return [] }
        return stage.layers.enumerated().map { idx, layer in
            var copy = layer
            if layer.kind == .tuningForkSet || layer.kind == .crystalResonancePad || layer.kind == .harmonicSingingBowl {
                var dp = layer.resolvedDesignParams
                dp[slot: 0] = tuningReference.normalizedParam0
                copy.designParams = dp
            }
            copy.sortOrder = idx
            return copy
        }
    }
}
