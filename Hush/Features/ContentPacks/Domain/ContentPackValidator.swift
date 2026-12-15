import Foundation

/// 【职责说明】：内容包 Schema 版本迁移与逐条目完整性校验引擎，支持 v1 -> v2 自动升版、引用声源合法性检查、双语齐备性校验与损坏数据优雅降级。
/// 【设计模式】：管道校验与容错解析器（Validation Pipeline & Resilient Item Decoder）。
/// 【设计原则】：遵循单一职责原则(SRP)与韧性降级原则（局部损坏绝不崩毁全库）。
public enum ContentPackValidator: Sendable {
    private struct ResilientBox<T: Decodable>: Decodable {
        let value: T?
        let decodeError: String?

        init(from decoder: Decoder) {
            do {
                self.value = try T(from: decoder)
                self.decodeError = nil
            } catch {
                self.value = nil
                self.decodeError = error.localizedDescription
            }
        }
    }

    /// 【业务意图】：对原始 JSON 内容包集合执行 Schema 迁移、逐项解码、唯一性与外键关联性校验，返回只读可用内容目录。
    /// 【边界条件】：若任意文件缺失或 JSON 损坏，自动记录 `.error` 级诊断并使用内建核心声景/课程兜底，绝不抛出崩溃。
    /// 【副作用】：纯计算，无磁盘与持久化写入副作用。
    public static func validateAndLoad(from raw: ContentPackRawPayloads) -> LoadedContentCatalog {
        var diagnostics: [ContentPackDiagnostic] = []
        var didDegrade = false
        let decoder = JSONDecoder()

        // 1. Manifest 解析与版本迁移检验
        let manifest = parseAndMigrateManifest(
            data: raw.manifestData,
            decoder: decoder,
            diagnostics: &diagnostics,
            didDegrade: &didDegrade
        )

        // 2. 逐项解析声景包并验证声源枚举与 ID 唯一性
        var validSoundscapes = decodeAndValidateSoundscapes(
            data: raw.soundscapesData,
            decoder: decoder,
            diagnostics: &diagnostics,
            didDegrade: &didDegrade
        )
        if validSoundscapes.isEmpty {
            didDegrade = true
            diagnostics.append(
                ContentPackDiagnostic(
                    severity: .warning,
                    packFile: "soundscapes_pack.json",
                    message: "声景包为空或全部条目损坏，已回退启用内建 12 套核心声景"
                )
            )
            validSoundscapes = fallbackCoreSoundscapePackItems()
        }
        let validSoundscapeIDs = Set(validSoundscapes.map(\.id))

        // 3. 逐项解析多日疗愈计划并验证日序连续性与声源引用
        var validPrograms = decodeAndValidatePrograms(
            data: raw.programsData,
            decoder: decoder,
            diagnostics: &diagnostics,
            didDegrade: &didDegrade
        )
        if validPrograms.isEmpty {
            didDegrade = true
            diagnostics.append(
                ContentPackDiagnostic(
                    severity: .warning,
                    packFile: "programs_pack.json",
                    message: "疗愈计划包为空或全部损坏，已回退启用核心内置疗愈计划"
                )
            )
            validPrograms = fallbackCoreProgramPackItems()
        }

        // 4. 逐项解析睡前故事与放松脚本并验证关联声景引用
        let validStories = decodeAndValidateStories(
            data: raw.storiesData,
            validSoundscapeIDs: validSoundscapeIDs,
            decoder: decoder,
            diagnostics: &diagnostics,
            didDegrade: &didDegrade
        )

        // 5. 呼吸法脚本与成就元数据
        let validBreathing = decodeResilientArray(
            BreathingScriptPackItem.self,
            data: raw.breathingScriptsData,
            fileName: "breathing_scripts_pack.json",
            decoder: decoder,
            diagnostics: &diagnostics,
            didDegrade: &didDegrade
        )

        let validAchievements = decodeResilientArray(
            AchievementPackItem.self,
            data: raw.achievementsData,
            fileName: "achievements_pack.json",
            decoder: decoder,
            diagnostics: &diagnostics,
            didDegrade: &didDegrade
        )

        let validSeasonalPack = decodeAndValidateSeasonalPack(
            data: raw.seasonalData,
            validSoundscapeIDs: validSoundscapeIDs,
            validStoryIDs: Set(validStories.map(\.id)),
            decoder: decoder,
            diagnostics: &diagnostics,
            didDegrade: &didDegrade
        )

        let validHelpArticles = decodeAndValidateHelpArticles(
            data: raw.helpCenterData,
            decoder: decoder,
            diagnostics: &diagnostics,
            didDegrade: &didDegrade
        )

        return LoadedContentCatalog(
            manifest: manifest,
            soundscapes: validSoundscapes,
            programs: validPrograms,
            stories: validStories,
            breathingScripts: validBreathing,
            achievements: validAchievements,
            seasonalPack: validSeasonalPack,
            helpArticles: validHelpArticles,
            diagnostics: diagnostics,
            didDegradeGracefully: didDegrade
        )
    }

