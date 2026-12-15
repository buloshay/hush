import Foundation

/// 【职责说明】：无状态确定性 PRNG（SplitMix64），确保同一自然日种子在不同终端算得完全相同的每日电台曲目与导语序列。
/// 【设计模式】：确定性伪随机数生成器（Deterministic SplitMix64）。
/// 【设计原则】：遵循单一职责原则(SRP)与纯算法零外部时钟隐式依赖原则。
public struct DeterministicSplitMix64: Sendable {
    private var state: UInt64

    public init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    public mutating func nextUInt64() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    public mutating func nextInt(upperBound: Int) -> Int {
        guard upperBound > 1 else { return 0 }
        return Int(nextUInt64() % UInt64(upperBound))
    }
}

/// 【职责说明】：每日混音电台核心算法编排引擎：确定性日期种子编排 24 小时节目单、原创 DJ 文学导语与手点电台多因子打分推荐。
/// 【设计模式】：无状态策略编排引擎（Stateless Curator Engine）。
/// 【设计原则】：遵循单一职责原则(SRP)与高可测试性原则。
public enum DailyRadioScheduleEngine: Sendable {
    /// 【业务意图】：依据公历年-月-日计算同一日全球一致的 `YYYY-MM-DD` 键与确定性 64 位整数种子。
    /// 【边界条件】：忽略时分秒波动；允许测试注入指定 `Calendar`。
    /// 【副作用】：纯计算。
    public static func dateKeyAndSeed(
        for date: Date,
        calendar: Calendar = .current
    ) -> (dateKey: String, seed: UInt64) {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 2026
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        let key = String(format: "%04d-%02d-%02d", y, m, d)
        let packed = UInt64(y) &* 10_000 &+ UInt64(m) &* 100 &+ UInt64(d)
        var rng = DeterministicSplitMix64(seed: packed ^ 0x4855_5241_4449_4F31)
        return (key, rng.nextUInt64())
    }

