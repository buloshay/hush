import Foundation

/// 【职责说明】：标识首次启动引导页的程序化视觉插画主题类型。
/// 【设计模式】：策略类型枚举（Illustration Strategy Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)，插画样式与文案配置完全解耦。
public enum OnboardingIllustrationKind: String, Sendable, Equatable {
    /// 9 路程序化实时声学合成环与波形展示
    case proceduralSynth
    /// 专注计时刻度圆盘与渐弱安眠波浪
    case focusSanctuary
    /// 灵动岛、桌面小组件与本机隐私保护
    case systemEcosystem
}

/// 【职责说明】：引导页强调色调语义，对应「夜幕声屿」暖琥珀与雾青双主调。
/// 【设计模式】：语义色调枚举（Semantic Tone Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum OnboardingAccentTone: String, Sendable, Equatable {
    /// 暖琥珀真空管强调色
    case amber
    /// 雾青声学高频辅助色
    case mist
}

/// 【职责说明】：定义首次启动产品介绍轮播单页的值模型与内置 3 页精选引导内容目录。
/// 【设计模式】：不可变值对象（Immutable Value Object）+ 静态预设目录。
/// 【设计原则】：遵循单一职责原则(SRP)与并发安全原则(`Sendable`)。
public struct OnboardingPage: Identifiable, Equatable, Sendable {
    /// 页面稳定标识
    public let id: String
    /// 顶部英文声学眉标
    public let eyebrow: String
    /// 主标题
    public let title: String
    /// 核心价值说明文案
    public let subtitle: String
    /// 提炼亮点标签列表
    public let highlights: [String]
    /// 对应的程序化动效插画类型
    public let illustration: OnboardingIllustrationKind
    /// 当前页面主强调色调
    public let accent: OnboardingAccentTone

    /// 【业务意图】：构建单页引导介绍模型。
    /// 【边界条件】：所有文本内容为静态精选展示字段。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        id: String,
        eyebrow: String,
        title: String,
        subtitle: String,
        highlights: [String],
        illustration: OnboardingIllustrationKind,
        accent: OnboardingAccentTone
    ) {
        self.id = id
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.highlights = highlights
        self.illustration = illustration
        self.accent = accent
    }

    /// 【业务意图】：提供「Hush · 声屿」首次启动的 3 页核心介绍目录，全面覆盖纯程序化声学合成、专注与助眠联动及本地优先系统生态。
    /// 【边界条件】：页面顺序固定为「声景合成 -> 专注与伴眠 -> 生态与隐私」。
    /// 【副作用】：静态只读常量。
    public static let catalog: [OnboardingPage] = [
        OnboardingPage(
            id: "procedural_synth",
            eyebrow: "PURE ACOUSTIC SYNTHESIS",
            title: "零素材纯代码声景工作室",
            subtitle: "9 路物理与声学算法实时编织白噪音、夜雨、海浪、篝火与远雷。自由调节每一轨音量与音色明暗，长时聆听自然耐听、无机械循环感。",
            highlights: ["9 路实时程序化合成", "独立音量与音色滤波", "无任何版权音频文件"],
            illustration: .proceduralSynth,
            accent: .amber
        ),
        OnboardingPage(
            id: "focus_sanctuary",
            eyebrow: "CHRONO & SLEEP SANCTUARY",
            title: "沉浸专注与渐弱入眠",
            subtitle: "开启专注计时自动带起心仪声景，结束时轻叩纯代码合成三音阶钵铃；入睡前启动独立睡眠定时器，按柔和曲线平滑淡出并安全停机。",
            highlights: ["专注与声景自动联动", "合成钵铃完成提示音", "独立渐弱睡眠定时器"],
            illustration: .focusSanctuary,
            accent: .mist
        ),
        OnboardingPage(
            id: "system_ecosystem",
            eyebrow: "NATIVE & LOCAL-FIRST",
            title: "融入日常，数据永不出本机",
            subtitle: "通过主屏小组件一键启播、灵动岛实时操控或 Siri 语音唤醒声屿。零账号登录、零第三方追踪 SDK，全部档案安静保存在设备本地。",
            highlights: ["桌面小组件 & 灵动岛", "Siri 快捷指令即刻直达", "零追踪纯本地隐私"],
            illustration: .systemEcosystem,
            accent: .amber
        )
    ]
}