    // MARK: - 1. Manifest & Schema 迁移

    private static func parseAndMigrateManifest(
        data: Data?,
        decoder: JSONDecoder,
        diagnostics: inout [ContentPackDiagnostic],
        didDegrade: inout Bool
    ) -> ContentPackManifest {
        guard let data, !data.isEmpty else {
            didDegrade = true
            diagnostics.append(
                ContentPackDiagnostic(
                    severity: .error,
                    packFile: "content_pack_manifest.json",
                    message: "缺少清单文件，已降级为默认 Schema v2 清单"
                )
            )
            return ContentPackManifest()
        }

        do {
            let decoded = try decoder.decode(ContentPackManifest.self, from: data)
            if decoded.schemaVersion == 1 {
                diagnostics.append(
                    ContentPackDiagnostic(
                        severity: .warning,
                        packFile: "content_pack_manifest.json",
                        itemID: decoded.packID,
                        message: "检测到旧版 Schema v1 清单，已自动迁移至 Schema v2"
                    )
                )
                return ContentPackManifest(
                    schemaVersion: ContentPackManifest.currentSchemaVersion,
                    packID: decoded.packID,
                    packVersion: decoded.packVersion,
                    updatedAt: decoded.updatedAt
                )
            } else if decoded.schemaVersion > ContentPackManifest.currentSchemaVersion {
                didDegrade = true
                diagnostics.append(
                    ContentPackDiagnostic(
                        severity: .warning,
                        packFile: "content_pack_manifest.json",
                        itemID: decoded.packID,
                        message: "内容包 Schema v\(decoded.schemaVersion) 高于客户端支持的 v\(ContentPackManifest.currentSchemaVersion)，以兼容模式加载"
                    )
                )
            }
            return decoded
        } catch {
            didDegrade = true
            diagnostics.append(
                ContentPackDiagnostic(
                    severity: .error,
                    packFile: "content_pack_manifest.json",
                    message: "清单 JSON 解析失败：\(error.localizedDescription)"
                )
            )
            return ContentPackManifest()
        }
    }

    // MARK: - 2. 声景包解析与完整性校验

    private static func decodeAndValidateSoundscapes(
        data: Data?,
        decoder: JSONDecoder,
        diagnostics: inout [ContentPackDiagnostic],
        didDegrade: inout Bool
    ) -> [SoundscapePackItem] {
        let rawItems = decodeResilientArray(
            SoundscapePackItem.self,
            data: data,
            fileName: "soundscapes_pack.json",
            decoder: decoder,
            diagnostics: &diagnostics,
            didDegrade: &didDegrade
        )

        var seenIDs = Set<UUID>()
        var result: [SoundscapePackItem] = []

        for item in rawItems {
            let idStr = item.id.uuidString
            guard !seenIDs.contains(item.id) else {
                didDegrade = true
                diagnostics.append(
                    ContentPackDiagnostic(
                        severity: .warning,
                        packFile: "soundscapes_pack.json",
                        itemID: idStr,
                        message: "声景 UUID 重复，已跳过后续副本"
                    )
                )
                continue
            }

            guard item.name.isComplete, item.subtitle.isComplete else {
                didDegrade = true
                diagnostics.append(
                    ContentPackDiagnostic(
                        severity: .error,
                        packFile: "soundscapes_pack.json",
                        itemID: idStr,
                        message: "声景双语名称或副标题不完整，已隔离跳过"
                    )
                )
                continue
            }

            guard !item.layers.isEmpty else {
                didDegrade = true
                diagnostics.append(
                    ContentPackDiagnostic(
                        severity: .error,
                        packFile: "soundscapes_pack.json",
                        itemID: idStr,
                        message: "声景不包含任何有效声层，已跳过"
                    )
                )
                continue
            }

            let invalidKinds = item.layers.map(\.kind).filter { SoundKind(rawValue: $0) == nil }
            guard invalidKinds.isEmpty else {
                didDegrade = true
                diagnostics.append(
                    ContentPackDiagnostic(
                        severity: .error,
                        packFile: "soundscapes_pack.json",
                        itemID: idStr,
                        message: "引用了未知程序化声源类型：\(invalidKinds.joined(separator: ", "))"
                    )
                )
                continue
            }

            seenIDs.insert(item.id)
            result.append(item)
        }

        return result
    }

