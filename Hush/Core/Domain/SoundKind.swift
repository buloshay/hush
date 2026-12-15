import Foundation

/// 【职责说明】：定义「Hush · 声屿」支持的所有纯程序化合成环境声源类型，禁止依赖外部版权音频文件。
/// 【设计模式】：策略模式键（Strategy Key），为音频合成策略注册表提供强类型唯一标识。
/// 【设计原则】：遵循开闭原则(OCP)，新增声源类型时仅需扩展枚举值并向注册表注入对应合成策略实现。
public enum SoundKind: String, CaseIterable, Codable, Sendable, Identifiable {
    /// 白噪音（全频段等能量随机噪声）
    case whiteNoise
    /// 粉红噪音（每倍频程衰减 3dB 的温和噪声）
    case pinkNoise
    /// 棕噪音（低频厚重、模拟远瀑或室内风道声）
    case brownNoise
    /// 雨声（随机雨滴脉冲与宽频细雨底噪混合）
    case rain
    /// 海浪（低频噪声经慢速包络调制形成潮汐起伏）
    case oceanWaves
    /// 山风（多频段非周期阵风共振峰呼啸与林梢沙沙声）
    case wind
    /// 篝火（低频木柴轰鸣叠加稀疏高频噼啪爆裂声）
    case campfire
    /// 风铃（受泊松随机风力触发的金属泛音谐振体）
    case windChimes
    /// 雷声（极低频滤波噪声叠加远近衰减包络）
    case thunder
    /// 清晨鸟鸣（多物种林鸟随机鸣叫编排）
    case morningBirds
    /// 夜间蟋蟀与虫鸣（高音脉冲颤音合奏）
    case nightCrickets
    /// 山间溪流（湍流噪声叠加气泡上滑音脉冲）
    case brookStream
    /// 咖啡馆氛围（人声共振峰底噪、瓷杯轻碰与蒸汽丝嘶声）
    case cafeAmbience
    /// 蒸汽火车旅途（四拍钢轨节律、蒸汽喷吐与低沉车厢震动）
    case steamTrain
    /// 万米机舱低鸣（双涡扇谐波与机舱增压稳态白幕）
    case airplaneCabin
    /// 复古机械时钟滴答（擒纵轮异频共振腔交替声响）
    case vintageClock
    /// 安心心跳（呼吸性窦性心律不齐调制的生理双音心搏）
    case heartbeat
    /// 深空长音（多谐波缓慢漂移轨道合成器 Drone）
    case spaceDrone
    /// 颂钵冥想垫（非谐青铜泛音持续揉钵与稀疏敲击）
    case singingBowl
    /// 双耳节拍专注音（左右耳差频诱发脑波节律）
    case binauralBeats
    /// 调音叉套组（支持 432Hz / 440Hz / 528Hz 基准切换三叉共振）
    case tuningForkSet
    /// 颂钵谐波层（非谐青铜泛音列叠加缓慢拍频干涉）
    case harmonicSingingBowl
    /// 水晶共振垫（高纯净石英钵体泛音铺垫与柔光包络）
    case crystalResonancePad

    /// 唯一标识，直接复用枚举原始值。
    public var id: String { rawValue }

    /// 【业务意图】：提供面向用户的中文声源展示名称。
    /// 【边界条件】：无外部输入边界，全部枚举分支显式覆盖。
    /// 【副作用】：纯计算属性，无状态变更或 I/O 副作用。
    public var displayName: String {
        switch self {
        case .whiteNoise:
            return "白噪音"
        case .pinkNoise:
            return "粉红噪音"
        case .brownNoise:
            return "深棕噪音"
        case .rain:
            return "夜雨"
        case .oceanWaves:
            return "海浪"
        case .wind:
            return "山风"
        case .campfire:
            return "篝火"
        case .windChimes:
            return "风铃"
        case .thunder:
            return "远雷"
        case .morningBirds:
            return "清晨鸟鸣"
        case .nightCrickets:
            return "夏夜虫鸣"
        case .brookStream:
            return "山间溪流"
        case .cafeAmbience:
            return "午后咖啡馆"
        case .steamTrain:
            return "蒸汽火车"
        case .airplaneCabin:
            return "万米机舱"
        case .vintageClock:
            return "复古时钟"
        case .heartbeat:
            return "安心心跳"
        case .spaceDrone:
            return "深空长音"
        case .singingBowl:
            return "颂钵冥想"
        case .binauralBeats:
            return "双耳节拍"
        case .tuningForkSet:
            return "调音叉套组"
        case .harmonicSingingBowl:
            return "颂钵谐波层"
        case .crystalResonancePad:
            return "水晶共振垫"
        }
    }

    /// 【业务意图】：提供用于工作室面板展示的声学类别副标题。
    /// 【边界条件】：覆盖全量枚举成员。
    /// 【副作用】：纯计算属性，无副作用。
    public var acousticCategory: String {
        switch self {
        case .whiteNoise, .pinkNoise, .brownNoise:
            return "频谱噪声"
        case .rain, .oceanWaves, .wind, .thunder, .brookStream:
            return "气象与潮汐"
        case .campfire, .windChimes, .vintageClock:
            return "物理共鸣"
        case .morningBirds, .nightCrickets:
            return "自然生灵"
        case .cafeAmbience:
            return "人文空间"
        case .steamTrain, .airplaneCabin:
            return "旅途律动"
        case .heartbeat:
            return "身心节律"
        case .spaceDrone, .singingBowl:
            return "声学冥想"
        case .binauralBeats:
            return "脑波专注"
        case .tuningForkSet, .harmonicSingingBowl, .crystalResonancePad:
            return "声浴调音"
        }
    }

    /// 【业务意图】：提供抽象语义图标标识，供自定义绘图或图标映射层引用。
    /// 【边界条件】：返回系统通用符号键名，UI 渲染层可自由替换为自定义矢量路径。
    /// 【副作用】：纯计算属性，无副作用。
    public var semanticSymbolName: String {
        switch self {
        case .whiteNoise:
            return "waveform"
        case .pinkNoise:
            return "waveform.path.ecg"
        case .brownNoise:
            return "aqi.low"
        case .rain:
            return "cloud.rain"
        case .oceanWaves:
            return "water.waves"
        case .wind:
            return "wind"
        case .campfire:
            return "flame"
        case .windChimes:
            return "bell.and.waves.left.and.right"
        case .thunder:
            return "cloud.bolt"
        case .morningBirds:
            return "bird.fill"
        case .nightCrickets:
            return "moon.haze"
        case .brookStream:
            return "drop.fill"
        case .cafeAmbience:
            return "cup.and.saucer.fill"
        case .steamTrain:
            return "train.side.front.car"
        case .airplaneCabin:
            return "airplane"
        case .vintageClock:
            return "clock.fill"
        case .heartbeat:
            return "heart.fill"
        case .spaceDrone:
            return "circle.hexagongrid.fill"
        case .singingBowl:
            return "dot.radiowaves.left.and.right"
        case .binauralBeats:
            return "headphones"
        case .tuningForkSet:
            return "tuningfork"
        case .harmonicSingingBowl:
            return "circle.circle.fill"
        case .crystalResonancePad:
            return "sparkle"
        }
    }
}
