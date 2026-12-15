import Foundation

/// 【职责说明】：定义成就徽章所属维度分组，用于收藏馆筛选与视觉徽章母题差异化绘制。
/// 【设计模式】：分类枚举（Achievement Category Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public enum AchievementCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    /// 专注历程与累计深潜里程碑
    case focus
    /// 连续专注连胜节奏
    case streak
    /// 声景收藏与声音实验室创作
    case soundscape
    /// 呼吸引导训练成就
    case breathing
    /// 多日疗愈计划推进
    case program
    /// 晨昏作息与深度伴眠仪式
    case ritual

    public var id: String { rawValue }

    /// 【业务意图】：返回中文类别名称。
    /// 【边界条件】：覆盖全部分支。
    /// 【副作用】：纯只读。
    public var displayName: String {
        switch self {
        case .focus:
            return "专注"
        case .streak:
            return "连胜"
        case .soundscape:
            return "声景"
        case .breathing:
            return "呼吸"
        case .program:
            return "疗愈"
        case .ritual:
            return "节律"
        }
    }
}

/// 【职责说明】：定义成就徽章稀有度阶梯，影响 Canvas 几何边框、光泽与配色渲染。
/// 【设计模式】：阶梯视觉规格枚举（Tier Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum AchievementTier: String, Codable, CaseIterable, Sendable {
    /// 青铜入门印记
    case bronze
    /// 雾银进阶印记
    case silver
    /// 暖琥珀尊享印记
    case gold
    /// 黑曜石典藏大成印记
    case obsidian

    /// 【业务意图】：返回阶梯中文标签。
    /// 【边界条件】：覆盖全部枚举。
    /// 【副作用】：纯只读。
    public var displayName: String {
        switch self {
        case .bronze:
            return "初阶"
        case .silver:
            return "进阶"
        case .gold:
            return "金辉"
        case .obsidian:
            return "典藏"
        }
    }
}

/// 【职责说明】：系统内置 30 枚成就徽章唯一标识符枚举，与纯函数判定引擎一对一严格对应。
/// 【设计模式】：强类型标识符枚举（Typed Identifier Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与编译期全枚举覆盖检查。
public enum AchievementID: String, CaseIterable, Codable, Identifiable, Sendable {
    // 专注维度（6）
    case firstFocus
    case focus5
    case focus25
    case focus100
    case focus100Min
    case focus1000Min

    // 连胜维度（4）
    case streak3
    case streak7
    case streak21
    case streak30

    // 声景与声音设计维度（5）
    case favorite3
    case customSoundscape1
    case customSoundscape5
    case customSound1
    case customSound5

    // 呼吸维度（3）
    case firstBreathing
    case breathingCycles30
    case breathingMaster

    // 疗愈计划维度（6）
    case programDay1
    case programDays5
    case programCompleted1
    case programGraduate2
    case programGraduate4
    case programGraduateAll

    // 晨昏作息、伴眠与故事引导维度（6）
    case earlyBird
    case nightOwl
    case sleepVoyager5
    case storyListener1
    case storyListener5
    case relaxationGuide3

    // 声浴与调音疗愈维度（3）
    case firstSoundBath
    case soundBathResonator5
    case harmonicAlchemist

    public var id: String { rawValue }
}

/// 【职责说明】：单枚成就徽章的静态目录定义与程序化图腾变体配置。
/// 【设计模式】：不可变元数据描述对象（Badge Descriptor）。
/// 【设计原则】：遵循单一职责原则(SRP)与 `Sendable` 并发安全规范。
public struct AchievementDefinition: Identifiable, Equatable, Hashable, Sendable {
    /// 成就唯一 ID
    public let id: AchievementID
    /// 徽章中文称号
    public let title: String
    /// 一句话叙事评语
    public let subtitle: String
    /// 清晰的未解锁条件引导文案
    public let unlockCriteriaText: String
    /// 所属分类
    public let category: AchievementCategory
    /// 徽章阶梯稀有度
    public let tier: AchievementTier
    /// 达标目标数值（用于进度条展示）
    public let targetValue: Int
    /// 程序化 Canvas 绘制图腾序号（0...3）
    public let emblemVariant: Int

