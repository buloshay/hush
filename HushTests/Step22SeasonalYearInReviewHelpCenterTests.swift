import XCTest
import Foundation
import PDFKit
@testable import Hush

/// 【职责说明】：全面验证第 22 步「四季内容包 + 年度回顾报告 + 应用内帮助中心」全部数据完整性、时间边界、规则引擎确定性、4 页年报 PDF 排版、成就判定、全文检索与四端 DI 集成。
/// 【设计模式】：纯内存确定性单元测试与边界校验夹具（Isolated Content Pack & Domain Test Suite）。
/// 【设计原则】：遵循单一职责原则(SRP)与高边界覆盖原则，每项断言验证真实业务契约。
@MainActor
final class Step22SeasonalYearInReviewHelpCenterTests: XCTestCase {
    // MARK: - 1. 四季内容包与 24 篇双语故事脚本完整性 & 损坏优雅降级

    func testContentPackLoadsSeasonalPack24StoriesAnd28HelpArticlesCleanly() {
        let catalog = HushContentPackRegistry.shared.catalog

        XCTAssertEqual(catalog.manifest.packVersion, "2.2.0")
        XCTAssertFalse(catalog.didDegradeGracefully, "正式发布内容包应零降级: \(catalog.diagnostics)")
        XCTAssertTrue(catalog.diagnostics.isEmpty)

        // 24 篇故事脚本 = 14 篇文学睡前故事 + 10 篇呼吸引导/身体扫描（严格新增 +4 与 +2）
        XCTAssertEqual(catalog.stories.count, 24)
        XCTAssertEqual(catalog.bedtimeStories.count, 14)
        XCTAssertEqual(catalog.relaxationScripts.count, 10)

        let soundscapeIDs = Set(catalog.soundscapes.map(\.id))
        let storyIDs = Set(catalog.stories.map(\.id))

        // 四季限定内容合集 4 季完整 + 有效声音/故事外键 + 签名音轨均可转域
        let pack = catalog.seasonalPack
        XCTAssertEqual(pack.collections.count, 4)
        XCTAssertEqual(Set(pack.collections.map(\.season)), Set(HushSeason.allCases))
        for col in pack.collections {
            XCTAssertTrue(col.title.isComplete)
            XCTAssertTrue(col.subtitle.isComplete)
            XCTAssertTrue(col.curatorIntro.isComplete)
            XCTAssertTrue(col.motto.isComplete)
            XCTAssertFalse(col.featuredSoundscapeIDs.isEmpty)
            XCTAssertTrue(col.featuredSoundscapeIDs.allSatisfy { soundscapeIDs.contains($0) })
            XCTAssertFalse(col.featuredStoryIDs.isEmpty)
            XCTAssertTrue(col.featuredStoryIDs.allSatisfy { storyIDs.contains($0) })
            XCTAssertNotNil(col.makeSignatureSoundscape(isEnglish: false))
            XCTAssertNotNil(col.makeSignatureSoundscape(isEnglish: true))
        }

        // 4 枚四季限定成就完备且不改变原有 33 枚核心成就数量
        XCTAssertEqual(pack.achievements.count, 4)
        XCTAssertEqual(AchievementCatalog.all.count, 33)
        XCTAssertEqual(catalog.achievements.count, 33)
        for badge in pack.achievements {
            XCTAssertTrue(badge.title.isComplete)
            XCTAssertTrue(badge.subtitle.isComplete)
            XCTAssertTrue(badge.criteriaText.isComplete)
            XCTAssertGreaterThan(badge.targetValue, 0)
        }
    }

    func testCorruptedSeasonalAndHelpPayloadsDegradeGracefullyWithoutCrash() {
        let corruptedPayloads = ContentPackRawPayloads(
            manifestData: nil,
            soundscapesData: nil,
            programsData: nil,
            storiesData: nil,
            breathingScriptsData: nil,
            achievementsData: nil,
            seasonalData: Data("{not valid json".utf8),
            helpCenterData: Data("[{\"bad\": 1}]".utf8)
        )
        let degraded = ContentPackValidator.validateAndLoad(from: corruptedPayloads)
        XCTAssertTrue(degraded.didDegradeGracefully)
        XCTAssertEqual(degraded.seasonalPack.collections.count, 4)
        XCTAssertFalse(degraded.diagnostics.isEmpty)
        XCTAssertTrue(degraded.helpArticles.isEmpty)
    }

