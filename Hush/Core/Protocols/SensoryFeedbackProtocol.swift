import Foundation

/// 【职责说明】：定义精细化触觉反馈语义事件，统一封装声学硬件交互的震动响应契约。
/// 【设计模式】：策略/门面抽象（Facade），屏蔽 CoreHaptics 与 UIFeedbackGenerator 差异。
/// 【设计原则】：遵循接口隔离原则(ISP)与里氏替换原则(LSP)，不支持震动的设备必须静默降级而非抛错。
@MainActor
public protocol SensoryFeedbackProviding: AnyObject {
    /// 【业务意图】：触发与指定交互动作匹配的触觉反馈波形。
    /// 【边界条件】：当用户关闭触觉或硬件不支持时应安全忽略。
    /// 【副作用】：调用系统触觉硬件驱动。
    func trigger(_ event: TactileEvent)
}

/// 【职责说明】：枚举应用内所有具象化的触觉交互事件。
/// 【设计模式】：值枚举（Value Enum），作为触觉调度器的输入指令。
/// 【设计原则】：遵循单一职责原则(SRP)，使 UI 层无需关心震动强度与频率参数。
public enum TactileEvent: Sendable, Equatable {
    /// 切换底部声学导航坞标签
    case dockSwitch
    /// 拨动或点击声层开关
    case layerToggle
    /// 调节推子跨越刻度或边界
    case sliderDetent
    /// 计时开始或完成确认
    case sessionBoundary
    /// 呼吸训练：吸气相位启始（轻柔上扬脉冲）
    case breathingInhale
    /// 呼吸训练：屏息相位切换（沉稳微定脉冲）
    case breathingHold
    /// 呼吸训练：呼气相位释放（舒缓柔和脉冲）
    case breathingExhale
    /// 新成就解锁双连清脆庆贺震动
    case achievementUnlocked
    /// 节拍器：小节首拍强重音清晰机械冲击
    case metronomeAccent
    /// 节拍器：常规主拍短促阻尼脉冲
    case metronomeBeat
    /// 节拍器：拍内细分轻柔微定触觉
    case metronomeSubdivision
}
