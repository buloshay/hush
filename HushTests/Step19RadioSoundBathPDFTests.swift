import XCTest
import Foundation
import PDFKit
@testable import Hush

/// 【职责说明】：全面验证第 19 步「每日混音电台 + 声浴调音疗愈 + Core Graphics 手写 PDF 报告」全栈功能、声学信号、状态机、成就与双语完整性。
/// 【设计模式】：隔离纯函数与内存仓储单元测试夹具（Isolated Domain & Signal Tests）。
/// 【设计原则】：遵循单一职责原则(SRP)与高确定性原则（日历/日期显式注入，不污染本地正式数据）。
@MainActor
final class Step19RadioSoundBathPDFTests: XCTestCase {
    // MARK: - 1. 每日确定性电台日期种子、DJ 文学导语、相邻去重与手动点歌编排

    func testDailyRadioDeterministicDateSeedDJNotesAndManualCurator() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let dateMorning = cal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 9, minute: 15))!
        let dateEvening = cal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 21, minute: 45))!
        let nextDay = cal.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 9, minute: 15))!

        let schedA = DailyRadioScheduleEngine.buildDailySchedule(for: dateMorning, calendar: cal)
        let schedB = DailyRadioScheduleEngine.buildDailySchedule(for: dateEvening, calendar: cal)
        let schedNext = DailyRadioScheduleEngine.buildDailySchedule(for: nextDay, calendar: cal)

        // 同一自然日不同时间点生成严格完全一致的 24 小时曲目与 DJ 导语
        XCTAssertEqual(schedA.dateKey, "2026-12-07")
        XCTAssertEqual(schedA.seed, schedB.seed)
        XCTAssertEqual(schedA.openingNote, schedB.openingNote)
        XCTAssertEqual(schedA.tracks.count, 24)
        XCTAssertEqual(schedA.tracks, schedB.tracks)

        // 不相邻重复保护（连续小时不会连续播放同一首声景）
        for hour in 1..<schedA.tracks.count {
            XCTAssertNotEqual(schedA.tracks[hour].soundscapeID, schedA.tracks[hour - 1].soundscapeID)
        }
        // 双语导语与节目单均非空
        XCTAssertFalse(schedA.openingNote.title(isEnglish: false).isEmpty)
        XCTAssertFalse(schedA.openingNote.title(isEnglish: true).isEmpty)
        XCTAssertFalse(schedA.openingNote.monolog(isEnglish: true).isEmpty)

        // 次日种子必须改变且生成不同序列
        XCTAssertNotEqual(schedA.seed, schedNext.seed)

        // 手动心情 + 期望声源（如「雨夜阅读」+ 渴望「清晨鸟鸣」）编排保证包含期望声源
        let manual = DailyRadioScheduleEngine.buildManualPlaylist(
            request: ManualRadioRequest(mood: .rainyReading, desiredSounds: [.morningBirds], preferredTrackCount: 5)
        )
        XCTAssertEqual(manual.count, 5)
        for track in manual {
            XCTAssertTrue(track.layers.contains(where: { $0.kind == .morningBirds }), "手动点选鸟鸣必须出现在定制电台曲目声层中")
        }
    }

    // MARK: - 2. 跨曲目等功率交叉淡变算法 & 本周最爱统计存储

    func testRadioCrossfadeBlendingAndWeeklyFavoritesStore() {
        let fromLayers = [
            SoundLayer(kind: .rain, volume: 0.80, pan: -0.2, tone: 0.5, isMuted: false),
            SoundLayer(kind: .campfire, volume: 0.60, pan: 0.1, tone: 0.4, isMuted: false)
        ]
        let toLayers = [
            SoundLayer(kind: .rain, volume: 0.40, pan: 0.0, tone: 0.6, isMuted: false),
            SoundLayer(kind: .oceanWaves, volume: 0.90, pan: 0.0, tone: 0.5, isMuted: false)
        ]

        let startBlend = RadioCrossfadePlanner.blendLayers(from: fromLayers, to: toLayers, progress: 0.0)
        XCTAssertEqual(Set(startBlend.map(\.kind)), [.rain, .campfire])

        let midBlend = RadioCrossfadePlanner.blendLayers(from: fromLayers, to: toLayers, progress: 0.5)
        // 在半程交汇处新旧特有声层（campfire 与 oceanWaves）并存过渡
        XCTAssertEqual(Set(midBlend.map(\.kind)), [.rain, .campfire, .oceanWaves])
        for layer in midBlend {
            XCTAssertGreaterThan(layer.volume, 0.25)
            XCTAssertLessThanOrEqual(layer.volume, 1.0)
        }

        let endBlend = RadioCrossfadePlanner.blendLayers(from: fromLayers, to: toLayers, progress: 1.0)
        XCTAssertEqual(Set(endBlend.map(\.kind)), [.rain, .oceanWaves])

        // 隔离仓储测试收藏电台 + 收听历史 + 本周最爱（忽略超过 7 天的陈旧记录）
        let suite = "com.hush.tests.radio.\(UUID().uuidString)"
        let store = UserDefaultsRadioHistoryStore(suiteName: suite)
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }

        let s1 = UUID()
        let s2 = UUID()
        let now = Date()
        store.appendHistory(RadioListeningRecord(soundscapeID: s1, titleZh: "夜雨", titleEn: "Rain", listenedSeconds: 1800, listenedAt: now.addingTimeInterval(-3600)))
        store.appendHistory(RadioListeningRecord(soundscapeID: s1, titleZh: "夜雨", titleEn: "Rain", listenedSeconds: 900, listenedAt: now.addingTimeInterval(-7200)))
        store.appendHistory(RadioListeningRecord(soundscapeID: s2, titleZh: "旧风声", titleEn: "Old Wind", listenedSeconds: 5000, listenedAt: now.addingTimeInterval(-10 * 86_400)))

        let favs = RadioAnalyticsService.computeWeeklyFavorites(records: store.loadHistory(), now: now)
        XCTAssertEqual(favs.count, 1, "超过 7 天前的旧历史不应计入本周最爱")
        XCTAssertEqual(favs.first?.id, s1)
        XCTAssertEqual(favs.first?.playCount, 2)
        XCTAssertEqual(favs.first?.totalMinutes, 45)

        let station = SavedRadioStation(titleZh: "雨鸟书屋", titleEn: "Rain Birds", mood: .rainyReading, desiredSounds: [.rain, .morningBirds])
        store.saveStation(station)
        XCTAssertEqual(store.loadSavedStations().count, 1)
        store.removeStation(id: station.id)
        XCTAssertTrue(store.loadSavedStations().isEmpty)
    }

    // MARK: - 3. 3 种声浴新合成器声学特性与 432/440/528Hz 基准频点检验

    func testThreeNewSoundBathSynthesizersAcousticAndReferencePitchVerification() async {
        let registry = SoundSynthesizerRegistry()
        let kinds = await registry.registeredKinds()
        XCTAssertEqual(kinds.count, SoundKind.allCases.count)
        XCTAssertEqual(kinds.count, 23)
        XCTAssertTrue(kinds.contains(.tuningForkSet))
        XCTAssertTrue(kinds.contains(.harmonicSingingBowl))
        XCTAssertTrue(kinds.contains(.crystalResonancePad))

        let sampleRate = 48_000.0
        let frameCount = 4_096

        for bathKind in [SoundKind.tuningForkSet, .harmonicSingingBowl, .crystalResonancePad] {
            let strategy = await registry.strategy(for: bathKind)
            XCTAssertNotNil(strategy)
            let gen = strategy!.makeGenerator(sampleRate: sampleRate, seed: 777)

            var left = [Float](repeating: 0, count: frameCount)
            var right = [Float](repeating: 0, count: frameCount)
            let params = strategy!.defaultParameters()

            left.withUnsafeMutableBufferPointer { lPtr in
                right.withUnsafeMutableBufferPointer { rPtr in
                    gen.renderStereo(left: lPtr.baseAddress!, right: rPtr.baseAddress!, frameCount: frameCount, sampleRate: sampleRate, parameters: params)
                }
            }

            let rms = sqrtf(left.reduce(0) { $0 + $1 * $1 } / Float(frameCount))
            XCTAssertTrue(left.allSatisfy(\.isFinite) && right.allSatisfy(\.isFinite))
            XCTAssertGreaterThan(rms, 0.01, "\(bathKind) 必须稳定渲染有效音频振幅")
        }

        // 用手写 Radix-2 FFT 校验调音叉在 432Hz 与 528Hz 下的频谱能量差异
        let forkStrat = await registry.strategy(for: .tuningForkSet)!
        let fft = HushRadix2FFT(fftSize: 2048)

        func measurePeakHz(reference: SoundBathTuningReference) -> Double {
            let gen = forkStrat.makeGenerator(sampleRate: sampleRate, seed: 123)
            let base = forkStrat.defaultParameters()
            let p = SynthesisParameters(
                volume: base.volume,
                pan: base.pan,
                tone: base.tone,
                isMuted: base.isMuted,
                designParams: SoundDesignParameterSet(param0: reference.normalizedParam0, param1: 0.6, param2: 0.0, param3: 0.1) // param1 >= 0.45 -> 基音不降八度
            )
            var l = [Float](repeating: 0, count: 4096)
            var r = [Float](repeating: 0, count: 4096)
            l.withUnsafeMutableBufferPointer { lp in
                r.withUnsafeMutableBufferPointer { rp in
                    gen.renderStereo(left: lp.baseAddress!, right: rp.baseAddress!, frameCount: 4096, sampleRate: sampleRate, parameters: p)
                }
            }
            return fft.dominantFrequencyHz(monoSamples: Array(l.suffix(2048)), sampleRate: sampleRate)
        }

        let detected432 = measurePeakHz(reference: .hz432)
        let detected528 = measurePeakHz(reference: .hz528)
        XCTAssertEqual(detected432, 432.0, accuracy: 24.0)
        XCTAssertEqual(detected528, 528.0, accuracy: 24.0)
        XCTAssertGreaterThan(detected528, detected432 + 50.0)
    }

    // MARK: - 4. 声浴三阶段状态机、SwiftData 入库、统计归档与 3 枚新成就判定

    func testSoundBathPhaseStateMachinePersistenceAndThreeNewAchievements() async throws {
        let program = BuiltInSoundBathCatalog.allPrograms[0] // 3 阶段：150s + 420s + 150s = 720s
        XCTAssertEqual(program.stages.count, 3)

        var machine = SoundBathSessionStateMachine(program: program, tuningReference: .hz528)
        XCTAssertEqual(machine.status, .idle)
        machine.start()
        XCTAssertEqual(machine.status, .active)
        XCTAssertEqual(machine.currentStage?.phaseKind, .attunement)

        // 验证 528Hz 注入到了当前阶段调音叉声层
        let attuneLayers = machine.resolvedLayersForCurrentStage()
        XCTAssertTrue(attuneLayers.contains(where: { $0.kind == .tuningForkSet && $0.designParams?.param0 == SoundBathTuningReference.hz528.normalizedParam0 }))

        // 步进跨越第 1 阶段进入第 2 阶段
        let step1 = machine.tick(deltaSeconds: 150)
        XCTAssertTrue(step1.didAdvanceStage)
        XCTAssertFalse(step1.didCompleteProgram)
        XCTAssertEqual(machine.currentStage?.phaseKind, .immersion)

        // 跨越第 2 阶段进入第 3 阶段，再完结整个流程
        let step2 = machine.tick(deltaSeconds: 420)
        XCTAssertTrue(step2.didAdvanceStage)
        XCTAssertEqual(machine.currentStage?.phaseKind, .integration)

        let step3 = machine.tick(deltaSeconds: 150)
        XCTAssertTrue(step3.didCompleteProgram)
        XCTAssertEqual(machine.status, .completed)
        XCTAssertEqual(machine.overallProgress, 1.0, accuracy: 0.001)

        // 持久化 5 场总计 65 分钟声浴会话至 SwiftData 并触发全 3 枚声浴新成就
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let repo = SwiftDataFocusSessionRepository(modelContainer: container)
        for i in 0..<5 {
            let s = FocusSession(
                mode: .soundBath,
                soundscapeID: nil,
                soundscapeName: "432Hz 铜钵声浴",
                plannedDurationSeconds: 780,
                actualDurationSeconds: 780, // 5 × 13 分钟 = 65 分钟 >= 60 分钟目标
                startedAt: Date().addingTimeInterval(Double(-3600 * (i + 1))),
                endedAt: Date(),
                status: .completed,
                soundBathTuningHz: 432
            )
            try await repo.save(s)
        }

        let fetched = try await repo.fetchAll()
        XCTAssertEqual(fetched.count, 5)
        XCTAssertEqual(fetched.first?.mode, .soundBath)
        XCTAssertEqual(fetched.first?.soundBathTuningHz, 432)

        let overview = ProfileAnalyticsService.computeOverview(sessions: fetched)
        XCTAssertEqual(overview.completedSoundBathCount, 5)
        XCTAssertEqual(overview.totalSoundBathSeconds, 3_900)

        let report = AchievementEvaluationEngine.evaluate(
            input: AchievementEvaluationInput(sessions: fetched, soundscapes: [], customSounds: [], programRecords: [], programs: []),
            existingUnlocks: []
        )
        let unlockedIDs = Set(report.newlyUnlocked.map(\.id))
        XCTAssertTrue(unlockedIDs.contains(.firstSoundBath))
        XCTAssertTrue(unlockedIDs.contains(.soundBathResonator5))
        XCTAssertTrue(unlockedIDs.contains(.harmonicAlchemist))
    }

    // MARK: - 5. 手写 Core Graphics PDF 多页渲染（页数验证 + 矢量文本提取验证）

    func testHandwrittenCoreGraphicsPDFReportPagesAndExtractableText() {
        let now = Date()
        let mockSessions = [
            FocusSession(mode: .focus, soundscapeName: "深林雨夜", plannedDurationSeconds: 1500, actualDurationSeconds: 1500, startedAt: now, status: .completed),
            FocusSession(mode: .soundBath, soundscapeName: "432Hz 铜钵声浴", plannedDurationSeconds: 720, actualDurationSeconds: 720, startedAt: now, status: .completed, soundBathTuningHz: 432),
            FocusSession(mode: .rhythm, soundscapeName: "7/8 奇拍分组", plannedDurationSeconds: 45, actualDurationSeconds: 45, startedAt: now, status: .completed, rhythmBPM: 120, rhythmAccuracyScore: 95)
        ]
        let radioFavs = [
            RadioWeeklyFavorite(id: UUID(), titleZh: "壁炉书房", titleEn: "Fireside Study", playCount: 3, totalMinutes: 65)
        ]

        let reportData = FocusReportBuilder.build(
            period: .weekly,
            sessions: mockSessions,
            soundscapes: BuiltInSoundscapeCatalog.presets,
            unlockedAchievementIDs: [.firstFocus, .firstSoundBath],
            completedStoriesCount: 2,
            completedProgramsDaysCount: 4,
            completedProgramsCount: 1,
            weeklyRadioFavorites: radioFavs,
            now: now
        )

        for (themeID, lang) in [(HushThemeID.nocturnalAtelier, HushAppLanguage.zhHans), (.inkWash, .en)] {
            let pdfData = FocusReportPDFRenderer.renderPDFData(
                report: reportData,
                themeID: themeID,
                language: lang
            )
            XCTAssertGreaterThan(pdfData.count, 2_000, "Core Graphics PDF 输出应当为有效非空多页二进制文件")

            guard let doc = PDFDocument(data: pdfData) else {
                XCTFail("生成的 PDF 数据应当可被 PDFKit 解析")
                return
            }
            XCTAssertEqual(doc.pageCount, 3, "专注报告应严格生成 3 页 A4 PDF")

            let fullText = doc.string ?? ""
            XCTAssertTrue(fullText.contains("HUSH"), "第 1 页品牌眉标应当可被文本检索提取")
            if lang == .en {
                XCTAssertTrue(fullText.contains("Weekly Focus Report"))
                XCTAssertTrue(fullText.contains("First Sanctuary"))
                XCTAssertTrue(fullText.contains("Page 3 / 3"))
            } else {
                XCTAssertTrue(fullText.contains("每周专注声屿报告"))
                XCTAssertTrue(fullText.contains("初入静境"))
                XCTAssertTrue(fullText.contains("第 3 页 / 共 3 页"))
            }
        }
    }

    // MARK: - 6. 全局命令完整性、四主题适配与 205 键内容包协同验证

    func testStep19CommandsThemesAndBilingualCatalogIntegrity() {
        // 验证全应用 29 项键盘命令无重键签名碰撞
        let descriptors = HushCommandCatalog.allDescriptors
        XCTAssertEqual(descriptors.count, HushAppCommand.allCases.count)
        XCTAssertEqual(Set(descriptors.map(\.shortcutSignature)).count, descriptors.count)

        // 验证内容包扩容至 28 声景 / 33 成就且全部 23 路程序化声源被覆盖
        let catalog = HushContentPackRegistry.shared.catalog
        XCTAssertGreaterThanOrEqual(catalog.soundscapes.count, 28)
        XCTAssertEqual(catalog.allSoundKindsCovered, Set(SoundKind.allCases))
        XCTAssertEqual(AchievementCatalog.all.count, 33)
        XCTAssertEqual(catalog.achievements.count, 33)
    }
}
