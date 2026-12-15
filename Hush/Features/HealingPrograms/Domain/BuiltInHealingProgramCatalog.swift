import Foundation

/// 【职责说明】：系统内置多日声景疗愈课程目录（4 套精选结构化课程，累计 28 个独立渐进日任务），全部文案与声层配方均为原创设计。
/// 【设计模式】：静态目录目录表（Curated Program Catalog）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)，所有声源均映射到纯程序化合成类型。
public enum BuiltInHealingProgramCatalog: Sendable {
    /// 全部内置结构化多日疗愈课程集合（核心 4 套基线课程，保持存量单测契约）
    public static let programs: [HealingProgram] = [
        deepSleep7Days,
        focusSprint5Days,
        afternoonRestore7Days,
        mindfulDeNoise9Days
    ]

    /// 【业务意图】：返回内容包驱动的全量多日疗愈课程目录（核心 4 套 + 第 16 步新增 5 套共 9 套课程），支持按界面语言返回双语课程文案。
    /// 【边界条件】：若 JSON 包发生降级则回退内建 `programs`。
    /// 【副作用】：纯只读映射。
    public static func allExpandedPrograms(language: HushAppLanguage = .zhHans) -> [HealingProgram] {
        let fromPack = HushContentPackRegistry.shared.catalog.programs.compactMap {
            $0.toDomainProgram(language: language)
        }
        return fromPack.isEmpty ? programs : fromPack
    }

    /// 便捷静态访问全量 9 套中文默认疗愈课程集合
    public static var expandedPrograms: [HealingProgram] {
        allExpandedPrograms(language: .zhHans)
    }

    /// 【业务意图】：根据稳定课程 ID 查找对应课程（覆盖全量 9 套扩容课程）。
    /// 【边界条件】：未找到返回 `nil`。
    /// 【副作用】：纯只读查找。
    public static func program(id: String) -> HealingProgram? {
        allExpandedPrograms().first { $0.id == id } ?? programs.first { $0.id == id }
    }

    // MARK: - 1. 七日深眠重建（7 天）

