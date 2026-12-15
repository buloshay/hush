import Foundation

/// 【职责说明】：集中定义「Hush · 声屿」内置精选声景预设目录，提供固定确定性 ID 与均衡的多声层立体声配比。
/// 【设计模式】：静态目录工厂（Static Preset Catalog）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)，所有预设完全基于程序化声源而不含任何外部音频依赖。
public enum BuiltInSoundscapeCatalog {
    /// 内置默认首推声景 ID（「深林雨夜」）
    public static let defaultPresetID = UUID(uuidString: "00000001-0000-4000-8000-000000000001")!
    private static let hearthStudyID = UUID(uuidString: "00000001-0000-4000-8000-000000000002")!
    private static let coastalDawnID = UUID(uuidString: "00000001-0000-4000-8000-000000000003")!
    private static let deepMaskID = UUID(uuidString: "00000001-0000-4000-8000-000000000004")!
    private static let eavesChimesID = UUID(uuidString: "00000001-0000-4000-8000-000000000005")!
    private static let stormIslandID = UUID(uuidString: "00000001-0000-4000-8000-000000000006")!
    private static let morningCreekID = UUID(uuidString: "00000001-0000-4000-8000-000000000007")!
    private static let summerCricketsID = UUID(uuidString: "00000001-0000-4000-8000-000000000008")!
    private static let rainyCafeID = UUID(uuidString: "00000001-0000-4000-8000-000000000009")!
    private static let midnightExpressID = UUID(uuidString: "00000001-0000-4000-8000-000000000010")!
    private static let cloudCruiseFocusID = UUID(uuidString: "00000001-0000-4000-8000-000000000011")!
    private static let stardustZenID = UUID(uuidString: "00000001-0000-4000-8000-000000000012")!

    // 4 套创作者专属高阶声景确定性标识
    private static let polarIceLakeID = UUID(uuidString: "00000002-0000-4000-8000-000000000101")!
    private static let kyotoMossID = UUID(uuidString: "00000002-0000-4000-8000-000000000102")!
    private static let abyssalBathysphereID = UUID(uuidString: "00000002-0000-4000-8000-000000000103")!
    private static let autumnCabinID = UUID(uuidString: "00000002-0000-4000-8000-000000000104")!

    /// 判断给定声景 ID 是否属于创作者包独占解锁声景
    public static func isCreatorExclusive(_ id: UUID) -> Bool {
        creatorExclusiveIDs.contains(id)
    }

    /// 【业务意图】：返回内容包全量校验加载后的全部 26 套内置声景预设（12 套经典基线 + 14 套新增 DSP 调音预设）。
    /// 【边界条件】：始终保留核心 12 套 `presets` 契约不动，向探索页与播放扩展提供全量目录；内容包缺失时优雅回退 `presets`。
    /// 【副作用】：读取已缓存的只读 `HushContentPackRegistry.shared` 目录。
    public static var allExpandedPresets: [Soundscape] {
        let converted = HushContentPackRegistry.shared.catalog.soundscapes.compactMap {
            $0.toDomainSoundscape()
        }
        return converted.isEmpty ? presets : converted
    }

    /// 【业务意图】：按 UUID 检索全量扩容声景预设（覆盖标准 12 套、新增 14 套及 4 套创作者专属预设）。
    /// 【边界条件】：未找到返回 `nil`。
    /// 【副作用】：纯只读。
    public static func expandedPreset(id: UUID) -> Soundscape? {
        if let found = allExpandedPresets.first(where: { $0.id == id }) {
            return found
        }
        return creatorExclusivePresets.first { $0.id == id }
    }

    /// 全部创作者专属声景 ID 集合
    public static let creatorExclusiveIDs: Set<UUID> = [
        polarIceLakeID,
        kyotoMossID,
        abyssalBathysphereID,
        autumnCabinID
    ]

