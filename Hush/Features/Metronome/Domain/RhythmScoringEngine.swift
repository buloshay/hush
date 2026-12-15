import Foundation

/// 【职责说明】：单次节奏击打的实时判定等级。
/// 【设计模式】：判定枚举（Timing Judgment Grade）。
/// 【设计原则】：遵循单一职责原则(SRP)与值语义原则(`Sendable`)。
public enum RhythmHitJudgment: String, CaseIterable, Sendable {
    /// 精准命中（|偏差| <= 25ms，100 分权重）
    case perfect
    /// 优秀命中（|偏差| <= 55ms，80 分权重）
    case great
    /// 合格命中（|偏差| <= 95ms，55 分权重）
    case good
    /// 漏击或严重偏差（> 95ms，0 分）
    case miss

    /// 该命中等级贡献的百分制分值
    public var scoreWeight: Double {
        switch self {
        case .perfect: return 100.0
        case .great: return 80.0
        case .good: return 55.0
        case .miss: return 0.0
        }
    }

    /// 【业务意图】：返回中英双语判定提示。
    /// 【边界条件】：全分支覆盖。
    /// 【副作用】：纯只读。
    public func displayLabel(isEnglish: Bool) -> String {
        switch self {
        case .perfect: return isEnglish ? "PERFECT" : "精准"
        case .great: return isEnglish ? "GREAT" : "优秀"
        case .good: return isEnglish ? "GOOD" : "合格"
        case .miss: return isEnglish ? "MISS" : "失误"
        }
    }
}

/// 【职责说明】：整体节奏偏差倾向诊断（抢拍 / 均衡 / 拖拍）。
/// 【设计模式】：诊断枚举（Timing Tendency Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum RhythmTimingTendency: String, Sendable {
    case early
    case balanced
    case late

    /// 【业务意图】：返回双语诊断文案。
    /// 【边界条件】：全分支覆盖。
    /// 【副作用】：纯只读。
    public func displayTitle(isEnglish: Bool) -> String {
        switch self {
        case .early: return isEnglish ? "Rushing (Early)" : "轻微抢拍（偏早）"
        case .balanced: return isEnglish ? "In the Pocket" : "中心稳拍（均衡）"
        case .late: return isEnglish ? "Dragging (Late)" : "轻微拖拍（偏迟）"
        }
    }
}

/// 【职责说明】：单个目标节拍的跟练配对评估明细。
/// 【设计模式】：不可变评估记录值对象（Evaluation Record Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct RhythmHitEvaluation: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let expectedStepIndex: Int
    public let expectedTimeSeconds: TimeInterval
    public let actualTimeSeconds: TimeInterval?
    /// 相对理想拍点的时间偏差（毫秒）；负值代表抢拍（偏早），正值代表拖拍（偏晚）
    public let offsetMs: Double?
    public let judgment: RhythmHitJudgment

    public init(
        id: UUID = UUID(),
        expectedStepIndex: Int,
        expectedTimeSeconds: TimeInterval,
        actualTimeSeconds: TimeInterval?,
        offsetMs: Double?,
        judgment: RhythmHitJudgment
    ) {
        self.id = id
        self.expectedStepIndex = expectedStepIndex
        self.expectedTimeSeconds = expectedTimeSeconds
        self.actualTimeSeconds = actualTimeSeconds
        self.offsetMs = offsetMs
        self.judgment = judgment
    }
}

/// 【职责说明】：一次节奏跟练课程结束后的完整评分报告（含百分制得分、字母评级、均值/标准差与抢拍/拖拍分布）。
/// 【设计模式】：不可变统计汇总值对象（Session Score Summary Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)与值语义并发安全原则。
public struct RhythmSessionScoreSummary: Equatable, Sendable {
    public let accuracyScore: Int
    public let grade: String
    public let meanOffsetMs: Double
    public let stdDevMs: Double
    public let perfectCount: Int
    public let greatCount: Int
    public let goodCount: Int
    public let missCount: Int
    public let earlyCount: Int
    public let lateCount: Int
    public let maxCombo: Int
    public let tendency: RhythmTimingTendency
    public let evaluations: [RhythmHitEvaluation]