    // MARK: - 3. 多日疗愈计划解析与校验

    private static func decodeAndValidatePrograms(
        data: Data?,
        decoder: JSONDecoder,
        diagnostics: inout [ContentPackDiagnostic],
        didDegrade: inout Bool
    ) -> [HealingProgramPackItem] {
        let rawItems = decodeResilientArray(
            HealingProgramPackItem.self,
            data: data,
            fileName: "programs_pack.json",
            decoder: decoder,
            diagnostics: &diagnostics,
            didDegrade: &didDegrade
        )

        var seenIDs = Set<String>()
        var result: [HealingProgramPackItem] = []

        for item in rawItems {
            guard !seenIDs.contains(item.id) else {
                didDegrade = true
                diagnostics.append(
                    ContentPackDiagnostic(
                        severity: .warning,
                        packFile: "programs_pack.json",
                        itemID: item.id,
                        message: "疗愈计划 ID 重复，已跳过后续副本"
                    )
                )
                continue
            }

            guard item.title.isComplete, item.subtitle.isComplete, item.overviewCopy.isComplete else {
                didDegrade = true
                diagnostics.append(
                    ContentPackDiagnostic(
                        severity: .error,
                        packFile: "programs_pack.json",
                        itemID: item.id,
                        message: "疗愈计划主文案缺少中英双语文本"
                    )
                )
                continue
            }

            let sortedDays = item.days.sorted { $0.dayIndex < $1.dayIndex }
            let expectedIndices = Array(1...max(1, sortedDays.count))
            let actualIndices = sortedDays.map(\.dayIndex)
            let hasInvalidDay = sortedDays.isEmpty
                || actualIndices != expectedIndices
                || sortedDays.contains { day in
                    !day.title.isComplete
                        || !day.subtitle.isComplete
                        || !day.guidanceCopy.isComplete
                        || day.suggestedDurationMinutes <= 0
                        || day.layerSpecs.isEmpty
                        || day.layerSpecs.contains { SoundKind(rawValue: $0.kind) == nil }
                }

            guard !hasInvalidDay else {
                didDegrade = true
                diagnostics.append(
                    ContentPackDiagnostic(
                        severity: .error,
                        packFile: "programs_pack.json",
                        itemID: item.id,
                        message: "疗愈计划日序不连续或单日声源/双语校验未通过，已隔离"
                    )
                )
                continue
            }

            seenIDs.insert(item.id)
            result.append(item)
        }

        return result
    }

    // MARK: - 4. 睡前故事与放松引导脚本解析校验