    // MARK: - 2. 季节自动检测边界（跨年、闰年 2/29、时区偏移与南半球对调）

    func testSeasonDetectorAcrossYearBoundaryLeapDayTimezonesAndHemispheres() {
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0)!

        var shanghaiCal = Calendar(identifier: .gregorian)
        shanghaiCal.timeZone = TimeZone(identifier: "Asia/Shanghai")!

        // 同一个绝对时间戳：UTC 2026-12-31 23:30 属于 2026 冬季；Shanghai 为 2027-01-01 07:30 跨年仍稳妥落在冬季
        let nyeInstant = utcCal.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 23, minute: 30))!
        XCTAssertEqual(SeasonDetector.currentSeason(for: nyeInstant, calendar: utcCal), .winter)
        XCTAssertEqual(SeasonDetector.currentSeason(for: nyeInstant, calendar: shanghaiCal), .winter)

        // LA（UTC-8）8月31日夜 vs UTC 9月1日凌晨：分别清晰判定为 夏 vs 秋，证明严格遵循显式传入日历时区
        var laCal = Calendar(identifier: .gregorian)
        laCal.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let augBoundary = utcCal.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: 3, minute: 0))!
        XCTAssertEqual(SeasonDetector.currentSeason(for: augBoundary, calendar: utcCal), .autumn)
        XCTAssertEqual(SeasonDetector.currentSeason(for: augBoundary, calendar: laCal), .summer)

        // 2024 闰年 2 月 29 日精准落在冬季，距离春天 3 月 1 日仅剩 1 天
        let leapDay = utcCal.date(from: DateComponents(year: 2024, month: 2, day: 29, hour: 12, minute: 0))!
        XCTAssertEqual(SeasonDetector.currentSeason(for: leapDay, calendar: utcCal), .winter)
        XCTAssertEqual(SeasonDetector.daysUntilNextSeason(from: leapDay, calendar: utcCal), 1)

        // 精确月际切换校验
        let feb28 = utcCal.date(from: DateComponents(year: 2026, month: 2, day: 28, hour: 12))!
        let mar01 = utcCal.date(from: DateComponents(year: 2026, month: 3, day: 1, hour: 12))!
        let may31 = utcCal.date(from: DateComponents(year: 2026, month: 5, day: 31, hour: 12))!
        let jun01 = utcCal.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 12))!
        XCTAssertEqual(SeasonDetector.currentSeason(for: feb28, calendar: utcCal), .winter)
        XCTAssertEqual(SeasonDetector.currentSeason(for: mar01, calendar: utcCal), .spring)
        XCTAssertEqual(SeasonDetector.currentSeason(for: may31, calendar: utcCal), .spring)
        XCTAssertEqual(SeasonDetector.currentSeason(for: jun01, calendar: utcCal), .summer)

        // 南半球全面反相对调
        XCTAssertEqual(SeasonDetector.currentSeason(for: mar01, calendar: utcCal, hemisphere: .southern), .autumn)
        XCTAssertEqual(SeasonDetector.currentSeason(for: jun01, calendar: utcCal, hemisphere: .southern), .winter)
        XCTAssertEqual(SeasonDetector.currentSeason(for: leapDay, calendar: utcCal, hemisphere: .southern), .summer)
    }

    // MARK: - 3. 四季限定成就评估、足迹存储与 SeasonalShowcaseViewModel 闭环

    func testSeasonalAchievementProgressionHistoryStoreAndShowcaseViewModel() async {
        let defs = HushContentPackRegistry.shared.catalog.seasonalPack.achievements
        let suite = "com.hush.tests.step22.seasonal.\(UUID().uuidString)"
        let store = UserDefaultsSeasonalHistoryStore(suiteName: suite)

        // 初始 0 解锁
        let initial = SeasonalAchievementEngine.evaluateAll(definitions: defs, playedSeasons: [], completedStoryIDs: [])
        XCTAssertTrue(initial.allSatisfy { !$0.isUnlocked })

        // 播放 1 季 -> 时令初遇解锁
        let after1 = SeasonalAchievementEngine.evaluateAll(definitions: defs, playedSeasons: [.spring], completedStoryIDs: [])
        let unlocked1 = SeasonalAchievementEngine.newlyUnlockedDefinitions(before: initial, after: after1)
        XCTAssertEqual(unlocked1.map(\.id), [.seasonalFirstEncounter])

        // 播放 2 季 -> 寒暑双栖解锁；集齐 4 季 -> 四季旅人解锁；读完 2 篇应季故事 -> 四时夜读人解锁
        let after4AndStories = SeasonalAchievementEngine.evaluateAll(
            definitions: defs,
            playedSeasons: Set(HushSeason.allCases),
            completedStoryIDs: ["story_spring_grain_rain_tea", "script_winter_hearth_warmth_scan"]
        )
        XCTAssertTrue(after4AndStories.allSatisfy(\.isUnlocked))

        // 端到端 ShowcaseViewModel 验证：播放两季不同限定合集持久化记录并自动更新成就
        let containerSuite = "com.hush.tests.step22.scvm.\(UUID().uuidString)"
        let container = AppContainer(inMemory: true, preferencesSuiteName: containerSuite)
        var playedAudioIDs: [UUID] = []
        let showcaseVM = SeasonalShowcaseViewModel(
            seasonalStore: store,
            storyFavoritesStore: container.storyFavoritesStore,
            onPlaySoundscape: { sc in
                playedAudioIDs.append(sc.id)
            },
            makeReaderViewModel: { st in
                container.makeStoryReaderViewModel(story: st)
            }
        )

        if let springCol = showcaseVM.collections.first(where: { $0.season == .spring }),
           let winterCol = showcaseVM.collections.first(where: { $0.season == .winter }) {
            await showcaseVM.playSignatureSoundscape(for: springCol, isEnglish: false)
            await showcaseVM.playSignatureSoundscape(for: winterCol, isEnglish: true)
            XCTAssertEqual(playedAudioIDs.count, 2)
            XCTAssertEqual(store.playedSeasons(), [.spring, .winter])
            XCTAssertTrue(showcaseVM.achievementProgresses.first(where: { $0.id == .seasonalSolsticeDuo })?.isUnlocked == true)
        } else {
            XCTFail("Expected spring and winter seasonal collections")
        }

        UserDefaults().removePersistentDomain(forName: suite)
        UserDefaults().removePersistentDomain(forName: containerSuite)
    }

    // MARK: - 4. 年度回顾引擎（零数据兜底 / 年份过滤 / 确定性关键词）与 4 页矢量年报 PDF

    func testYearInReviewEngineZeroDataAndStrictYearFilteringAndKeywordArchetypes() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let ref = cal.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 12))!

        // 1. 零数据兜底测试
        let zeroReport = YearInReviewEngine.generate(
            year: 2026,
            sessions: [],
            soundscapes: BuiltInSoundscapeCatalog.presets,
            isEnglish: false,
            referenceDate: ref,
            calendar: cal
        )
        XCTAssertTrue(zeroReport.isZeroDataFallback)
        XCTAssertEqual(zeroReport.totalFocusMinutes, 0)
        XCTAssertEqual(zeroReport.monthlySummaries.count, 12)
        XCTAssertEqual(zeroReport.personalKeyword.archetype, .quietAwakening)
        XCTAssertEqual(zeroReport.chapters.count, 5)

        // 2. 混入 2025 年超长噪音数据，核对生成 2026 年报时严守年份切片绝不串入跨年分钟
        let d2025 = cal.date(from: DateComponents(year: 2025, month: 11, day: 10, hour: 23))!
        let d2026NightA = cal.date(from: DateComponents(year: 2026, month: 9, day: 12, hour: 23, minute: 30))!
        let d2026NightB = cal.date(from: DateComponents(year: 2026, month: 9, day: 13, hour: 0, minute: 15))!
        let d2026Morning = cal.date(from: DateComponents(year: 2026, month: 4, day: 8, hour: 8, minute: 0))!
        let topID = BuiltInSoundscapeCatalog.presets[0].id

        let sessions = [
            FocusSession(mode: .focus, soundscapeID: topID, soundscapeName: "去年的干扰", plannedDurationSeconds: 7_200, actualDurationSeconds: 7_200, startedAt: d2025, status: .completed),
            FocusSession(mode: .focus, soundscapeID: topID, soundscapeName: "深林雨夜", plannedDurationSeconds: 2_400, actualDurationSeconds: 2_400, startedAt: d2026NightA, status: .completed),
            FocusSession(mode: .focus, soundscapeID: topID, soundscapeName: "深林雨夜", plannedDurationSeconds: 3_600, actualDurationSeconds: 3_600, startedAt: d2026NightB, status: .completed),
            FocusSession(mode: .sleep, soundscapeID: topID, soundscapeName: "深林雨夜", plannedDurationSeconds: 1_800, actualDurationSeconds: 1_800, startedAt: d2026Morning, status: .completed)
        ]

        let years = YearInReviewEngine.availableYears(from: sessions, referenceDate: ref, calendar: cal)
        XCTAssertEqual(years, [2026, 2025])

        let report2026A = YearInReviewEngine.generate(
            year: 2026,
            sessions: sessions,
            soundscapes: BuiltInSoundscapeCatalog.presets,
            unlockedAchievementsCount: 8,
            seasonalAchievementsUnlocked: 2,
            isEnglish: false,
            referenceDate: ref,
            calendar: cal
        )
        let report2026B = YearInReviewEngine.generate(
            year: 2026,
            sessions: sessions,
            soundscapes: BuiltInSoundscapeCatalog.presets,
            unlockedAchievementsCount: 8,
            seasonalAchievementsUnlocked: 2,
            isEnglish: false,
            referenceDate: ref,
            calendar: cal
        )

        // 确定性逐字段一致
        XCTAssertEqual(report2026A, report2026B)
        XCTAssertFalse(report2026A.isZeroDataFallback)
        XCTAssertEqual(report2026A.totalFocusMinutes, 100) // (2400+3600)/60，绝不包含 2025 的 120m
        XCTAssertEqual(report2026A.totalSleepMinutes, 30)
        XCTAssertEqual(report2026A.peakMonth.month, 9)
        XCTAssertEqual(report2026A.sonicPortrait.topSoundscapeName, "深林雨夜")
        XCTAssertEqual(report2026A.personalKeyword.archetype, .midnightLighthouse)
    }

    func testYearInReviewPDFRendererGenerates4VectorPagesAcrossAllThemesAndLanguages() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 10))!
        let sampleSessions = [
            FocusSession(
                mode: .focus,
                soundscapeID: BuiltInSoundscapeCatalog.defaultPresetID,
                soundscapeName: "壁炉书房",
                plannedDurationSeconds: 3_000,
                actualDurationSeconds: 3_000,
                startedAt: now,
                status: .completed
            )
        ]

        let reportEN = YearInReviewEngine.generate(
            year: 2026,
            sessions: sampleSessions,
            soundscapes: BuiltInSoundscapeCatalog.presets,
            isEnglish: true,
            referenceDate: now,
            calendar: cal
        )
        let reportZH = YearInReviewEngine.generate(
            year: 2026,
            sessions: sampleSessions,
            soundscapes: BuiltInSoundscapeCatalog.presets,
            isEnglish: false,
            referenceDate: now,
            calendar: cal
        )

        for themeID in HushThemeID.allCases {
            let pdfEN = YearInReviewPDFRenderer.renderPDFData(report: reportEN, themeID: themeID, language: .en)
            let docEN = try XCTUnwrap(PDFDocument(data: pdfEN))
            XCTAssertEqual(docEN.pageCount, 4, "Theme \(themeID) EN PDF 应严格生成 4 页")
            let textEN = docEN.string ?? ""
            XCTAssertTrue(textEN.contains("HUSH · YEAR IN REVIEW 2026"))
            XCTAssertTrue(textEN.contains("Page 4 / 4"))

            let pdfZH = YearInReviewPDFRenderer.renderPDFData(report: reportZH, themeID: themeID, language: .zhHans)
            let docZH = try XCTUnwrap(PDFDocument(data: pdfZH))
            XCTAssertEqual(docZH.pageCount, 4, "Theme \(themeID) ZH PDF 应严格生成 4 页")
            let textZH = docZH.string ?? ""
            XCTAssertTrue(textZH.contains("2026 声屿年度回响录"))
            XCTAssertTrue(textZH.contains("第 4 页 / 共 4 页"))
        }
    }

    // MARK: - 5. 帮助中心目录（7 类 × 4 篇 = 28 篇）、搜索排名、上下文锚点路由与邮件深链

    func testHelpCenterCatalogSearchRoutingAndMailtoDeepLink() {
        let articles = HushContentPackRegistry.shared.catalog.helpArticles
        XCTAssertEqual(articles.count, 28)

        let articleIDSet = Set(articles.map(\.id))
        for category in HelpCategory.allCases {
            let catArticles = articles.filter { $0.category == category }
            XCTAssertGreaterThanOrEqual(catArticles.count, 4, "分类 \(category.rawValue) 至少需 4 篇教程")
        }

        for item in articles {
            XCTAssertTrue(item.title.isComplete)
            XCTAssertTrue(item.summary.isComplete)
            XCTAssertGreaterThanOrEqual(item.sections.count, 3)
            for relID in item.relatedArticleIDs {
                XCTAssertTrue(articleIDSet.contains(relID), "关联文章 ID \(relID) 无效")
            }
        }

        // 中英双语全文检索：搜索 HUSH1 必定首位或高相关命中 share code 文章
        let hushHits = HelpCenterSearchEngine.search(articles: articles, category: nil, query: "HUSH1", isEnglish: true)
        XCTAssertEqual(hushHits.first?.id, "help_mix_share_code_protocol")

        // 中文搜索备份必定匹配 backup 文章
        let backupHits = HelpCenterSearchEngine.search(articles: articles, category: .dataAndBackup, query: "SHA-256 备份", isEnglish: false)
        XCTAssertEqual(backupHits.first?.id, "help_data_backup_format")

        // 不存在词汇安全空数组，无崩
        XCTAssertTrue(HelpCenterSearchEngine.search(articles: articles, category: nil, query: "zzzz_nonexistent_help_token", isEnglish: false).isEmpty)

        // 全套 contextual 帮助锚点均解析至真实存在的教程文章
        for anchor in HelpTopicAnchor.allCases {
            let resolved = HelpCenterSearchEngine.resolveArticle(for: anchor, in: articles)
            XCTAssertNotNil(resolved, "Anchor \(anchor.rawValue) 必须命中有效帮助文档")
        }

        // 邮件深链构造 RFC 安全检验
        let url = HelpCenterSearchEngine.makeSupportMailtoURL(
            appVersion: "1.0.0",
            platformName: "macOS Catalyst",
            isEnglish: true,
            topicTitle: "Share Code"
        )
        XCTAssertNotNil(url)
        XCTAssertEqual(url?.scheme, "mailto")
        XCTAssertTrue(url?.absoluteString.contains(HelpCenterSearchEngine.supportEmailAddress) == true)
        XCTAssertTrue(url?.absoluteString.contains("Share%20Code") == true)
    }

    // MARK: - 6. Step 22 全局键盘命令、225 键国际化对齐与 AppContainer 装配闭环

    func testStep22CommandsLocalizationAndDIContainerIntegration() async throws {
        // 1. 快捷键总数与无重键校验（含 3 项新增命令）
        let descs = HushCommandCatalog.allDescriptors
        XCTAssertEqual(descs.count, HushAppCommand.allCases.count)
        XCTAssertEqual(Set(descs.map(\.shortcutSignature)).count, descs.count)
        XCTAssertTrue(HushAppCommand.allCases.contains(.openSeasonalShowcase))
        XCTAssertTrue(HushAppCommand.allCases.contains(.openYearInReview))
        XCTAssertTrue(HushAppCommand.allCases.contains(.openHelpCenter))

        // 2. 全枚举 HushStringKey 具备双语不空值
        for key in HushStringKey.allCases {
            XCTAssertFalse(key.fallbackValue(for: .zhHans).isEmpty)
            XCTAssertFalse(key.fallbackValue(for: .en).isEmpty)
        }

        // 3. DI 容器完整组装与 ProfileViewModel 跳转链路闭环
        let suite = "com.hush.tests.step22.container.\(UUID().uuidString)"
        let container = AppContainer(inMemory: true, preferencesSuiteName: suite)

        let studioVM = container.makeStudioViewModel()
        let seasonalVM = container.makeSeasonalShowcaseViewModel(studioViewModel: studioVM)
        let yearVM = container.makeYearInReviewViewModel()
        let helpVM = container.makeHelpCenterViewModel(initialAnchor: .shareCodeImportError)
        let profileVM = container.makeProfileViewModel()
        let galleryVM = container.makeAchievementGalleryViewModel()

        XCTAssertEqual(seasonalVM.collections.count, 4)
        XCTAssertEqual(helpVM.selectedArticle?.id, "help_mix_share_code_protocol")

        await yearVM.load(themeID: .dawnMist, isEnglish: false)
        XCTAssertEqual(PDFDocument(data: yearVM.pdfData)?.pageCount, 4)

        profileVM.presentYearInReview()
        XCTAssertTrue(profileVM.isYearInReviewPresented)
        profileVM.presentHelpCenter(anchor: .backupAndRestore)
        XCTAssertTrue(profileVM.isHelpCenterPresented)
        XCTAssertEqual(profileVM.activeHelpCenterViewModel?.selectedArticle?.id, "help_data_backup_format")

        await galleryVM.refresh()
        XCTAssertEqual(galleryVM.seasonalProgresses.count, 4)
        XCTAssertEqual(AchievementCatalog.all.count, 33)

        // 验证 YearInReviewViewModel 章节推进与多年度刷新
        await yearVM.advanceChapter()
        XCTAssertEqual(yearVM.currentChapterIndex, 1)

        // 验证 HelpCenterViewModel 检索、关联阅读跳转与重置筛选
        helpVM.selectCategory(.focusAndSleep)
        XCTAssertTrue(helpVM.filteredArticles(isEnglish: true).allSatisfy { $0.category == .focusAndSleep })
        helpVM.searchQuery = "PDF"
        XCTAssertFalse(helpVM.filteredArticles(isEnglish: false).isEmpty)
        if let firstArticle = helpVM.filteredArticles(isEnglish: true).first {
            XCTAssertFalse(helpVM.relatedArticles(for: firstArticle).isEmpty)
        }
        helpVM.resetFilters()
        XCTAssertNil(helpVM.selectedCategory)
        XCTAssertEqual(helpVM.filteredArticles(isEnglish: true).count, 28)

        UserDefaults().removePersistentDomain(forName: suite)
    }

    func testYearInReviewAdditionalKeywordArchetypes() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let ref = cal.date(from: DateComponents(year: 2026, month: 10, day: 15, hour: 12))!
        let defaultID = BuiltInSoundscapeCatalog.defaultPresetID

        // Dawn Stroller: 清晨 7:30 集中打卡
        let dawnSessions = (0..<4).map { idx in
            let d = cal.date(from: DateComponents(year: 2026, month: 10, day: 1 + idx, hour: 7, minute: 30))!
            return FocusSession(mode: .focus, soundscapeID: defaultID, soundscapeName: "晨光林溪", plannedDurationSeconds: 1_500, actualDurationSeconds: 1_500, startedAt: d, status: .completed)
        }
        let dawnReport = YearInReviewEngine.generate(year: 2026, sessions: dawnSessions, soundscapes: BuiltInSoundscapeCatalog.presets, referenceDate: ref, calendar: cal)
        XCTAssertEqual(dawnReport.personalKeyword.archetype, .dawnStroller)

        // Sonic Sculptor: 自建超过 3 个声景或跨 6 种以上声景名称
        let afternoon = cal.date(from: DateComponents(year: 2026, month: 10, day: 5, hour: 14, minute: 0))!
        let sculptorSessions = [
            FocusSession(mode: .focus, soundscapeID: defaultID, soundscapeName: "自定义混音", plannedDurationSeconds: 1_800, actualDurationSeconds: 1_800, startedAt: afternoon, status: .completed)
        ]
        let sculptorReport = YearInReviewEngine.generate(year: 2026, sessions: sculptorSessions, soundscapes: BuiltInSoundscapeCatalog.presets, customSoundscapesCount: 4, referenceDate: ref, calendar: cal)
        XCTAssertEqual(sculptorReport.personalKeyword.archetype, .sonicSculptor)
    }
}
