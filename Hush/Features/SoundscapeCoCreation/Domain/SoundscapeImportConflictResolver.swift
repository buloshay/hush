import Foundation

/// 【职责说明】：定义通过分享码或声景市场导入新声景遇到同 ID 冲突时的合并解决策略。
/// 【设计模式】：策略枚举（Conflict Resolution Strategy Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与保护系统内置预设不可被篡改原则。
public enum SoundscapeImportConflictStrategy: String, CaseIterable, Identifiable, Sendable {
    /// 保留现有声景，同时分配全新 UUID 作为副本来保存导入版本
    case keepBothAsNewCopy
    /// 将导入声景中含有的声层与混响设置非破坏性地并入同名/同 ID 自定义声景
    case mergeLayersIntoExisting
    /// 直接用导入的配方覆盖现有同 ID 自定义声景（若现有声景为系统内置，则安全降级为保留副本）
    case overwriteExisting

    public var id: String { rawValue }

    /// 双语展示名称
    public func displayTitle(isEnglish: Bool) -> String {
        switch self {
        case .keepBothAsNewCopy:
            return isEnglish ? "Keep Both (Save as New Copy)" : "保留两者（另存新副本）"
        case .mergeLayersIntoExisting:
            return isEnglish ? "Merge Layers into Existing" : "合并声层到已有配方"
        case .overwriteExisting:
            return isEnglish ? "Replace Existing Custom Mix" : "覆盖现有自定义声景"
        }
    }
}

/// 【职责说明】：描述一次分享码或市场声景导入解析结果与冲突处理结论，供界面向用户展示可预见确认预览。
/// 【设计模式】：不可变解析结论快照（Resolution Result Snapshot）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct SoundscapeImportResolutionResult: Equatable, Sendable {
    /// 最终应持久化写入本地仓库的声景实体（始终为 `isBuiltIn = false`）
    public let resolvedSoundscape: Soundscape
    /// 实际生效的处理策略（遇到系统内置冲突时可能由 `.overwriteExisting` 降级）
    public let appliedStrategy: SoundscapeImportConflictStrategy
    /// 是否检测到了同 ID 碰撞
    public let hadIDConflict: Bool
    /// 若发生冲突，原同 ID 声景是否受内置保护
    public let conflictedWithBuiltIn: Bool
}

/// 【职责说明】：无状态导入冲突裁决引擎与 Remix 谱系生成器，确保分享码闭环安全无损地落地到个人声景库。
/// 【设计模式】：无状态领域服务（Stateless Domain Service）。
/// 【设计原则】：遵循单一职责原则(SRP)、开闭原则(OCP)与零持久化副作用纯函数原则。
public enum SoundscapeImportConflictResolver: Sendable {
    /// 【业务意图】：依据本地既有声景列表和用户选择策略，计算最终落库声景。
    /// 【边界条件】：系统内置声景禁止被覆写或混入损坏，遇到碰撞时安全切分新 UUID 副本并保留原始署名链。
    /// 【副作用】：纯函数计算，不直接调用数据库。
    public static func resolve(
        incoming: Soundscape,
        existingSoundscapes: [Soundscape],
        strategy: SoundscapeImportConflictStrategy,
        now: Date = Date()
    ) -> SoundscapeImportResolutionResult {
        let match = existingSoundscapes.first { $0.id == incoming.id }
        let hasConflict = match != nil
        let builtInProtected = match?.isBuiltIn ?? false

        guard let existing = match else {
            let fresh = Soundscape(
                id: incoming.id,
                name: incoming.name,
                subtitle: incoming.subtitle,
                layers: normalizedLayers(incoming.layers),
                isFavorite: false,
                isBuiltIn: false,
                reverbConfig: incoming.reverbConfig,
                remixAttribution: incoming.remixAttribution,
                createdAt: now,
                updatedAt: now
            )
            return SoundscapeImportResolutionResult(
                resolvedSoundscape: fresh,
                appliedStrategy: strategy,
                hadIDConflict: false,
                conflictedWithBuiltIn: false
            )
        }

        // 内置预设保护：永不覆盖或改写系统自带配方
        let effectiveStrategy: SoundscapeImportConflictStrategy =
            existing.isBuiltIn ? .keepBothAsNewCopy : strategy

        switch effectiveStrategy {
        case .keepBothAsNewCopy:
            let copy = Soundscape(
                id: UUID(),
                name: "\(incoming.name) · 导入",
                subtitle: incoming.subtitle,
                layers: normalizedLayers(incoming.layers),
                isFavorite: existing.isFavorite,
                isBuiltIn: false,
                reverbConfig: incoming.reverbConfig,
                remixAttribution: incoming.remixAttribution,
                createdAt: now,
                updatedAt: now
            )
            return SoundscapeImportResolutionResult(
                resolvedSoundscape: copy,
                appliedStrategy: .keepBothAsNewCopy,
                hadIDConflict: hasConflict,
                conflictedWithBuiltIn: builtInProtected
            )

        case .mergeLayersIntoExisting:
            var mergedByKind: [SoundKind: SoundLayer] = [:]
            for layer in existing.layers {
                mergedByKind[layer.kind] = layer
            }
            for incomingLayer in incoming.layers where !incomingLayer.isMuted || mergedByKind[incomingLayer.kind] == nil {
                mergedByKind[incomingLayer.kind] = incomingLayer
            }
            let mergedLayers = normalizedLayers(Array(mergedByKind.values))
            let merged = Soundscape(
                id: existing.id,
                name: existing.name,
                subtitle: incoming.subtitle.isEmpty ? existing.subtitle : incoming.subtitle,
                layers: mergedLayers,
                isFavorite: existing.isFavorite,
                isBuiltIn: false,
                reverbConfig: incoming.reverbConfig ?? existing.reverbConfig,
                remixAttribution: incoming.remixAttribution ?? existing.remixAttribution,
                createdAt: existing.createdAt,
                updatedAt: now
            )
            return SoundscapeImportResolutionResult(
                resolvedSoundscape: merged,
                appliedStrategy: .mergeLayersIntoExisting,
                hadIDConflict: hasConflict,
                conflictedWithBuiltIn: builtInProtected
            )

        case .overwriteExisting:
            let replaced = Soundscape(
                id: existing.id,
                name: incoming.name,
                subtitle: incoming.subtitle,
                layers: normalizedLayers(incoming.layers),
                isFavorite: existing.isFavorite,
                isBuiltIn: false,
                reverbConfig: incoming.reverbConfig,
                remixAttribution: incoming.remixAttribution,
                createdAt: existing.createdAt,
                updatedAt: now
            )
            return SoundscapeImportResolutionResult(
                resolvedSoundscape: replaced,
                appliedStrategy: .overwriteExisting,
                hadIDConflict: hasConflict,
                conflictedWithBuiltIn: builtInProtected
            )
        }
    }

