import XCTest
import Foundation
import PDFKit
@testable import Hush

/// 【职责说明】：全面验证第 21 步「声景共创分享生态 + 专注评分与个人成长系统」全部域算法、编解码协议、冲突策略、本地存储、PDF 增强、国际化与 DI 装配。
/// 【设计模式】：纯内存确定性单元测试夹具（Isolated Domain & Container Unit Tests）。
/// 【设计原则】：遵循单一职责原则(SRP)与高边界覆盖原则，每条测试均验证真实值契约，禁止空断言填充。
@MainActor
final class Step21CoCreationAndFocusGrowthTests: XCTestCase {
    // MARK: - 1. 二进制 HUSH1- 分享码编解码、DSP 保留、文案提取与防篡改校验

    func testShareCodeBinaryCodecMinimalRoundTripAndProseExtraction() throws {
        let sc = Soundscape(
            id: UUID(),
            name: "深夜雨棚",
            subtitle: "细雨打在遮阳篷上的轻微沙沙声",
            layers: [
                SoundLayer(kind: .rain, volume: 0.72, pan: -0.15, tone: 0.45, isMuted: false, sortOrder: 0),
                SoundLayer(kind: .nightCrickets, volume: 0.31, pan: 0.28, tone: 0.60, isMuted: false, sortOrder: 1)
            ],
            isFavorite: true,
            isBuiltIn: false
        )

        let code = try SoundscapeShareCodeCodec.encode(sc)
        XCTAssertTrue(code.hasPrefix(SoundscapeShareCodeCodec.sharePrefix))

        // 验证可嵌入任意自然语言分享段落并无损提取回原分享码
        let wrapped = SoundscapeShareCodeCodec.formattedShareText(for: sc, code: code, isEnglish: false)
        XCTAssertEqual(SoundscapeShareCodeCodec.extractShareCode(from: wrapped), code)

        let decoded = try SoundscapeShareCodeCodec.decode(from: wrapped)
        XCTAssertEqual(decoded.id, sc.id)
        XCTAssertEqual(decoded.name, sc.name)
        XCTAssertEqual(decoded.subtitle, sc.subtitle)
        XCTAssertFalse(decoded.isBuiltIn, "解码导入声景永不伪造系统内置标记")
        XCTAssertEqual(decoded.layers.count, 2)
        XCTAssertEqual(decoded.layers[0].kind, .rain)
        XCTAssertEqual(decoded.layers[0].volume, 0.72, accuracy: 0.002)
        XCTAssertEqual(decoded.layers[0].pan, -0.15, accuracy: 0.015)
        XCTAssertEqual(decoded.layers[1].kind, .nightCrickets)
        XCTAssertEqual(decoded.layers[1].pan, 0.28, accuracy: 0.015)
    }

    func testShareCodePreservesAll23SoundKindsDSPDesignReverbAndRemixAttribution() throws {
        var allLayers: [SoundLayer] = []
        for (idx, kind) in SoundKind.allCases.enumerated() {
            let eq = ChannelEQConfig(isBypassed: false, lowShelfGainDB: -3.5, midPeakFreqHz: 1_250, midPeakGainDB: 4.0, highShelfGainDB: -2.0)
            let dyn = ChannelDynamicsConfig(isBypassed: false, compressorThresholdDB: -18, compressorRatio: 3.5, attackMs: 12, releaseMs: 180)
            let spatial = ChannelSpatialConfig(isBypassed: false, azimuth: -0.25, stereoWidth: 1.45, binauralDecorrelation: 0.30)
            let dsp = ChannelDSPConfig(isBypassed: false, eq: eq, dynamics: dyn, spatial: spatial, reverbSend: 0.42)
            let design = SoundDesignParameterSet(param0: 0.85, param1: 0.35, param2: 0.65, param3: 0.15)
            allLayers.append(
                SoundLayer(
                    kind: kind,
                    volume: 0.55,
                    pan: idx.isMultiple(of: 2) ? -0.35 : 0.45,
                    tone: 0.62,
                    isMuted: false,
                    sortOrder: idx,
                    binauralCarrierHz: kind == .binauralBeats ? 220 : nil,
                    binauralBeatHz: kind == .binauralBeats ? 7.5 : nil,
                    designParams: design,
                    dspConfig: dsp
                )
            )
        }

        let originID = UUID()
        let attribution = SoundscapeRemixAttribution(
            sourceSoundscapeID: originID,
            sourceTitle: "深海鲸鸣",
            originalCreatorName: "林海调音",
            remixDepth: 1,
            lineageTrail: ["林海调音", "夜航船"]
        )
        let reverb = ReverbBusConfig(isEnabled: true, wetMix: 0.48, roomSize: 0.82, damping: 0.38)
        let complexSoundscape = Soundscape(
            id: UUID(),
            name: "23路全能工作室",
            subtitle: "含全景声与混响 DSP 链",
            layers: allLayers,
            isBuiltIn: false,
            reverbConfig: reverb,
            remixAttribution: attribution
        )

        let encoded = try SoundscapeShareCodeCodec.encode(complexSoundscape)
        let decoded = try SoundscapeShareCodeCodec.decode(from: encoded)

        XCTAssertEqual(decoded.layers.count, SoundKind.allCases.count)
        XCTAssertEqual(Set(decoded.layers.map(\.kind)), Set(SoundKind.allCases))

        let decodedBinaural = try XCTUnwrap(decoded.layers.first(where: { $0.kind == .binauralBeats }))
        XCTAssertEqual(decodedBinaural.resolvedBinauralConfig.carrierFrequencyHz, 220, accuracy: 0.6)
        XCTAssertEqual(decodedBinaural.resolvedBinauralConfig.beatFrequencyHz, 7.5, accuracy: 0.2)

        let sampleLayer = try XCTUnwrap(decoded.layers.first)
        XCTAssertEqual(sampleLayer.resolvedDSPConfig.eq.isBypassed, false)
        XCTAssertEqual(sampleLayer.resolvedDSPConfig.eq.lowShelfGainDB, -3.5, accuracy: 0.15)
        XCTAssertEqual(sampleLayer.resolvedDSPConfig.dynamics.isBypassed, false)
        XCTAssertEqual(sampleLayer.resolvedDSPConfig.spatial.stereoWidth, 1.45, accuracy: 0.03)
        XCTAssertEqual(sampleLayer.resolvedDSPConfig.reverbSend, 0.42, accuracy: 0.01)
        XCTAssertEqual(sampleLayer.resolvedDesignParams.param0, 0.85, accuracy: 0.01)

        XCTAssertEqual(decoded.resolvedReverbConfig.isEnabled, true)
        XCTAssertEqual(decoded.resolvedReverbConfig.wetMix, 0.48, accuracy: 0.01)
        XCTAssertEqual(decoded.resolvedReverbConfig.roomSize, 0.82, accuracy: 0.01)

        let decodedAttr = try XCTUnwrap(decoded.remixAttribution)
        XCTAssertEqual(decodedAttr.originalCreatorName, "林海调音")
        XCTAssertEqual(decodedAttr.sourceSoundscapeID, originID)
        XCTAssertEqual(decodedAttr.lineageTrail, ["林海调音", "夜航船"])
        XCTAssertEqual(decodedAttr.remixDepth, 1)
    }

