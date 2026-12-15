import Foundation
#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
import ActivityKit

/// 【职责说明】：定义「Hush · 声屿」专注计时与伴眠定时器共用的 ActivityKit 实时活动属性及动态状态结构。
/// 【设计模式】：跨进程契约模型（ActivityAttributes Contract）。
/// 【设计原则】：遵循单一职责原则(SRP)与值语义并发安全原则(`Sendable`)，在主 App 与 `HushLiveActivity` 扩展间严格共享同一定义。
public struct HushSessionActivityAttributes: ActivityAttributes, Sendable {
    /// 【职责说明】：实时活动运行过程中动态刷新的状态载荷（倒计时目标、暂停态、声景名与进度）。
    /// 【设计模式】：不可变动态内容状态（ContentState DTO）。
    /// 【设计原则】：保持载荷精简（远低于 ActivityKit 4KB 限制）且完全 `Codable & Hashable & Sendable`。
    public struct ContentState: Codable, Hashable, Sendable {
        /// 会话阶段标签（如 "专注中"、"已暂停"、"助眠倒计时"、"渐弱收声中"）
        public let phaseLabel: String
        /// 当前伴随声景名称
        public let soundscapeName: String
        /// 是否处于暂停状态
        public let isPaused: Bool
        /// 是否已完成（用于收尾展示）
        public let isCompleted: Bool
        /// 系统级自动递减倒计时结束时间戳（仅非暂停且未完成时生效）
        public let targetEndDate: Date
        /// 暂停或静态展示时的剩余秒数
        public let remainingSeconds: Int
        /// 总计划秒数
        public let totalSeconds: Int

        /// 【业务意图】：计算实时活动内弧形/线性进度条比例（0.0 ~ 1.0）。
        /// 【边界条件】：总秒数 <= 0 时返回 0。
        /// 【副作用】：纯计算。
        public var progress: Double {
            guard totalSeconds > 0 else { return 0.0 }
            if isCompleted { return 1.0 }
            let elapsed = max(0, totalSeconds - remainingSeconds)
            return min(max(Double(elapsed) / Double(totalSeconds), 0.0), 1.0)
        }

        /// 【业务意图】：提供暂停或静态回退时展示的 `MM:SS` 格式化倒计时文本。
        /// 【边界条件】：非负整数秒数。
        /// 【副作用】：纯字符串计算。
        public var formattedRemainingText: String {
            let clamped = max(0, remainingSeconds)
            let hrs = clamped / 3_600
            let mins = (clamped % 3_600) / 60
            let secs = clamped % 60
            if hrs > 0 {
                return String(format: "%d:%02d:%02d", hrs, mins, secs)
            }
            return String(format: "%02d:%02d", mins, secs)
        }

        /// 【业务意图】：构建实时活动动态状态。
        /// 【边界条件】：所有整型参数保护性钳位为非负。
        /// 【副作用】：纯值构造。
        public init(
            phaseLabel: String,
            soundscapeName: String,
            isPaused: Bool,
            isCompleted: Bool = false,
            targetEndDate: Date,
            remainingSeconds: Int,
            totalSeconds: Int
        ) {
            self.phaseLabel = phaseLabel
            self.soundscapeName = soundscapeName
            self.isPaused = isPaused
            self.isCompleted = isCompleted
            self.targetEndDate = targetEndDate
            self.remainingSeconds = max(0, remainingSeconds)
            self.totalSeconds = max(1, totalSeconds)
        }
    }

    /// 活动模式原始标识（`"focus"` 专注模式 / `"sleep"` 伴眠模式）
    public let modeKind: String
    /// 会话开始时间戳
    public let startedAt: Date

    /// 【业务意图】：指示当前实时活动是否为助眠陪伴模式。
    /// 【边界条件】：默认匹配 `"sleep"`。
    /// 【副作用】：纯计算。
    public var isSleepMode: Bool {
        modeKind == "sleep"
    }

    /// 【业务意图】：初始化实时活动静态属性。
    /// 【边界条件】：`modeKind` 建议使用 `"focus"` 或 `"sleep"`。
    /// 【副作用】：纯值构造。
    public init(modeKind: String, startedAt: Date = Date()) {
        self.modeKind = modeKind
        self.startedAt = startedAt
    }
}
#endif
