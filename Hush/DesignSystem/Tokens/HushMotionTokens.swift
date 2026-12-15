import SwiftUI

/// 【职责说明】：定义各视觉主题专属的弹簧阻尼与过渡动效个性参数，确保不同设计语言拥有匹配的物理手感节奏。
/// 【设计模式】：动效令牌包（Motion Personality Tokens）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 `Sendable` 原则。
public struct HushMotionTokens: Equatable, Sendable {
    /// 弹簧响应周期（秒）
    public let springResponse: Double
    /// 弹簧阻尼系数
    public let springDamping: Double
    /// 主题切换与页面显隐过渡时长（秒）
    public let transitionDuration: Double

    /// 夜幕声屿：利落精准的机械档位回弹
    public static let nocturnalAtelier = HushMotionTokens(
        springResponse: 0.30,
        springDamping: 0.78,
        transitionDuration: 0.28
    )

    /// 晨雾微光：轻柔舒展的丝绸呼吸过渡
    public static let dawnMist = HushMotionTokens(
        springResponse: 0.44,
        springDamping: 0.86,
        transitionDuration: 0.36
    )

    /// 苔原森林：略带弹性生物韧性的林间回响
    public static let tundralMoss = HushMotionTokens(
        springResponse: 0.38,
        springDamping: 0.72,
        transitionDuration: 0.34
    )

    /// 水墨留白：克制凝练、少冗余晃动的落笔定帧手感
    public static let inkWash = HushMotionTokens(
        springResponse: 0.48,
        springDamping: 0.94,
        transitionDuration: 0.30
    )

    /// 【业务意图】：返回供交互控件与导航栏使用的 SwiftUI 弹簧动画。
    /// 【边界条件】：基于配置常数即时构建。
    /// 【副作用】：纯只读属性。
    public var interactiveSpring: Animation {
        .spring(response: springResponse, dampingFraction: springDamping)
    }

    /// 【业务意图】：构造动效个性令牌。
    /// 【边界条件】：响应周期与阻尼限制在安全正值区间。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        springResponse: Double,
        springDamping: Double,
        transitionDuration: Double
    ) {
        self.springResponse = min(max(springResponse, 0.12), 1.2)
        self.springDamping = min(max(springDamping, 0.45), 1.0)
        self.transitionDuration = min(max(transitionDuration, 0.10), 1.0)
    }
}
