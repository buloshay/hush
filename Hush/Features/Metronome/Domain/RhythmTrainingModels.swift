import Foundation

/// 【职责说明】：节奏读谱训练课程的难度分级。
/// 【设计模式】：分级值枚举（Difficulty Tier Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与并发安全(`Sendable`)。
public enum RhythmLessonDifficulty: String, CaseIterable, Identifiable, Sendable {
    case beginner
    case intermediate
    case advanced

    public var id: String { rawValue }

    /// 【业务意图】：提供中英双语难度标签。
    /// 【边界条件】：全分支覆盖。
    /// 【副作用】：纯只读。
    public func displayTitle(isEnglish: Bool) -> String {
        switch self {
        case .beginner: return isEnglish ? "Foundations" : "基础稳拍"
        case .intermediate: return isEnglish ? "Groove & Sub" : "律动进阶"
        case .advanced: return isEnglish ? "Odd Meters" : "奇拍精密"
        }
    }
}

/// 【职责说明】：读谱网格中的单步乐理事件（音符击打或休止符），用于驱动前端读谱光标与跟练时间期望对齐。
/// 【设计模式】：不可变值对象（Notation Step Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct RhythmGridStep: Identifiable, Equatable, Sendable {
    /// 小节内单步序号（`0 ..< beatsPerBar * subdivision.stepsPerBeat`）
    public let stepIndex: Int
    /// 所属主拍索引
    public let beatIndex: Int
    /// 拍内细分序号
    public let subdivisionIndex: Int
    /// 该网格步是否要求练习者击打（`false` 代表休止符）
    public let expectsHit: Bool
    /// 建议发力强弱与重音级
    public let accentLevel: BeatAccentLevel
    /// 音符谱面象形符号
    public let notationGlyph: String

    public var id: Int { stepIndex }

    public init(
        stepIndex: Int,
        beatIndex: Int,
        subdivisionIndex: Int,
        expectsHit: Bool,
        accentLevel: BeatAccentLevel,
        notationGlyph: String
    ) {
        self.stepIndex = stepIndex
        self.beatIndex = beatIndex
        self.subdivisionIndex = subdivisionIndex
        self.expectsHit = expectsHit
        self.accentLevel = accentLevel
        self.notationGlyph = notationGlyph
    }
}

/// 【职责说明】：一套完整的读谱式节奏跟练课程配方，涵盖双语乐理解说、拍号细分、建议速度、小节数量与单小节期望音符网格。
/// 【设计模式】：不可变课程领域实体（Curriculum Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)与双语一致性原则。
public struct RhythmTrainingLesson: Identifiable, Equatable, Sendable {
    public let id: String
    public let titleZh: String
    public let titleEn: String
    public let subtitleZh: String
    public let subtitleEn: String
    public let coachingTipZh: String
    public let coachingTipEn: String
    public let difficulty: RhythmLessonDifficulty
    public let timeSignature: TimeSignature
    public let subdivision: BeatSubdivision
    public let recommendedBPM: Double
    public let barsCount: Int
    public let barPattern: [RhythmGridStep]

    public init(
        id: String,
        titleZh: String,
        titleEn: String,
        subtitleZh: String,
        subtitleEn: String,
        coachingTipZh: String,
        coachingTipEn: String,
        difficulty: RhythmLessonDifficulty,
        timeSignature: TimeSignature,
        subdivision: BeatSubdivision,
        recommendedBPM: Double,
        barsCount: Int,
        barPattern: [RhythmGridStep]
    ) {
        self.id = id
        self.titleZh = titleZh
        self.titleEn = titleEn
        self.subtitleZh = subtitleZh
        self.subtitleEn = subtitleEn
        self.coachingTipZh = coachingTipZh
        self.coachingTipEn = coachingTipEn
        self.difficulty = difficulty
        self.timeSignature = timeSignature
        self.subdivision = subdivision
        self.recommendedBPM = min(max(recommendedBPM, MetronomeKernelConfig.minBPM), MetronomeKernelConfig.maxBPM)
        self.barsCount = max(1, barsCount)
        self.barPattern = barPattern
    }

