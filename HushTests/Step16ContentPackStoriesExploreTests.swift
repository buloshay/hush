import XCTest
import Foundation
@testable import Hush

/// 【职责说明】：全面验证第 16 步交付成果：数据驱动 JSON 内容包加载与全 20 路声源/26 声景/9 课程/18 篇故事与引导/30 成就完整性校验、Schema 迁移与损坏包优雅降级、双语文案非空一致性、`StoryReaderPaceEngine` 确定性步进与倍速调节、9 套多日疗愈课程日序合法性、新增 6 枚成就规则判定及探索中心多维过滤/深链往返。
/// 【设计模式】：隔离纯域单元测试 + 损坏数据故障注入替身。
/// 【设计原则】：遵循单一职责原则(SRP)与零外部副作用原则。
@MainActor
final class Step16ContentPackStoriesExploreTests: XCTestCase {
    // MARK: - 1. 内容包全量加载与声源覆盖

    func testContentPackLoadsExpandedCatalogWithFullCoverage() {
        let catalog = HushContentPackRegistry.shared.catalog

        XCTAssertEqual(catalog.manifest.schemaVersion, ContentPackManifest.currentSchemaVersion)
        XCTAssertGreaterThanOrEqual(catalog.soundscapes.count, 24)
        XCTAssertGreaterThanOrEqual(catalog.soundscapes.count, 26)
        XCTAssertGreaterThanOrEqual(catalog.bedtimeStories.count, 10)
        XCTAssertGreaterThanOrEqual(catalog.relaxationScripts.count, 8)
        XCTAssertGreaterThanOrEqual(catalog.programs.count, 8)
        XCTAssertEqual(catalog.programs.count, 9)
        XCTAssertGreaterThanOrEqual(catalog.breathingScripts.count, 3)
        XCTAssertGreaterThanOrEqual(catalog.achievements.count, 30)
        XCTAssertGreaterThanOrEqual(AchievementCatalog.all.count, 30)
        XCTAssertGreaterThanOrEqual(AchievementID.allCases.count, 30)

        // 全 20 种程序化声源在内置扩容声景包中均有覆盖
        XCTAssertEqual(catalog.allSoundKindsCovered, Set(SoundKind.allCases))
        XCTAssertFalse(catalog.didDegradeGracefully)
        XCTAssertTrue(catalog.diagnostics.isEmpty, "预期零错误/告警诊断，实际为: \(catalog.diagnostics)")
    }

    // MARK: - 2. 中英双语完整性与声景/故事外键引用合法性

    func testContentPackBilingualCompletenessAndValidReferences() {
        let catalog = HushContentPackRegistry.shared.catalog
        let soundscapeIDs = Set(catalog.soundscapes.map(\.id))

        for ss in catalog.soundscapes {
            XCTAssertTrue(ss.name.isComplete, "声景名称双语缺失: \(ss.id)")
            XCTAssertTrue(ss.subtitle.isComplete, "声景副标题双语缺失: \(ss.id)")
            XCTAssertNotNil(ss.toDomainSoundscape(), "声景域转换失败: \(ss.id)")
            XCTAssertFalse(ss.scenarios.isEmpty, "声景未标定探索情境: \(ss.id)")
        }

        for story in catalog.stories {
            XCTAssertTrue(story.title.isComplete, "故事标题双语缺失: \(story.id)")
            XCTAssertTrue(story.subtitle.isComplete, "故事副标题双语缺失: \(story.id)")
            XCTAssertTrue(story.authorNote.isComplete, "故事导语双语缺失: \(story.id)")
            XCTAssertGreaterThanOrEqual(story.segments.count, 5, "故事段落过少: \(story.id)")
            XCTAssertTrue(soundscapeIDs.contains(story.recommendedSoundscapeID), "推荐声景未在目录内: \(story.id)")
            for segment in story.segments {
                XCTAssertTrue(segment.body.isComplete, "段落正文双语缺失: \(story.id)#\(segment.index)")
            }
        }

        for item in catalog.achievements {
            XCTAssertTrue(item.title.isComplete, "成就标题双语缺失: \(item.id)")
            XCTAssertTrue(item.subtitle.isComplete, "成就副标题双语缺失: \(item.id)")
            XCTAssertTrue(item.criteriaText.isComplete, "成就条件双语缺失: \(item.id)")
        }
    }

    // MARK: - 3. 损坏内容包 / 未知声源 / Schema v1 自动迁移优雅降级

