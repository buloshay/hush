import Foundation

/// 【职责说明】：集中管理双语内容实体变体（20 路纯程序化声源、12 套免费声景 + 4 套创作者专属声景、24 枚成就徽章、4 套多日疗愈课程、4 套设计主题及呼吸法），确保英文命名体系自然优雅且零机翻痕迹。
/// 【设计模式】：双语内容目录映射表（Bilingual Editorial Catalog）。
/// 【设计原则】：遵循单一职责原则(SRP)与向后兼容原则（领域实体底层仍保留中文基准名以确保存量 SwiftData 与既有单测零破坏，展示层依据 `HushAppLanguage` 切换原文/译文）。
public enum HushBilingualContentCatalog: Sendable {
    // MARK: - 1. 20 种声源双语命名与副标题

    /// 【业务意图】：返回指定 `SoundKind` 在对应语言下的显示名与声学类别。
    /// 【边界条件】：完整覆盖 20 路全部枚举。
    /// 【副作用】：纯只读。
    public static func soundDisplayName(for kind: SoundKind, language: HushAppLanguage) -> String {
        guard language.effectiveLanguage() == .en else { return kind.displayName }
        switch kind {
        case .whiteNoise: return "White Noise"
        case .pinkNoise: return "Pink Noise"
        case .brownNoise: return "Brown Noise"
        case .rain: return "Night Rain"
        case .oceanWaves: return "Ocean Tide"
        case .wind: return "Alpine Wind"
        case .campfire: return "Hearth Fire"
        case .windChimes: return "Copper Chimes"
        case .thunder: return "Distant Thunder"
        case .morningBirds: return "Dawn Chorus"
        case .nightCrickets: return "Night Crickets"
        case .brookStream: return "Mountain Brook"
        case .cafeAmbience: return "Rainy Café"
        case .steamTrain: return "Midnight Express"
        case .airplaneCabin: return "Cruising Cabin"
        case .vintageClock: return "Atelier Clock"
        case .heartbeat: return "Calm Pulse"
        case .spaceDrone: return "Deep Space Drone"
        case .singingBowl: return "Bronze Bowl"
        case .binauralBeats: return "Binaural Focus"
        case .tuningForkSet: return "Tuning Fork Set"
        case .harmonicSingingBowl: return "Harmonic Bowl Pad"
        case .crystalResonancePad: return "Crystal Resonance"
        }
    }

    /// 【业务意图】：返回声源声学类别说明。
    /// 【边界条件】：完整覆盖 20 路全部枚举。
    /// 【副作用】：纯只读。
    public static func soundCategory(for kind: SoundKind, language: HushAppLanguage) -> String {
        guard language.effectiveLanguage() == .en else { return kind.acousticCategory }
        switch kind {
        case .whiteNoise, .pinkNoise, .brownNoise: return "Broadband Masking"
        case .rain, .oceanWaves, .thunder, .brookStream: return "Water & Atmosphere"
        case .campfire, .cafeAmbience, .steamTrain, .airplaneCabin, .vintageClock: return "Ambient Enclosure"
        case .wind, .windChimes, .morningBirds, .nightCrickets: return "Living Woodlands"
        case .heartbeat, .spaceDrone, .singingBowl, .binauralBeats, .tuningForkSet, .harmonicSingingBowl, .crystalResonancePad: return "Harmonic & Sound Bath"
        }
    }

    // MARK: - 2. 12 套内置免费声景 + 4 套创作者专属声景（ID 对齐）

    /// 按 UUID 索引的全部官方内置/专属声景英文编辑版命名（含内容包扩容声景）
    public static func soundscapeTitle(for soundscape: Soundscape, language: HushAppLanguage) -> String {
        guard language.effectiveLanguage() == .en else { return soundscape.name }
        if let mapped = englishSoundscapeCopy[soundscape.id]?.title {
            return mapped
        }
        if let packItem = HushContentPackRegistry.shared.catalog.soundscapeItem(id: soundscape.id) {
            return packItem.name.en
        }
        return soundscape.name
    }

    public static func soundscapeSubtitle(for soundscape: Soundscape, language: HushAppLanguage) -> String {
        guard language.effectiveLanguage() == .en else { return soundscape.subtitle }
        if let mapped = englishSoundscapeCopy[soundscape.id]?.subtitle {
            return mapped
        }
        if let packItem = HushContentPackRegistry.shared.catalog.soundscapeItem(id: soundscape.id) {
            return packItem.subtitle.en
        }
        return soundscape.subtitle
    }