    public init(
        accuracyScore: Int,
        grade: String,
        meanOffsetMs: Double,
        stdDevMs: Double,
        perfectCount: Int,
        greatCount: Int,
        goodCount: Int,
        missCount: Int,
        earlyCount: Int,
        lateCount: Int,
        maxCombo: Int,
        tendency: RhythmTimingTendency,
        evaluations: [RhythmHitEvaluation]
    ) {
        self.accuracyScore = min(max(accuracyScore, 0), 100)
        self.grade = grade
        self.meanOffsetMs = meanOffsetMs
        self.stdDevMs = max(0, stdDevMs)
        self.perfectCount = max(0, perfectCount)
        self.greatCount = max(0, greatCount)
        self.goodCount = max(0, goodCount)
        self.missCount = max(0, missCount)
        self.earlyCount = max(0, earlyCount)
        self.lateCount = max(0, lateCount)
        self.maxCombo = max(0, maxCombo)
        self.tendency = tendency
        self.evaluations = evaluations
    }
}

/// 【职责说明】：无状态纯函数式节奏精度评判引擎，执行一对一最邻近时间对齐与高精度时间分布统计。
/// 【设计模式】：无状态领域算法服务（Stateless Scoring Engine）。
/// 【设计原则】：遵循单一职责原则(SRP)与确定性高可测试原则。
public enum RhythmScoringEngine: Sendable {
    /// 单次打击毫秒级时间窗口阈值定义
    public static let perfectWindowMs: Double = 25.0
    public static let greatWindowMs: Double = 55.0
    public static let goodWindowMs: Double = 95.0

    /// 【业务意图】：根据单次时间偏移（毫秒）判定实时命中等级。
    /// 【边界条件】：绝对偏差 <= 25ms 为 `.perfect`，<= 55ms 为 `.great`，<= 95ms 为 `.good`，超过则为 `.miss`。
    /// 【副作用】：纯计算，无副作用。
    public static func judge(offsetMs: Double) -> RhythmHitJudgment {
        guard offsetMs.isFinite else { return .miss }
        let absMs = abs(offsetMs)
        if absMs <= perfectWindowMs {
            return .perfect
        } else if absMs <= greatWindowMs {
            return .great
        } else if absMs <= goodWindowMs {
            return .good
        } else {
            return .miss
        }
    }