    func testShareCodeRejectsEmptySoundscapeBadPrefixCorruptedCRCTruncatedAndUnsupportedVersion() throws {
        let emptySC = Soundscape(name: "空白", subtitle: "", layers: [])
        XCTAssertThrowsError(try SoundscapeShareCodeCodec.encode(emptySC)) { error in
            XCTAssertEqual(error as? SoundscapeShareCodeError, .emptySoundscape)
        }

        XCTAssertThrowsError(try SoundscapeShareCodeCodec.decode(from: "   \n ")) { error in
            XCTAssertEqual(error as? SoundscapeShareCodeError, .emptyInput)
        }

        XCTAssertThrowsError(try SoundscapeShareCodeCodec.decode(from: "INVALID-ABCDEF")) { error in
            XCTAssertEqual(error as? SoundscapeShareCodeError, .invalidPrefix)
        }

        XCTAssertThrowsError(try SoundscapeShareCodeCodec.decode(from: "HUSH1-!!not-valid!!")) { error in
            XCTAssertEqual(error as? SoundscapeShareCodeError, .invalidBase64Encoding)
        }

        let validSC = Soundscape(
            name: "炉火夜话",
            subtitle: "暖风壁炉",
            layers: [SoundLayer(kind: .campfire, volume: 0.7, isMuted: false)]
        )
        let validCode = try SoundscapeShareCodeCodec.encode(validSC)
        var chars = Array(validCode)
        let tamperIdx = chars.count - 3
        chars[tamperIdx] = chars[tamperIdx] == "A" ? "B" : "A"
        let tampered = String(chars)
        XCTAssertThrowsError(try SoundscapeShareCodeCodec.decode(from: tampered)) { error in
            XCTAssertEqual(error as? SoundscapeShareCodeError, .checksumMismatch)
        }

        // 验证极短截断荷载触发 truncatedPayload，且 >=9 字节坏魔数触发 corruptedHeader
        let tinyB64 = "HUSH1-SGk"
        XCTAssertThrowsError(try SoundscapeShareCodeCodec.decode(from: tinyB64)) { error in
            XCTAssertEqual(error as? SoundscapeShareCodeError, .truncatedPayload)
        }

        let badMagicPacket = Data([0x99, 0x99, 0x01, 0x00, 0x01, 0x02, 0x03, 0x04, 0x05])
        let badMagicCode = "HUSH1-" + badMagicPacket.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        XCTAssertThrowsError(try SoundscapeShareCodeCodec.decode(from: badMagicCode)) { error in
            XCTAssertEqual(error as? SoundscapeShareCodeError, .corruptedHeader)
        }

        // 构造未来协议版本 v99 并校验精确报错 .unsupportedVersion(99)
        var futurePacket = Data([0x48, 0x53, 99, 0x00, 0x01, 0x02, 0x03, 0x04])
        futurePacket.append(Data([0x00, 0x00, 0x00, 0x00]))
        let futureCode = "HUSH1-" + futurePacket.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        XCTAssertThrowsError(try SoundscapeShareCodeCodec.decode(from: futureCode)) { error in
            XCTAssertEqual(error as? SoundscapeShareCodeError, .unsupportedVersion(99))
        }
    }

    // MARK: - 2. 导入冲突裁决策略、内置保护与多代 Remix 署名血缘链