    private static let englishSoundscapeCopy: [UUID: (title: String, subtitle: String)] = [
        // 12 套标准内置声景
        UUID(uuidString: "00000001-0000-4000-8000-000000000001")!: (
            "Midnight Cedar Rain",
            "Steady rainfall through evergreen needles cushioned by deep brown noise"
        ),
        UUID(uuidString: "00000001-0000-4000-8000-000000000002")!: (
            "Fireside Study",
            "Warm hearth crackle beneath quiet rain tapping at the windowpane"
        ),
        UUID(uuidString: "00000001-0000-4000-8000-000000000003")!: (
            "Coastal Daybreak",
            "Rhythmic surf brushing shore pebbles with faint morning chimes"
        ),
        UUID(uuidString: "00000001-0000-4000-8000-000000000004")!: (
            "Deep Masking Veil",
            "Balanced pink and brown spectrum engineered to seal out distractions"
        ),
        UUID(uuidString: "00000001-0000-4000-8000-000000000005")!: (
            "Eaves & Wind Chimes",
            "Resonant courtyard chimes swaying in cool drizzle and soft breeze"
        ),
        UUID(uuidString: "00000001-0000-4000-8000-000000000006")!: (
            "Stormbound Lighthouse",
            "Heavy downpour, rolling thunder, and dark ocean swells offshore"
        ),
        UUID(uuidString: "00000001-0000-4000-8000-000000000007")!: (
            "Sunlit Brook & Songbirds",
            "Sparkling mountain creek threaded with early woodland birdsong"
        ),
        UUID(uuidString: "00000001-0000-4000-8000-000000000008")!: (
            "Midsummer Crickets",
            "Cool evening breeze across meadow grass and gentle stream currents"
        ),
        UUID(uuidString: "00000001-0000-4000-8000-000000000009")!: (
            "Corner Espresso & Rain",
            "Muted cafe chatter, porcelain clinks, ticking pendulum, and rainy glass"
        ),
        UUID(uuidString: "00000001-0000-4000-8000-000000000010")!: (
            "Sleeper Car Nocturne",
            "Four-beat steel rail cadence gliding cleanly through a rainy night"
        ),
        UUID(uuidString: "00000001-0000-4000-8000-000000000011")!: (
            "Stratosphere Flow (16 Hz)",
            "Steady pressurized cabin drone tuned with Beta 16 Hz focus entrainment"
        ),
        UUID(uuidString: "00000001-0000-4000-8000-000000000012")!: (
            "Stardust Singing Bowl",
            "Singing bronze harmonics and slow cosmic synth over Theta 6 Hz stillness"
        ),
        // 4 套创作者专属高级声景
        UUID(uuidString: "00000002-0000-4000-8000-000000000101")!: (
            "Polar Ice Lake",
            "Sub-zero wind sweep above glacial stillness and Delta 2.5 Hz slumber"
        ),
        UUID(uuidString: "00000002-0000-4000-8000-000000000102")!: (
            "Kyoto Moss Courtyard",
            "Fine garden rain on stone lanterns, copper chimes, and gentle mountain brook"
        ),
        UUID(uuidString: "00000002-0000-4000-8000-000000000103")!: (
            "Abyssal Bathysphere",
            "Deep pelagic hull resonance, calm pulse, and hypnotic space synth"
        ),
        UUID(uuidString: "00000002-0000-4000-8000-000000000104")!: (
            "Autumn Cedar Cabin",
            "Crackling timber hearth, grandfather clock escapement, and evening wind"
        )
    ]

    // MARK: - 3. 24 枚成就徽章双语映射

    public static func achievementTitle(_ def: AchievementDefinition, language: HushAppLanguage) -> String {
        guard language.effectiveLanguage() == .en else { return def.title }
        return englishAchievementCopy[def.id]?.title ?? def.title
    }

    public static func achievementSubtitle(_ def: AchievementDefinition, language: HushAppLanguage) -> String {
        guard language.effectiveLanguage() == .en else { return def.subtitle }
        return englishAchievementCopy[def.id]?.subtitle ?? def.subtitle
    }

    public static func achievementCriteria(_ def: AchievementDefinition, language: HushAppLanguage) -> String {
        guard language.effectiveLanguage() == .en else { return def.unlockCriteriaText }
        return englishAchievementCopy[def.id]?.criteria ?? def.unlockCriteriaText
    }

