import Foundation

/// 【职责说明】：声浴调音基准频率标准枚举（支持 432Hz 自然暖调 / 440Hz 国际基准 / 528Hz 明澈泛音实时切换）。
/// 【设计模式】：调音基准枚举（Tuning Standard Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 并发安全原则(`Sendable`)。
public enum SoundBathTuningReference: Int, CaseIterable, Identifiable, Codable, Sendable {
    case hz432 = 432
    case hz440 = 440
    case hz528 = 528

    public var id: Int { rawValue }

    /// 对应调音叉与泛音合成器精确基频（Hz）
    public var frequencyHz: Double { Double(rawValue) }

    /// 映射到 `SoundDesignParameterSet.param0`（作为兜底参考比例）
    public var normalizedParam0: Double {
        switch self {
        case .hz432: return 0.18
        case .hz440: return 0.50
        case .hz528: return 0.85
        }
    }

    public var badgeLabel: String { "\(rawValue) Hz" }

    public func displaySubtitle(isEnglish: Bool) -> String {
        switch self {
        case .hz432:
            return isEnglish ? "Grounded Warmth · Deep Nervous Reset" : "432Hz 自然温润共振 · 深度卸压"
        case .hz440:
            return isEnglish ? "Concert Reference · Clear Harmonic Anchor" : "440Hz 国际标准基准 · 清晰校频"
        case .hz528:
            return isEnglish ? "Luminous Solfeggio · Bright Heart Overtones" : "528Hz 明澈清朗泛音 · 轻盈舒展"
        }
    }
}

/// 【职责说明】：声浴会话三阶段生命周期（调音入静 → 渐进声浴 → 余韵收束）。
/// 【设计模式】：阶段语义枚举（Session Stage Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum SoundBathPhaseKind: String, CaseIterable, Codable, Sendable {
    /// 第一阶段：调音叉精准锚定听觉重心，令呼吸放慢
    case attunement
    /// 第二阶段：颂钵与水晶共振全展开，进入深层拍频声浴
    case immersion
    /// 第三阶段：渐退高频闪烁并留驻微弱低频余韵，温和唤醒或滑入睡眠
    case integration

    public func displayTitle(isEnglish: Bool) -> String {
        switch self {
        case .attunement: return isEnglish ? "Phase I · Tuning Attunement" : "阶段一 · 调音入静"
        case .immersion: return isEnglish ? "Phase II · Progressive Sound Bath" : "阶段二 · 渐进声浴"
        case .integration: return isEnglish ? "Phase III · Gentle Integration" : "阶段三 · 余韵收束"
        }
    }

    public var symbolName: String {
        switch self {
        case .attunement: return "tuningfork"
        case .immersion: return "circle.hexagongrid.fill"
        case .integration: return "sparkles"
        }
    }
}

/// 【职责说明】：描述单阶段声浴的持续秒数、原创双语引导词、该阶段独立声层配比与空间混响。
/// 【设计模式】：阶段编排蓝图（Stage Specification Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct SoundBathStageSpec: Identifiable, Equatable, Sendable {
    public let id: String
    public let phaseKind: SoundBathPhaseKind
    public let durationSeconds: Int
    public let guidanceZh: String
    public let guidanceEn: String
    public let layers: [SoundLayer]
    public let reverbConfig: ReverbBusConfig

    public init(
        id: String,
        phaseKind: SoundBathPhaseKind,
        durationSeconds: Int,
        guidanceZh: String,
        guidanceEn: String,
        layers: [SoundLayer],
        reverbConfig: ReverbBusConfig
    ) {
        self.id = id
        self.phaseKind = phaseKind
        self.durationSeconds = max(10, durationSeconds)
        self.guidanceZh = guidanceZh
        self.guidanceEn = guidanceEn
        self.layers = layers
        self.reverbConfig = reverbConfig
    }

    public func guidance(isEnglish: Bool) -> String { isEnglish ? guidanceEn : guidanceZh }
}

/// 【职责说明】：一套完整的多阶段声浴调音疗愈处方，支持叠加呼吸引导或睡眠定时器联动收尾。
/// 【设计模式】：疗愈处方聚合模型（Program Aggregate Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)与全原创双语原则。
public struct SoundBathProgram: Identifiable, Equatable, Sendable {
    public let id: String
    public let titleZh: String
    public let titleEn: String
    public let subtitleZh: String
    public let subtitleEn: String
    public let defaultTuning: SoundBathTuningReference
    public let recommendsBreathingCompanion: Bool
    public let recommendsSleepFadeEnd: Bool
    public let stages: [SoundBathStageSpec]

    public var totalDurationSeconds: Int {
        stages.reduce(0) { $0 + $1.durationSeconds }
    }