    /// 【业务意图】：将任意声景（内置预设、声景市场条目或分享码导入作品）派生为当前用户的可编辑自定义 Remix，并完整写入署名传承链。
    /// 【边界条件】：默认自动追加 `" · Remix"` 后缀（用户传入自定义名字则优先使用）；保证新 ID 与 `isBuiltIn = false`。
    /// 【副作用】：纯计算，无副作用。
    public static func makeRemix(
        from source: Soundscape,
        sourceCreatorAlias: String? = nil,
        remixerAlias: String = "我的创作",
        customName: String? = nil,
        now: Date = Date()
    ) -> Soundscape {
        let baseCreator = (sourceCreatorAlias?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
            $0.isEmpty ? nil : $0
        } ?? (source.isBuiltIn ? "Hush 声屿工坊" : (source.remixAttribution?.originalCreatorName ?? "声屿旅人"))

        let cleanRemixer = remixerAlias.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveRemixer = cleanRemixer.isEmpty ? "我的创作" : cleanRemixer

        let attribution: SoundscapeRemixAttribution
        if let existingAttr = source.remixAttribution {
            attribution = existingAttr.nextGeneration(
                fromSourceID: source.id,
                sourceTitle: source.name,
                newCreatorName: effectiveRemixer,
                now: now
            )
        } else {
            attribution = SoundscapeRemixAttribution(
                sourceSoundscapeID: source.id,
                sourceTitle: source.name,
                originalCreatorName: baseCreator,
                remixDepth: 1,
                lineageTrail: [baseCreator, effectiveRemixer],
                remixedAt: now
            )
        }

        let trimmedCustom = customName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let remixTitle = (trimmedCustom?.isEmpty == false)
            ? trimmedCustom!
            : "\(source.name) · Remix"

        return Soundscape(
            id: UUID(),
            name: remixTitle,
            subtitle: source.subtitle,
            layers: normalizedLayers(source.layers),
            isFavorite: false,
            isBuiltIn: false,
            reverbConfig: source.reverbConfig,
            remixAttribution: attribution,
            createdAt: now,
            updatedAt: now
        )
    }

    private static func normalizedLayers(_ raw: [SoundLayer]) -> [SoundLayer] {
        raw.sorted { $0.sortOrder < $1.sortOrder }.enumerated().map { idx, item in
            SoundLayer(
                kind: item.kind,
                volume: item.volume,
                pan: item.pan,
                tone: item.tone,
                isMuted: item.isMuted,
                sortOrder: idx,
                binauralCarrierHz: item.binauralCarrierHz,
                binauralBeatHz: item.binauralBeatHz,
                designParams: item.designParams,
                dspConfig: item.dspConfig,
                customSoundID: item.customSoundID,
                customSoundName: item.customSoundName
            )
        }
    }
}