    private static func decodeAndValidateStories(
        data: Data?,
        validSoundscapeIDs: Set<UUID>,
        decoder: JSONDecoder,
        diagnostics: inout [ContentPackDiagnostic],
        didDegrade: inout Bool
    ) -> [BedtimeStoryItem] {
        let rawItems = decodeResilientArray(
            BedtimeStoryItem.self,
            data: data,
            fileName: "stories_pack.json",
            decoder: decoder,
            diagnostics: &diagnostics,
            didDegrade: &didDegrade
        )

        var seenIDs = Set<String>()
        var result: [BedtimeStoryItem] = []

        for item in rawItems {
            guard !seenIDs.contains(item.id) else {
                didDegrade = true
                diagnostics.append(
                    ContentPackDiagnostic(
                        severity: .warning,
                        packFile: "stories_pack.json",
                        itemID: item.id,
                        message: "故事/脚本 ID 重复，已跳过"
                    )
                )
                continue
            }

            guard item.title.isComplete,
                  item.subtitle.isComplete,
                  item.authorNote.isComplete,
                  item.estimatedMinutes > 0,
                  !item.segments.isEmpty,
                  item.segments.allSatisfy({ $0.body.isComplete })
            else {
                didDegrade = true
                diagnostics.append(
                    ContentPackDiagnostic(
                        severity: .error,
                        packFile: "stories_pack.json",
                        itemID: item.id,
                        message: "故事/脚本文案或段落双语完整性校验失败，已跳过"
                    )
                )
                continue
            }

            let resolvedSoundscapeID: UUID
            if validSoundscapeIDs.contains(item.recommendedSoundscapeID) {
                resolvedSoundscapeID = item.recommendedSoundscapeID
            } else {
                didDegrade = true
                diagnostics.append(
                    ContentPackDiagnostic(
                        severity: .warning,
                        packFile: "stories_pack.json",
                        itemID: item.id,
                        message: "推荐声景 \(item.recommendedSoundscapeID.uuidString) 不存在，已自动回退默认声景"
                    )
                )
                resolvedSoundscapeID = BuiltInSoundscapeCatalog.defaultPresetID
            }

            let sanitized = BedtimeStoryItem(
                id: item.id,
                kind: item.kind,
                category: item.category,
                title: item.title,
                subtitle: item.subtitle,
                authorNote: item.authorNote,
                estimatedMinutes: item.estimatedMinutes,
                scenarios: item.scenarios,
                recommendedSoundscapeID: resolvedSoundscapeID,
                accentHex: item.accentHex,
                segments: item.segments.sorted { $0.index < $1.index }
            )

            seenIDs.insert(sanitized.id)
            result.append(sanitized)
        }

        return result
    }

    // MARK: - 通用容错数组解码器与核心兜底

    private static func decodeResilientArray<T: Decodable>(
        _ type: T.Type,
        data: Data?,
        fileName: String,
        decoder: JSONDecoder,
        diagnostics: inout [ContentPackDiagnostic],
        didDegrade: inout Bool
    ) -> [T] {
        guard let data, !data.isEmpty else {
            didDegrade = true
            diagnostics.append(
                ContentPackDiagnostic(
                    severity: .error,
                    packFile: fileName,
                    message: "数据包缺失或为空"
                )
            )
            return []
        }

        do {
            let boxes = try decoder.decode([ResilientBox<T>].self, from: data)
            var items: [T] = []
            for (idx, box) in boxes.enumerated() {
                if let value = box.value {
                    items.append(value)
                } else {
                    didDegrade = true
                    diagnostics.append(
                        ContentPackDiagnostic(
                            severity: .error,
                            packFile: fileName,
                            itemID: "index_\(idx)",
                            message: "条目反序列化损坏已跳过：\(box.decodeError ?? "未知错误")"
                        )
                    )
                }
            }
            return items
        } catch {
            didDegrade = true
            diagnostics.append(
                ContentPackDiagnostic(
                    severity: .error,
                    packFile: fileName,
                    message: "JSON 数组顶层结构损坏：\(error.localizedDescription)"
                )
            )
            return []
        }
    }

    private static func fallbackCoreSoundscapePackItems() -> [SoundscapePackItem] {
        BuiltInSoundscapeCatalog.presets.map { soundscape in
            let dtos = soundscape.layers.map { layer in
                SoundscapePackLayerDTO(
                    kind: layer.kind.rawValue,
                    volume: layer.volume,
                    pan: layer.pan,
                    tone: layer.tone,
                    binauralCarrierHz: layer.binauralCarrierHz,
                    binauralBeatHz: layer.binauralBeatHz,
                    dspConfig: layer.dspConfig
                )
            }
            return SoundscapePackItem(
                id: soundscape.id,
                name: LocalizedStringPair(
                    zhHans: soundscape.name,
                    en: HushBilingualContentCatalog.soundscapeTitle(for: soundscape, language: .en)
                ),
                subtitle: LocalizedStringPair(
                    zhHans: soundscape.subtitle,
                    en: HushBilingualContentCatalog.soundscapeSubtitle(for: soundscape, language: .en)
                ),
                scenarios: [.sleep, .deepFocus],
                recommendedMinutes: 30,
                isCreatorExclusive: false,
                reverbConfig: soundscape.resolvedReverbConfig,
                layers: dtos
            )
        }
    }

