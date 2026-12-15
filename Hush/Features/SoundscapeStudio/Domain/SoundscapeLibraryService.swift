import Foundation

/// 【职责说明】：声景库领域业务契约，统一收口内置预设幂等注入与用户自定义声景 CRUD 逻辑。
/// 【设计模式】：领域服务协议（Domain Service Protocol）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与接口隔离原则(ISP)。
public protocol SoundscapeLibraryManaging: Sendable {
    /// 【业务意图】：幂等确保全部内置预设已写入持久化层，但不覆盖用户对内置预设的收藏偏好。
    /// 【边界条件】：若内置预设已存在则直接保留原有记录；返回按规则排序后的全量声景列表。
    /// 【副作用】：首次冷启动时向 `SoundscapeRepository` 写入缺失内置预设。
    func seedBuiltInPresetsIfNeeded() async throws -> [Soundscape]

    /// 【业务意图】：读取并按展示优先级排序全部声景（收藏置顶、其余按更新时间倒序）。
    /// 【边界条件】：仓储为空时返回空数组。
    /// 【副作用】：触发只读持久化查询。
    func fetchAllSoundscapes() async throws -> [Soundscape]

    /// 【业务意图】：将当前工作室混音状态保存为一条新的用户自定义声景。
    /// 【边界条件】：仅保留非静音有效声层；若名称为空白或没有活跃声层，应抛出 `HushError.invalidParameter`。
    /// 【副作用】：向持久化层新增一条 `isBuiltIn = false` 的声景记录。
    func saveCustomSoundscape(
        name: String,
        subtitle: String,
        layers: [SoundLayer],
        reverbConfig: ReverbBusConfig?
    ) async throws -> Soundscape

    /// 【业务意图】：落盘外部导入、分享口令还原或 Remix 派生的完整声景（保留既定 ID、混响参数与血缘署名）。
    /// 【边界条件】：强制将 `isBuiltIn` 置为 `false`，至少要求存在 1 个非静音声层且名称非空。
    /// 【副作用】：向持久化层新增或覆写声景记录。
    @discardableResult
    func saveImportedSoundscape(_ soundscape: Soundscape) async throws -> Soundscape

    /// 【业务意图】：重命名并更新指定声景的标题与氛围副标题。
    /// 【边界条件】：若目标不存在抛出 `HushError.entityNotFound`；若新名称为空白抛出 `HushError.invalidParameter`；内置预设不允许重命名。
    /// 【副作用】：更新持久化层记录与 `updatedAt`。
    func renameSoundscape(
        id: UUID,
        newName: String,
        newSubtitle: String
    ) async throws -> Soundscape

    /// 【业务意图】：切换指定声景的收藏星标状态（同时支持内置预设与用户创作）。
    /// 【边界条件】：若记录不存在抛出 `HushError.entityNotFound`。
    /// 【副作用】：更新持久化层 `isFavorite` 字段（不篡改既定内置排序时间或可保留收藏优先）。
    func toggleFavorite(id: UUID) async throws -> Soundscape

    /// 【业务意图】：永久删除用户自定义的声景预设。
    /// 【边界条件】：若目标为内置预设（`isBuiltIn == true`），必须拒绝并抛出 `HushError.invalidParameter`。
    /// 【副作用】：从持久化层移除目标记录。
    func deleteSoundscape(id: UUID) async throws
}

public extension SoundscapeLibraryManaging {
    /// 【业务意图】：保持既有 3 参调用签名的向后兼容性。
    /// 【边界条件】：默认不额外指定全局混响参数。
    /// 【副作用】：委托调用完整重载。
    func saveCustomSoundscape(
        name: String,
        subtitle: String,
        layers: [SoundLayer]
    ) async throws -> Soundscape {
        try await saveCustomSoundscape(
            name: name,
            subtitle: subtitle,
            layers: layers,
            reverbConfig: nil
        )
    }
}

/// 【职责说明】：声景库领域服务默认实现，隔离 ViewModel 与仓储层的业务校验细节。
/// 【设计模式】：领域服务（Domain Service）+ 仓储消费者。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)，仅依赖抽象 `SoundscapeRepository`。
public final class DefaultSoundscapeLibraryService: SoundscapeLibraryManaging {
    private let repository: SoundscapeRepository