    /// 【业务意图】：依据当天确定性种子从声景库构建 24 小时不间断轮播节目单，确保相邻时段不重复且贴合昼夜作息气候。
    /// 【边界条件】：当 `soundscapes` 为空时自动回退采用 `BuiltInSoundscapeCatalog.presets` 保障总有完整 24 小时节目单。
    /// 【副作用】：纯计算，无副作用。
    public static func buildDailySchedule(
        for date: Date = Date(),
        soundscapes: [SoundscapePackItem] = HushContentPackRegistry.shared.catalog.soundscapes,
        calendar: Calendar = .current
    ) -> DailyRadioSchedule {
        let pool: [SoundscapePackItem] = soundscapes.isEmpty
            ? BuiltInSoundscapeCatalog.presets.map {
                SoundscapePackItem(
                    id: $0.id,
                    name: LocalizedStringPair(zhHans: $0.name, en: HushBilingualContentCatalog.soundscapeTitle(for: $0, language: .en)),
                    subtitle: LocalizedStringPair(zhHans: $0.subtitle, en: HushBilingualContentCatalog.soundscapeSubtitle(for: $0, language: .en)),
                    scenarios: [.deepFocus, .relaxation],
                    recommendedMinutes: 30,
                    isCreatorExclusive: false,
                    reverbConfig: $0.reverbConfig ?? .off,
                    layers: $0.layers.filter { !$0.isMuted }.map {
                        SoundscapePackLayerDTO(kind: $0.kind.rawValue, volume: $0.volume, pan: $0.pan, tone: $0.tone, binauralCarrierHz: $0.binauralCarrierHz, binauralBeatHz: $0.binauralBeatHz, dspConfig: $0.dspConfig)
                    }
                )
            }
            : soundscapes

        let (dateKey, seed) = dateKeyAndSeed(for: date, calendar: calendar)
        var rng = DeterministicSplitMix64(seed: seed)

        let noteTemplate = openingNoteCatalog[rng.nextInt(upperBound: openingNoteCatalog.count)]
        let freqBandLabel = String(format: "%.1f MHz", 88.1 + Double(seed % 190) * 0.1)
        let openingNote = RadioDJOpeningNote(
            dateKey: dateKey,
            stationCode: "HUSH · \(freqBandLabel)",
            titleZh: noteTemplate.titleZh,
            titleEn: noteTemplate.titleEn,
            monologZh: noteTemplate.monologZh,
            monologEn: noteTemplate.monologEn,
            moodTagZh: noteTemplate.moodTagZh,
            moodTagEn: noteTemplate.moodTagEn
        )

        var tracks: [RadioTrackItem] = []
        tracks.reserveCapacity(24)
        var previousID: UUID?

        for hour in 0..<24 {
            let circadian = RadioCircadianSlot.forHour(hour)
            let preferredTags = Set(circadian.recommendedScenarios)

            // 筛选贴合本时段气候标签的候选声景并打分洗牌
            var candidates = pool.filter { item in
                !item.scenarios.filter { preferredTags.contains($0) }.isEmpty
            }
            if candidates.count < 2 {
                candidates = pool
            }

            let nonRepeating = candidates.filter { $0.id != previousID }
            let finalPool = nonRepeating.isEmpty ? candidates : nonRepeating
            let picked = finalPool[rng.nextInt(upperBound: finalPool.count)]
            previousID = picked.id

            let domain = picked.toDomainSoundscape()
            let deterministicLayers: [SoundLayer] = (domain?.layers ?? []).enumerated().map { layerIdx, layer in
                SoundLayer(
                    id: deterministicTrackUUID(
                        seed: seed ^ (UInt64(layerIdx + 1) &* 0x9E37_79B9_7F4A_7C15),
                        hour: hour
                    ),
                    kind: layer.kind,
                    volume: layer.volume,
                    pan: layer.pan,
                    tone: layer.tone,
                    isMuted: layer.isMuted,
                    sortOrder: layer.sortOrder,
                    binauralCarrierHz: layer.binauralCarrierHz,
                    binauralBeatHz: layer.binauralBeatHz,
                    designParams: layer.designParams,
                    dspConfig: layer.dspConfig,
                    customSoundID: layer.customSoundID,
                    customSoundName: layer.customSoundName
                )
            }
            let curatorPairs = curatorLines(for: circadian)
            let curator = curatorPairs[rng.nextInt(upperBound: curatorPairs.count)]

            tracks.append(
                RadioTrackItem(
                    id: deterministicTrackUUID(seed: seed, hour: hour),
                    hourSlot: hour,
                    circadianSlot: circadian,
                    soundscapeID: picked.id,
                    titleZh: picked.name.zhHans,
                    titleEn: picked.name.en,
                    subtitleZh: picked.subtitle.zhHans,
                    subtitleEn: picked.subtitle.en,
                    curatorLineZh: curator.zh,
                    curatorLineEn: curator.en,
                    durationMinutes: max(15, min(60, picked.recommendedMinutes)),
                    layers: deterministicLayers,
                    reverbConfig: picked.reverbConfig
                )
            )
        }

        return DailyRadioSchedule(
            dateKey: dateKey,
            seed: seed,
            openingNote: openingNote,
            tracks: tracks
        )
    }

    /// 【业务意图】：根据手动选择的「心情」与「期望声源」即时加权算法排序并组装个性化连续播放曲目列表。
    /// 【边界条件】：若用户点选了在预设里未包含的稀缺声源，自动将对应声源的柔化独奏声层注入合成曲目兜底，保证一定听得到期望声源。
    /// 【副作用】：纯计算，无副作用。
    public static func buildManualPlaylist(
        request: ManualRadioRequest,
        soundscapes: [SoundscapePackItem] = HushContentPackRegistry.shared.catalog.soundscapes
    ) -> [RadioTrackItem] {
        let desiredSet = Set(request.desiredSounds)
        let moodSet = Set(request.mood.preferredKinds)

        let scored: [(item: SoundscapePackItem, score: Int)] = soundscapes.map { item in
            let kinds = Set(item.soundKinds)
            let desiredMatches = kinds.intersection(desiredSet).count * 12
            let moodMatches = kinds.intersection(moodSet).count * 5
            let scenarioBonus = (request.mood == .nocturnalDream && item.scenarios.contains(.sleep)) ? 4 : 0
            return (item, desiredMatches + moodMatches + scenarioBonus)
        }
        .sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return lhs.item.recommendedMinutes < rhs.item.recommendedMinutes
        }

