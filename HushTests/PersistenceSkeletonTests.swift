import XCTest
@testable import Hush

/// 【职责说明】：验证第 1 步工程骨架的数据层持久化契约、偏好存储与程序化音频引擎抽象连通性。
/// 【设计模式】：隔离测试夹具（Isolated Test Fixture，全量使用内存存储与测试专用 Suite）。
/// 【设计原则】：遵循单一职责原则(SRP)与可重复测试原则，不污染宿主磁盘或默认配置。
final class PersistenceSkeletonTests: XCTestCase {
    /// 【业务意图】：验证声景聚合根在 SwiftData 内存容器中的创建、查询、更新（含声层顺序与孤儿清理）及删除闭环。
    /// 【边界条件】：使用 `inMemory: true` 容器确保测试隔离；验证 `sortOrder` 稳定性。
    /// 【副作用】：仅操作内存中的 `ModelContainer`。
    func testSoundscapeRepositoryCRUDAndLayerOrder() async throws {
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let repository = SwiftDataSoundscapeRepository(modelContainer: container)

        let id = UUID()
        let initialLayers = [
            SoundLayer(kind: .rain, volume: 0.72, pan: -0.2, tone: 0.6, isMuted: false, sortOrder: 0),
            SoundLayer(kind: .thunder, volume: 0.40, pan: 0.1, tone: 0.3, isMuted: false, sortOrder: 1),
            SoundLayer(kind: .campfire, volume: 0.55, pan: 0.3, tone: 0.5, isMuted: true, sortOrder: 2)
        ]
        let created = Soundscape(
            id: id,
            name: "深夜檐雨",
            subtitle: "雨滴与远处低沉雷鸣",
            layers: initialLayers,
            isFavorite: true,
            isBuiltIn: false
        )

        try await repository.save(created)

        let fetched = try await repository.fetch(id: id)
        XCTAssertNotNil(fetched)
        XCTAssertEqual(fetched?.name, "深夜檐雨")
        XCTAssertEqual(fetched?.layers.count, 3)
        XCTAssertEqual(fetched?.layers.map(\.kind), [.rain, .thunder, .campfire])

        // 更新声景：缩减声层并调换顺序，检验旧声层实体是否被干净移除
        let updated = Soundscape(
            id: id,
            name: "篝火独坐",
            subtitle: "暖炉与微风",
            layers: [
                SoundLayer(kind: .windChimes, volume: 0.35, pan: -0.4, tone: 0.8, isMuted: false, sortOrder: 0),
                SoundLayer(kind: .campfire, volume: 0.80, pan: 0.0, tone: 0.4, isMuted: false, sortOrder: 1)
            ],
            isFavorite: false,
            isBuiltIn: false,
            createdAt: created.createdAt,
            updatedAt: Date().addingTimeInterval(10)
        )
        try await repository.save(updated)

        let fetchedAfterUpdate = try await repository.fetch(id: id)
        XCTAssertEqual(fetchedAfterUpdate?.name, "篝火独坐")
        XCTAssertEqual(fetchedAfterUpdate?.layers.count, 2)
        XCTAssertEqual(fetchedAfterUpdate?.layers.map(\.kind), [.windChimes, .campfire])

        try await repository.delete(id: id)
        let fetchedAfterDelete = try await repository.fetch(id: id)
        XCTAssertNil(fetchedAfterDelete)
    }

