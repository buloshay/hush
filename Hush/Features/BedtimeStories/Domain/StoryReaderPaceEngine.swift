import Foundation

/// 【职责说明】：控制睡前故事与放松引导脚本自动滚动速度的档位枚举。
/// 【设计模式】：策略倍速枚举（Reading Speed Strategy Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与 `Sendable` 并发安全。
public enum StoryReadingSpeed: String, CaseIterable, Codable, Identifiable, Sendable {
    /// 慢读：适合临睡前眼睑沉重阶段（0.75x 流速）
    case slow
    /// 轻缓：均衡舒适的常规夜间跟读节奏（1.00x 流速）
    case gentle
    /// 稳速：稍快浏览或身体扫描熟练者节拍（1.35x 流速）
    case steady

    public var id: String { rawValue }

    /// 时间流速倍率（倍速越快，每段停留时间越短）
    public var speedMultiplier: Double {
        switch self {
        case .slow: return 0.75
        case .gentle: return 1.0
        case .steady: return 1.35
        }
    }

    /// 【业务意图】：提供双语速度档位短标签。
    /// 【边界条件】：覆盖全部枚举。
    /// 【副作用】：纯只读。
    public func displayTitle(language: HushAppLanguage) -> String {
        let isEn = language.effectiveLanguage() == .en
        switch self {
        case .slow: return isEn ? "0.75× Slow" : "慢读 0.75×"
        case .gentle: return isEn ? "1.0× Gentle" : "轻缓 1.0×"
        case .steady: return isEn ? "1.35× Steady" : "稳速 1.35×"
        }
    }
}

/// 【职责说明】：睡前夜读屏幕暗夜遮罩等级，夜间护眼不刺目。
/// 【设计模式】：配置枚举（Dimmer Veil Level）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum StoryScreenDimLevel: String, CaseIterable, Codable, Identifiable, Sendable {
    case off
    case dusk
    case midnight

    public var id: String { rawValue }

    /// 叠加在视图之上的暗夜遮罩不透明度
    public var overlayOpacity: Double {
        switch self {
        case .off: return 0.0
        case .dusk: return 0.35
        case .midnight: return 0.65
        }
    }

    /// 顺次循环切换下一档暗屏强度
    public var next: StoryScreenDimLevel {
        switch self {
        case .off: return .dusk
        case .dusk: return .midnight
        case .midnight: return .off
        }
    }

    /// 【业务意图】：提供双语暗夜遮罩提示文案。
    /// 【边界条件】：覆盖全部分支。
    /// 【副作用】：纯只读。
    public func label(language: HushAppLanguage) -> String {
        let isEn = language.effectiveLanguage() == .en
        switch self {
        case .off: return isEn ? "Full Ink" : "常规亮度"
        case .dusk: return isEn ? "Dusk Veil" : "暮色降暗"
        case .midnight: return isEn ? "Night Veil" : "深夜护眼"
        }
    }
}

/// 【职责说明】：纯粹、可完全确定性单测的睡前故事/放松引导分段节律步进状态机，根据正文长度、段落停顿与阅读速度计算每段耗时与当前聚光段落。
/// 【设计模式】：纯值语义步进状态机（Deterministic Pacing State Machine）。
/// 【设计原则】：遵循单一职责原则(SRP)、开闭原则(OCP)与零定时器耦合可测性原则。
public struct StoryReaderPaceEngine: Equatable, Sendable {
    public let segments: [StorySegment]
    public let language: HushAppLanguage
    public private(set) var speed: StoryReadingSpeed
    public private(set) var currentSegmentIndex: Int
    public private(set) var elapsedInSegment: Double
    public private(set) var isCompleted: Bool