    public func title(isEnglish: Bool) -> String { isEnglish ? titleEn : titleZh }
    public func subtitle(isEnglish: Bool) -> String { isEnglish ? subtitleEn : subtitleZh }
    public func coachingTip(isEnglish: Bool) -> String { isEnglish ? coachingTipEn : coachingTipZh }

    /// 【业务意图】：计算整套课程期望演奏的总击打点数。
    /// 【边界条件】：单小节命中步数乘以 `barsCount`。
    /// 【副作用】：纯计算。
    public var totalExpectedHits: Int {
        barPattern.filter(\.expectsHit).count * barsCount
    }
}

/// 【职责说明】：内置 8 套双语原创读谱节奏课程目录（基础四分 / 华尔兹 / 反拍八分 / 三连音 / 十六分切分 / 6-8 复拍 / 5-4 奇拍 / 7-8 巴尔干复合拍）。
/// 【设计模式】：静态课程工厂目录（Built-In Lesson Catalog）。
/// 【设计原则】：遵循单一职责原则(SRP)与高可读性构造原则。
public enum BuiltInRhythmLessonCatalog: Sendable {
    public static let allLessons: [RhythmTrainingLesson] = [
        // 1. 4/4 基础四分稳拍（4 小节 = 16 拍）
        makeLesson(
            id: "rhythm_4_4_quarter_anchor",
            titleZh: "四分音符内钟锚定",
            titleEn: "Quarter-Note Pocket Anchor",
            subtitleZh: "4/4 拍 · 均匀稳健落在每一主拍核心点",
            subtitleEn: "4/4 · Lock dead-center onto each steady downbeat pulse",
            coachingTipZh: "聆听主拍的呼吸间隙，避免每次加速冲前（抢拍），保持第 1 拍重心下沉、第 3 拍自然承接。",
            coachingTipEn: "Feel the space between clicks to avoid rushing. Let Beat 1 ground firmly and Beat 3 balance the bar.",
            difficulty: .beginner,
            timeSignature: .fourFour,
            subdivision: .quarter,
            recommendedBPM: 84,
            barsCount: 4,
            hitMask: [true, true, true, true],
            glyphs: ["♩", "♩", "♩", "♩"]
        ),
        // 2. 3/4 维也纳华尔兹律动
        makeLesson(
            id: "rhythm_3_4_waltz_sway",
            titleZh: "三拍子摇曳律动",
            titleEn: "3/4 Waltz Pendulum Sway",
            subtitleZh: "3/4 拍 · 重 - 轻 - 轻圆舞曲摆动",
            subtitleEn: "3/4 · Classic strong–light–light ternary pendulum sway",
            coachingTipZh: "第 1 拍厚重下沉，第 2、3 拍如荡秋千般轻盈掠过，体会三拍循环的圆滑惯性。",
            coachingTipEn: "Lean gently into Beat 1 and let Beats 2 and 3 float upward like a smooth pendulum arc.",
            difficulty: .beginner,
            timeSignature: .threeFour,
            subdivision: .quarter,
            recommendedBPM: 96,
            barsCount: 4,
            hitMask: [true, true, true],
            glyphs: ["♩", "♩", "♩"]
        ),
        // 3. 2/4 呼吸休止控制（一拍打、二拍空）
        makeLesson(
            id: "rhythm_2_4_rest_control",
            titleZh: "休止符内默读控速",
            titleEn: "Silent-Rest Pocket Discipline",
            subtitleZh: "2/4 拍 · 显式敲击与默数休止交替检验内节奏",
            subtitleEn: "2/4 · Alternating active strokes and silent rests test inner clock",
            coachingTipZh: "第 2 拍遇到休止符时身体轻微点头或默数“二”，靠内在韵律而不是等下一声才反应。",
            coachingTipEn: "Count Beat 2 silently inside your body during each rest rather than reacting late to the next downbeat.",
            difficulty: .beginner,
            timeSignature: .twoFour,
            subdivision: .eighth,
            recommendedBPM: 88,
            barsCount: 4,
            hitMask: [true, false, true, true],
            glyphs: ["♪", "𝄽", "♪", "♪"]
        ),
        // 4. 4/4 八分反拍（Backbeat + Upbeat 切分）
        makeLesson(
            id: "rhythm_4_4_eighth_upbeat",
            titleZh: "八分正反拍交错切分",
            titleEn: "Eighth-Note Offbeat Groove",
            subtitleZh: "4/4 拍八分细分 · 激活反拍 “and” 律动敏感度",
            subtitleEn: "4/4 Eighth Sub · Sharpen upbeat '&' pocket and groove lock",
            coachingTipZh: "口中默念“1-and-2-and-3-and-4-and”，反拍切分务必等齐正拍后半程落槌。",
            coachingTipEn: "Subdivide verbally as '1-and-2-and-3-and-4-and'; place every upbeat right in the middle of the beat.",
            difficulty: .intermediate,
            timeSignature: .fourFour,
            subdivision: .eighth,
            recommendedBPM: 92,
            barsCount: 4,
            hitMask: [true, false, true, true, false, true, true, false],
            glyphs: ["♩", "𝄽", "♪", "♪", "𝄽", "♪", "♩", "𝄽"]
        ),
        // 5. 4/4 三连音摇摆切分（Triplet Shuffle）
        makeLesson(
            id: "rhythm_4_4_triplet_shuffle",
            titleZh: "三连音与 Shuffle 摇摆",
            titleEn: "Triplet & Blues Shuffle Feel",
            subtitleZh: "4/4 拍三连音 · 建立 3 等分时间网格直觉",
            subtitleEn: "4/4 Triplet · Build effortless ternary subdivision awareness",
            coachingTipZh: "第一拍均匀走满三连音“1-trip-let”，第二拍切入长短 Shuffle，体验爵士与布鲁斯的弹性张力。",
            coachingTipEn: "Evenly space '1-trip-let' on Beat 1 before leaning into the long–short shuffle skip on Beat 2.",
            difficulty: .intermediate,
            timeSignature: .fourFour,
            subdivision: .triplet,
            recommendedBPM: 78,
            barsCount: 3,
            hitMask: [true, true, true, true, false, true, true, true, true, true, false, true],
            glyphs: ["3", "3", "3", "♪", "𝄽", "♪", "3", "3", "3", "♪", "𝄽", "♪"]
        ),
        // 6. 6/8 复合二拍子（2×3 海洋摇篮律动）
        makeLesson(
            id: "rhythm_6_8_compound_six",
            titleZh: "6/8 复合摇摆六拍",
            titleEn: "6/8 Compound Binary Pulse",
            subtitleZh: "6/8 拍 · 1 与 4 双重心领跑的三连式波动",
            subtitleEn: "6/8 · Dual-anchor ternary compound swing (1-2-3, 4-5-6)",
            coachingTipZh: "将 6 拍感知为两组大三拍（1-2-3 / 4-5-6），第 1 拍最强，第 4 拍次强。",
            coachingTipEn: "Group six pulses into two sweeping threes: strong accent on 1 and secondary lift on 4.",
            difficulty: .intermediate,
            timeSignature: .sixEight,
            subdivision: .quarter,
            recommendedBPM: 108,
            barsCount: 4,
            hitMask: [true, false, true, true, true, false],
            glyphs: ["♩", "𝄽", "♪", "♩", "♪", "𝄽"]
        ),
        // 7. 4/4 十六分前十六/切分密集网格
        makeLesson(
            id: "rhythm_4_4_sixteenth_syncopation",
            titleZh: "十六分切分密集锁定",
            titleEn: "16th-Note Funk Syncopation",
            subtitleZh: "4/4 拍十六分细分 · 高精微时值解析力练习",
            subtitleEn: "4/4 16th Sub · High-resolution rhythmic micro-grid control",
            coachingTipZh: "心中稳定保持 “1-e-and-a”，尤其是 “e” 与 “a” 位置不可滑移成三连音。",
            coachingTipEn: "Keep '1-e-and-a' crisp and mechanical; ensure 'e' and 'a' stay strictly at 25% and 75%.",
            difficulty: .advanced,
            timeSignature: .fourFour,
            subdivision: .sixteenth,
            recommendedBPM: 72,
            barsCount: 3,
            hitMask: [
                true, true, true, false,
                true, false, true, true,
                true, true, false, true,
                true, false, true, false
            ],
            glyphs: [
                "♬", "♬", "♪", "𝄽",
                "♪", "𝄽", "♬", "♬",
                "♬", "♬", "𝄽", "♬",
                "♪", "𝄽", "♪", "𝄽"
            ]
        ),
        // 8. 5/4 与 7/8 复合奇拍（7/8 2+2+3 非对称律动）
        makeLesson(
            id: "rhythm_7_8_balkan_asymmetry",
            titleZh: "7/8 奇拍 2+2+3 分组",
            titleEn: "7/8 Asymmetric (2+2+3) Cycle",
            subtitleZh: "7/8 拍 · 打破对称思维的高级不对称拍循环",
            subtitleEn: "7/8 · Master the 2+2+3 short-short-long asymmetric dance",
            coachingTipZh: "默唱“短-短-长（1-2 · 1-2 · 1-2-3）”，第 1、3、5 拍落点分别定义三组脉冲入口。",
            coachingTipEn: "Think 'short–short–long' (1-2 · 1-2 · 1-2-3) with clean anchors on Beats 1, 3, and 5.",
            difficulty: .advanced,
            timeSignature: .sevenEight,
            subdivision: .quarter,
            recommendedBPM: 124,
            barsCount: 4,
            hitMask: [true, false, true, false, true, false, true],
            glyphs: ["♩", "𝄽", "♩", "𝄽", "♩", "𝄽", "♪"]
        )
    ]