    /// 【业务意图】：验证专注与睡眠会话记录在 SwiftData 内存容器中的保存、按开始时间倒序拉取及删除闭环。
    /// 【边界条件】：验证 `limit <= 0` 边界与时间倒序排序准确性。
    /// 【副作用】：仅操作内存中的 `ModelContainer`。
    func testFocusSessionRepositoryCRUD() async throws {
        let container = try HushModelContainerFactory.makeContainer(inMemory: true)
        let repository = SwiftDataFocusSessionRepository(modelContainer: container)

        let olderDate = Date(timeIntervalSince1970: 1_700_000_000)
        let newerDate = Date(timeIntervalSince1970: 1_700_003_600)

        let olderSession = FocusSession(
            mode: .focus,
            soundscapeName: "静谧松林",
            plannedDurationSeconds: 1500,
            actualDurationSeconds: 1500,
            startedAt: olderDate,
            endedAt: olderDate.addingTimeInterval(1500),
            status: .completed
        )
        let newerSession = FocusSession(
            mode: .sleep,
            soundscapeName: "潮汐夜航",
            plannedDurationSeconds: 1800,
            actualDurationSeconds: 1200,
            startedAt: newerDate,
            endedAt: newerDate.addingTimeInterval(1200),
            status: .cancelled
        )

        try await repository.save(olderSession)
        try await repository.save(newerSession)

        let emptyLimit = try await repository.fetchRecent(limit: 0)
        XCTAssertTrue(emptyLimit.isEmpty)

        let recent = try await repository.fetchRecent(limit: 10)
        XCTAssertEqual(recent.count, 2)
        XCTAssertEqual(recent.first?.id, newerSession.id)
        XCTAssertEqual(recent.last?.id, olderSession.id)

        try await repository.delete(id: olderSession.id)
        let remaining = try await repository.fetchRecent(limit: 10)
        XCTAssertEqual(remaining.map(\.id), [newerSession.id])
    }

    /// 【业务意图】：验证程序化合成策略注册表默认覆盖所有 `SoundKind` 声源并输出静音占位帧。
    /// 【边界条件】：核查 8 种声源均已就绪，且 `renderPlaceholderSilence` 输出准确长度。
    /// 【副作用】：纯内存计算校验，无音频硬件访问。
    func testSynthesizerRegistryRegistration() async {
        let registry = SoundSynthesizerRegistry()
        let kinds = await registry.registeredKinds()

        XCTAssertEqual(Set(kinds), Set(SoundKind.allCases))
        XCTAssertEqual(kinds.count, SoundKind.allCases.count)

        let rainStrategy = await registry.strategy(for: .rain)
        XCTAssertNotNil(rainStrategy)
        let silenceBuffer = rainStrategy?.renderPlaceholderSilence(frameCount: 256, sampleRate: 48_000)
        XCTAssertEqual(silenceBuffer?.count, 256)
        XCTAssertEqual(silenceBuffer?.allSatisfy { $0 == 0.0 }, true)
    }

    /// 【业务意图】：验证音频引擎骨架在隔离会话桩下能够完成合法生命周期迁移与声层同步。
    /// 【边界条件】：使用无硬件副作用的测试会话管理器桩替代真机 `AVAudioSession`。
    /// 【副作用】：纯内存状态机流转验证。
    func testAudioEngineSkeletonStateTransitions() async throws {
        let sessionStub = StubAudioSessionManager()
        let registry = SoundSynthesizerRegistry()
        let engine = ProceduralAudioEngineSkeleton(sessionManager: sessionStub, registry: registry)

        let initial = await engine.currentSnapshot()
        XCTAssertEqual(initial.state, .idle)

        await engine.applyLayers([
            SoundLayer(kind: .whiteNoise, volume: 0.5, isMuted: false, sortOrder: 0),
            SoundLayer(kind: .oceanWaves, volume: 0.8, isMuted: true, sortOrder: 1)
        ])
        try await engine.start()

        let playing = await engine.currentSnapshot()
        XCTAssertEqual(playing.state, .playing)
        XCTAssertEqual(playing.activeLayerCount, 1)

        await engine.pause()
        let paused = await engine.currentSnapshot()
        XCTAssertEqual(paused.state, .paused)

        await engine.stop()
        let stopped = await engine.currentSnapshot()
        XCTAssertEqual(stopped.state, .idle)
    }
}

/// 【职责说明】：单元测试专用的音频会话管理器空桩，确保模拟器与 CI 环境不触碰硬件音频路由。
/// 【设计模式】：测试替身 / 桩对象（Test Stub）。
/// 【设计原则】：遵循里氏替换原则(LSP)，完整履行 `AudioSessionManaging` 契约。
private final class StubAudioSessionManager: AudioSessionManaging {
    /// 【业务意图】：空实现配置方法，模拟会话配置成功。
    /// 【边界条件】：始终成功返回。
    /// 【副作用】：无副作用。
    func configureForAmbientPlayback() throws {}

    /// 【业务意图】：空实现释放方法，模拟会话释放成功。
    /// 【边界条件】：始终成功返回。
    /// 【副作用】：无副作用。
    func deactivateIfNeeded() throws {}
}