    func testContentPackCorruptJSONGracefulDegradationAndV1Migration() throws {
        let v1Manifest = """
        {
          "schemaVersion": 1,
          "packID": "com.hush.test.corrupt",
          "packVersion": "1.0.0",
          "updatedAt": "2026-01-01"
        }
        """.data(using: .utf8)

        // 包含：1 条合法条目 + 1 条未知 SoundKind + 1 条结构损坏条目 + 1 条重复 UUID
        let mixedSoundscapes = """
        [
          {
            "id": "00000001-0000-4000-8000-000000000001",
            "name": { "zhHans": "有效夜雨", "en": "Valid Rain" },
            "subtitle": { "zhHans": "合法测试条目", "en": "Valid entry" },
            "scenarios": ["sleep"],
            "recommendedMinutes": 20,
            "isCreatorExclusive": false,
            "reverbConfig": { "isEnabled": false, "wetMix": 0.0, "roomSize": 0.5, "preDelayMs": 10.0, "damping": 0.5 },
            "layers": [{ "kind": "rain", "volume": 0.6, "pan": 0.0, "tone": 0.5 }]
          },
          {
            "id": "00000009-0000-4000-8000-000000000901",
            "name": { "zhHans": "坏声源", "en": "Bad Kind" },
            "subtitle": { "zhHans": "未知声源", "en": "Unknown kind" },
            "scenarios": ["sleep"],
            "recommendedMinutes": 20,
            "isCreatorExclusive": false,
            "reverbConfig": { "isEnabled": false, "wetMix": 0.0, "roomSize": 0.5, "preDelayMs": 10.0, "damping": 0.5 },
            "layers": [{ "kind": "non_existent_synth", "volume": 0.5, "pan": 0.0, "tone": 0.5 }]
          },
          { "corrupt_field_only": true },
          {
            "id": "00000001-0000-4000-8000-000000000001",
            "name": { "zhHans": "重复 ID", "en": "Duplicate ID" },
            "subtitle": { "zhHans": "重复", "en": "Dup" },
            "scenarios": ["sleep"],
            "recommendedMinutes": 20,
            "isCreatorExclusive": false,
            "reverbConfig": { "isEnabled": false, "wetMix": 0.0, "roomSize": 0.5, "preDelayMs": 10.0, "damping": 0.5 },
            "layers": [{ "kind": "wind", "volume": 0.5, "pan": 0.0, "tone": 0.5 }]
          }
        ]
        """.data(using: .utf8)

        let brokenPrograms = "{ not even an array".data(using: .utf8)

        let payloads = ContentPackRawPayloads(
            manifestData: v1Manifest,
            soundscapesData: mixedSoundscapes,
            programsData: brokenPrograms,
            storiesData: "[]".data(using: .utf8),
            breathingScriptsData: "[]".data(using: .utf8),
            achievementsData: nil
        )

        let loaded = HushContentPackRegistry.load(from: payloads)
        XCTAssertEqual(loaded.manifest.schemaVersion, ContentPackManifest.currentSchemaVersion)
        XCTAssertTrue(loaded.didDegradeGracefully)
        XCTAssertEqual(loaded.soundscapes.count, 1)
        XCTAssertEqual(loaded.programs.count, BuiltInHealingProgramCatalog.programs.count)
        XCTAssertGreaterThanOrEqual(loaded.diagnostics.count, 4)
    }

    // MARK: - 4. StoryReaderPaceEngine 确定性推进与倍速标度