    private static let deepSleep7Days = HealingProgram(
        id: "deep_sleep_7",
        title: "七日深眠重建",
        subtitle: "从夜雨隔离思绪到 Delta 脑波深沉入梦",
        category: .sleep,
        accentHex: 0x6FB6B8,
        overviewCopy: "遵循「声学屏蔽 → 节律降频 → 深睡过渡」七日阶梯，逐晚降低中高频信息密度并收窄混响空间感，帮助入睡前思绪亢奋的人群重建平稳就寝仪式。",
        days: [
            HealingProgramDay(
                dayIndex: 1,
                title: "第 1 夜 · 粉噪卸甲",
                subtitle: "柔和遮蔽室内细碎环境音",
                guidanceCopy: "今晚不追求立刻入睡，只让温润的粉红噪音与细雨把注意力从白昼琐事上轻轻托起。闭眼感受十次匀缓长呼气，其余交给声音流动。",
                suggestedDurationMinutes: 25,
                layerSpecs: [
                    HealingLayerSpec(kind: .pinkNoise, volume: 0.48, tone: 0.36),
                    HealingLayerSpec(kind: .rain, volume: 0.56, tone: 0.44)
                ],
                reverbConfig: .intimateWoodRoom,
                isSleepSession: true
            ),
            HealingProgramDay(
                dayIndex: 2,
                title: "第 2 夜 · 潮汐同步",
                subtitle: "用海浪长周期牵引呼吸减速",
                guidanceCopy: "海浪涌起时轻吸，潮水退向砾石时慢慢呼空。不必严格计时，只需追随海浪天然的涨落振幅，让心率与夜间节奏接轨。",
                suggestedDurationMinutes: 30,
                layerSpecs: [
                    HealingLayerSpec(kind: .oceanWaves, volume: 0.68, tone: 0.40),
                    HealingLayerSpec(kind: .wind, volume: 0.28, tone: 0.34)
                ],
                reverbConfig: .cathedralHall,
                isSleepSession: true
            ),
            HealingProgramDay(
                dayIndex: 3,
                title: "第 3 夜 · 炉畔余温",
                subtitle: "稳定暖音陪伴肩颈松解",
                guidanceCopy: "木柴缓慢裂响与低频棕噪营造安全的封闭暖意。听见噼啪火星时，试着将双肩向床面沉降一厘米，松开咬紧的后槽牙。",
                suggestedDurationMinutes: 30,
                layerSpecs: [
                    HealingLayerSpec(kind: .brownNoise, volume: 0.42, tone: 0.32),
                    HealingLayerSpec(kind: .campfire, volume: 0.62, tone: 0.46)
                ],
                reverbConfig: .intimateWoodRoom,
                isSleepSession: true
            ),
            HealingProgramDay(
                dayIndex: 4,
                title: "第 4 夜 · 心搏安顿",
                subtitle: "低频心搏与远雷边界感",
                guidanceCopy: "若白天压力余波仍在脑中盘旋，请把听觉焦点放在平缓的生理心跳脉冲上。每一次轻搏都在提醒身体：今夜安全、可以熄火休眠。",
                suggestedDurationMinutes: 35,
                layerSpecs: [
                    HealingLayerSpec(kind: .heartbeat, volume: 0.58, tone: 0.35),
                    HealingLayerSpec(kind: .thunder, volume: 0.34, tone: 0.28),
                    HealingLayerSpec(kind: .rain, volume: 0.46, tone: 0.38)
                ],
                reverbConfig: .mistyCavern,
                isSleepSession: true
            ),
            HealingProgramDay(
                dayIndex: 5,
                title: "第 5 夜 · Theta 初探",
                subtitle: "入眠临界波段与溪流清音",
                guidanceCopy: "佩戴舒适耳机更佳。6 Hz Theta 双耳节拍配合微弱山间溪流，引导大脑从紧张的 Beta 思考态平稳滑入半梦半醒的灰质宁静区。",
                suggestedDurationMinutes: 35,
                layerSpecs: [
                    HealingLayerSpec(kind: .brookStream, volume: 0.50, tone: 0.40),
                    HealingLayerSpec(kind: .binauralBeats, volume: 0.32, tone: 0.30, binauralCarrierHz: 144.0, binauralBeatHz: 6.0)
                ],
                reverbConfig: .intimateWoodRoom,
                isSleepSession: true
            ),
            HealingProgramDay(
                dayIndex: 6,
                title: "第 6 夜 · 夜虫星空",
                subtitle: "空旷田野的低刺激自然背景",
                guidanceCopy: "稀疏而有秩序的夏夜虫鸣构建出远方纵深感，大脑无需分析任何语言或旋律线索，自然而然减少前额叶自我审查。",
                suggestedDurationMinutes: 40,
                layerSpecs: [
                    HealingLayerSpec(kind: .nightCrickets, volume: 0.46, tone: 0.42),
                    HealingLayerSpec(kind: .brownNoise, volume: 0.44, tone: 0.26)
                ],
                reverbConfig: .cathedralHall,
                isSleepSession: true
            ),
            HealingProgramDay(
                dayIndex: 7,
                title: "第 7 夜 · Delta 深潭",
                subtitle: "超低频率闭环深睡巩固",
                guidanceCopy: "最后一步将全频段亮度降至最柔和区间，以 2.5 Hz Delta 节拍叠合极暗棕噪音，伴随预设末尾自动柔和淡出，祝你整夜安眠。",
                suggestedDurationMinutes: 45,
                layerSpecs: [
                    HealingLayerSpec(kind: .brownNoise, volume: 0.52, tone: 0.24),
                    HealingLayerSpec(kind: .oceanWaves, volume: 0.44, tone: 0.30),
                    HealingLayerSpec(kind: .binauralBeats, volume: 0.30, tone: 0.25, binauralCarrierHz: 112.0, binauralBeatHz: 2.5)
                ],
                reverbConfig: .intimateWoodRoom,
                isSleepSession: true
            )
        ]
    )

    // MARK: - 2. 五日深度专注冲刺（5 天）