        let pickedItems = Array(scored.prefix(request.preferredTrackCount).map(\.item))
        var result: [RadioTrackItem] = []

        for (idx, item) in pickedItems.enumerated() {
            var layers = item.toDomainSoundscape()?.layers ?? []
            // 若用户勾选了特定期望声源（如“鸟鸣”）但最高分预设中缺少该层，温和混入 35% 比例以满足个性化请求
            let presentKinds = Set(layers.map(\.kind))
            for desiredKind in request.desiredSounds where !presentKinds.contains(desiredKind) {
                layers.append(
                    SoundLayer(
                        kind: desiredKind,
                        volume: 0.35,
                        pan: idx.isMultiple(of: 2) ? -0.15 : 0.15,
                        tone: 0.48,
                        isMuted: false,
                        sortOrder: layers.count
                    )
                )
            }

            let circadian: RadioCircadianSlot = request.mood == .nocturnalDream ? .midnightSlumber : .afternoonFlow
            result.append(
                RadioTrackItem(
                    hourSlot: idx,
                    circadianSlot: circadian,
                    soundscapeID: item.id,
                    titleZh: item.name.zhHans,
                    titleEn: item.name.en,
                    subtitleZh: item.subtitle.zhHans,
                    subtitleEn: item.subtitle.en,
                    curatorLineZh: "手动调台 · \(request.mood.displayTitle(isEnglish: false))专属混音单元",
                    curatorLineEn: "Custom Tuned · \(request.mood.displayTitle(isEnglish: true)) flow unit",
                    durationMinutes: item.recommendedMinutes,
                    layers: layers,
                    reverbConfig: item.reverbConfig
                )
            )
        }
        return result
    }

    // MARK: - 私有数据与确定性辅助

    private static func deterministicTrackUUID(seed: UInt64, hour: Int) -> UUID {
        var rng = DeterministicSplitMix64(seed: seed ^ UInt64(hour &+ 100))
        let a = UInt32(truncatingIfNeeded: rng.nextUInt64())
        let b = UInt16(truncatingIfNeeded: rng.nextUInt64())
        let c = (UInt16(truncatingIfNeeded: rng.nextUInt64()) & 0x0FFF) | 0x4000
        let d = (UInt16(truncatingIfNeeded: rng.nextUInt64()) & 0x3FFF) | 0x8000
        let e = rng.nextUInt64() & 0xFFFF_FFFF_FFFF
        let hex = String(format: "%08X-%04X-%04X-%04X-%012llX", a, b, c, d, e)
        return UUID(uuidString: hex) ?? UUID()
    }

    private static let openingNoteCatalog: [(titleZh: String, titleEn: String, monologZh: String, monologEn: String, moodTagZh: String, moodTagEn: String)] = [
        (
            "檐角初霁 · 声屿早班电台",
            "After Rain at the Eaves",
            "欢迎回到声屿调频。今天的世界或许仍有些仓促，但在这里，每一滴雨水与每一缕风声都已经为你按昼夜节律排好次序，你只需把注意力交还给手边的事。",
            "Welcome back to Hush FM. The outer world moves in a hurry, yet inside this frequency every drop of rain and drift of wind is sequenced for your calmest hours.",
            "清冽松风 · 心流稳定",
            "Crisp Pine · Steady Flow"
        ),
        (
            "琥珀微灯 · 静夜信号台",
            "Amber Filament Dispatch",
            "信号灯已经点亮。今日算法为你挑选了由浅入深的自然共振轨迹，让清晨轻巧唤醒、午后稳健隔离喧嚣，入夜时悄然化作伴眠潮汐。",
            "The amber filament is warm and live. Today's deterministic arc opens softly at dawn, seals distractions by midday, and dissolves into ocean tides past dusk.",
            "暖光书房 · 无痕过渡",
            "Warm Study · Seamless Blend"
        ),
        (
            "林海长波 · 全天候声场站",
            "Timberline Wave Station",
            "有些日子适合把窗关严听雨，有些日子适合让山林鸟鸣穿堂而过。今天这组 24 小时声景链条已就位，陪你安安静静渡过每一个整点。",
            "Some days ask for rain-muted shutters; others invite mountain breeze and distant birdsong across the desk. Twenty-four hours of continuous tone await.",
            "森林呼吸 · 昼夜循行",
            "Forest Breath · Circadian Arc"
        ),
        (
            "弦外之境 · 青铜频段广播",
            "Overtone Horizon Broadcast",
            "在所有复杂的日程表之外，替自己留出一条只流淌声波与微光的电台轨道。无需选歌，直接按下播放，让声音自动衔接你的专注与休憩。",
            "Keep one steady acoustic frequency running quietly beside your daily calendar. Press play once and let seamless crossfades carry work into rest.",
            "泛音共鸣 · 轻柔护航",
            "Harmonic Resonance · Gentle Escort"
        ),
        (
            "潮汐时刻表 · 水汽电台",
            "Tidal Timetable Radio",
            "远处的海浪与山涧溪流从未停止过计算时间的脚步。今天从第一杯热茶到深夜熄灯，我们替你守候整整二十四轮声学潮汐。",
            "Coastal swells and alpine streams measure time more gently than digital clocks. From first kettle to lights-out, today's cycle is tuned and ready.",
            "山涧微澜 · 专注护城河",
            "Brook Drift · Quiet Moat"
        )
    ]

    private static func curatorLines(for slot: RadioCircadianSlot) -> [(zh: String, en: String)] {
        switch slot {
        case .dawnAwakening:
            return [
                ("晨光初透，清风与林声缓缓推开新的一天。", "First daylight softening across woodland canopies."),
                ("温和醒神频段，唤醒感官而绝不惊扰清晨的宁静。", "Gentle morning luminance tuning perception without haste.")
            ]
        case .morningFocus:
            return [
                ("高密度屏障底噪就绪，为深度思考筑起静音墙。", "Dense broadband masking calibrated for uninterrupted deep flow."),
                ("稳态谐波与细腻水幕并置，托住午前黄金工作小时。", "Balanced tonal curtains supporting peak morning clarity.")
            ]
        case .middayDrift:
            return [
                ("把目光暂时从屏幕挪开，听一会儿光阴缓慢滑落的声音。", "Step away from glare for twenty unhurried acoustic minutes."),
                ("温和微澜铺底，帮助交感神经悄然放缓心率节拍。", "Soft atmospheric textures letting afternoon tension uncoil.")
            ]
        case .afternoonFlow:
            return [
                ("稳重低频托底，平稳渡过午后容易分神的时间谷底。", "Grounded low-band warmth lifting you past the midday dip."),
                ("木火余温与适度立体空间感，延续灵感的第二次爬升。", "Hearth warmth and airy spatial tails fueling second-wind focus.")
            ]
        case .twilightUnwind:
            return [
                ("暮色降临，让白天的待办事项随这一曲缓缓沉入水面之下。", "Dusk settles; let unfinished tasks drift beneath calm water."),
                ("铜铃与晚风接棒，正式把频率切换回属于自己的私人夜晚。", "Chimes and evening air mark the crossing back to personal night.")
            ]
        case .midnightSlumber:
            return [
                ("熄灯模式已就位，低频包裹感陪你安静交出清醒意识。", "Lights-out cocoon ready to hold the edge of restful sleep."),
                ("毫无突兀瞬态的深夜慢浪，兼容睡眠定时平滑淡出停机。", "Transient-free nocturnal swell crafted to fade smoothly with sleep timers.")
            ]
        }
    }
}

