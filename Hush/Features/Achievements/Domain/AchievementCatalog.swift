import Foundation

/// 【职责说明】：内置 30 枚完整成就徽章静态目录表，涵盖专注、连胜、声景设计、呼吸训练、疗愈计划及晨昏/故事六大维度。
/// 【设计模式】：静态目录工厂（Catalog Registry）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)，所有文案为原创中文成就叙事。
public enum AchievementCatalog: Sendable {
    /// 全量 30 枚成就徽章定义清单
    public static let all: [AchievementDefinition] = [
        // 1. 专注维度（6）
        AchievementDefinition(
            id: .firstFocus,
            title: "初入静境",
            subtitle: "点亮声屿后的第一次完整专注",
            unlockCriteriaText: "完成 1 次完整专注计时",
            category: .focus,
            tier: .bronze,
            targetValue: 1,
            emblemVariant: 0
        ),
        AchievementDefinition(
            id: .focus5,
            title: "微光成林",
            subtitle: "心流开始形成可信赖的日常轨道",
            unlockCriteriaText: "累计完成 5 次专注计时",
            category: .focus,
            tier: .silver,
            targetValue: 5,
            emblemVariant: 1
        ),
        AchievementDefinition(
            id: .focus25,
            title: "深潜行者",
            subtitle: "二十五次安静落锚，噪声已难近身",
            unlockCriteriaText: "累计完成 25 次专注计时",
            category: .focus,
            tier: .gold,
            targetValue: 25,
            emblemVariant: 2
        ),
        AchievementDefinition(
            id: .focus100,
            title: "百炼钟鸣",
            subtitle: "百轮不缀的笃定与沉潜力量",
            unlockCriteriaText: "累计完成 100 次专注计时",
            category: .focus,
            tier: .obsidian,
            targetValue: 100,
            emblemVariant: 3
        ),
        AchievementDefinition(
            id: .focus100Min,
            title: "百分钟静思",
            subtitle: "攒下一段足以彻底改变输出质量的纯粹时间",
            unlockCriteriaText: "累计专注时长达到 100 分钟",
            category: .focus,
            tier: .silver,
            targetValue: 100,
            emblemVariant: 1
        ),
        AchievementDefinition(
            id: .focus1000Min,
            title: "千分铸屿",
            subtitle: "你在声波深处为自己修筑起一座安静岛屿",
            unlockCriteriaText: "累计专注时长达到 1,000 分钟",
            category: .focus,
            tier: .obsidian,
            targetValue: 1_000,
            emblemVariant: 3
        ),

        // 2. 连胜维度（4）
        AchievementDefinition(
            id: .streak3,
            title: "三日拾光",
            subtitle: "连续三天在同一片声景里落座",
            unlockCriteriaText: "连续专注天数达到 3 天",
            category: .streak,
            tier: .bronze,
            targetValue: 3,
            emblemVariant: 0
        ),
        AchievementDefinition(
            id: .streak7,
            title: "七日连胜",
            subtitle: "一整周的专注习惯已初具雏形",
            unlockCriteriaText: "连续专注天数达到 7 天",
            category: .streak,
            tier: .silver,
            targetValue: 7,
            emblemVariant: 1
        ),
        AchievementDefinition(
            id: .streak21,
            title: "三周契约",
            subtitle: "二十一天自然而然地回到声屿工作室",
            unlockCriteriaText: "连续专注天数达到 21 天",
            category: .streak,
            tier: .gold,
            targetValue: 21,
            emblemVariant: 2
        ),
        AchievementDefinition(
            id: .streak30,
            title: "月度守夜人",
            subtitle: "整月未曾间断的精神锚点与定力",
            unlockCriteriaText: "连续专注天数达到 30 天",
            category: .streak,
            tier: .obsidian,
            targetValue: 30,
            emblemVariant: 3
        ),

        // 3. 声景与声音设计维度（5）
        AchievementDefinition(
            id: .favorite3,
            title: "声景收藏家",
            subtitle: "为偏爱的环境声音标定专属星标",
            unlockCriteriaText: "收藏至少 3 套声景预设",
            category: .soundscape,
            tier: .bronze,
            targetValue: 3,
            emblemVariant: 0
        ),
        AchievementDefinition(
            id: .customSoundscape1,
            title: "声场策展人",
            subtitle: "亲手混调出第一座只属于自己的环境声景",
            unlockCriteriaText: "保存 1 套自定义混音声景",
            category: .soundscape,
            tier: .silver,
            targetValue: 1,
            emblemVariant: 1
        ),
        AchievementDefinition(
            id: .customSoundscape5,
            title: "声景建筑师",
            subtitle: "五种情境声场随心切换自如",
            unlockCriteriaText: "保存 5 套自定义混音声景",
            category: .soundscape,
            tier: .gold,
            targetValue: 5,
            emblemVariant: 2
        ),
        AchievementDefinition(
            id: .customSound1,
            title: "声音设计师",
            subtitle: "踏入合成器与 DSP 调音室雕琢专属纹理",
            unlockCriteriaText: "在「声音设计工作室」保存 1 个自定义声音",
            category: .soundscape,
            tier: .silver,
            targetValue: 1,
            emblemVariant: 1
        ),
        AchievementDefinition(
            id: .customSound5,
            title: "声学炼金师",
            subtitle: "熟稔 EQ、动态与空间化打造个人音源库",
            unlockCriteriaText: "在「声音设计工作室」保存 5 个自定义声音",
            category: .soundscape,
            tier: .gold,
            targetValue: 5,
            emblemVariant: 2
        ),

        // 4. 呼吸训练维度（3）
        AchievementDefinition(
            id: .firstBreathing,
            title: "调息初醒",
            subtitle: "第一次用节律光晕校准迷走神经",
            unlockCriteriaText: "完成 1 次呼吸引导训练",
            category: .breathing,
            tier: .bronze,
            targetValue: 1,
            emblemVariant: 0
        ),
        AchievementDefinition(
            id: .breathingCycles30,
            title: "三十周汐",
            subtitle: "三十轮有觉察的深长呼与吸",
            unlockCriteriaText: "累计完成 30 轮呼吸周期",
            category: .breathing,
            tier: .silver,
            targetValue: 30,
            emblemVariant: 1
        ),
        AchievementDefinition(
            id: .breathingMaster,
            title: "呼吸大师",
            subtitle: "胸腹间自然流淌着稳如汐流的节律",
            unlockCriteriaText: "累计完成 120 轮呼吸周期或 15 次完整呼吸训练",
            category: .breathing,
            tier: .obsidian,
            targetValue: 120,
            emblemVariant: 3
        ),

        // 5. 多日疗愈计划维度（3）
        AchievementDefinition(
            id: .programDay1,
            title: "序章启程",
            subtitle: "在结构化多日疗愈计划中落定第一笔打卡",
            unlockCriteriaText: "完成任意疗愈计划的第 1 天打卡",
            category: .program,
            tier: .bronze,
            targetValue: 1,
            emblemVariant: 0
        ),
        AchievementDefinition(
            id: .programDays5,
            title: "循声渐进",
            subtitle: "五日阶梯稳步推进，感知日渐澄明",
            unlockCriteriaText: "全平台累计完成 5 个疗愈计划课程日",
            category: .program,
            tier: .silver,
            targetValue: 5,
            emblemVariant: 1
        ),
        AchievementDefinition(
            id: .programCompleted1,
            title: "全卷圆满",
            subtitle: "走完一套完整多日疗愈计划的每一日",
            unlockCriteriaText: "圆满完成任意 1 套完整多日疗愈计划",
            category: .program,
            tier: .gold,
            targetValue: 1,
            emblemVariant: 2
        ),
        AchievementDefinition(
            id: .programGraduate2,
            title: "双轨修习者",
            subtitle: "打通两套系统化声学课程，建立昼夜平衡节律",
            unlockCriteriaText: "圆满完成 2 套多日疗愈计划",
            category: .program,
            tier: .silver,
            targetValue: 2,
            emblemVariant: 1
        ),
        AchievementDefinition(
            id: .programGraduate4,
            title: "声景学院派",
            subtitle: "四门多日课程全数结业，谙熟睡眠、专注与减压配比",
            unlockCriteriaText: "圆满完成 4 套多日疗愈计划",
            category: .program,
            tier: .gold,
            targetValue: 4,
            emblemVariant: 2
        ),
        AchievementDefinition(
            id: .programGraduateAll,
            title: "大满贯领航人",
            subtitle: "完成八套及以上多日疗愈计划的终极声学修习勋章",
            unlockCriteriaText: "圆满完成 8 套多日疗愈计划",
            category: .program,
            tier: .obsidian,
            targetValue: 8,
            emblemVariant: 3
        ),

        // 6. 晨昏仪式、安眠与睡前故事维度（6）
        AchievementDefinition(
            id: .earlyBird,
            title: "晨曦先声",
            subtitle: "在清晨万物苏醒时率先点亮一盏静灯",
            unlockCriteriaText: "在清晨 05:00 ~ 08:30 完成 1 次练习会话",
            category: .ritual,
            tier: .silver,
            targetValue: 1,
            emblemVariant: 1
        ),
        AchievementDefinition(
            id: .nightOwl,
            title: "星夜独行",
            subtitle: "深夜未眠时的冷静陪伴与精神护栏",
            unlockCriteriaText: "在深夜 22:30 ~ 次日 03:30 完成 1 次练习会话",
            category: .ritual,
            tier: .silver,
            targetValue: 1,
            emblemVariant: 2
        ),
        AchievementDefinition(
            id: .sleepVoyager5,
            title: "云端安眠客",
            subtitle: "五次安心伴眠淡出，托付每一夜好梦",
            unlockCriteriaText: "完成 5 次睡眠定时陪伴会话",
            category: .ritual,
            tier: .gold,
            targetValue: 5,
            emblemVariant: 3
        ),
        AchievementDefinition(
            id: .storyListener1,
            title: "灯下听书人",
            subtitle: "熄灯后完整听读第一篇睡前故事或放松引导",
            unlockCriteriaText: "完整完成 1 篇睡前故事或放松引导",
            category: .ritual,
            tier: .bronze,
            targetValue: 1,
            emblemVariant: 0
        ),
        AchievementDefinition(
            id: .storyListener5,
            title: "夜屿藏书阁",
            subtitle: "五个夜晚的故事微光叠合，织就温暖枕边仪式",
            unlockCriteriaText: "累计完成 5 篇睡前故事或放松引导",
            category: .ritual,
            tier: .gold,
            targetValue: 5,
            emblemVariant: 2
        ),
        AchievementDefinition(
            id: .relaxationGuide3,
            title: "松弛解结师",
            subtitle: "熟练运用三次身体扫描与肌肉渐进松弛安顿神经",
            unlockCriteriaText: "累计完成 3 篇身体扫描或放松引导脚本",
            category: .ritual,
            tier: .silver,
            targetValue: 3,
            emblemVariant: 1
        ),
        AchievementDefinition(
            id: .firstSoundBath,
            title: "初试泛音声浴",
            subtitle: "置身于调音叉与青铜共振声场中的首次深度疗愈",
            unlockCriteriaText: "完成 1 次多阶段声浴调音疗愈会话",
            category: .program,
            tier: .bronze,
            targetValue: 1,
            emblemVariant: 0
        ),
        AchievementDefinition(
            id: .soundBathResonator5,
            title: "铜钵谐振守望者",
            subtitle: "五次踏入水晶与颂钵叠加的泛音场域校频归心",
            unlockCriteriaText: "累计完成 5 次声浴调音疗愈会话",
            category: .program,
            tier: .silver,
            targetValue: 5,
            emblemVariant: 2
        ),
        AchievementDefinition(
            id: .harmonicAlchemist,
            title: "432Hz 共振炼金术",
            subtitle: "在完整小时的泛音与调音疗愈里彻底卸除紧绷感",
            unlockCriteriaText: "累计完成 60 分钟声浴调音疗愈时长",
            category: .ritual,
            tier: .gold,
            targetValue: 60,
            emblemVariant: 3
        )
    ]

    /// 按枚举快速索引查找静态定义
    public static func definition(for id: AchievementID) -> AchievementDefinition? {
        all.first { $0.id == id }
    }
}
