import Foundation

/// 【职责说明】：声音设计工作室的四维宏观合成器参数集（0.0 ~ 1.0 归一化），以统一数据契约控制 20 种异构合成器的实时物理发声特性。
/// 【设计模式】：通用参数向量（Uniform Normalized Macro Vector），避免每种合成器膨胀大量互斥字段。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)，`0.5` 代表各合成器经校准的原厂标准默认值。
public struct SoundDesignParameterSet: Codable, Equatable, Hashable, Sendable {
    /// 第一宏参（通常映射事件密度 / 周期速度 / 中心频率）
    public var param0: Double
    /// 第二宏参（通常映射底床厚度 / 浪花比例 / 音高基准偏移）
    public var param1: Double
    /// 第三宏参（通常映射瞬态起伏速率 / 空间立体宽度 / 谐波比例）
    public var param2: Double
    /// 第四宏参（通常映射高频点缀颗粒 / 闪辉光泽 / 空气呼吸）
    public var param3: Double

    /// 原厂中位默认参数集（所有宏参均处于校准中心 `0.5`）
    public static let neutral = SoundDesignParameterSet(param0: 0.5, param1: 0.5, param2: 0.5, param3: 0.5)

    /// 【业务意图】：构建并钳位四维合成器微观发声宏参数集。
    /// 【边界条件】：所有值限定于 `0.0...1.0`，非有限值自动回落 `0.5`。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        param0: Double = 0.5,
        param1: Double = 0.5,
        param2: Double = 0.5,
        param3: Double = 0.5
    ) {
        self.param0 = Self.clamp(param0)
        self.param1 = Self.clamp(param1)
        self.param2 = Self.clamp(param2)
        self.param3 = Self.clamp(param3)
    }

    /// 【业务意图】：按槽位索引读取或修改指定宏参数（0~3）。
    /// 【边界条件】：越界索引安全返回 `0.5` 或忽略写入。
    /// 【副作用】：下标写入修改对应字段并自动钳位。
    public subscript(slot index: Int) -> Double {
        get {
            switch index {
            case 0: return param0
            case 1: return param1
            case 2: return param2
            case 3: return param3
            default: return 0.5
            }
        }
        set {
            let clamped = Self.clamp(newValue)
            switch index {
            case 0: param0 = clamped
            case 1: param1 = clamped
            case 2: param2 = clamped
            case 3: param3 = clamped
            default: break
            }
        }
    }

    private static func clamp(_ value: Double) -> Double {
        let safe = value.isFinite ? value : 0.5
        return min(max(safe, 0.0), 1.0)
    }
}

/// 【职责说明】：描述声音设计界面中单个旋钮/推子的业务名称与左右端点声学语义标注。
/// 【设计模式】：视图元数据描述符（UI Parameter Descriptor）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct SoundDesignParameterDescriptor: Identifiable, Equatable, Sendable {
    /// 稳定标识
    public let id: Int
    /// 对应 `SoundDesignParameterSet` 槽位索引（0~3）
    public let slotIndex: Int
    /// 参数名称（如「雨滴密度」、「海浪周期」）
    public let title: String
    /// 左端点最小值语义描述（如「稀疏」、「慢潮」）
    public let minLabel: String
    /// 右端点最大值语义描述（如「骤密」、「急浪」）
    public let maxLabel: String
    /// 默认基准值（通常 0.5）
    public let defaultValue: Double

    /// 【业务意图】：构建合成参数控件元数据描述对象。
    /// 【边界条件】：无外部状态依赖。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        slotIndex: Int,
        title: String,
        minLabel: String,
        maxLabel: String,
        defaultValue: Double = 0.5
    ) {
        self.id = slotIndex
        self.slotIndex = slotIndex
        self.title = title
        self.minLabel = minLabel
        self.maxLabel = maxLabel
        self.defaultValue = defaultValue
    }
}