    public var totalDurationMinutes: Int {
        max(1, Int((Double(totalDurationSeconds) / 60.0).rounded()))
    }

    public func title(isEnglish: Bool) -> String { isEnglish ? titleEn : titleZh }
    public func subtitle(isEnglish: Bool) -> String { isEnglish ? subtitleEn : subtitleZh }
}

/// 【职责说明】：内置 5 套原创双语声浴与调音疗愈处方目录，完整协同调音叉套组、颂钵谐波层与水晶共振垫三大新合成器。
/// 【设计模式】：静态处方工厂（Built-In Sound Bath Catalog）。
/// 【设计原则】：遵循单一职责原则(SRP)与高原创质量文案约束。
public enum BuiltInSoundBathCatalog: Sendable {
    public static let allPrograms: [SoundBathProgram] = [
        // 1. 432Hz 铜钵深度校频声浴（12 分钟标准流程）
        SoundBathProgram(
            id: "soundbath_432_bronze_reset",
            titleZh: "432Hz 铜钵全频声浴",
            titleEn: "432Hz Bronze Sanctuary Bath",
            subtitleZh: "三阶共振卸除脑雾与肩颈紧绷，唤醒平稳副交感神经节律",
            subtitleEn: "Three-act harmonic tuning and overtone immersion to uncoil deep cognitive fatigue",
            defaultTuning: .hz432,
            recommendsBreathingCompanion: true,
            recommendsSleepFadeEnd: false,
            stages: [
                SoundBathStageSpec(
                    id: "432_attune",
                    phaseKind: .attunement,
                    durationSeconds: 150,
                    guidanceZh: "闭上双眼，先只聆听一对纯五度调音叉轻轻敲响的初始余振。每次呼气时，刻意让双肩向下沉落半寸。",
                    guidanceEn: "Close your eyes and track only the opening fifth tuning fork. With each exhale, drop your shoulders half an inch.",
                    layers: [
                        SoundLayer(kind: .tuningForkSet, volume: 0.62, pan: 0.0, tone: 0.45, isMuted: false),
                        SoundLayer(kind: .pinkNoise, volume: 0.14, pan: 0.0, tone: 0.32, isMuted: false)
                    ],
                    reverbConfig: ReverbBusConfig(isEnabled: true, wetMix: 0.34, roomSize: 0.76, preDelayMs: 22, damping: 0.44)
                ),
                SoundBathStageSpec(
                    id: "432_immerse",
                    phaseKind: .immersion,
                    durationSeconds: 420,
                    guidanceZh: "青铜颂钵的慢速拍频干涉与水晶铺垫正缓缓包围听觉空间，不去分析音高变化，只让泛音替你抚平杂念。",
                    guidanceEn: "Beating bronze overtones and soft crystal pads now fill the room. Stop naming the notes—let the gentle pulse hold your attention.",
                    layers: [
                        SoundLayer(kind: .harmonicSingingBowl, volume: 0.68, pan: -0.10, tone: 0.50, isMuted: false),
                        SoundLayer(kind: .crystalResonancePad, volume: 0.48, pan: 0.12, tone: 0.52, isMuted: false),
                        SoundLayer(kind: .tuningForkSet, volume: 0.34, pan: 0.0, tone: 0.40, isMuted: false)
                    ],
                    reverbConfig: ReverbBusConfig(isEnabled: true, wetMix: 0.44, roomSize: 0.86, preDelayMs: 30, damping: 0.38)
                ),
                SoundBathStageSpec(
                    id: "432_integrate",
                    phaseKind: .integration,
                    durationSeconds: 150,
                    guidanceZh: "高频光晕渐渐退场，余下干净的铜音长尾陪伴归位。准备完毕后轻轻眨眼，带着从容感回到当下。",
                    guidanceEn: "Bright upper harmonics recede into calm lingering echoes. Gently return to the room whenever the bell softens.",
                    layers: [
                        SoundLayer(kind: .singingBowl, volume: 0.44, pan: 0.0, tone: 0.40, isMuted: false),
                        SoundLayer(kind: .tuningForkSet, volume: 0.28, pan: 0.0, tone: 0.36, isMuted: false)
                    ],
                    reverbConfig: ReverbBusConfig(isEnabled: true, wetMix: 0.48, roomSize: 0.88, preDelayMs: 34, damping: 0.52)
                )
            ]
        ),
        // 2. 528Hz 水晶极光晨间清醒浴（10 分钟）
        SoundBathProgram(
            id: "soundbath_528_crystal_clarity",
            titleZh: "528Hz 水晶清澈唤醒",
            titleEn: "528Hz Quartz Morning Clarity",
            subtitleZh: "清亮高透石英泛音配温和鸟鸣，适合晨起或午后恢复敏锐注意力",
            subtitleEn: "Luminous quartz harmonics layered softly with distant woodland stillness for mental clarity",
            defaultTuning: .hz528,
            recommendsBreathingCompanion: true,
            recommendsSleepFadeEnd: false,
            stages: [
                SoundBathStageSpec(
                    id: "528_attune",
                    phaseKind: .attunement,
                    durationSeconds: 120,
                    guidanceZh: "吸气四拍感受胸腔展开，聆听清脆调音叉定出第一道明亮重心，仿佛晨雾正在缓缓散尽。",
                    guidanceEn: "Inhale across four counts as the luminous tuning fork marks a crisp focal point like lifting morning fog.",
                    layers: [
                        SoundLayer(kind: .tuningForkSet, volume: 0.58, pan: 0.0, tone: 0.62, isMuted: false)
                    ],
                    reverbConfig: ReverbBusConfig(isEnabled: true, wetMix: 0.30, roomSize: 0.70, preDelayMs: 18, damping: 0.38)
                ),
                SoundBathStageSpec(
                    id: "528_immerse",
                    phaseKind: .immersion,
                    durationSeconds: 360,
                    guidanceZh: "水晶共振垫与高次泛音在左右耳微幅游走，将游离的思绪重新凝聚回清澈的呼吸锚点。",
                    guidanceEn: "Shimmering quartz pads drift softly from ear to ear, gathering scattered thoughts back toward serene focus.",
                    layers: [
                        SoundLayer(kind: .crystalResonancePad, volume: 0.68, pan: 0.0, tone: 0.64, isMuted: false),
                        SoundLayer(kind: .harmonicSingingBowl, volume: 0.42, pan: 0.0, tone: 0.56, isMuted: false),
                        SoundLayer(kind: .brookStream, volume: 0.22, pan: -0.18, tone: 0.55, isMuted: false)
                    ],
                    reverbConfig: ReverbBusConfig(isEnabled: true, wetMix: 0.38, roomSize: 0.78, preDelayMs: 24, damping: 0.35)
                ),
                SoundBathStageSpec(
                    id: "528_integrate",
                    phaseKind: .integration,
                    durationSeconds: 120,
                    guidanceZh: "尾声的泛音收敛成一条平稳声线，把这份安静的通透感带入接下来的创作或学习时段。",
                    guidanceEn: "Upper tones settle into one clean pulse. Carry this quiet clarity straight into your creative block.",
                    layers: [
                        SoundLayer(kind: .crystalResonancePad, volume: 0.38, pan: 0.0, tone: 0.52, isMuted: false),
                        SoundLayer(kind: .tuningForkSet, volume: 0.32, pan: 0.0, tone: 0.50, isMuted: false)
                    ],
                    reverbConfig: ReverbBusConfig(isEnabled: true, wetMix: 0.34, roomSize: 0.74, preDelayMs: 22, damping: 0.42)
                )
            ]
        ),
        // 3. 深夜睡前渐弱声浴舱（15 分钟，适配睡眠定时无缝衔接）
        SoundBathProgram(
            id: "soundbath_midnight_slumber_cradle",
            titleZh: "深夜颂钵伴眠降噪",
            titleEn: "Midnight Overtone Slumber",
            subtitleZh: "极低频深棕色温床托起慢拍青铜钵音，可衔接睡眠定时自然熄声",
            subtitleEn: "Low brown-noise cradle beneath ultra-slow beating bowls built to hand off to sleep fade-out",
            defaultTuning: .hz432,
            recommendsBreathingCompanion: false,
            recommendsSleepFadeEnd: true,
            stages: [
                SoundBathStageSpec(
                    id: "sleep_attune",
                    phaseKind: .attunement,
                    durationSeconds: 180,
                    guidanceZh: "平躺并让后脑彻底沉入枕面。每次缓慢呼气 7~8 秒，允许全身重量交给床垫。",
                    guidanceEn: "Settle flat against the pillow. Lengthen every exhale to seven or eight counts and surrender muscular grip.",
                    layers: [
                        SoundLayer(kind: .brownNoise, volume: 0.36, pan: 0.0, tone: 0.30, isMuted: false),
                        SoundLayer(kind: .tuningForkSet, volume: 0.45, pan: 0.0, tone: 0.34, isMuted: false)
                    ],
                    reverbConfig: ReverbBusConfig(isEnabled: true, wetMix: 0.38, roomSize: 0.80, preDelayMs: 26, damping: 0.62)
                ),
                SoundBathStageSpec(
                    id: "sleep_immerse",
                    phaseKind: .immersion,
                    durationSeconds: 540,
                    guidanceZh: "深沉颂钵的 0.5Hz 慢速拍频如同夜海呼吸，无需刻意追随任何声响，困意到来时安心入梦。",
                    guidanceEn: "Subtle half-hertz beating bowls rock like nocturnal surf. Release active listening whenever drowsiness arrives.",
                    layers: [
                        SoundLayer(kind: .harmonicSingingBowl, volume: 0.56, pan: 0.0, tone: 0.36, isMuted: false),
                        SoundLayer(kind: .crystalResonancePad, volume: 0.34, pan: 0.0, tone: 0.38, isMuted: false),
                        SoundLayer(kind: .brownNoise, volume: 0.32, pan: 0.0, tone: 0.28, isMuted: false)
                    ],
                    reverbConfig: ReverbBusConfig(isEnabled: true, wetMix: 0.46, roomSize: 0.88, preDelayMs: 32, damping: 0.68)
                ),
                SoundBathStageSpec(
                    id: "sleep_integrate",
                    phaseKind: .integration,
                    durationSeconds: 180,
                    guidanceZh: "声场亮度进一步降至暗夜低幕，伴随睡眠定时器平稳滑向全然安静。",
                    guidanceEn: "Harmonics dim into a warm low curtain, ready to dissolve seamlessly into midnight silence.",
                    layers: [
                        SoundLayer(kind: .brownNoise, volume: 0.34, pan: 0.0, tone: 0.24, isMuted: false),
                        SoundLayer(kind: .harmonicSingingBowl, volume: 0.28, pan: 0.0, tone: 0.28, isMuted: false)
                    ],
                    reverbConfig: ReverbBusConfig(isEnabled: true, wetMix: 0.42, roomSize: 0.84, preDelayMs: 28, damping: 0.72)
                )
            ]
        ),
        // 4. 440Hz 工坊急速午休校频（6 分钟短疗程）
        SoundBathProgram(
            id: "soundbath_440_express_calibrate",
            titleZh: "6 分钟午间急速校频",
            titleEn: "6-Minute Express Harmonic Reset",
            subtitleZh: "紧凑高效的调音 + 水晶声浴微循环，迅速清零会议过载",
            subtitleEn: "Compact three-step acoustic reset to clear screen strain between meetings",
            defaultTuning: .hz440,
            recommendsBreathingCompanion: true,
            recommendsSleepFadeEnd: false,
            stages: [
                SoundBathStageSpec(
                    id: "exp_attune",
                    phaseKind: .attunement,
                    durationSeconds: 90,
                    guidanceZh: "用三个深长叹息式呼吸拉开会议间隔，调音叉正帮助你重新建立专注边界。",
                    guidanceEn: "Take three unhurried physiological sighs as the 440Hz tuning fork draws a crisp acoustic boundary.",
                    layers: [
                        SoundLayer(kind: .tuningForkSet, volume: 0.60, pan: 0.0, tone: 0.48, isMuted: false)
                    ],
                    reverbConfig: ReverbBusConfig(isEnabled: true, wetMix: 0.28, roomSize: 0.65, preDelayMs: 16, damping: 0.42)
                ),
                SoundBathStageSpec(
                    id: "exp_immerse",
                    phaseKind: .immersion,
                    durationSeconds: 180,
                    guidanceZh: "短暂关闭内心的待办倒计时，只关注左右双耳微弱干涉带来的身体微麻舒展感。",
                    guidanceEn: "Pause mental checklists for three minutes and observe the soothing stereo beating across both ears.",
                    layers: [
                        SoundLayer(kind: .harmonicSingingBowl, volume: 0.58, pan: 0.0, tone: 0.50, isMuted: false),
                        SoundLayer(kind: .crystalResonancePad, volume: 0.45, pan: 0.0, tone: 0.54, isMuted: false)
                    ],
                    reverbConfig: ReverbBusConfig(isEnabled: true, wetMix: 0.36, roomSize: 0.75, preDelayMs: 22, damping: 0.40)
                ),
                SoundBathStageSpec(
                    id: "exp_integrate",
                    phaseKind: .integration,
                    durationSeconds: 90,
                    guidanceZh: "随着水晶余波散去，轻微活动指尖和肩胛骨，精神饱满重返节奏。",
                    guidanceEn: "As the crystal trail tapers off, roll your shoulders gently and step back into calm productivity.",
                    layers: [
                        SoundLayer(kind: .crystalResonancePad, volume: 0.34, pan: 0.0, tone: 0.48, isMuted: false),
                        SoundLayer(kind: .tuningForkSet, volume: 0.30, pan: 0.0, tone: 0.46, isMuted: false)
                    ],
                    reverbConfig: ReverbBusConfig(isEnabled: true, wetMix: 0.32, roomSize: 0.70, preDelayMs: 18, damping: 0.46)
                )
            ]
        )
    ]

    public static func program(id: String) -> SoundBathProgram {
        allPrograms.first { $0.id == id } ?? allPrograms[0]
    }
}
