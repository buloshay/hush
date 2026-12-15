import Foundation

/// 【职责说明】：抽象 watchOS Taptic Engine 的标准脉冲事件语义，剥离对 `WatchKit.WKHapticType` 的强耦合，以便在单元测试与领域模型层精确断言节拍图案。
/// 【设计模式】：数据语义枚举（Haptic Cue Value Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)。
public enum WatchHapticCueKind: String, Codable, Equatable, Sendable {
    /// 轻巧指示点击（对应 `.click`）
    case click
    /// 柔和上行启动脉冲（对应 `.start`）
    case start
    /// 清脆下行收尾脉冲（对应 `.stop`）
    case stop
    /// 上行方向节拍（吸气起势，对应 `.directionUp`）
    case directionUp
    /// 下行方向节拍（呼气沉降，对应 `.directionDown`）
    case directionDown
    /// 通知锚点轻拍（屏息定锚，对应 `.notification`）
    case notification
    /// 完成祝贺脉冲（专注完成 / 呼吸结束，对应 `.success`）
    case success
}

/// 【职责说明】：描述串联多拍 Taptic 节律中的单个触觉敲击帧（延时偏移 + 脉冲类型）。
/// 【设计模式】：不可变值对象（Haptic Beat Descriptor）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct WatchHapticBeat: Equatable, Sendable {
    /// 相对本相位开始的触发延迟（毫秒，非负）
    public let delayMilliseconds: Int
    /// 脉冲语义种类
    public let cue: WatchHapticCueKind

    /// 【业务意图】：构造单个触觉节拍步。
    /// 【边界条件】：延迟毫秒非负。
    /// 【副作用】：纯值构造。
    public init(delayMilliseconds: Int, cue: WatchHapticCueKind) {
        self.delayMilliseconds = max(0, delayMilliseconds)
        self.cue = cue
    }
}

/// 【职责说明】：封装完整腕上交互或呼吸相位对应的多拍 Taptic 触发序列，实现盲眼呼吸亦可通过手腕节奏准确分辨「吸气 / 屏息 / 呼气」。
/// 【设计模式】：值类型策略模式表（Taptic Pattern Specification）。
/// 【设计原则】：遵循单一职责原则(SRP)与纯函数确定性可测性原则。
public struct WatchHapticPattern: Equatable, Sendable {
    /// 模式语义标识
    public let patternID: String
    /// 按时间先后排列的触觉敲击节拍帧
    public let beats: [WatchHapticBeat]

    /// 【业务意图】：构建固定触觉图案，并自动按毫秒偏移排序保证调度顺滑。
    /// 【边界条件】：至少允许空数组（静默模式）。
    /// 【副作用】：纯值构造。
    public init(patternID: String, beats: [WatchHapticBeat]) {
        self.patternID = patternID
        self.beats = beats.sorted { $0.delayMilliseconds < $1.delayMilliseconds }
    }

    // MARK: - 标准呼吸相位与腕上机械交互 Taptic 图谱

    /// 吸气：双拍清晰上行提示（0ms directionUp -> 220ms start），模拟肺部扩张升力
    public static let breathInhale = WatchHapticPattern(
        patternID: "breath.inhale",
        beats: [
            WatchHapticBeat(delayMilliseconds: 0, cue: .directionUp),
            WatchHapticBeat(delayMilliseconds: 220, cue: .start)
        ]
    )

    /// 屏息：单拍平稳定锚提示（0ms notification），清晰区分吸/呼且保持安静稳定
    public static let breathHold = WatchHapticPattern(
        patternID: "breath.hold",
        beats: [
            WatchHapticBeat(delayMilliseconds: 0, cue: .notification)
        ]
    )

    /// 呼气：渐缓下行双拍（0ms directionDown -> 300ms click），引导副交感神经释放
    public static let breathExhale = WatchHapticPattern(
        patternID: "breath.exhale",
        beats: [
            WatchHapticBeat(delayMilliseconds: 0, cue: .directionDown),
            WatchHapticBeat(delayMilliseconds: 300, cue: .click)
        ]
    )

    /// 完整一轮呼吸切换：轻巧节拍锚点
    public static let breathCycleTick = WatchHapticPattern(
        patternID: "breath.cycleComplete",
        beats: [
            WatchHapticBeat(delayMilliseconds: 0, cue: .click)
        ]
    )

    /// 呼吸训练圆满结束：祝贺三连升脉冲
    public static let breathCompleted = WatchHapticPattern(
        patternID: "breath.completed",
        beats: [
            WatchHapticBeat(delayMilliseconds: 0, cue: .success),
            WatchHapticBeat(delayMilliseconds: 260, cue: .directionUp)
        ]
    )

    /// 专注启动提示
    public static let focusStarted = WatchHapticPattern(
        patternID: "focus.started",
        beats: [
            WatchHapticBeat(delayMilliseconds: 0, cue: .start)
        ]
    )

    /// 专注圆满结束脉冲
    public static let focusCompleted = WatchHapticPattern(
        patternID: "focus.completed",
        beats: [
            WatchHapticBeat(delayMilliseconds: 0, cue: .success),
            WatchHapticBeat(delayMilliseconds: 320, cue: .notification)
        ]
    )

    /// 表冠转动轻微机械棘轮刻度反馈
    public static let crownDetent = WatchHapticPattern(
        patternID: "crown.detent",
        beats: [
            WatchHapticBeat(delayMilliseconds: 0, cue: .click)
        ]
    )

    /// 伴眠渐弱停机轻抚反馈
    public static let sleepFadeStop = WatchHapticPattern(
        patternID: "sleep.fadeStop",
        beats: [
            WatchHapticBeat(delayMilliseconds: 0, cue: .stop)
        ]
    )
}