    private static func fallbackCoreProgramPackItems() -> [HealingProgramPackItem] {
        BuiltInHealingProgramCatalog.programs.map { program in
            let dayDTOs = program.days.map { day in
                HealingProgramPackDayDTO(
                    dayIndex: day.dayIndex,
                    title: LocalizedStringPair(zhHans: day.title, en: day.title),
                    subtitle: LocalizedStringPair(zhHans: day.subtitle, en: day.subtitle),
                    guidanceCopy: LocalizedStringPair(zhHans: day.guidanceCopy, en: day.guidanceCopy),
                    suggestedDurationMinutes: day.suggestedDurationMinutes,
                    recommendedSoundscapeID: day.recommendedSoundscapeID,
                    layerSpecs: day.layerSpecs.map { spec in
                        SoundscapePackLayerDTO(
                            kind: spec.kind.rawValue,
                            volume: spec.volume,
                            tone: spec.tone,
                            binauralCarrierHz: spec.binauralCarrierHz,
                            binauralBeatHz: spec.binauralBeatHz
                        )
                    },
                    reverbConfig: day.reverbConfig,
                    isSleepSession: day.isSleepSession
                )
            }
            return HealingProgramPackItem(
                id: program.id,
                title: LocalizedStringPair(
                    zhHans: program.title,
                    en: HushBilingualContentCatalog.programTitle(program, language: .en)
                ),
                subtitle: LocalizedStringPair(
                    zhHans: program.subtitle,
                    en: HushBilingualContentCatalog.programSubtitle(program, language: .en)
                ),
                overviewCopy: LocalizedStringPair(zhHans: program.overviewCopy, en: program.overviewCopy),
                category: program.category,
                accentHex: program.accentHex,
                scenarios: [.relaxation],
                days: dayDTOs
            )
        }
    }

    // MARK: - 6. 四季内容包与帮助中心解析校验

    private static func decodeAndValidateSeasonalPack(
        data: Data?,
        validSoundscapeIDs: Set<UUID>,
        validStoryIDs: Set<String>,
        decoder: JSONDecoder,
        diagnostics: inout [ContentPackDiagnostic],
        didDegrade: inout Bool
    ) -> SeasonalContentPack {
        guard let data else {
            return fallbackSeasonalPack()
        }

        do {
            let decoded = try decoder.decode(SeasonalContentPack.self, from: data)
            var validCollections: [SeasonalCollectionItem] = []
            var seenSeasons = Set<HushSeason>()

            for col in decoded.collections {
                guard !seenSeasons.contains(col.season) else {
                    didDegrade = true
                    diagnostics.append(
                        ContentPackDiagnostic(
                            severity: .warning,
                            packFile: "seasonal_pack.json",
                            itemID: col.id,
                            message: "季节合集重复，已跳过副本"
                        )
                    )
                    continue
                }
                guard col.title.isComplete,
                      col.subtitle.isComplete,
                      col.curatorIntro.isComplete,
                      col.motto.isComplete,
                      !col.signatureLayers.isEmpty,
                      col.signatureLayers.allSatisfy({ SoundKind(rawValue: $0.kind) != nil })
                else {
                    didDegrade = true
                    diagnostics.append(
                        ContentPackDiagnostic(
                            severity: .error,
                            packFile: "seasonal_pack.json",
                            itemID: col.id,
                            message: "季节合集双语或声源签名层校验失败，已跳过"
                        )
                    )
                    continue
                }

                let sanitizedSoundscapeIDs = col.featuredSoundscapeIDs.filter { validSoundscapeIDs.contains($0) }
                let sanitizedStoryIDs = col.featuredStoryIDs.filter { validStoryIDs.contains($0) }
                if sanitizedSoundscapeIDs.count != col.featuredSoundscapeIDs.count ||
                    sanitizedStoryIDs.count != col.featuredStoryIDs.count {
                    didDegrade = true
                    diagnostics.append(
                        ContentPackDiagnostic(
                            severity: .warning,
                            packFile: "seasonal_pack.json",
                            itemID: col.id,
                            message: "季节合集内包含未知关联声景或故事 ID，已过滤保留合法引用"
                        )
                    )
                }

                seenSeasons.insert(col.season)
                validCollections.append(
                    SeasonalCollectionItem(
                        id: col.id,
                        season: col.season,
                        title: col.title,
                        subtitle: col.subtitle,
                        curatorIntro: col.curatorIntro,
                        motto: col.motto,
                        symbolName: col.symbolName,
                        accentHex: col.accentHex,
                        featuredSoundscapeIDs: sanitizedSoundscapeIDs,
                        featuredStoryIDs: sanitizedStoryIDs,
                        reverbConfig: col.reverbConfig,
                        signatureLayers: col.signatureLayers
                    )
                )
            }

            if validCollections.isEmpty {
                didDegrade = true
                diagnostics.append(
                    ContentPackDiagnostic(
                        severity: .warning,
                        packFile: "seasonal_pack.json",
                        message: "四季内容包无有效合集，已回退启用最小内置四季配置"
                    )
                )
                return fallbackSeasonalPack()
            }

            let validAchievements = decoded.achievements.filter {
                $0.title.isComplete && $0.subtitle.isComplete && $0.criteriaText.isComplete && $0.targetValue > 0
            }
            return SeasonalContentPack(
                collections: validCollections,
                achievements: validAchievements.isEmpty ? fallbackSeasonalPack().achievements : validAchievements
            )
        } catch {
            didDegrade = true
            diagnostics.append(
                ContentPackDiagnostic(
                    severity: .error,
                    packFile: "seasonal_pack.json",
                    message: "四季内容包 JSON 解析失败：\(error.localizedDescription)"
                )
            )
            return fallbackSeasonalPack()
        }
    }