    /// 创作者包独占的 4 套签名多维空间混音预设（不改动免费 12 套 `presets` 基准数量）
    public static var creatorExclusivePresets: [Soundscape] {
        let baseDate = Date(timeIntervalSince1970: 1_730_500_000)
        return [
            Soundscape(
                id: polarIceLakeID,
                name: "极夜冰湖",
                subtitle: "冰封湖畔寒风掠过冰晶微振，辅以 Delta 2.5Hz 深睡波频",
                layers: [
                    SoundLayer(kind: .wind, volume: 0.62, pan: -0.15, tone: 0.36, isMuted: false, sortOrder: 0),
                    SoundLayer(kind: .spaceDrone, volume: 0.46, pan: 0.15, tone: 0.42, isMuted: false, sortOrder: 1),
                    SoundLayer(
                        kind: .binauralBeats,
                        volume: 0.35,
                        pan: 0.0,
                        tone: 0.30,
                        isMuted: false,
                        sortOrder: 2,
                        binauralCarrierHz: 160.0,
                        binauralBeatHz: 2.5
                    )
                ],
                isFavorite: false,
                isBuiltIn: true,
                reverbConfig: .mistyCavern,
                createdAt: baseDate,
                updatedAt: baseDate.addingTimeInterval(400)
            ),
            Soundscape(
                id: kyotoMossID,
                name: "京都雨庭",
                subtitle: "石灯笼檐角细雨点苔，廊下铜铃与山庭石涧浅鸣",
                layers: [
                    SoundLayer(kind: .rain, volume: 0.65, pan: -0.10, tone: 0.50, isMuted: false, sortOrder: 0),
                    SoundLayer(kind: .windChimes, volume: 0.44, pan: 0.28, tone: 0.66, isMuted: false, sortOrder: 1),
                    SoundLayer(kind: .brookStream, volume: 0.52, pan: -0.22, tone: 0.48, isMuted: false, sortOrder: 2)
                ],
                isFavorite: false,
                isBuiltIn: true,
                reverbConfig: .intimateWoodRoom,
                createdAt: baseDate,
                updatedAt: baseDate.addingTimeInterval(300)
            ),
            Soundscape(
                id: abyssalBathysphereID,
                name: "深海声纳舱",
                subtitle: "幽深耐压舱体包覆安心心搏脉动与漂移深空合成声底",
                layers: [
                    SoundLayer(kind: .brownNoise, volume: 0.54, pan: 0.0, tone: 0.30, isMuted: false, sortOrder: 0),
                    SoundLayer(kind: .heartbeat, volume: 0.48, pan: 0.0, tone: 0.40, isMuted: false, sortOrder: 1),
                    SoundLayer(kind: .spaceDrone, volume: 0.52, pan: 0.0, tone: 0.44, isMuted: false, sortOrder: 2)
                ],
                isFavorite: false,
                isBuiltIn: true,
                reverbConfig: .cathedralHall,
                createdAt: baseDate,
                updatedAt: baseDate.addingTimeInterval(200)
            ),
            Soundscape(
                id: autumnCabinID,
                name: "秋林木屋",
                subtitle: "红木老钟擒纵轻敲搭配篝火噼啪，窗外秋风穿林沙沙作响",
                layers: [
                    SoundLayer(kind: .campfire, volume: 0.68, pan: -0.16, tone: 0.52, isMuted: false, sortOrder: 0),
                    SoundLayer(kind: .vintageClock, volume: 0.42, pan: 0.22, tone: 0.50, isMuted: false, sortOrder: 1),
                    SoundLayer(kind: .wind, volume: 0.38, pan: 0.0, tone: 0.44, isMuted: false, sortOrder: 2)
                ],
                isFavorite: false,
                isBuiltIn: true,
                reverbConfig: .intimateWoodRoom,
                createdAt: baseDate,
                updatedAt: baseDate.addingTimeInterval(100)
            )
        ]
    }