    /// 【业务意图】：构造一枚完整的成就静态定义。
    /// 【边界条件】：`targetValue` 至少为 `1`。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        id: AchievementID,
        title: String,
        subtitle: String,
        unlockCriteriaText: String,
        category: AchievementCategory,
        tier: AchievementTier,
        targetValue: Int,
        emblemVariant: Int = 0
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.unlockCriteriaText = unlockCriteriaText
        self.category = category
        self.tier = tier
        self.targetValue = max(1, targetValue)
        self.emblemVariant = emblemVariant
    }
}

/// 【职责说明】：SwiftData 持久化记录的已解锁成就印记实体。
/// 【设计模式】：值语义解锁记录（Unlock Record DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct AchievementUnlockRecord: Identifiable, Codable, Equatable, Sendable {
    /// 已解锁成就标识
    public let achievementID: AchievementID
    /// 首次解锁时间戳
    public let unlockedAt: Date
    /// 是否已完成前端弹窗/震动庆祝展示
    public var hasBeenCelebrated: Bool

    public var id: String { achievementID.rawValue }

    /// 【业务意图】：构造一条成就解锁档案记录。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        achievementID: AchievementID,
        unlockedAt: Date = Date(),
        hasBeenCelebrated: Bool = false
    ) {
        self.achievementID = achievementID
        self.unlockedAt = unlockedAt
        self.hasBeenCelebrated = hasBeenCelebrated
    }
}

/// 【职责说明】：向 UI 成就收藏馆展示的单枚徽章实时状态快照（当前完成度 + 是否已点亮）。
/// 【设计模式】：表现快照值对象（Presentation Progress Snapshot）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct AchievementProgressSnapshot: Identifiable, Equatable, Sendable {
    /// 静态徽章定义
    public let definition: AchievementDefinition
    /// 当前已累计进度值（已钳位至 `0...targetValue`）
    public let currentValue: Int
    /// 若已解锁则返回解锁时间，否则为 `nil`
    public let unlockedAt: Date?

    public var id: AchievementID { definition.id }

    /// 是否已达成解锁条件
    public var isUnlocked: Bool { unlockedAt != nil }

    /// 归一化达成比例（0.0 ~ 1.0）
    public var progressRatio: Double {
        if isUnlocked { return 1.0 }
        return min(max(Double(currentValue) / Double(definition.targetValue), 0.0), 1.0)
    }

    /// 【业务意图】：构造单项成就展示快照。
    /// 【边界条件】：当前进度限制在 `0...definition.targetValue`。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        definition: AchievementDefinition,
        currentValue: Int,
        unlockedAt: Date?
    ) {
        self.definition = definition
        self.currentValue = min(max(0, currentValue), definition.targetValue)
        self.unlockedAt = unlockedAt
    }
}

/// 【职责说明】：为纯函数成就判定引擎提供全部无副作用输入数据集。
/// 【设计模式】：查询参数聚合对象（Evaluator Input DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与可测试性原则。
public struct AchievementEvaluationInput: Sendable {
    /// 全量历史会话（专注 / 睡眠 / 呼吸）
    public let sessions: [FocusSession]
    /// 全量声景集合
    public let soundscapes: [Soundscape]
    /// 全量自定义声音配方
    public let customSounds: [CustomSound]
    /// 用户疗愈计划进度档案
    public let programRecords: [ProgramEnrollmentRecord]
    /// 系统内置疗愈课程全集
    public let programs: [HealingProgram]
    /// 已完整完成读/听的睡前故事篇数
    public let completedStoriesCount: Int
    /// 已完整完成的放松/身体扫描引导脚本篇数
    public let completedRelaxationScriptsCount: Int

    /// 【业务意图】：构造成就评估输入快照。
    /// 【边界条件】：所有集合允许为空（冷启动全零态势），故事与脚本完成数默认为 0 以保持既有测试接口兼容。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        sessions: [FocusSession] = [],
        soundscapes: [Soundscape] = [],
        customSounds: [CustomSound] = [],
        programRecords: [ProgramEnrollmentRecord] = [],
        programs: [HealingProgram] = [],
        completedStoriesCount: Int = 0,
        completedRelaxationScriptsCount: Int = 0
    ) {
        self.sessions = sessions
        self.soundscapes = soundscapes
        self.customSounds = customSounds
        self.programRecords = programRecords
        self.programs = programs
        self.completedStoriesCount = max(0, completedStoriesCount)
        self.completedRelaxationScriptsCount = max(0, completedRelaxationScriptsCount)
    }
}