    private static let focusSprint5Days = HealingProgram(
        id: "focus_sprint_5",
        title: "五日专注力冲刺",
        subtitle: "从 25 分钟抗干扰切入到 60 分钟深度心流",
        category: .focus,
        accentHex: 0xE8A85A,
        overviewCopy: "为需要高强度交付方案、编码或备考的人群设计。通过五天逐步拉长专注区间并切换从遮蔽粉噪到 Beta 节拍声场，帮助大脑稳定进入无干扰心流状态。",
        days: [
            HealingProgramDay(
                dayIndex: 1,
                title: "第 1 日 · 划定边界",
                subtitle: "25 分钟经典番茄起步",
                guidanceCopy: "在开表前只明确一件必须推进的小目标。用细腻白噪音与稳定微雨切断周遭突兀响动，前五分钟允许自己缓慢起跑。",
                suggestedDurationMinutes: 25,
                layerSpecs: [
                    HealingLayerSpec(kind: .rain, volume: 0.58, tone: 0.56),
                    HealingLayerSpec(kind: .whiteNoise, volume: 0.28, tone: 0.44)
                ],
                reverbConfig: .off,
                isSleepSession: false
            ),
            HealingProgramDay(
                dayIndex: 2,
                title: "第 2 日 · 律动节拍器",
                subtitle: "机械钟摆建立时间密度",
                guidanceCopy: "复古擒纵机构的均匀滴答声赋予工作节奏以物理刻度，配合咖啡馆温和低频人声雾幕，非常适合起草结构大纲或代码重构。",
                suggestedDurationMinutes: 35,
                layerSpecs: [
                    HealingLayerSpec(kind: .vintageClock, volume: 0.44, tone: 0.52),
                    HealingLayerSpec(kind: .cafeAmbience, volume: 0.50, tone: 0.48)
                ],
                reverbConfig: .intimateWoodRoom,
                isSleepSession: false
            ),
            HealingProgramDay(
                dayIndex: 3,
                title: "第 3 日 · Alpha 清晰窗口",
                subtitle: "10 Hz 稳定放松警觉态",
                guidanceCopy: "中段常常伴随疲惫与刷手机冲动。开启 10 Hz Alpha 节拍与溪水声景，不急不躁维持清明注意力，完成一次 45 分钟不中断输出。",
                suggestedDurationMinutes: 45,
                layerSpecs: [
                    HealingLayerSpec(kind: .brookStream, volume: 0.54, tone: 0.58),
                    HealingLayerSpec(kind: .binauralBeats, volume: 0.36, tone: 0.40, binauralCarrierHz: 210.0, binauralBeatHz: 10.0)
                ],
                reverbConfig: .intimateWoodRoom,
                isSleepSession: false
            ),
            HealingProgramDay(
                dayIndex: 4,
                title: "第 4 日 · 列车巡航心流",
                subtitle: "长途稳态驱动解决难题",
                guidanceCopy: "蒸汽列车恒定的四拍钢轨韵律能有效抑制拖延微焦虑。把最难啃的问题摊开在眼前，跟随行进声一路向前推进 50 分钟。",
                suggestedDurationMinutes: 50,
                layerSpecs: [
                    HealingLayerSpec(kind: .steamTrain, volume: 0.58, tone: 0.50),
                    HealingLayerSpec(kind: .pinkNoise, volume: 0.32, tone: 0.38)
                ],
                reverbConfig: .off,
                isSleepSession: false
            ),
            HealingProgramDay(
                dayIndex: 5,
                title: "第 5 日 · Beta 全速收官",
                subtitle: "60 分钟终极冲刺交付",
                guidanceCopy: "结合 16 Hz 清晰 Beta 双耳节拍与极简深海棕噪底衬，将听觉干扰压缩到极限，专注完成本周关键成果的收尾与复盘。",
                suggestedDurationMinutes: 60,
                layerSpecs: [
                    HealingLayerSpec(kind: .brownNoise, volume: 0.46, tone: 0.45),
                    HealingLayerSpec(kind: .binauralBeats, volume: 0.38, tone: 0.42, binauralCarrierHz: 240.0, binauralBeatHz: 16.0)
                ],
                reverbConfig: .off,
                isSleepSession: false
            )
        ]
    )