    /// 【业务意图】：根据故事分段与语言初始化节奏状态机。
    /// 【边界条件】：自动按 `index` 排序；空段落故事立即视作完成态防止除零或越界。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        segments: [StorySegment],
        language: HushAppLanguage = .zhHans,
        speed: StoryReadingSpeed = .gentle
    ) {
        self.segments = segments.sorted { $0.index < $1.index }
        self.language = language
        self.speed = speed
        self.currentSegmentIndex = 0
        self.elapsedInSegment = 0.0
        self.isCompleted = self.segments.isEmpty
    }

    /// 【业务意图】：计算指定段落在指定速度档位下的基础阅读与呼吸停顿秒数。
    /// 【边界条件】：越界索引回退 `0`；至少保证 `5.0` 秒基础展示时长；倍速变更时即时按比率缩放。
    /// 【副作用】：纯计算，无状态变化。
    public static func baseDuration(
        for segment: StorySegment,
        language: HushAppLanguage
    ) -> Double {
        let readingSeconds: Double
        if language.effectiveLanguage() == .en {
            let wordCount = segment.body.en
                .split { $0.isWhitespace || $0.isNewline }
                .count
            // 夜间放松英语阅读约 115 词/分（~1.9 词/秒）
            readingSeconds = Double(wordCount) / 1.9
        } else {
            let charCount = segment.body.zhHans
                .filter { !$0.isWhitespace && !$0.isNewline }
                .count
            // 夜间放松中文朗读节奏约 3.4 字/秒
            readingSeconds = Double(charCount) / 3.4
        }
        return max(5.0, readingSeconds + max(1.0, segment.pauseSeconds))
    }

    /// 获取指定索引段落在当前倍速下的实际展示秒数
    public func duration(forSegmentAt index: Int) -> Double {
        guard segments.indices.contains(index) else { return 0.0 }
        let base = Self.baseDuration(for: segments[index], language: language)
        return base / max(0.25, speed.speedMultiplier)
    }

    /// 当前活跃段落预计停留秒数
    public var currentSegmentDuration: Double {
        duration(forSegmentAt: currentSegmentIndex)
    }

    /// 整篇故事/引导在当前速度下的总耗时（秒）
    public var totalDuration: Double {
        segments.indices.reduce(0.0) { $0 + duration(forSegmentAt: $1) }
    }

    /// 当前累计已流逝秒数
    public var totalElapsed: Double {
        guard !segments.isEmpty else { return 0.0 }
        if isCompleted { return totalDuration }
        let prior = (0..<currentSegmentIndex).reduce(0.0) { $0 + duration(forSegmentAt: $1) }
        return min(totalDuration, prior + elapsedInSegment)
    }

    /// 当前剩余阅读/引导秒数
    public var remainingDuration: Double {
        max(0.0, totalDuration - totalElapsed)
    }

    /// 全局阅读进度比例（0.0 ~ 1.0）
    public var overallProgress: Double {
        let total = totalDuration
        guard total > 0.001 else { return isCompleted ? 1.0 : 0.0 }
        if isCompleted { return 1.0 }
        return min(max(totalElapsed / total, 0.0), 1.0)
    }

    /// 当前高光聚光段落对象
    public var currentSegment: StorySegment? {
        guard segments.indices.contains(currentSegmentIndex) else { return nil }
        return segments[currentSegmentIndex]
    }

    /// 【业务意图】：推进指定时间增量（秒），跨段溢出自动延续到后续段落直至篇末完成。
    /// 【边界条件】：非正数时间增量静默忽略；已进入完成态后不再推进。
    /// 【副作用】：更新 `currentSegmentIndex`、`elapsedInSegment` 与 `isCompleted`。
    @discardableResult
    public mutating func advance(by deltaSeconds: Double) -> Bool {
        guard !isCompleted, deltaSeconds.isFinite, deltaSeconds > 0 else { return false }
        var remainingDelta = deltaSeconds
        let previousIndex = currentSegmentIndex

        while remainingDelta > 0 && !isCompleted {
            let segDuration = max(0.5, duration(forSegmentAt: currentSegmentIndex))
            let spaceLeft = segDuration - elapsedInSegment
            if remainingDelta < spaceLeft {
                elapsedInSegment += remainingDelta
                remainingDelta = 0
            } else {
                remainingDelta -= spaceLeft
                if currentSegmentIndex + 1 < segments.count {
                    currentSegmentIndex += 1
                    elapsedInSegment = 0.0
                } else {
                    elapsedInSegment = segDuration
                    isCompleted = true
                    remainingDelta = 0
                }
            }
        }
        return currentSegmentIndex != previousIndex || isCompleted
    }

    /// 【业务意图】：用户手动点选或上下翻动至指定段落，并将该段内计时归零。
    /// 【边界条件】：索引合法性经安全钳位；跳转到有效段落时取消完成态。
    /// 【副作用】：变更当前段落光标并清零段内流逝秒数。
    public mutating func jumpToSegment(_ index: Int) {
        guard !segments.isEmpty else { return }
        let clamped = min(max(index, 0), segments.count - 1)
        currentSegmentIndex = clamped
        elapsedInSegment = 0.0
        isCompleted = false
    }

    /// 【业务意图】：动态切换朗读/滚动倍速，等比例换算当前段内已读进度百分比避免跳变。
    /// 【边界条件】：倍率一致时直接返回；保持原段落内进展比例。
    /// 【副作用】：更新 `speed` 与校准 `elapsedInSegment`。
    public mutating func setSpeed(_ nextSpeed: StoryReadingSpeed) {
        guard nextSpeed != speed else { return }
        let oldDuration = max(0.5, currentSegmentDuration)
        let ratio = min(max(elapsedInSegment / oldDuration, 0.0), 1.0)
        speed = nextSpeed
        if !isCompleted {
            elapsedInSegment = duration(forSegmentAt: currentSegmentIndex) * ratio
        }
    }

    /// 【业务意图】：将故事阅读游标归零至第一段开头，供重新聆听或重置界面使用。
    /// 【边界条件】：保留用户偏好的速度档位。
    /// 【副作用】：归零段序号与完成标志。
    public mutating func reset() {
        currentSegmentIndex = 0
        elapsedInSegment = 0.0
        isCompleted = segments.isEmpty
    }
}