    /// 【业务意图】：按最邻近且唯一配对约束将实际敲击（或麦克风起音）序列对齐至理论期望节拍点序列，汇总最终得分与抢拖拍诊断。
    /// 【边界条件】：采用严格一对一匹配防止连续双击刷分；对超出最大匹配窗的孤立多余击打不给予正分，并按多余误击扣除轻微惩罚分（每多敲一次 -2 分，保底 0 分）。
    /// 【副作用】：纯计算，无副作用。
    public static func evaluate(
        expectedTimes: [TimeInterval],
        actualTaps: [TimeInterval],
        maxMatchWindowMs: Double = 140.0
    ) -> RhythmSessionScoreSummary {
        let sortedExpected = expectedTimes.filter(\.isFinite)
        guard !sortedExpected.isEmpty else {
            return RhythmSessionScoreSummary(
                accuracyScore: 0,
                grade: "C",
                meanOffsetMs: 0,
                stdDevMs: 0,
                perfectCount: 0,
                greatCount: 0,
                goodCount: 0,
                missCount: 0,
                earlyCount: 0,
                lateCount: 0,
                maxCombo: 0,
                tendency: .balanced,
                evaluations: []
            )
        }

        let sortedTaps = actualTaps.filter(\.isFinite).sorted()
        var usedTapIndices = Set<Int>()
        let maxWindowSeconds = max(0.05, maxMatchWindowMs / 1000.0)

        var evaluations: [RhythmHitEvaluation] = []
        evaluations.reserveCapacity(sortedExpected.count)

        var totalWeightedPoints: Double = 0
        var matchedOffsetsMs: [Double] = []
        var perfectCount = 0
        var greatCount = 0
        var goodCount = 0
        var missCount = 0
        var earlyCount = 0
        var lateCount = 0
        var currentCombo = 0
        var maxCombo = 0

        for (idx, targetTime) in sortedExpected.enumerated() {
            var bestTapIdx: Int?
            var bestAbsDiff = maxWindowSeconds

            for (tapIdx, tapTime) in sortedTaps.enumerated() {
                if usedTapIndices.contains(tapIdx) { continue }
                let diff = abs(tapTime - targetTime)
                if diff <= bestAbsDiff {
                    bestAbsDiff = diff
                    bestTapIdx = tapIdx
                }
            }

            if let matchedIdx = bestTapIdx {
                usedTapIndices.insert(matchedIdx)
                let actual = sortedTaps[matchedIdx]
                let offsetMs = (actual - targetTime) * 1000.0
                let judgment = judge(offsetMs: offsetMs)

                switch judgment {
                case .perfect:
                    perfectCount += 1
                    currentCombo += 1
                case .great:
                    greatCount += 1
                    currentCombo += 1
                case .good:
                    goodCount += 1
                    currentCombo += 1
                case .miss:
                    missCount += 1
                    currentCombo = 0
                }

                maxCombo = max(maxCombo, currentCombo)
                totalWeightedPoints += judgment.scoreWeight

                if judgment != .miss {
                    matchedOffsetsMs.append(offsetMs)
                    if offsetMs < -8.0 {
                        earlyCount += 1
                    } else if offsetMs > 8.0 {
                        lateCount += 1
                    }
                }

                evaluations.append(
                    RhythmHitEvaluation(
                        expectedStepIndex: idx,
                        expectedTimeSeconds: targetTime,
                        actualTimeSeconds: actual,
                        offsetMs: offsetMs,
                        judgment: judgment
                    )
                )
            } else {
                missCount += 1
                currentCombo = 0
                evaluations.append(
                    RhythmHitEvaluation(
                        expectedStepIndex: idx,
                        expectedTimeSeconds: targetTime,
                        actualTimeSeconds: nil,
                        offsetMs: nil,
                        judgment: .miss
                    )
                )
            }
        }

        // 多余误击轻微扣分（防止胡乱狂敲刷命中）
        let strayTapCount = max(0, sortedTaps.count - usedTapIndices.count)
        let baseAvgScore = totalWeightedPoints / Double(sortedExpected.count)
        let finalScore = max(0, min(100, Int((baseAvgScore - Double(strayTapCount) * 2.0).rounded())))

        let grade: String
        if finalScore >= 92 {
            grade = "S"
        } else if finalScore >= 80 {
            grade = "A"
        } else if finalScore >= 65 {
            grade = "B"
        } else {
            grade = "C"
        }

        let meanOffset: Double
        let stdDev: Double
        if matchedOffsetsMs.isEmpty {
            meanOffset = 0
            stdDev = 0
        } else {
            meanOffset = matchedOffsetsMs.reduce(0, +) / Double(matchedOffsetsMs.count)
            let varSum = matchedOffsetsMs.reduce(0.0) { acc, off in
                let d = off - meanOffset
                return acc + d * d
            }
            stdDev = sqrt(varSum / Double(matchedOffsetsMs.count))
        }

        let tendency: RhythmTimingTendency
        if matchedOffsetsMs.isEmpty || abs(meanOffset) <= 10.0 {
            tendency = .balanced
        } else if meanOffset < 0 {
            tendency = .early
        } else {
            tendency = .late
        }

        return RhythmSessionScoreSummary(
            accuracyScore: finalScore,
            grade: grade,
            meanOffsetMs: (meanOffset * 10.0).rounded() / 10.0,
            stdDevMs: (stdDev * 10.0).rounded() / 10.0,
            perfectCount: perfectCount,
            greatCount: greatCount,
            goodCount: goodCount,
            missCount: missCount,
            earlyCount: earlyCount,
            lateCount: lateCount,
            maxCombo: maxCombo,
            tendency: tendency,
            evaluations: evaluations
        )
    }
}