    public static func achievementCategoryTitle(_ category: AchievementCategory, language: HushAppLanguage) -> String {
        guard language.effectiveLanguage() == .en else { return category.displayName }
        switch category {
        case .focus: return "Focus"
        case .streak: return "Streaks"
        case .soundscape: return "Soundscapes"
        case .breathing: return "Breathing"
        case .program: return "Programs"
        case .ritual: return "Rituals"
        }
    }

    public static func achievementTierTitle(_ tier: AchievementTier, language: HushAppLanguage) -> String {
        guard language.effectiveLanguage() == .en else { return tier.displayName }
        switch tier {
        case .bronze: return "Initiate"
        case .silver: return "Artisan"
        case .gold: return "Signature"
        case .obsidian: return "Obsidian"
        }
    }

    private static let englishAchievementCopy: [AchievementID: (title: String, subtitle: String, criteria: String)] = [
        .firstFocus: ("First Sanctuary", "Your inaugural unbroken focus session inside the atelier.", "Complete 1 focus session"),
        .focus5: ("Quiet Momentum", "Deep work is taking shape as an effortless daily habit.", "Complete 5 focus sessions"),
        .focus25: ("Deep Diver", "Twenty-five calm anchors cast well below the noise floor.", "Complete 25 focus sessions"),
        .focus100: ("Iron Bell Resonance", "One hundred rounds of unhurried mastery and poise.", "Complete 100 focus sessions"),
        .focus100Min: ("Century of Stillness", "One hundred pure minutes reclaimed for meaningful work.", "Accumulate 100 focus minutes"),
        .focus1000Min: ("Island Architect", "A thousand minutes forging your personal sanctuary of quiet.", "Accumulate 1,000 focus minutes"),
        .streak3: ("Three-Day Spark", "Three consecutive days honoring your quiet boundary.", "Maintain a 3-day focus streak"),
        .streak7: ("Seven-Day Cadence", "A full week anchored in deliberate acoustic ritual.", "Maintain a 7-day focus streak"),
        .streak21: ("Habit Crystallized", "Three weeks straight where focus comes without friction.", "Maintain a 21-day focus streak"),
        .streak30: ("Mooncycle Steadfast", "Thirty unbroken days of mindful craftsmanship.", "Maintain a 30-day focus streak"),
        .favorite3: ("Curated Ear", "You know the exact acoustic textures that quiet your mind.", "Favorite 3 soundscapes"),
        .customSoundscape1: ("First Composition", "Blending your own sonic sanctuary from raw procedural timbre.", "Save 1 custom soundscape"),
        .customSoundscape5: ("Atelier Composer", "Five original sonic spaces crafted for distinct moods.", "Save 5 custom soundscapes"),
        .customSound1: ("Timber Sculptor", "Opening the sound lab to shape raw synthesis parameters.", "Create 1 custom sound recipe"),
        .customSound5: ("Master Luthiery", "Five sculpted sound presets dialed across EQ and reverb.", "Create 5 custom sound recipes"),
        .firstBreathing: ("First Exhale", "One guided cycle to reset your autonomic nervous system.", "Complete 1 breathing session"),
        .breathingCycles30: ("Breath Anchor", "Thirty measured cycles of unhurried respiratory poise.", "Complete 30 breathing cycles"),
        .breathingMaster: ("Vagal Equilibrium", "Twelve guided breathwork sessions woven into your rhythm.", "Complete 12 breathing sessions"),
        .programDay1: ("Day One Arrival", "Stepping onto a structured multi-day acoustic curriculum.", "Check in on 1 program day"),
        .programDays5: ("Steady Passage", "Five structured sessions guiding deeper calm and clarity.", "Check in on 5 program days"),
        .programCompleted1: ("Full Pilgrimage", "Completing every single day of a curated healing program.", "Finish 1 full healing program"),
        .programGraduate2: ("Dual Curriculum Fellow", "Graduating from two multi-day acoustic curricula across rest and flow.", "Complete 2 full healing programs"),
        .programGraduate4: ("Sound Sanctuary Scholar", "Four full curricula mastered across sleep, focus, and restoration.", "Complete 4 full healing programs"),
        .programGraduateAll: ("Grand Curriculum Laureate", "Completing eight or more complete multi-day healing curricula.", "Complete 8 full healing programs"),
        .earlyBird: ("Dawn Listener", "Greeted the morning in clarity before the city awoke.", "Finish a focus session between 05:00 and 08:00"),
        .nightOwl: ("Lantern Watch", "Steered deep creative focus smoothly into the midnight quiet.", "Finish a focus session between 23:00 and 04:00"),
        .sleepVoyager5: ("Nocturnal Voyager", "Five restful nights escorted gently toward sleep.", "Complete 5 sleep timer sessions"),
        .storyListener1: ("Midnight Page-Turner", "Finished your first original bedtime story or relaxation script.", "Complete 1 bedtime story or guide"),
        .storyListener5: ("Keeper of Night Tales", "Five peaceful nights spent inside curated literature and acoustic rain.", "Complete 5 bedtime stories or guides"),
        .relaxationGuide3: ("Somatic Unwinder", "Completed three somatic body-scan and progressive relaxation scripts.", "Complete 3 relaxation scripts"),
        .firstSoundBath: ("First Resonance", "Immersed in your first multi-stage sound bath & tuning session.", "Complete 1 sound bath healing session"),
        .soundBathResonator5: ("Overtones Keeper", "Returned five times to the bronze bowls and crystal resonance chamber.", "Complete 5 sound bath healing sessions"),
        .harmonicAlchemist: ("432 & Beyond", "Practiced deeply across multi-frequency sound bath & tuning sequences.", "Complete 60 minutes of sound bath healing")
    ]