    func testStoryReaderPaceEngineDeterminismAndSpeedScaling() {
        let segments = [
            StorySegment(
                index: 0,
                heading: LocalizedStringPair(zhHans: "一", en: "One"),
                body: LocalizedStringPair(zhHans: "细雨安静落在青苔瓦檐上，让人缓缓卸下白昼疲惫。", en: "Soft drizzle settles gently over dark moss tiles and eaves."),
                pauseSeconds: 3.0
            ),
            StorySegment(
                index: 1,
                heading: LocalizedStringPair(zhHans: "二", en: "Two"),
                body: LocalizedStringPair(zhHans: "窗内铜炉余温正好，长呼一口气安然闭眼入睡。", en: "Hearth warmth lingers cleanly indoors as eyelids drift shut."),
                pauseSeconds: 4.0
            )
        ]

        var gentle = StoryReaderPaceEngine(segments: segments, language: .zhHans, speed: .gentle)
        let gentleTotal = gentle.totalDuration
        XCTAssertGreaterThan(gentleTotal, 10.0)
        XCTAssertEqual(gentle.currentSegmentIndex, 0)
        XCTAssertEqual(gentle.overallProgress, 0.0, accuracy: 0.0001)

        let slow = StoryReaderPaceEngine(segments: segments, language: .zhHans, speed: .slow)
        let steady = StoryReaderPaceEngine(segments: segments, language: .zhHans, speed: .steady)
        XCTAssertGreaterThan(slow.totalDuration, gentle.totalDuration)
        XCTAssertLessThan(steady.totalDuration, gentle.totalDuration)
        XCTAssertEqual(slow.duration(forSegmentAt: 0) * 0.75, gentle.duration(forSegmentAt: 0), accuracy: 0.01)

        // 推进超过第一段时长，精确跨入第二段
        let firstSegDuration = gentle.duration(forSegmentAt: 0)
        let didTransition = gentle.advance(by: firstSegDuration + 0.25)
        XCTAssertTrue(didTransition)
        XCTAssertEqual(gentle.currentSegmentIndex, 1)
        XCTAssertFalse(gentle.isCompleted)

        // 切换倍速并推进完剩余全部时长
        gentle.setSpeed(.steady)
        let rem = gentle.remainingDuration
        gentle.advance(by: rem + 1.0)
        XCTAssertTrue(gentle.isCompleted)
        XCTAssertEqual(gentle.overallProgress, 1.0, accuracy: 0.0001)

        // 手动回跳到第 0 段清除完成状态
        gentle.jumpToSegment(0)
        XCTAssertEqual(gentle.currentSegmentIndex, 0)
        XCTAssertFalse(gentle.isCompleted)
        XCTAssertEqual(gentle.overallProgress, 0.0, accuracy: 0.0001)
    }

    // MARK: - 5. 全 9 套扩容疗愈计划逐日结构校验

    func testExpandedHealingProgramsDayIntegrity() {
        let zhPrograms = BuiltInHealingProgramCatalog.allExpandedPrograms(language: .zhHans)
        let enPrograms = BuiltInHealingProgramCatalog.allExpandedPrograms(language: .en)
        XCTAssertEqual(zhPrograms.count, 9)
        XCTAssertEqual(enPrograms.count, 9)

        let totalDays = zhPrograms.reduce(0) { $0 + $1.days.count }
        XCTAssertGreaterThanOrEqual(totalDays, 70)

        for (zhProg, enProg) in zip(zhPrograms, enPrograms) {
            XCTAssertEqual(zhProg.id, enProg.id)
            XCTAssertNotEqual(zhProg.title, enProg.title)
            XCTAssertEqual(zhProg.days.map(\.dayIndex), Array(1...zhProg.days.count))
            for (zhDay, enDay) in zip(zhProg.days, enProg.days) {
                XCTAssertFalse(zhDay.layerSpecs.isEmpty)
                XCTAssertGreaterThan(zhDay.suggestedDurationMinutes, 0)
                XCTAssertNotEqual(zhDay.title, enDay.title)
            }
        }
    }

    // MARK: - 6. 第 16 步新增 6 枚成就徽章规则验证与双语完整

    func testStep16SixNewAchievementsUnlockRules() {
        let allPrograms = BuiltInHealingProgramCatalog.expandedPrograms
        XCTAssertEqual(allPrograms.count, 9)

        // 造出前 8 套已完整打卡记录
        let records = allPrograms.prefix(8).map { program in
            ProgramEnrollmentRecord(
                programID: program.id,
                completedDayIndices: Array(1...program.totalDays),
                checkInDates: [Date()],
                isActive: true
            )
        }

        let input = AchievementEvaluationInput(
            sessions: [],
            soundscapes: [],
            customSounds: [],
            programRecords: records,
            programs: allPrograms,
            completedStoriesCount: 3,
            completedRelaxationScriptsCount: 3
        )

        let report = AchievementEvaluationEngine.evaluate(input: input, existingUnlocks: [])
        let unlockedIDs = Set(report.newlyUnlocked.map(\.id))

        XCTAssertTrue(unlockedIDs.contains(.programGraduate2))
        XCTAssertTrue(unlockedIDs.contains(.programGraduate4))
        XCTAssertTrue(unlockedIDs.contains(.programGraduateAll))
        XCTAssertTrue(unlockedIDs.contains(.storyListener1))
        XCTAssertTrue(unlockedIDs.contains(.storyListener5))
        XCTAssertTrue(unlockedIDs.contains(.relaxationGuide3))

        // 校验全部 30 枚成就均有独立英文翻译标题
        for def in AchievementCatalog.all {
            let enTitle = HushBilingualContentCatalog.achievementTitle(def, language: .en)
            XCTAssertFalse(enTitle.isEmpty)
            XCTAssertNotEqual(enTitle, def.title, "成就 \(def.id.rawValue) 缺少英文标题映射")
        }
    }