    /// 【业务意图】：返回全部内置精品声景预设清单，采用固定基准时间梯度保持初始展示顺序稳定。
    /// 【边界条件】：每套预设均至少包含 3 路调校完备的活跃声层，可直接传入引擎播放与 SwiftData 持久化。
    /// 【副作用】：纯值构造，无副作用。
    public static var presets: [Soundscape] {
        let baseDate = Date(timeIntervalSince1970: 1_730_000_000)

        return [
            Soundscape(
                id: defaultPresetID,
                name: "深林雨夜",
                subtitle: "松涛微风轻拂，细雨穿透枝叶落在林间",
                layers: [
                    SoundLayer(kind: .rain, volume: 0.72, pan: 0.0, tone: 0.54, isMuted: false, sortOrder: 0),
                    SoundLayer(kind: .wind, volume: 0.36, pan: -0.18, tone: 0.44, isMuted: false, sortOrder: 1),
                    SoundLayer(kind: .brownNoise, volume: 0.28, pan: 0.12, tone: 0.36, isMuted: false, sortOrder: 2)
                ],
                isFavorite: true,
                isBuiltIn: true,
                createdAt: baseDate,
                updatedAt: baseDate.addingTimeInterval(600)
            ),
            Soundscape(
                id: hearthStudyID,
                name: "壁炉书房",
                subtitle: "窗外疏雨敲瓦，室内木柴暖炉微爆作响",
                layers: [
                    SoundLayer(kind: .campfire, volume: 0.76, pan: -0.12, tone: 0.58, isMuted: false, sortOrder: 0),
                    SoundLayer(kind: .rain, volume: 0.42, pan: 0.25, tone: 0.38, isMuted: false, sortOrder: 1),
                    SoundLayer(kind: .pinkNoise, volume: 0.20, pan: 0.0, tone: 0.35, isMuted: false, sortOrder: 2)
                ],
                isFavorite: false,
                isBuiltIn: true,
                createdAt: baseDate,
                updatedAt: baseDate.addingTimeInterval(500)
            ),
            Soundscape(
                id: coastalDawnID,
                name: "海岸日出",
                subtitle: "潮汐周期性拍岸，晨风掠过砾石与铜铃",
                layers: [
                    SoundLayer(kind: .oceanWaves, volume: 0.78, pan: 0.0, tone: 0.55, isMuted: false, sortOrder: 0),
                    SoundLayer(kind: .wind, volume: 0.32, pan: -0.22, tone: 0.60, isMuted: false, sortOrder: 1),
                    SoundLayer(kind: .windChimes, volume: 0.26, pan: 0.24, tone: 0.65, isMuted: false, sortOrder: 2)
                ],
                isFavorite: false,
                isBuiltIn: true,
                createdAt: baseDate,
                updatedAt: baseDate.addingTimeInterval(400)
            ),
            Soundscape(
                id: deepMaskID,
                name: "深度白幕",
                subtitle: "纯净频谱屏蔽场，隔绝外界环境杂波干扰",
                layers: [
                    SoundLayer(kind: .pinkNoise, volume: 0.62, pan: 0.0, tone: 0.48, isMuted: false, sortOrder: 0),
                    SoundLayer(kind: .brownNoise, volume: 0.48, pan: 0.0, tone: 0.40, isMuted: false, sortOrder: 1),
                    SoundLayer(kind: .whiteNoise, volume: 0.18, pan: 0.0, tone: 0.45, isMuted: false, sortOrder: 2)
                ],
                isFavorite: false,
                isBuiltIn: true,
                createdAt: baseDate,
                updatedAt: baseDate.addingTimeInterval(300)
            ),
            Soundscape(
                id: eavesChimesID,
                name: "檐下听铃",
                subtitle: "廊檐铜铃随风轻鸣，伴微雨静气凝神",
                layers: [
                    SoundLayer(kind: .windChimes, volume: 0.60, pan: 0.15, tone: 0.62, isMuted: false, sortOrder: 0),
                    SoundLayer(kind: .rain, volume: 0.45, pan: -0.15, tone: 0.46, isMuted: false, sortOrder: 1),
                    SoundLayer(kind: .wind, volume: 0.30, pan: 0.0, tone: 0.48, isMuted: false, sortOrder: 2)
                ],
                isFavorite: false,
                isBuiltIn: true,
                createdAt: baseDate,
                updatedAt: baseDate.addingTimeInterval(200)
            ),
            Soundscape(
                id: stormIslandID,
                name: "风暴孤岛",
                subtitle: "滂沱急雨与远天滚雷交织，深沉涌浪环绕",
                layers: [
                    SoundLayer(kind: .rain, volume: 0.76, pan: 0.0, tone: 0.62, isMuted: false, sortOrder: 0),
                    SoundLayer(kind: .thunder, volume: 0.70, pan: -0.10, tone: 0.48, isMuted: false, sortOrder: 1),
                    SoundLayer(kind: .oceanWaves, volume: 0.50, pan: 0.15, tone: 0.42, isMuted: false, sortOrder: 2)
                ],
                isFavorite: false,
                isBuiltIn: true,
                createdAt: baseDate,
                updatedAt: baseDate.addingTimeInterval(100)
            ),
            Soundscape(
                id: morningCreekID,
                name: "晨光林溪",
                subtitle: "清晨林鸟轮唱于泉石之上，清冽溪水淙淙东流",
                layers: [
                    SoundLayer(kind: .morningBirds, volume: 0.62, pan: -0.12, tone: 0.60, isMuted: false, sortOrder: 0),
                    SoundLayer(kind: .brookStream, volume: 0.68, pan: 0.10, tone: 0.56, isMuted: false, sortOrder: 1),
                    SoundLayer(kind: .wind, volume: 0.24, pan: 0.0, tone: 0.52, isMuted: false, sortOrder: 2)
                ],
                isFavorite: false,
                isBuiltIn: true,
                createdAt: baseDate,
                updatedAt: baseDate.addingTimeInterval(90)
            ),
            Soundscape(
                id: summerCricketsID,
                name: "夏夜听虫",
                subtitle: "竹篱草丛虫声阵阵，山溪微风送来夏夜凉意",
                layers: [
                    SoundLayer(kind: .nightCrickets, volume: 0.58, pan: 0.0, tone: 0.50, isMuted: false, sortOrder: 0),
                    SoundLayer(kind: .brookStream, volume: 0.45, pan: -0.15, tone: 0.44, isMuted: false, sortOrder: 1),
                    SoundLayer(kind: .wind, volume: 0.22, pan: 0.15, tone: 0.42, isMuted: false, sortOrder: 2)
                ],
                isFavorite: false,
                isBuiltIn: true,
                createdAt: baseDate,
                updatedAt: baseDate.addingTimeInterval(80)
            ),
            Soundscape(
                id: rainyCafeID,
                name: "雨后慢咖啡",
                subtitle: "落地窗外檐雨未歇，室内谈笑底噪与挂钟轻摇",
                layers: [
                    SoundLayer(kind: .cafeAmbience, volume: 0.64, pan: 0.0, tone: 0.52, isMuted: false, sortOrder: 0),
                    SoundLayer(kind: .rain, volume: 0.40, pan: -0.22, tone: 0.44, isMuted: false, sortOrder: 1),
                    SoundLayer(kind: .vintageClock, volume: 0.34, pan: 0.25, tone: 0.48, isMuted: false, sortOrder: 2)
                ],
                isFavorite: false,
                isBuiltIn: true,
                createdAt: baseDate,
                updatedAt: baseDate.addingTimeInterval(70)
            ),
            Soundscape(
                id: midnightExpressID,
                name: "午夜蒸汽列车",
                subtitle: "老式卧铺车厢枕轨节律前行，夜雨拍打车窗",
                layers: [
                    SoundLayer(kind: .steamTrain, volume: 0.72, pan: 0.0, tone: 0.48, isMuted: false, sortOrder: 0),
                    SoundLayer(kind: .rain, volume: 0.44, pan: 0.18, tone: 0.42, isMuted: false, sortOrder: 1),
                    SoundLayer(kind: .brownNoise, volume: 0.24, pan: -0.12, tone: 0.35, isMuted: false, sortOrder: 2)
                ],
                isFavorite: false,
                isBuiltIn: true,
                createdAt: baseDate,
                updatedAt: baseDate.addingTimeInterval(60)
            ),
            Soundscape(
                id: cloudCruiseFocusID,
                name: "云端巡航专注",
                subtitle: "万米机舱均匀气压底幕配合 Beta 16Hz 深度心流",
                layers: [
                    SoundLayer(kind: .airplaneCabin, volume: 0.66, pan: 0.0, tone: 0.44, isMuted: false, sortOrder: 0),
                    SoundLayer(
                        kind: .binauralBeats,
                        volume: 0.40,
                        pan: 0.0,
                        tone: 0.32,
                        isMuted: false,
                        sortOrder: 1,
                        binauralCarrierHz: 220.0,
                        binauralBeatHz: 16.0
                    ),
                    SoundLayer(kind: .pinkNoise, volume: 0.20, pan: 0.0, tone: 0.40, isMuted: false, sortOrder: 2)
                ],
                isFavorite: false,
                isBuiltIn: true,
                createdAt: baseDate,
                updatedAt: baseDate.addingTimeInterval(50)
            ),
            Soundscape(
                id: stardustZenID,
                name: "星尘颂钵禅修",
                subtitle: "深空长音配青铜颂钵余振，安心心搏伴 Theta 6Hz 冥想",
                layers: [
                    SoundLayer(kind: .singingBowl, volume: 0.60, pan: 0.0, tone: 0.54, isMuted: false, sortOrder: 0),
                    SoundLayer(kind: .spaceDrone, volume: 0.54, pan: 0.0, tone: 0.46, isMuted: false, sortOrder: 1),
                    SoundLayer(kind: .heartbeat, volume: 0.38, pan: 0.0, tone: 0.40, isMuted: false, sortOrder: 2),
                    SoundLayer(
                        kind: .binauralBeats,
                        volume: 0.34,
                        pan: 0.0,
                        tone: 0.28,
                        isMuted: false,
                        sortOrder: 3,
                        binauralCarrierHz: 180.0,
                        binauralBeatHz: 6.0
                    )
                ],
                isFavorite: false,
                isBuiltIn: true,
                createdAt: baseDate,
                updatedAt: baseDate.addingTimeInterval(40)
            )
        ]
    }
}