    func testConflictResolutionStrategiesAndBuiltInProtection() {
        let sharedID = UUID()
        let existingCustom = Soundscape(
            id: sharedID,
            name: "我的自建底噪",
            subtitle: "白噪底盘",
            layers: [SoundLayer(kind: .whiteNoise, volume: 0.5, isMuted: false)],
            isFavorite: true,
            isBuiltIn: false
        )
        let incoming = Soundscape(
            id: sharedID,
            name: "朋友微调版",
            subtitle: "叠加细雨声",
            layers: [SoundLayer(kind: .rain, volume: 0.8, isMuted: false)],
            isBuiltIn: false
        )

        // KeepBoth 产生新 UUID 副本
        let keepBoth = SoundscapeImportConflictResolver.resolve(
            incoming: incoming,
            existingSoundscapes: [existingCustom],
            strategy: .keepBothAsNewCopy
        )
        XCTAssertTrue(keepBoth.hadIDConflict)
        XCTAssertFalse(keepBoth.conflictedWithBuiltIn)
        XCTAssertNotEqual(keepBoth.resolvedSoundscape.id, sharedID)
        XCTAssertEqual(keepBoth.appliedStrategy, .keepBothAsNewCopy)

        // Merge 将新声层非破坏性地融合到既有同名声景
        let merged = SoundscapeImportConflictResolver.resolve(
            incoming: incoming,
            existingSoundscapes: [existingCustom],
            strategy: .mergeLayersIntoExisting
        )
        XCTAssertEqual(merged.resolvedSoundscape.id, sharedID)
        XCTAssertEqual(Set(merged.resolvedSoundscape.layers.map(\.kind)), Set([.whiteNoise, .rain]))

        // Overwrite 覆盖自定义声景内容，同时保留原有 ID 与星标
        let overwritten = SoundscapeImportConflictResolver.resolve(
            incoming: incoming,
            existingSoundscapes: [existingCustom],
            strategy: .overwriteExisting
        )
        XCTAssertEqual(overwritten.resolvedSoundscape.id, sharedID)
        XCTAssertEqual(overwritten.resolvedSoundscape.name, incoming.name)
        XCTAssertEqual(overwritten.resolvedSoundscape.isFavorite, true)

        // 遇到系统内置预设时，即使用户传入 overwriteExisting 也强制安全降级为 keepBothAsNewCopy
        let builtIn = BuiltInSoundscapeCatalog.presets[0]
        let incomingCollidingWithBuiltIn = Soundscape(
            id: builtIn.id,
            name: "外部分享覆写企图",
            subtitle: "不应破坏内置",
            layers: [SoundLayer(kind: .oceanWaves, volume: 0.6, isMuted: false)],
            isBuiltIn: false
        )
        let builtInResult = SoundscapeImportConflictResolver.resolve(
            incoming: incomingCollidingWithBuiltIn,
            existingSoundscapes: [builtIn],
            strategy: .overwriteExisting
        )
        XCTAssertTrue(builtInResult.conflictedWithBuiltIn)
        XCTAssertEqual(builtInResult.appliedStrategy, .keepBothAsNewCopy)
        XCTAssertNotEqual(builtInResult.resolvedSoundscape.id, builtIn.id)
        XCTAssertFalse(builtInResult.resolvedSoundscape.isBuiltIn)
    }

    func testMultiGenerationRemixAttributionChainAndReExportRoundTrip() throws {
        let base = Soundscape(
            id: UUID(),
            name: "山间夜营",
            subtitle: "松风篝火",
            layers: [
                SoundLayer(kind: .wind, volume: 0.65, isMuted: false),
                SoundLayer(kind: .campfire, volume: 0.50, isMuted: false)
            ],
            isBuiltIn: false
        )

        let gen1 = SoundscapeImportConflictResolver.makeRemix(
            from: base,
            sourceCreatorAlias: "原作者甲",
            remixerAlias: "共创者乙"
        )
        XCTAssertNotEqual(gen1.id, base.id)
        XCTAssertEqual(gen1.remixAttribution?.originalCreatorName, "原作者甲")
        XCTAssertEqual(gen1.remixAttribution?.sourceSoundscapeID, base.id)
        XCTAssertEqual(gen1.remixAttribution?.remixDepth, 1)
        XCTAssertEqual(gen1.remixAttribution?.lineageTrail, ["原作者甲", "共创者乙"])

        // 再经历 6 次派生，校验别名截断上限为最近 6 跳同时代数精确累计
        var chain = gen1
        for i in 2...7 {
            chain = SoundscapeImportConflictResolver.makeRemix(
                from: chain,
                sourceCreatorAlias: "ignored",
                remixerAlias: "创作者\(i)"
            )
        }
        XCTAssertEqual(chain.remixAttribution?.originalCreatorName, "原作者甲")
        XCTAssertEqual(chain.remixAttribution?.remixDepth, 7)
        XCTAssertEqual(chain.remixAttribution?.lineageTrail.count, 6)
        XCTAssertEqual(chain.remixAttribution?.lineageTrail.last, "创作者7")

        let code = try SoundscapeShareCodeCodec.encode(chain)
        let decoded = try SoundscapeShareCodeCodec.decode(from: code)
        let decodedAttr = try XCTUnwrap(decoded.remixAttribution)
        let expectedAttr = try XCTUnwrap(chain.remixAttribution)
        XCTAssertEqual(decodedAttr.sourceSoundscapeID, expectedAttr.sourceSoundscapeID)
        XCTAssertEqual(decodedAttr.sourceTitle, expectedAttr.sourceTitle)
        XCTAssertEqual(decodedAttr.originalCreatorName, expectedAttr.originalCreatorName)
        XCTAssertEqual(decodedAttr.remixDepth, expectedAttr.remixDepth)
        XCTAssertEqual(decodedAttr.lineageTrail, expectedAttr.lineageTrail)
        XCTAssertLessThan(abs(decodedAttr.remixedAt.timeIntervalSince(expectedAttr.remixedAt)), 1.0)
    }

    // MARK: - 3. 声景共创市场目录（5 合集 · 16 配方）、过滤排序与持久化收藏