    // MARK: - 7. 探索中心多维过滤 & 深链路由往返

    func testExploreMultiDimensionalFilteringAndDeepLinks() {
        let prefsRepo = UserDefaultsPreferencesRepository(
            suiteName: "com.hush.tests.explore.\(UUID().uuidString)"
        )
        let registry = HushContentPackRegistry.shared
        let favoritesStore = UserDefaultsStoryFavoritesStore(
            suiteName: "com.hush.tests.stories.\(UUID().uuidString)"
        )
        let soundEngine = ProceduralAudioEngine(
            sessionManager: DefaultAudioSessionManager(),
            registry: SoundSynthesizerRegistry()
        )
        let sleepTimer = SleepTimerController(
            audioEngine: soundEngine,
            sessionRepository: InMemoryExploreSessionRepo(),
            preferencesRepository: prefsRepo
        )
        let exploreVM = ExploreContentViewModel(
            contentRegistry: registry,
            favoritesStore: favoritesStore,
            onSelectSoundscape: { _ in },
            makeReaderViewModel: { story in
                StoryReaderViewModel(
                    story: story,
                    contentRegistry: registry,
                    audioEngine: soundEngine,
                    sleepTimer: sleepTimer,
                    sessionRepository: InMemoryExploreSessionRepo(),
                    favoritesStore: favoritesStore
                )
            },
            makeProgramsViewModel: { _ in
                fatalError("Not invoked in filter test")
            }
        )

        XCTAssertGreaterThanOrEqual(exploreVM.totalSoundscapesCount, 26)
        XCTAssertEqual(exploreVM.totalSoundscapesCount, 28)
        XCTAssertEqual(exploreVM.totalStoriesCount, 24)
        XCTAssertEqual(exploreVM.totalProgramsCount, 9)
        XCTAssertEqual(exploreVM.totalMatchCount, exploreVM.totalSoundscapesCount + exploreVM.totalStoriesCount + exploreVM.totalProgramsCount)

        // 筛选双耳节拍声源，应精确命中使用双耳节拍的声景、故事与课程
        exploreVM.toggleSoundKind(.binauralBeats)
        XCTAssertTrue(exploreVM.hasActiveFilters)
        XCTAssertTrue(exploreVM.filteredSoundscapes.allSatisfy { $0.soundKinds.contains(.binauralBeats) })
        XCTAssertGreaterThan(exploreVM.filteredSoundscapes.count, 0)

        // 再叠加睡眠情境
        exploreVM.toggleScenario(.sleep)
        XCTAssertTrue(exploreVM.filteredSoundscapes.allSatisfy { $0.scenarios.contains(.sleep) })

        exploreVM.resetAllFilters()
        XCTAssertFalse(exploreVM.hasActiveFilters)
        XCTAssertGreaterThanOrEqual(exploreVM.totalMatchCount, 53)
        XCTAssertEqual(exploreVM.totalMatchCount, exploreVM.totalSoundscapesCount + exploreVM.totalStoriesCount + exploreVM.totalProgramsCount)

        // 深链 + Universal Link 往返校验
        let routes: [HushDeepLink] = [
            .explore,
            .story(id: nil),
            .story(id: "story_lighthouse_keeper")
        ]
        for route in routes {
            XCTAssertEqual(HushDeepLink.parse(route.url), route)
            XCTAssertEqual(HushDeepLink.parse(route.universalLinkURL), route)
        }
    }
}

private final class InMemoryExploreSessionRepo: FocusSessionRepository, @unchecked Sendable {
    func save(_ session: FocusSession) async throws {}
    func fetchRecent(limit: Int) async throws -> [FocusSession] { [] }
    func fetchAll() async throws -> [FocusSession] { [] }
    func delete(id: UUID) async throws {}
    func deleteAll() async throws {}
}