    // MARK: - 3. 七日午后能量恢复（7 天）

    private static let afternoonRestore7Days = HealingProgram(
        id: "afternoon_restore_7",
        title: "七日午后能量恢复",
        subtitle: "20 分钟声学能量小憩与认知刷新",
        category: .restoration,
        accentHex: 0x7EC89B,
        overviewCopy: "专为午饭后困倦或长会议间隙打造。不依赖过量咖啡因，每天用 15~25 分钟自然高频唤醒声场与 Theta/Alpha 过渡声景，轻盈重启下午工作力。",
        days: [
            HealingProgramDay(
                dayIndex: 1,
                title: "第 1 日 · 林间晴光",
                subtitle: "晨鸟与风铃轻度唤醒感官",
                guidanceCopy: "闭眼仰靠十五分钟，听稀疏鸟鸣与微风穿林。既不惊醒困顿，又在明亮的空气质感里把午后浊气一扫而空。",
                suggestedDurationMinutes: 15,
                layerSpecs: [
                    HealingLayerSpec(kind: .morningBirds, volume: 0.56, tone: 0.62),
                    HealingLayerSpec(kind: .windChimes, volume: 0.30, tone: 0.54)
                ],
                reverbConfig: .cathedralHall,
                isSleepSession: false
            ),
            HealingProgramDay(
                dayIndex: 2,
                title: "第 2 日 · 云端客舱闭目",
                subtitle: "平稳低鸣隔绝办公嘈杂",
                guidanceCopy: "加压客舱浑厚的屏蔽噪音就像一段不受打扰的短途航班。设定 20 分钟小憩，在落地般的温和静谧里恢复注意带宽。",
                suggestedDurationMinutes: 20,
                layerSpecs: [
                    HealingLayerSpec(kind: .airplaneCabin, volume: 0.60, tone: 0.42),
                    HealingLayerSpec(kind: .pinkNoise, volume: 0.25, tone: 0.38)
                ],
                reverbConfig: .off,
                isSleepSession: true
            ),
            HealingProgramDay(
                dayIndex: 3,
                title: "第 3 日 · 泉畔冷萃",
                subtitle: "高频气泡冲击疲劳钝感",
                guidanceCopy: "山涧泉水的清脆声波对视觉疲劳尤其有效。摘下眼镜望向远处，只单纯数着气泡上浮破裂的声音二十分钟。",
                suggestedDurationMinutes: 20,
                layerSpecs: [
                    HealingLayerSpec(kind: .brookStream, volume: 0.66, tone: 0.68),
                    HealingLayerSpec(kind: .morningBirds, volume: 0.34, tone: 0.58)
                ],
                reverbConfig: .intimateWoodRoom,
                isSleepSession: false
            ),
            HealingProgramDay(
                dayIndex: 4,
                title: "第 4 日 · Theta 20 分能量盹",
                subtitle: "浅度修复不致睡沉起晕",
                guidanceCopy: "刚好卡在深睡之前的 7 Hz 临界共振，搭配缓慢潮汐，唤醒后无睡醒惯性，适合连续用脑后的中场快速补能。",
                suggestedDurationMinutes: 20,
                layerSpecs: [
                    HealingLayerSpec(kind: .oceanWaves, volume: 0.52, tone: 0.44),
                    HealingLayerSpec(kind: .binauralBeats, volume: 0.34, tone: 0.36, binauralCarrierHz: 168.0, binauralBeatHz: 7.0)
                ],
                reverbConfig: .intimateWoodRoom,
                isSleepSession: true
            ),
            HealingProgramDay(
                dayIndex: 5,
                title: "第 5 日 · 檐下阵雨",
                subtitle: "清冽空气感焕活思绪",
                guidanceCopy: "听中高频微调偏亮的新雨拍打屋檐，随后推窗深吸几口气，带着湿润清新重新接手下午待办。",
                suggestedDurationMinutes: 20,
                layerSpecs: [
                    HealingLayerSpec(kind: .rain, volume: 0.64, tone: 0.64),
                    HealingLayerSpec(kind: .wind, volume: 0.32, tone: 0.52)
                ],
                reverbConfig: .intimateWoodRoom,
                isSleepSession: false
            ),
            HealingProgramDay(
                dayIndex: 6,
                title: "第 6 日 · 颂钵余韵校准",
                subtitle: "青铜泛音消除会议烦躁",
                guidanceCopy: "刚刚经历高压沟通？青铜颂钵舒展的长音与少量山风可以把紧绷的耳膜和心绪重新拉回中正。",
                suggestedDurationMinutes: 18,
                layerSpecs: [
                    HealingLayerSpec(kind: .singingBowl, volume: 0.58, tone: 0.52),
                    HealingLayerSpec(kind: .wind, volume: 0.26, tone: 0.42)
                ],
                reverbConfig: .cathedralHall,
                isSleepSession: false
            ),
            HealingProgramDay(
                dayIndex: 7,
                title: "第 7 日 · 咖啡馆重启序曲",
                subtitle: "温和社交底噪回归行动力",
                guidanceCopy: "用轻快咖啡馆氛围叠加清晰 Alpha 11 Hz 声波，结束能量整备，丝滑衔接到下午的创作状态。",
                suggestedDurationMinutes: 25,
                layerSpecs: [
                    HealingLayerSpec(kind: .cafeAmbience, volume: 0.54, tone: 0.58),
                    HealingLayerSpec(kind: .binauralBeats, volume: 0.30, tone: 0.40, binauralCarrierHz: 200.0, binauralBeatHz: 11.0)
                ],
                reverbConfig: .intimateWoodRoom,
                isSleepSession: false
            )
        ]
    )