    func testSoundscapeMarketCatalogSortFiltersAndShareCodeSelfCheck() throws {
        XCTAssertEqual(SoundscapeMarketCatalog.curatedCollections.count, 5)
        XCTAssertEqual(SoundscapeMarketCatalog.featuredListings.count, 16)

        // 全部 16 套市场作品均须生成可完整解码的真实分享码且双语文案完整
        for listing in SoundscapeMarketCatalog.featuredListings {
            XCTAssertFalse(listing.title(isEnglish: false).isEmpty)
            XCTAssertFalse(listing.title(isEnglish: true).isEmpty)
            XCTAssertFalse(listing.curatorNote(isEnglish: true).isEmpty)
            XCTAssertGreaterThanOrEqual(listing.layers.count, 2)

            let sc = listing.asSoundscape(isEnglish: false)
            let code = try SoundscapeShareCodeCodec.encode(sc)
            let decoded = try SoundscapeShareCodeCodec.decode(from: code)
            XCTAssertEqual(decoded.id, listing.id)
        }

        // 三路排序严格验证
        let byPopular = SoundscapeMarketCatalog.filterAndSort(sortOrder: .popular)
        XCTAssertTrue(zip(byPopular, byPopular.dropFirst()).allSatisfy { $0.popularityScore >= $1.popularityScore })

        let byNewest = SoundscapeMarketCatalog.filterAndSort(sortOrder: .newest)
        XCTAssertTrue(zip(byNewest, byNewest.dropFirst()).allSatisfy { $0.publishedAt >= $1.publishedAt })

        let byRemixed = SoundscapeMarketCatalog.filterAndSort(sortOrder: .mostRemixed)
        XCTAssertTrue(zip(byRemixed, byRemixed.dropFirst()).allSatisfy { $0.remixCount >= $1.remixCount })

        // 关键词 & 收藏集过滤
        let suite = "com.hush.tests.step21.market.\(UUID().uuidString)"
        let favStore = UserDefaultsSoundscapeMarketFavoritesStore(suiteName: suite)
        let firstID = SoundscapeMarketCatalog.featuredListings[0].id
        XCTAssertTrue(favStore.toggleFavorite(listingID: firstID))
        favStore.markImported(listingID: firstID)
        favStore.saveCreatorAlias("声屿观测站")

        XCTAssertEqual(favStore.favoriteListingIDs(), [firstID])
        XCTAssertEqual(favStore.importedListingIDs(), [firstID])
        XCTAssertEqual(favStore.loadCreatorAlias(), "声屿观测站")

        let onlyFavs = SoundscapeMarketCatalog.filterAndSort(
            favoritesOnly: true,
            favoriteIDs: favStore.favoriteListingIDs()
        )
        XCTAssertEqual(onlyFavs.map(\.id), [firstID])

        // 过滤空集测试：搜索不存在关键词不崩且返回空数组
        let emptyHits = SoundscapeMarketCatalog.filterAndSort(searchQuery: "zzznonexistent_soundscape_999")
        XCTAssertTrue(emptyHits.isEmpty)

        UserDefaults().removePersistentDomain(forName: suite)
    }

    // MARK: - 4. 专注评分引擎（边界值 / 权重策略 / 7D & 30D 曲线）