    // MARK: - 4. 多日疗愈课程（含内容包扩容）& 呼吸法 & 四主题双语映射

    public static func programTitle(_ program: HealingProgram, language: HushAppLanguage) -> String {
        guard language.effectiveLanguage() == .en else { return program.title }
        switch program.id {
        case "deep_sleep_7": return "7-Night Deep Sleep Reset"
        case "focus_sprint_5": return "5-Day Deep Focus Sprint"
        case "afternoon_restore_7": return "7-Day Afternoon Recovery"
        case "mindful_denoise_9": return "9-Day Mindful De-Noise"
        default:
            return HushContentPackRegistry.shared.catalog.programItem(id: program.id)?.title.en ?? program.title
        }
    }

    public static func programSubtitle(_ program: HealingProgram, language: HushAppLanguage) -> String {
        guard language.effectiveLanguage() == .en else { return program.subtitle }
        switch program.id {
        case "deep_sleep_7": return "Progressive night rain, oceanic tides, and Delta stillness for restorative rest"
        case "focus_sprint_5": return "Acoustically sealed pink noise masks and Beta entrainment for flow work"
        case "afternoon_restore_7": return "20-minute midday woodland breaks to clear cognitive fatigue"
        case "mindful_denoise_9": return "Bronze singing bowls, mountain brooks, and Theta silence meditation"
        default:
            return HushContentPackRegistry.shared.catalog.programItem(id: program.id)?.subtitle.en ?? program.subtitle
        }
    }

    public static func breathingTitle(_ technique: BreathingTechnique, language: HushAppLanguage) -> String {
        guard language.effectiveLanguage() == .en else { return technique.title }
        switch technique {
        case .box4444: return "Box Breathing (4-4-4-4)"
        case .relax478: return "Deep Calm (4-7-8)"
        case .coherent55: return "Coherent Heartbeat (5-5)"
        }
    }

    public static func breathingSubtitle(_ technique: BreathingTechnique, language: HushAppLanguage) -> String {
        guard language.effectiveLanguage() == .en else { return technique.subtitle }
        switch technique {
        case .box4444: return "Four equal phases to steady focus and soothe acute pressure"
        case .relax478: return "Extended exhales trigger vagal calm for restful evenings"
        case .coherent55: return "Six balanced breaths per minute synchronizing heart rate variability"
        }
    }

    public static func themeDisplayName(_ themeID: HushThemeID, language: HushAppLanguage) -> String {
        guard language.effectiveLanguage() == .en else { return themeID.displayName }
        switch themeID {
        case .nocturnalAtelier: return "Nocturnal Atelier"
        case .dawnMist: return "Dawn Mist"
        case .tundralMoss: return "Tundral Moss"
        case .inkWash: return "Sumi Ink Wash"
        }
    }

    public static func themeTagline(_ themeID: HushThemeID, language: HushAppLanguage) -> String {
        guard language.effectiveLanguage() == .en else { return themeID.tagline }
        switch themeID {
        case .nocturnalAtelier: return "Brushed basalt darkroom, warm vacuum-tube amber, and machined detent faders"
        case .dawnMist: return "Soft daylight paper grain, floating silk capsules, and frosted cloud dock"
        case .tundralMoss: return "Nordic mossy woodland, bioluminescent spores, and botanical toggle pods"
        case .inkWash: return "Hand-pressed rice paper negative space, ink-rule faders, and cinnabar seals"
        }
    }
}