    /// 【业务意图】：按唯一课程 ID 查找对应课程，未知时安全回退第一套基础课程。
    /// 【边界条件】：始终保证返回有效课程。
    /// 【副作用】：纯只读查找。
    public static func lesson(id: String) -> RhythmTrainingLesson {
        allLessons.first { $0.id == id } ?? allLessons[0]
    }

    private static func makeLesson(
        id: String,
        titleZh: String,
        titleEn: String,
        subtitleZh: String,
        subtitleEn: String,
        coachingTipZh: String,
        coachingTipEn: String,
        difficulty: RhythmLessonDifficulty,
        timeSignature: TimeSignature,
        subdivision: BeatSubdivision,
        recommendedBPM: Double,
        barsCount: Int,
        hitMask: [Bool],
        glyphs: [String]
    ) -> RhythmTrainingLesson {
        let accents = timeSignature.defaultAccents
        let stepsPerBeat = subdivision.stepsPerBeat
        let totalSteps = timeSignature.beatsPerBar * stepsPerBeat
        var steps: [RhythmGridStep] = []
        steps.reserveCapacity(totalSteps)

        for idx in 0..<totalSteps {
            let beatIdx = idx / stepsPerBeat
            let subIdx = idx % stepsPerBeat
            let expectsHit = idx < hitMask.count ? hitMask[idx] : (subIdx == 0)
            let accent = subIdx == 0 && beatIdx < accents.count ? accents[beatIdx] : .normal
            let glyph = idx < glyphs.count ? glyphs[idx] : (expectsHit ? subdivision.symbolGlyph : "𝄽")
            steps.append(
                RhythmGridStep(
                    stepIndex: idx,
                    beatIndex: beatIdx,
                    subdivisionIndex: subIdx,
                    expectsHit: expectsHit,
                    accentLevel: expectsHit ? accent : .mute,
                    notationGlyph: glyph
                )
            )
        }

        return RhythmTrainingLesson(
            id: id,
            titleZh: titleZh,
            titleEn: titleEn,
            subtitleZh: subtitleZh,
            subtitleEn: subtitleEn,
            coachingTipZh: coachingTipZh,
            coachingTipEn: coachingTipEn,
            difficulty: difficulty,
            timeSignature: timeSignature,
            subdivision: subdivision,
            recommendedBPM: recommendedBPM,
            barsCount: barsCount,
            barPattern: steps
        )
    }
}