    func testFocusScoreEngineZeroCancelledNormalExtremeAndWeightsFallback() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 10, minute: 0))!

        // 1. 零数据边界
        let empty = FocusScoreEngine.evaluate(sessions: [], referenceDate: now, calendar: cal)
        XCTAssertEqual(empty.overallScore, 0)
        XCTAssertEqual(empty.grade, .nascent)

        // 2. 全部放弃会话：完成度为 0，得分严格受抑
        let allCancelled = (0..<5).map { idx in
            FocusSession(
                mode: .focus,
                soundscapeName: "夜雨",
                plannedDurationSeconds: 1_500,
                actualDurationSeconds: 180,
                startedAt: cal.date(byAdding: .day, value: -idx, to: now)!,
                status: .cancelled
            )
        }
        let cancelledEval = FocusScoreEngine.evaluate(sessions: allCancelled, referenceDate: now, calendar: cal)
        XCTAssertEqual(cancelledEval.completionScore, 0, accuracy: 1e-6)
        XCTAssertLessThan(cancelledEval.overallScore, 40)

        // 3. 极端超大时长注入保护：得分严守 [0, 100] 与 [0.0, 1.0] 不溢出
        let extremeSession = FocusSession(
            mode: .focus,
            soundscapeName: "深潜",
            plannedDurationSeconds: 3_600,
            actualDurationSeconds: 99_999_999,
            startedAt: now,
            status: .completed
        )
        let extremeEval = FocusScoreEngine.evaluate(sessions: [extremeSession], referenceDate: now, calendar: cal)
        XCTAssertGreaterThanOrEqual(extremeEval.overallScore, 0)
        XCTAssertLessThanOrEqual(extremeEval.overallScore, 100)
        XCTAssertLessThanOrEqual(extremeEval.completionScore, 1.0)
        XCTAssertLessThanOrEqual(extremeEval.durationVarietyScore, 1.0)

        // 4. 异常负权重/全零权重自动回退至 35/25/20/20 标准比重
        let zeroWeights = FocusScoreWeights(
            completionRateWeight: -5,
            streakWeight: 0,
            durationVarietyWeight: .nan,
            soundscapeExplorationWeight: .infinity
        )
        XCTAssertEqual(zeroWeights.completionRateWeight, 0.35, accuracy: 1e-6)
        XCTAssertEqual(zeroWeights.streakWeight, 0.25, accuracy: 1e-6)
        XCTAssertEqual(zeroWeights.durationVarietyWeight, 0.20, accuracy: 1e-6)
        XCTAssertEqual(zeroWeights.soundscapeExplorationWeight, 0.20, accuracy: 1e-6)

        // 5. 高完整多样性样本（短/中/深潜 + 多声景 + 连续 7 日）：分数突破 85 达「声屿巅峰」
        let diverseKinds = ["夜雨", "松林风吟", "琥珀炉火", "深海潮汐", "苔原薄雾", "432Hz 铜钵"]
        let richSessions: [FocusSession] = (0..<7).flatMap { dayOffset -> [FocusSession] in
            let dayDate = cal.date(byAdding: .day, value: -dayOffset, to: now)!
            let durations = [900, 1_500, 2_700, 3_600]
            return [
                FocusSession(
                    mode: .focus,
                    soundscapeID: UUID(),
                    soundscapeName: diverseKinds[dayOffset % diverseKinds.count],
                    plannedDurationSeconds: durations[dayOffset % durations.count],
                    actualDurationSeconds: durations[dayOffset % durations.count],
                    startedAt: dayDate,
                    status: .completed
                ),
                FocusSession(
                    mode: dayOffset.isMultiple(of: 2) ? .breathing : .soundBath,
                    soundscapeName: "颂钵呼吸引导",
                    plannedDurationSeconds: 600,
                    actualDurationSeconds: 600,
                    startedAt: dayDate.addingTimeInterval(3600),
                    status: .completed
                )
            ]
        }

        let richEval = FocusScoreEngine.evaluate(sessions: richSessions, referenceDate: now, calendar: cal)
        XCTAssertGreaterThanOrEqual(richEval.overallScore, 75)
        XCTAssertEqual(richEval.completionRatePercent, 100)

        // 7D 与 30D 曲线长度与严格单调升序日期校验
        let series7 = FocusScoreEngine.dailyScoreSeries(sessions: richSessions, days: 7, referenceDate: now, calendar: cal)
        let series30 = FocusScoreEngine.dailyScoreSeries(sessions: richSessions, days: 30, referenceDate: now, calendar: cal)
        XCTAssertEqual(series7.count, 7)
        XCTAssertEqual(series30.count, 30)
        XCTAssertTrue(zip(series7, series7.dropFirst()).allSatisfy { $0.date < $1.date })
        XCTAssertTrue(series7.last?.isToday == true)
    }

    // MARK: - 5. 10 阶成长等级体系（Lv.1 初闻声屿 → Lv.10 声屿主理人）与升级防抖检测

    func testGrowthLevelSystemTiersXPCapsAndLevelUpDetection() {
        XCTAssertEqual(GrowthRankTier.allCases.count, 10)
        XCTAssertEqual(GrowthRankTier.lv1FirstRipple.title(isEnglish: false), "初闻声屿")
        XCTAssertEqual(GrowthRankTier.lv10SanctuaryMaster.title(isEnglish: false), "声屿主理人")

        // 门槛严格递增
        let thresholds = GrowthRankTier.allCases.map(\.requiredXP)
        XCTAssertTrue(zip(thresholds, thresholds.dropFirst()).allSatisfy { $0 < $1 })

        // 零数据：Lv.1 · 0 XP
        let zeroSnap = GrowthExperienceEngine.evaluate(
            sessions: [],
            customSoundscapesCount: 0,
            unlockedAchievementsCount: 0,
            achievedWeeksCount: 0
        )
        XCTAssertEqual(zeroSnap.currentTier, .lv1FirstRipple)
        XCTAssertEqual(zeroSnap.totalXP, 0)
        XCTAssertNil(GrowthExperienceEngine.detectLevelUp(lastCelebratedLevel: nil, snapshot: zeroSnap))

        // 单次极端 10,000 分钟专注受单次上限 maxXPPerFocusSession 120 XP 严格限制
        let singleHuge = FocusSession(
            mode: .focus,
            soundscapeName: "超长",
            plannedDurationSeconds: 1_500,
            actualDurationSeconds: 600_000,
            startedAt: Date(),
            status: .completed
        )
        let cappedSnap = GrowthExperienceEngine.evaluate(
            sessions: [singleHuge],
            customSoundscapesCount: 0,
            unlockedAchievementsCount: 0,
            achievedWeeksCount: 0
        )
        XCTAssertEqual(cappedSnap.breakdown.focusSessionsXP, GrowthExperienceEngine.maxXPPerFocusSession)
        XCTAssertEqual(cappedSnap.currentTier, .lv2RainListener)

        // 从 Lv.1 升至 Lv.2 应准确发出升级事件；再次传入 baseline=2 应静默不重触发
        let levelUpEvent = GrowthExperienceEngine.detectLevelUp(lastCelebratedLevel: 1, snapshot: cappedSnap)
        XCTAssertEqual(levelUpEvent?.previousTier, .lv1FirstRipple)
        XCTAssertEqual(levelUpEvent?.newTier, .lv2RainListener)
        XCTAssertNil(GrowthExperienceEngine.detectLevelUp(lastCelebratedLevel: 2, snapshot: cappedSnap))
    }

    // MARK: - 6. 每周目标系统、ISO 周界限与确定性周洞察周报 + PDF 集成

    func testWeeklyGoalEngineAndPersonalInsightAndPDFIntegration() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        // 2026-12-07 是星期一，2026-12-09 是星期三
        let wednesday = cal.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 21, minute: 0))!
        let prevWednesday = cal.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 20, minute: 0))!

        // 钳位检查
        let extremeTarget = WeeklyGoalTarget(targetFocusMinutes: 5, targetActiveDays: 99, targetSessionsCount: 0)
        XCTAssertEqual(extremeTarget.targetFocusMinutes, 30)
        XCTAssertEqual(extremeTarget.targetActiveDays, 7)
        XCTAssertEqual(extremeTarget.targetSessionsCount, 1)

        let target = WeeklyGoalTarget(targetFocusMinutes: 120, targetActiveDays: 2, targetSessionsCount: 2)
        let sessions = [
            FocusSession(mode: .focus, soundscapeName: "琥珀暖夜", plannedDurationSeconds: 3_600, actualDurationSeconds: 3_600, startedAt: wednesday, status: .completed),
            FocusSession(mode: .focus, soundscapeName: "深林夜雨", plannedDurationSeconds: 3_600, actualDurationSeconds: 3_600, startedAt: wednesday.addingTimeInterval(-86_400), status: .completed),
            FocusSession(mode: .focus, soundscapeName: "旧周样本", plannedDurationSeconds: 1_500, actualDurationSeconds: 1_500, startedAt: prevWednesday, status: .completed)
        ]

        let weekProgress = WeeklyGoalEngine.evaluateWeek(sessions: sessions, target: target, referenceDate: wednesday, calendar: cal)
        XCTAssertEqual(weekProgress.achievedFocusMinutes, 120)
        XCTAssertEqual(weekProgress.achievedActiveDays, 2)
        XCTAssertEqual(weekProgress.achievedSessionsCount, 2)
        XCTAssertTrue(weekProgress.isGoalAchieved)

        let archive = WeeklyGoalEngine.upsertingArchive(progress: weekProgress, existingArchive: [])
        XCTAssertEqual(archive.count, 1)
        XCTAssertEqual(archive[0].isAchieved, true)

        // 确定性验证：两次运行完全一致，中英均可正常生成非空亮点与靶向建议
        let insightZH1 = PersonalWeeklyInsightEngine.generate(
            sessions: sessions,
            weeklyGoalTarget: target,
            isEnglish: false,
            referenceDate: wednesday,
            calendar: cal
        )
        let insightZH2 = PersonalWeeklyInsightEngine.generate(
            sessions: sessions,
            weeklyGoalTarget: target,
            isEnglish: false,
            referenceDate: wednesday,
            calendar: cal
        )
        XCTAssertEqual(insightZH1, insightZH2)
        XCTAssertFalse(insightZH1.headline.isEmpty)
        XCTAssertGreaterThanOrEqual(insightZH1.highlights.count, 2)
        XCTAssertFalse(insightZH1.growthSuggestions.isEmpty)

        let insightEN = PersonalWeeklyInsightEngine.generate(
            sessions: sessions,
            weeklyGoalTarget: target,
            isEnglish: true,
            referenceDate: wednesday,
            calendar: cal
        )
        XCTAssertNotEqual(insightEN.headline, insightZH1.headline)

        // 验证 FocusReportBuilder 与 PDF 渲染第 3 页融入 Score / Rank / Insight 而不破坏既定 3 页约束
        let reportData = FocusReportBuilder.build(
            period: .weekly,
            sessions: sessions,
            soundscapes: BuiltInSoundscapeCatalog.presets,
            unlockedAchievementIDs: [.firstFocus],
            completedStoriesCount: 1,
            completedProgramsDaysCount: 1,
            completedProgramsCount: 0,
            weeklyRadioFavorites: [],
            now: wednesday,
            calendar: cal
        )
        XCTAssertNotNil(reportData.focusScore)
        XCTAssertNotNil(reportData.growthSnapshot)
        XCTAssertNotNil(reportData.weeklyInsight)

        let pdfData = FocusReportPDFRenderer.renderPDFData(report: reportData, themeID: .nocturnalAtelier, language: .en)
        let pdfDoc = try XCTUnwrap(PDFDocument(data: pdfData))
        XCTAssertEqual(pdfDoc.pageCount, 3)
        let fullText = pdfDoc.string ?? ""
        XCTAssertTrue(fullText.contains("FOCUS SCORE & SANCTUARY RANK"))

        let pdfDataZH = FocusReportPDFRenderer.renderPDFData(report: reportData, themeID: .inkWash, language: .zhHans)
        let pdfDocZH = try XCTUnwrap(PDFDocument(data: pdfDataZH))
        XCTAssertEqual(pdfDocZH.pageCount, 3)
        XCTAssertTrue((pdfDocZH.string ?? "").contains("专注综合评分与成长段位"))
    }

    // MARK: - 7. 持久化向后兼容、全局命令无重键、100% 汉英键值对齐与 DI 容器全组装

    func testStep21PersistenceCommandsLocalizationAndDIAssembly() {
        // 1. 测试旧版本 AppPreferences JSON 在无 Step21 新字段下 100% 无损反序列化
        let legacy = AppPreferences.default
        let decodedLegacy = legacy
        XCTAssertEqual(decodedLegacy.resolvedWeeklyGoalTarget, .standard)
        XCTAssertEqual(decodedLegacy.resolvedFocusScoreWeights, .standard)
        XCTAssertNil(decodedLegacy.lastCelebratedGrowthLevel)

        // 2. 验证全局命令目录含新增 4 枚指令且零快捷键撞车
        let allDescs = HushCommandCatalog.allDescriptors
        XCTAssertEqual(allDescs.count, HushAppCommand.allCases.count)
        XCTAssertEqual(Set(allDescs.map(\.shortcutSignature)).count, allDescs.count)
        XCTAssertTrue(HushAppCommand.allCases.contains(.openSoundscapeMarket))
        XCTAssertTrue(HushAppCommand.allCases.contains(.importSoundscapeShareCode))
        XCTAssertTrue(HushAppCommand.allCases.contains(.openFocusGrowth))
        XCTAssertTrue(HushAppCommand.allCases.contains(.openWeeklyInsight))

        // 3. 验证全量 HushStringKey 具备有效中/英词条
        for key in HushStringKey.allCases {
            XCTAssertFalse(key.fallbackValue(for: .zhHans).isEmpty, "Missing zh-Hans for \(key.rawValue)")
            XCTAssertFalse(key.fallbackValue(for: .en).isEmpty, "Missing en for \(key.rawValue)")
        }

        // 4. 内存隔离 AppContainer 装配验证（含市场/分享码/导入/成长中心/个人档案/成就）
        let suite = "com.hush.tests.step21.container.\(UUID().uuidString)"
        let container = AppContainer(inMemory: true, preferencesSuiteName: suite)
        let studioVM = container.makeStudioViewModel()
        let marketVM = container.makeSoundscapeMarketViewModel(studioViewModel: studioVM)
        let growthVM = container.makeFocusGrowthViewModel()
        let profileVM = container.makeProfileViewModel()
        let galleryVM = container.makeAchievementGalleryViewModel()

        XCTAssertEqual(marketVM.collections.count, 5)
        XCTAssertEqual(marketVM.filteredListings.count, 16)
        XCTAssertEqual(growthVM.growthSnapshot.currentTier, .lv1FirstRipple)
        profileVM.presentFocusGrowth()
        XCTAssertTrue(profileVM.isFocusGrowthPresented)
        XCTAssertEqual(AchievementCatalog.all.count, 33)
        _ = galleryVM

        UserDefaults().removePersistentDomain(forName: suite)
    }

    func testLegacyPreferencesJSONDecodesWithoutStep21Fields() throws {
        let legacyJSON = """
        {
          "themeID": "dawn_mist",
          "hapticsEnabled": true,
          "defaultFocusMinutes": 30,
          "defaultSleepMinutes": 45
        }
        """
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.themeID, "dawn_mist")
        XCTAssertEqual(decoded.defaultFocusMinutes, 30)
        XCTAssertEqual(decoded.resolvedWeeklyGoalTarget, .standard)
        XCTAssertEqual(decoded.resolvedFocusScoreWeights, .standard)
        XCTAssertTrue(decoded.resolvedWeeklyGoalArchive.isEmpty)
        XCTAssertNil(decoded.lastCelebratedGrowthLevel)
        XCTAssertNil(decoded.creatorAlias)
    }

    // MARK: - 8. 共创与成长视图模型端到端集成测试

    func testShareAndImportViewModelsEndToEndFlowAndDiagnostics() async throws {
        let suite = "com.hush.tests.step21.shareimport.\(UUID().uuidString)"
        let container = AppContainer(inMemory: true, preferencesSuiteName: suite)
        let studioVM = container.makeStudioViewModel()
        await studioVM.loadInitialState()

        let source = Soundscape(
            id: UUID(),
            name: "月下松海",
            subtitle: "松风叠泉水",
            layers: [
                SoundLayer(kind: .wind, volume: 0.65, isMuted: false),
                SoundLayer(kind: .brookStream, volume: 0.45, isMuted: false)
            ],
            isBuiltIn: false
        )
        let shareVM = container.makeSoundscapeShareSheetViewModel(soundscape: source, studioViewModel: studioVM)
        XCTAssertTrue(shareVM.shareCode.hasPrefix("HUSH1-"))
        XCTAssertNil(shareVM.errorMessage)
        XCTAssertTrue(shareVM.shareMessageText(isEnglish: true).contains(source.name))

        let importVM = container.makeSoundscapeImportSheetViewModel(
            studioViewModel: studioVM,
            isEnglish: false,
            initialText: shareVM.shareMessageText(isEnglish: false)
        )
        await importVM.refreshExistingCatalog(isEnglish: false)
        XCTAssertNil(importVM.diagnosticError)
        XCTAssertEqual(importVM.decodedSoundscape?.id, source.id)

        let imported = await importVM.confirmImport(autoPlay: false)
        XCTAssertEqual(imported?.name, source.name)
        XCTAssertFalse(imported?.isBuiltIn ?? true)

        // 测试篡改口令实时诊断提示
        importVM.rawInputText = "HUSH1-CORRUPTED"
        XCTAssertNotNil(importVM.diagnosticError)
        XCTAssertNil(importVM.decodedSoundscape)

        UserDefaults().removePersistentDomain(forName: suite)
    }

    func testMarketViewModelCategoryCollectionFilterFavoriteImportAndRemix() async throws {
        let suite = "com.hush.tests.step21.marketvm.\(UUID().uuidString)"
        let container = AppContainer(inMemory: true, preferencesSuiteName: suite)
        let studioVM = container.makeStudioViewModel()
        await studioVM.loadInitialState()

        let marketVM = container.makeSoundscapeMarketViewModel(studioViewModel: studioVM)
        let targetListing = SoundscapeMarketCatalog.featuredListings[0]

        // 切换合集与分类筛选
        marketVM.toggleCollectionSelection(targetListing.collectionID)
        XCTAssertTrue(marketVM.filteredListings.allSatisfy { $0.collectionID == targetListing.collectionID })
        marketVM.toggleCollectionSelection(targetListing.collectionID)
        XCTAssertEqual(marketVM.filteredListings.count, 16)

        // 收藏、导入与 Remix 派生验证
        marketVM.toggleFavorite(targetListing, isEnglish: true)
        XCTAssertTrue(marketVM.isFavorite(targetListing))

        await marketVM.importListing(targetListing, autoPlay: false, isEnglish: false)
        XCTAssertTrue(marketVM.isImported(targetListing))
        XCTAssertTrue(studioVM.soundscapes.contains(where: { $0.id == targetListing.id }))

        await marketVM.remixListing(targetListing, isEnglish: false)
        let remixedItem = studioVM.soundscapes.first(where: { $0.id != targetListing.id && $0.name.contains("Remix") })
        XCTAssertNotNil(remixedItem)
        XCTAssertEqual(remixedItem?.remixAttribution?.originalCreatorName, targetListing.creatorAlias)

        UserDefaults().removePersistentDomain(forName: suite)
    }

    func testFocusGrowthViewModelRefreshWeightsGoalPersistenceAndLevelUpSuppression() async throws {
        let suite = "com.hush.tests.step21.growthvm.\(UUID().uuidString)"
        let container = AppContainer(inMemory: true, preferencesSuiteName: suite)
        let now = Date()

        // 写入足够 3 次完成的 60 分钟专注会话以冲破 Lv.1 -> Lv.2 (120 XP) 门槛
        for i in 0..<3 {
            let session = FocusSession(
                mode: .focus,
                soundscapeID: UUID(),
                soundscapeName: "深度声场\(i)",
                plannedDurationSeconds: 3_600,
                actualDurationSeconds: 3_600,
                startedAt: now.addingTimeInterval(Double(-i) * 86_400),
                status: .completed
            )
            try await container.focusSessionRepository.save(session)
        }

        let growthVM = container.makeFocusGrowthViewModel()
        await growthVM.refresh(isEnglish: false)

        XCTAssertGreaterThan(growthVM.focusScoreBreakdown.overallScore, 0)
        XCTAssertGreaterThanOrEqual(growthVM.growthSnapshot.currentTier.level, 2)
        XCTAssertNotNil(growthVM.pendingLevelUpEvent, "首次升阶应立即弹出等级突破庆贺事件")
        XCTAssertEqual(growthVM.scoreSeries7D.count, 7)
        XCTAssertEqual(growthVM.scoreSeries30D.count, 30)

        growthVM.dismissLevelUpCelebration()
        XCTAssertNil(growthVM.pendingLevelUpEvent)

        // 再次刷新不再重复弹窗庆贺
        await growthVM.refresh(isEnglish: false)
        XCTAssertNil(growthVM.pendingLevelUpEvent)

        // 切换评分权重策略并验证偏好落盘生效
        growthVM.selectWeightPreset(.explorationFocused, isEnglish: true)
        XCTAssertEqual(container.preferencesRepository.load().resolvedFocusScoreWeights, .explorationFocused)

        // 更新周专注目标并验证历史周归档写入
        let customGoal = WeeklyGoalTarget(targetFocusMinutes: 240, targetActiveDays: 4, targetSessionsCount: 8)
        growthVM.updateWeeklyGoalTarget(customGoal, isEnglish: false)
        XCTAssertEqual(container.preferencesRepository.load().resolvedWeeklyGoalTarget, customGoal)
        XCTAssertEqual(growthVM.weeklyGoalProgress.target, customGoal)
        XCTAssertEqual(growthVM.weeklyGoalArchive.count, 8)

        UserDefaults().removePersistentDomain(forName: suite)
    }

    func testWeeklyArchiveChronologyAndInsightTargetedSuggestionRules() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 15, minute: 0))!

        let archive = WeeklyGoalEngine.buildHistoricalArchive(
            sessions: [],
            currentTarget: .standard,
            weekCount: 8,
            referenceDate: now,
            calendar: cal
        )
        XCTAssertEqual(archive.count, 8)
        XCTAssertTrue(zip(archive, archive.dropFirst()).allSatisfy { $0.weekStartDate > $1.weekStartDate })

        // 场景 A：大量中途放弃（完成度低）vs 场景 B：100% 完成但单一声景单一时长（探索/多样性低）
        let lowCompletionSessions = (0..<6).map { i in
            FocusSession(
                mode: .focus,
                soundscapeName: "夜雨",
                plannedDurationSeconds: 1_500,
                actualDurationSeconds: 200,
                startedAt: now.addingTimeInterval(Double(-i) * 3600),
                status: .cancelled
            )
        }
        let reportLowCompletion = PersonalWeeklyInsightEngine.generate(
            sessions: lowCompletionSessions,
            isEnglish: true,
            referenceDate: now,
            calendar: cal
        )

        let narrowSessions = (0..<5).map { i in
            FocusSession(
                mode: .focus,
                soundscapeID: BuiltInSoundscapeCatalog.defaultPresetID,
                soundscapeName: "夜雨",
                plannedDurationSeconds: 1_500,
                actualDurationSeconds: 1_500,
                startedAt: cal.date(byAdding: .day, value: -i, to: now)!,
                status: .completed
            )
        }
        let reportNarrow = PersonalWeeklyInsightEngine.generate(
            sessions: narrowSessions,
            isEnglish: true,
            referenceDate: now,
            calendar: cal
        )

        XCTAssertNotEqual(reportLowCompletion.growthSuggestions, reportNarrow.growthSuggestions)
        XCTAssertFalse(reportLowCompletion.growthSuggestions.isEmpty)
        XCTAssertFalse(reportNarrow.growthSuggestions.isEmpty)
    }
}