    // MARK: - 4. 九日心灵降噪冥想（9 天）

    private static let mindfulDeNoise9Days = HealingProgram(
        id: "mindful_denoise_9",
        title: "九日心灵降噪冥想",
        subtitle: "从感官觉察到空灵星海的深度静观之旅",
        category: .mindfulness,
        accentHex: 0xB89CE8,
        overviewCopy: "九天由表入里的正念声学陪伴。从分辨风吹与雨水纹理的「单感官锚定」，逐步深入颂钵泛音与太空长音营造的宏大包络，练习与情绪和平共处。",
        days: [
            HealingProgramDay(
                dayIndex: 1,
                title: "第 1 日 · 听见雨的层次",
                subtitle: "练习识别底噪与雨滴质感",
                guidanceCopy: "坐姿端正但无需僵硬。辨认细雨底幕与随机坠落的雨滴瞬间，一旦发现念头飘走，温柔标定「飘走」再回到雨声之中。",
                suggestedDurationMinutes: 12,
                layerSpecs: [HealingLayerSpec(kind: .rain, volume: 0.60, tone: 0.54)],
                reverbConfig: .intimateWoodRoom
            ),
            HealingProgramDay(
                dayIndex: 2,
                title: "第 2 日 · 观风来去",
                subtitle: "呼吸与阵风起伏共鸣",
                guidanceCopy: "情绪正如山风，有聚有散。感受低频风声在耳畔流过，既不追逐阵风加强，也不抗拒风势减弱。",
                suggestedDurationMinutes: 15,
                layerSpecs: [
                    HealingLayerSpec(kind: .wind, volume: 0.58, tone: 0.48),
                    HealingLayerSpec(kind: .pinkNoise, volume: 0.25, tone: 0.40)
                ],
                reverbConfig: .mistyCavern
            ),
            HealingProgramDay(
                dayIndex: 3,
                title: "第 3 日 · 木火与微光",
                subtitle: "倾听当下的温暖驻留",
                guidanceCopy: "想象夜晚坐在林间木屋中取暖，把散乱在外的人际与未来计划拉回到自己这具安稳呼吸着的身体之内。",
                suggestedDurationMinutes: 15,
                layerSpecs: [
                    HealingLayerSpec(kind: .campfire, volume: 0.58, tone: 0.50),
                    HealingLayerSpec(kind: .nightCrickets, volume: 0.30, tone: 0.46)
                ],
                reverbConfig: .intimateWoodRoom
            ),
            HealingProgramDay(
                dayIndex: 4,
                title: "第 4 日 · 心搏之内",
                subtitle: "觉察生命本身的恒常律动",
                guidanceCopy: "安静观察自己当下真实的心率与胸腹起伏。低沉心跳与远雨提醒着我们：此时此刻活着与呼吸本身已足够完整。",
                suggestedDurationMinutes: 18,
                layerSpecs: [
                    HealingLayerSpec(kind: .heartbeat, volume: 0.56, tone: 0.38),
                    HealingLayerSpec(kind: .rain, volume: 0.36, tone: 0.38)
                ],
                reverbConfig: .intimateWoodRoom
            ),
            HealingProgramDay(
                dayIndex: 5,
                title: "第 5 日 · 风铃惊醒觉知",
                subtitle: "利用随机铃音召回游走思绪",
                guidanceCopy: "每当金属管风铃在空旷谷风中随机清响，把它当作正念的温柔唤醒钟，重新检查自己的姿势与当下专注。",
                suggestedDurationMinutes: 18,
                layerSpecs: [
                    HealingLayerSpec(kind: .windChimes, volume: 0.48, tone: 0.56),
                    HealingLayerSpec(kind: .brookStream, volume: 0.42, tone: 0.48)
                ],
                reverbConfig: .cathedralHall
            ),
            HealingProgramDay(
                dayIndex: 6,
                title: "第 6 日 · 颂钵共振场",
                subtitle: "沉浸在无边青铜泛音之中",
                guidanceCopy: "让颂钵低沉而绵长的正弦谐波包裹整座声场，不评判大脑中涌现的念头好坏，只让声音把空间感撑开。",
                suggestedDurationMinutes: 20,
                layerSpecs: [
                    HealingLayerSpec(kind: .singingBowl, volume: 0.62, tone: 0.50),
                    HealingLayerSpec(kind: .brownNoise, volume: 0.24, tone: 0.32)
                ],
                reverbConfig: .cathedralHall
            ),
            HealingProgramDay(
                dayIndex: 7,
                title: "第 7 日 · Theta 静观深处",
                subtitle: "5 Hz 深层直觉平静窗口",
                guidanceCopy: "极轻量太空长音垫托 5 Hz Theta 双耳节拍，进入最纯粹的内观静默练习，适合解决内耗与深度接纳。",
                suggestedDurationMinutes: 22,
                layerSpecs: [
                    HealingLayerSpec(kind: .spaceDrone, volume: 0.48, tone: 0.44),
                    HealingLayerSpec(kind: .binauralBeats, volume: 0.32, tone: 0.34, binauralCarrierHz: 136.1, binauralBeatHz: 5.0)
                ],
                reverbConfig: .mistyCavern
            ),
            HealingProgramDay(
                dayIndex: 8,
                title: "第 8 日 · 雨霁初晴鸟语",
                subtitle: "从深沉接纳走向轻盈开放",
                guidanceCopy: "听山间细溪流动与林鸟和鸣，体验情绪过境之后的清透心境——不抓紧、不留恋，随声音自然焕新。",
                suggestedDurationMinutes: 20,
                layerSpecs: [
                    HealingLayerSpec(kind: .morningBirds, volume: 0.50, tone: 0.58),
                    HealingLayerSpec(kind: .brookStream, volume: 0.50, tone: 0.54)
                ],
                reverbConfig: .cathedralHall
            ),
            HealingProgramDay(
                dayIndex: 9,
                title: "第 9 日 · 星云无界收官",
                subtitle: "自由觉察与日常携带平静",
                guidanceCopy: "九日练习至此圆满。D Lydian 漂移长音与轻微颂钵余韵交织出无边界的声景星海，愿这份定力随你步入每一天。",
                suggestedDurationMinutes: 25,
                layerSpecs: [
                    HealingLayerSpec(kind: .spaceDrone, volume: 0.52, tone: 0.48),
                    HealingLayerSpec(kind: .singingBowl, volume: 0.42, tone: 0.50),
                    HealingLayerSpec(kind: .oceanWaves, volume: 0.34, tone: 0.40)
                ],
                reverbConfig: .cathedralHall
            )
        ]
    )
}