// MARK: - 平滑交叉淡入淡出规划器 & 统计工具

/// 【职责说明】：计算电台自动切歌或手动过渡期时的跨曲目声层交叉淡出/淡入包络混合纯函数（等功率三角交叉曲线）。
/// 【设计模式】：无状态混音过渡规划器（Stateless Crossfade Blender）。
/// 【设计原则】：遵循单一职责原则(SRP)与高频平滑无爆音过渡原则。
public enum RadioCrossfadePlanner: Sendable {
    /// 【业务意图】：在 `progress` ∈ `0.0...1.0` 之间计算旧曲目声层（渐隐）与新曲目声层（渐显）的等功率合并槽位。
    /// 【边界条件】：相同 `SoundKind` 的通道采用平滑线性音量融合；独有通道从原始音量乘以 `cos(progress * π/2)` 或从零渐增乘以 `sin(progress * π/2)`；`progress >= 1.0` 彻底干净退出旧层。
    /// 【副作用】：纯计算，无副作用。
    public static func blendLayers(
        from sourceLayers: [SoundLayer],
        to targetLayers: [SoundLayer],
        progress: Double
    ) -> [SoundLayer] {
        let t = min(max(progress.isFinite ? progress : 1.0, 0.0), 1.0)
        if t <= 0.0001 {
            return sourceLayers.filter { !$0.isMuted }
        }
        if t >= 0.9999 {
            return targetLayers.filter { !$0.isMuted }
        }

        // 等功率交叉渐变增益曲线（保持交界总能量平稳不塌陷）
        let fadeOutGain = cos(t * Double.pi * 0.5)
        let fadeInGain = sin(t * Double.pi * 0.5)

        let sourceMap = Dictionary(
            sourceLayers.filter { !$0.isMuted }.map { ($0.kind, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let targetMap = Dictionary(
            targetLayers.filter { !$0.isMuted }.map { ($0.kind, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var allKinds: [SoundKind] = []
        for layer in targetLayers where !layer.isMuted && !allKinds.contains(layer.kind) {
            allKinds.append(layer.kind)
        }
        for layer in sourceLayers where !layer.isMuted && !allKinds.contains(layer.kind) {
            allKinds.append(layer.kind)
        }

        var blended: [SoundLayer] = []
        blended.reserveCapacity(allKinds.count)

        for (idx, kind) in allKinds.enumerated() {
            let src = sourceMap[kind]
            let dst = targetMap[kind]

            let srcVol = src?.volume ?? 0.0
            let dstVol = dst?.volume ?? 0.0
            let mixedVol = srcVol * fadeOutGain + dstVol * fadeInGain
            let template = dst ?? src
            guard let template, mixedVol > 0.002 else { continue }

            let pan = (src?.pan ?? dst?.pan ?? 0.0) * (1.0 - t) + (dst?.pan ?? src?.pan ?? 0.0) * t
            let tone = (src?.tone ?? dst?.tone ?? 0.5) * (1.0 - t) + (dst?.tone ?? src?.tone ?? 0.5) * t

            blended.append(
                SoundLayer(
                    id: template.id,
                    kind: kind,
                    volume: min(max(mixedVol, 0.0), 1.0),
                    pan: pan,
                    tone: tone,
                    isMuted: false,
                    sortOrder: idx,
                    binauralCarrierHz: dst?.binauralCarrierHz ?? src?.binauralCarrierHz,
                    binauralBeatHz: dst?.binauralBeatHz ?? src?.binauralBeatHz,
                    designParams: dst?.designParams ?? src?.designParams,
                    dspConfig: dst?.dspConfig ?? src?.dspConfig
                )
            )
        }
        return blended
    }
}

/// 【职责说明】：计算过去 7 天电台收听统计与「本周最爱」曲目排行。
/// 【设计模式】：无状态分析工具（Stateless Radio Analytics）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum RadioAnalyticsService: Sendable {
    public static func computeWeeklyFavorites(
        records: [RadioListeningRecord],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [RadioWeeklyFavorite] {
        let cutoff = calendar.date(byAdding: .day, value: -7, to: now) ?? now.addingTimeInterval(-7 * 86_400)
        let recent = records.filter { $0.listenedAt >= cutoff }
        guard !recent.isEmpty else { return [] }

        struct Bucket {
            let titleZh: String
            let titleEn: String
            var count: Int
            var seconds: Int
        }

        var map: [UUID: Bucket] = [:]
        for r in recent {
            var b = map[r.soundscapeID] ?? Bucket(titleZh: r.titleZh, titleEn: r.titleEn, count: 0, seconds: 0)
            b.count += 1
            b.seconds += r.listenedSeconds
            map[r.soundscapeID] = b
        }

        return map.map { id, b in
            RadioWeeklyFavorite(
                id: id,
                titleZh: b.titleZh,
                titleEn: b.titleEn,
                playCount: b.count,
                totalMinutes: max(1, b.seconds / 60)
            )
        }
        .sorted { lhs, rhs in
            if lhs.totalMinutes != rhs.totalMinutes { return lhs.totalMinutes > rhs.totalMinutes }
            return lhs.playCount > rhs.playCount
        }
        .prefix(5)
        .map { $0 }
    }
}