    private static func decodeAndValidateHelpArticles(
        data: Data?,
        decoder: JSONDecoder,
        diagnostics: inout [ContentPackDiagnostic],
        didDegrade: inout Bool
    ) -> [HelpArticleItem] {
        guard let data else {
            return []
        }

        let rawItems = decodeResilientArray(
            HelpArticleItem.self,
            data: data,
            fileName: "help_center_pack.json",
            decoder: decoder,
            diagnostics: &diagnostics,
            didDegrade: &didDegrade
        )

        var seenIDs = Set<String>()
        var result: [HelpArticleItem] = []

        for article in rawItems {
            guard !seenIDs.contains(article.id) else {
                didDegrade = true
                diagnostics.append(
                    ContentPackDiagnostic(
                        severity: .warning,
                        packFile: "help_center_pack.json",
                        itemID: article.id,
                        message: "帮助文章 ID 重复，已跳过"
                    )
                )
                continue
            }
            guard article.title.isComplete,
                  article.summary.isComplete,
                  !article.sections.isEmpty,
                  article.sections.allSatisfy({ $0.heading.isComplete && $0.body.isComplete })
            else {
                didDegrade = true
                diagnostics.append(
                    ContentPackDiagnostic(
                        severity: .error,
                        packFile: "help_center_pack.json",
                        itemID: article.id,
                        message: "帮助文章双语或章节结构校验未通过，已跳过"
                    )
                )
                continue
            }
            seenIDs.insert(article.id)
            result.append(article)
        }
        return result
    }

    private static func fallbackSeasonalPack() -> SeasonalContentPack {
        let collections: [SeasonalCollectionItem] = HushSeason.allCases.map { season in
            let titlePair: LocalizedStringPair = switch season {
            case .spring: LocalizedStringPair(zhHans: "谷雨苔径", en: "Grain Rain Moss Path")
            case .summer: LocalizedStringPair(zhHans: "夏夜萤河", en: "Firefly Creek Nocturne")
            case .autumn: LocalizedStringPair(zhHans: "红叶风谣", en: "Maple Wind Ballad")
            case .winter: LocalizedStringPair(zhHans: "初雪围炉", en: "First Snow & Hearth")
            }
            let layerKind: SoundKind = switch season {
            case .spring: .rain
            case .summer: .nightCrickets
            case .autumn: .windChimes
            case .winter: .campfire
            }
            return SeasonalCollectionItem(
                id: "season_\(season.rawValue)",
                season: season,
                title: titlePair,
                subtitle: LocalizedStringPair(zhHans: "四时应季声景配方", en: "Seasonal acoustic sanctuary blend"),
                curatorIntro: LocalizedStringPair(zhHans: "依时令轮替呈现的程序化环境声景。", en: "Curated seasonal procedural ambience."),
                motto: LocalizedStringPair(zhHans: "顺应四时节奏，安静此刻。", en: "Move gently with the season."),
                symbolName: season.symbolName,
                accentHex: 0xD89E52,
                featuredSoundscapeIDs: [BuiltInSoundscapeCatalog.defaultPresetID],
                featuredStoryIDs: [],
                reverbConfig: .off,
                signatureLayers: [SoundscapePackLayerDTO(kind: layerKind.rawValue, volume: 0.55, pan: 0.0, tone: 0.5)]
            )
        }
        return SeasonalContentPack(collections: collections, achievements: [])
    }
}