/// 【职责说明】：集中维护全套 20 种合成器各自独有的 4 维发声参数语义目录，供「声音设计工作室」按声源动态渲染旋钮阵列。
/// 【设计模式】：静态目录策略映射（Descriptor Catalog）。
/// 【设计原则】：遵循开闭原则(OCP)与单一职责原则(SRP)。
public enum SoundDesignProfileCatalog {
    /// 【业务意图】：查询指定 `SoundKind` 的 4 项专属发声调校参数说明。
    /// 【边界条件】：100% 覆盖 `SoundKind.allCases` 全部分支。
    /// 【副作用】：纯只读映射，无副作用。
    public static func descriptors(for kind: SoundKind) -> [SoundDesignParameterDescriptor] {
        switch kind {
        case .rain:
            return [
                SoundDesignParameterDescriptor(slotIndex: 0, title: "雨滴密度", minLabel: "疏落微雨", maxLabel: "骤密檐雨"),
                SoundDesignParameterDescriptor(slotIndex: 1, title: "雨幕厚度", minLabel: "清透薄纱", maxLabel: "绵密水帘"),
                SoundDesignParameterDescriptor(slotIndex: 2, title: "阵雨起伏", minLabel: "平缓稳态", maxLabel: "风驱波动"),
                SoundDesignParameterDescriptor(slotIndex: 3, title: "水花脆度", minLabel: "闷润落叶", maxLabel: "清亮水泡")
            ]
        case .oceanWaves:
            return [
                SoundDesignParameterDescriptor(slotIndex: 0, title: "海浪周期", minLabel: "舒缓长潮", maxLabel: "频密拍岸"),
                SoundDesignParameterDescriptor(slotIndex: 1, title: "碎浪白沫", minLabel: "深海静涌", maxLabel: "浪花四溅"),
                SoundDesignParameterDescriptor(slotIndex: 2, title: "海岸宽度", minLabel: "聚焦海湾", maxLabel: "广角斜浪"),
                SoundDesignParameterDescriptor(slotIndex: 3, title: "远海深潜", minLabel: "浅滩轻波", maxLabel: "厚重深涌")
            ]
        case .campfire:
            return [
                SoundDesignParameterDescriptor(slotIndex: 0, title: "木柴噼啪率", minLabel: "微火余烬", maxLabel: "松枝连爆"),
                SoundDesignParameterDescriptor(slotIndex: 1, title: "暖炉轰鸣", minLabel: "轻烟细焰", maxLabel: "熊熊热浪"),
                SoundDesignParameterDescriptor(slotIndex: 2, title: "火舌摇曳", minLabel: "稳静炭床", maxLabel: "跳跃气流"),
                SoundDesignParameterDescriptor(slotIndex: 3, title: "火星清脆度", minLabel: "厚实低爆", maxLabel: "爽脆火花")
            ]
        case .windChimes:
            return [
                SoundDesignParameterDescriptor(slotIndex: 0, title: "微风敲击率", minLabel: "偶发独响", maxLabel: "连串轻鸣"),
                SoundDesignParameterDescriptor(slotIndex: 1, title: "余韵延音", minLabel: "短促清脆", maxLabel: "悠长回荡"),
                SoundDesignParameterDescriptor(slotIndex: 2, title: "音阶音高移位", minLabel: "低沉大铜", maxLabel: "清亮细铝"),
                SoundDesignParameterDescriptor(slotIndex: 3, title: "金属泛音光泽", minLabel: "纯净基音", maxLabel: "闪耀倍音")
            ]
        case .morningBirds:
            return [
                SoundDesignParameterDescriptor(slotIndex: 0, title: "鸣唱活跃度", minLabel: "稀疏孤鸣", maxLabel: "晨林喧闹"),
                SoundDesignParameterDescriptor(slotIndex: 1, title: "音区移位", minLabel: "低吟鸠鸣", maxLabel: "高亢柳莺"),
                SoundDesignParameterDescriptor(slotIndex: 2, title: "林间声场", minLabel: "近景树枝", maxLabel: "阔景林海"),
                SoundDesignParameterDescriptor(slotIndex: 3, title: "晨雾风声", minLabel: "澄净无风", maxLabel: "林梢微息")
            ]
        case .singingBowl:
            return [
                SoundDesignParameterDescriptor(slotIndex: 0, title: "敲击频次", minLabel: "纯揉钵态", maxLabel: "禅意常叩"),
                SoundDesignParameterDescriptor(slotIndex: 1, title: "余振延音", minLabel: "凝练收尾", maxLabel: "绵延空谷"),
                SoundDesignParameterDescriptor(slotIndex: 2, title: "颂钵口径", minLabel: "大号深钵", maxLabel: "灵巧高钵"),
                SoundDesignParameterDescriptor(slotIndex: 3, title: "青铜泛音比", minLabel: "温润浑厚", maxLabel: "晶莹金属")
            ]
        case .whiteNoise, .pinkNoise, .brownNoise:
            return [
                SoundDesignParameterDescriptor(slotIndex: 0, title: "频谱倾斜", minLabel: "低频饱满", maxLabel: "全频锐利"),
                SoundDesignParameterDescriptor(slotIndex: 1, title: "柔和包络感", minLabel: "稳定恒常", maxLabel: "微澜呼吸"),
                SoundDesignParameterDescriptor(slotIndex: 2, title: "左右去相关", minLabel: "凝实居中", maxLabel: "环绕包裹"),
                SoundDesignParameterDescriptor(slotIndex: 3, title: "空气光泽", minLabel: "暗夜柔幕", maxLabel: "通透白幕")
            ]
        case .wind, .thunder, .brookStream:
            return [
                SoundDesignParameterDescriptor(slotIndex: 0, title: "流动速率", minLabel: "慢速缓流", maxLabel: "急湍呼啸"),
                SoundDesignParameterDescriptor(slotIndex: 1, title: "低频体量", minLabel: "轻盈飘渺", maxLabel: "厚实深沉"),
                SoundDesignParameterDescriptor(slotIndex: 2, title: "事件动态度", minLabel: "静谧底床", maxLabel: "瞬态跃动"),
                SoundDesignParameterDescriptor(slotIndex: 3, title: "水汽/风梢高频", minLabel: "远景低哑", maxLabel: "近景清晰")
            ]
        case .nightCrickets, .cafeAmbience, .steamTrain, .airplaneCabin:
            return [
                SoundDesignParameterDescriptor(slotIndex: 0, title: "事件节奏密", minLabel: "疏朗留白", maxLabel: "忙碌紧凑"),
                SoundDesignParameterDescriptor(slotIndex: 1, title: "空间环境底声", minLabel: "聚焦前景", maxLabel: "浓郁氛围"),
                SoundDesignParameterDescriptor(slotIndex: 2, title: "声景机械/群体感", minLabel: "柔和孤远", maxLabel: "饱满丰富"),
                SoundDesignParameterDescriptor(slotIndex: 3, title: "细节清亮度", minLabel: "温吞柔和", maxLabel: "细腻分明")
            ]
        case .vintageClock, .heartbeat:
            return [
                SoundDesignParameterDescriptor(slotIndex: 0, title: "节拍速率微调", minLabel: "舒缓沉着", maxLabel: "轻快清晰"),
                SoundDesignParameterDescriptor(slotIndex: 1, title: "腔体/胸腔共鸣", minLabel: "单薄干脆", maxLabel: "浑厚实木"),
                SoundDesignParameterDescriptor(slotIndex: 2, title: "冲击瞬态感", minLabel: "轻柔抚触", maxLabel: "质感饱满"),
                SoundDesignParameterDescriptor(slotIndex: 3, title: "环境微底音", minLabel: "极静纯粹", maxLabel: "细腻陪伴")
            ]
        case .spaceDrone, .binauralBeats, .tuningForkSet, .harmonicSingingBowl, .crystalResonancePad:
            return [
                SoundDesignParameterDescriptor(slotIndex: 0, title: "基准音高 / 拍频速率", minLabel: "432Hz 沉静", maxLabel: "528Hz 透亮"),
                SoundDesignParameterDescriptor(slotIndex: 1, title: "共振腔体厚度", minLabel: "轻盈悬浮", maxLabel: "沉稳厚重"),
                SoundDesignParameterDescriptor(slotIndex: 2, title: "立体空间拍频", minLabel: "凝聚居中", maxLabel: "宽域流转"),
                SoundDesignParameterDescriptor(slotIndex: 3, title: "高次泛音微光", minLabel: "纯音沉潜", maxLabel: "柔和星尘")
            ]
        }
    }
}