    /// 【业务意图】：通过依赖注入声景持久化仓储构造声景库领域服务。
    /// 【边界条件】：不直接依赖 SwiftData 实体类型。
    /// 【副作用】：无副作用。
    public init(repository: SoundscapeRepository) {
        self.repository = repository
    }

    /// 【业务意图】：冷启动时幂等补全缺失的内置声景预设，保留已有用户收藏状态与自建声景。
    /// 【边界条件】：多次重复调用安全幂等，不会造成重复记录。
    /// 【副作用】：按需向仓储写入缺失内置预设。
    public func seedBuiltInPresetsIfNeeded() async throws -> [Soundscape] {
        let existing = try await repository.fetchAll()
        let existingIDs = Set(existing.map(\.id))

        for preset in BuiltInSoundscapeCatalog.presets where !existingIDs.contains(preset.id) {
            try await repository.save(preset)
        }
        return try await fetchAllSoundscapes()
    }

    /// 【业务意图】：读取全量声景并统一应用展示排序规则（收藏优先 -> 用户自建最新优先 -> 内置预设顺序）。
    /// 【边界条件】：稳定排序保证列表不随每次刷新乱跳。
    /// 【副作用】：触发只读持久化查询。
    public func fetchAllSoundscapes() async throws -> [Soundscape] {
        let all = try await repository.fetchAll()
        return sortSoundscapes(all)
    }

    /// 【业务意图】：校验并持久化用户新创建的自定义声景，为各声层分配全新独立 `UUID` 避免与工作台引用冲突。
    /// 【边界条件】：要求至少存在 1 个非静音 (`!isMuted && volume > 0.001`) 声层，且名称非空。
    /// 【副作用】：在仓储层持久化新声景。
    public func saveCustomSoundscape(
        name: String,
        subtitle: String,
        layers: [SoundLayer],
        reverbConfig: ReverbBusConfig? = nil
    ) async throws -> Soundscape {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            throw HushError.invalidParameter("声景名称不能为空")
        }

        let activeLayers = layers
            .filter { !$0.isMuted && $0.volume > 0.001 }
            .enumerated()
            .map { index, layer in
                SoundLayer(
                    id: UUID(),
                    kind: layer.kind,
                    volume: layer.volume,
                    pan: layer.pan,
                    tone: layer.tone,
                    isMuted: false,
                    sortOrder: index,
                    binauralCarrierHz: layer.binauralCarrierHz,
                    binauralBeatHz: layer.binauralBeatHz,
                    designParams: layer.designParams,
                    dspConfig: layer.dspConfig,
                    customSoundID: layer.customSoundID,
                    customSoundName: layer.customSoundName
                )
            }

        guard !activeLayers.isEmpty else {
            throw HushError.invalidParameter("请先至少开启一个声层后再保存为声景")
        }

        let trimmedSubtitle = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let summarySubtitle = trimmedSubtitle.isEmpty
            ? activeLayers.map { $0.customSoundName ?? $0.kind.displayName }.joined(separator: " · ")
            : trimmedSubtitle

        let now = Date()
        let created = Soundscape(
            id: UUID(),
            name: trimmedName,
            subtitle: summarySubtitle,
            layers: activeLayers,
            isFavorite: false,
            isBuiltIn: false,
            reverbConfig: reverbConfig,
            createdAt: now,
            updatedAt: now
        )
        try await repository.save(created)
        return created
    }

    /// 【业务意图】：校验并持久化导入/Remix 声景，保留指定主键、DSP、混响配置与共创署名链。
    /// 【边界条件】：禁止覆写内置标识，强制置 `isBuiltIn = false` 并清洗无效静音声层后分配独立声层 ID。
    /// 【副作用】：向 `SoundscapeRepository` 持久化目标声景。
    @discardableResult
    public func saveImportedSoundscape(_ soundscape: Soundscape) async throws -> Soundscape {
        let trimmedName = soundscape.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            throw HushError.invalidParameter("声景名称不能为空")
        }

        let activeLayers = soundscape.layers
            .filter { !$0.isMuted && $0.volume > 0.001 }
            .enumerated()
            .map { index, layer in
                SoundLayer(
                    id: UUID(),
                    kind: layer.kind,
                    volume: layer.volume,
                    pan: layer.pan,
                    tone: layer.tone,
                    isMuted: false,
                    sortOrder: index,
                    binauralCarrierHz: layer.binauralCarrierHz,
                    binauralBeatHz: layer.binauralBeatHz,
                    designParams: layer.designParams,
                    dspConfig: layer.dspConfig,
                    customSoundID: layer.customSoundID,
                    customSoundName: layer.customSoundName
                )
            }

        guard !activeLayers.isEmpty else {
            throw HushError.invalidParameter("导入声景必须包含至少 1 个有效发声层")
        }

        let trimmedSubtitle = soundscape.subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let summarySubtitle = trimmedSubtitle.isEmpty
            ? activeLayers.map { $0.customSoundName ?? $0.kind.displayName }.joined(separator: " · ")
            : trimmedSubtitle

        let sanitized = Soundscape(
            id: soundscape.id,
            name: trimmedName,
            subtitle: summarySubtitle,
            layers: activeLayers,
            isFavorite: soundscape.isFavorite,
            isBuiltIn: false,
            reverbConfig: soundscape.reverbConfig,
            remixAttribution: soundscape.remixAttribution,
            createdAt: soundscape.createdAt,
            updatedAt: Date()
        )
        try await repository.save(sanitized)
        return sanitized
    }

    /// 【业务意图】：修改用户自定义声景的名称与副标题。
    /// 【边界条件】：禁止重命名不存在记录或内置预设。
    /// 【副作用】：更新持久化仓储记录。
    public func renameSoundscape(
        id: UUID,
        newName: String,
        newSubtitle: String
    ) async throws -> Soundscape {
        let trimmedName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            throw HushError.invalidParameter("声景名称不能为空")
        }

        guard var target = try await repository.fetch(id: id) else {
            throw HushError.entityNotFound(id.uuidString)
        }
        guard !target.isBuiltIn else {
            throw HushError.invalidParameter("内置预设声景不支持重命名")
        }

        let trimmedSubtitle = newSubtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        target.name = trimmedName
        if !trimmedSubtitle.isEmpty {
            target.subtitle = trimmedSubtitle
        }
        target.updatedAt = Date()
        try await repository.save(target)
        return target
    }

    /// 【业务意图】：翻转指定声景的收藏状态并持久化。
    /// 【边界条件】：目标不存在时抛出 `HushError.entityNotFound`。
    /// 【副作用】：写入更新后的收藏标志。
    public func toggleFavorite(id: UUID) async throws -> Soundscape {
        guard var target = try await repository.fetch(id: id) else {
            throw HushError.entityNotFound(id.uuidString)
        }
        target.isFavorite.toggle()
        try await repository.save(target)
        return target
    }

    /// 【业务意图】：删除指定的用户自定义声景。
    /// 【边界条件】：拒绝删除内置预设；不存在的 ID 抛出 `HushError.entityNotFound` 以明确反馈。
    /// 【副作用】：从持久化存储永久移除目标声景及其级联声层。
    public func deleteSoundscape(id: UUID) async throws {
        guard let target = try await repository.fetch(id: id) else {
            throw HushError.entityNotFound(id.uuidString)
        }
        guard !target.isBuiltIn else {
            throw HushError.invalidParameter("内置预设声景不可删除")
        }
        try await repository.delete(id: id)
    }

    /// 【业务意图】：统一排序声景列表：收藏置顶，自建声景优先于内置预设按更新时间倒序。
    /// 【边界条件】：确定性稳定比较。
    /// 【副作用】：纯排序计算，无副作用。
    private func sortSoundscapes(_ items: [Soundscape]) -> [Soundscape] {
        items.sorted { lhs, rhs in
            if lhs.isFavorite != rhs.isFavorite {
                return lhs.isFavorite && !rhs.isFavorite
            }
            if lhs.isBuiltIn != rhs.isBuiltIn {
                return !lhs.isBuiltIn && rhs.isBuiltIn
            }
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }
            return lhs.name < rhs.name
        }
    }
}
