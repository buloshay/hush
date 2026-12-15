import Foundation

/// 【职责说明】：定义声景聚合模型的持久化读写契约，隔离领域层与 SwiftData 等具体存储引擎。
/// 【设计模式】：仓储模式（Repository Pattern）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与接口隔离原则(ISP)，仅暴露声景相关操作。
public protocol SoundscapeRepository: Sendable {
    /// 【业务意图】：拉取全部已保存声景（含内置预设与用户自建预设）。
    /// 【边界条件】：当存储为空时返回空数组；读写失败时抛出 `HushError.persistenceFailure`。
    /// 【副作用】：可能触发后台线程数据库读取。
    func fetchAll() async throws -> [Soundscape]

    /// 【业务意图】：按唯一标识符精确查询单个声景。
    /// 【边界条件】：未找到记录时返回 `nil` 而非抛错。
    /// 【副作用】：触发单条持久化查询。
    func fetch(id: UUID) async throws -> Soundscape?

    /// 【业务意图】：新增或覆写保存指定声景及其全部声层。
    /// 【边界条件】：若相同 `id` 已存在则执行全量属性与声层同步更新；失败抛出 `HushError.persistenceFailure`。
    /// 【副作用】：修改本地持久化存储状态。
    func save(_ soundscape: Soundscape) async throws

    /// 【业务意图】：按唯一标识符删除指定声景及其级联声层。
    /// 【边界条件】：若目标 `id` 不存在应幂等返回或按约定静默处理，不得导致崩溃。
    /// 【副作用】：永久移除对应持久化记录。
    func delete(id: UUID) async throws
}

/// 【职责说明】：定义专注与睡眠会话记录的持久化读写契约。
/// 【设计模式】：仓储模式（Repository Pattern）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与接口隔离原则(ISP)，与声景仓储职责彻底分离。
public protocol FocusSessionRepository: Sendable {
    /// 【业务意图】：按开始时间倒序获取最近的若干条会话记录。
    /// 【边界条件】：当 `limit <= 0` 时返回空数组。
    /// 【副作用】：触发持久化查询，不修改记录。
    func fetchRecent(limit: Int) async throws -> [FocusSession]

    /// 【业务意图】：拉取全部历史专注与睡眠会话记录（按开始时间倒序），供统计聚合与 CSV 全量导出使用。
    /// 【边界条件】：存储为空时返回空数组。
    /// 【副作用】：触发持久化读取。
    func fetchAll() async throws -> [FocusSession]

    /// 【业务意图】：持久化一条新的专注或睡眠会话记录（或更新已有记录状态）。
    /// 【边界条件】：写入失败时抛出 `HushError.persistenceFailure`。
    /// 【副作用】：修改本地持久化存储状态。
    func save(_ session: FocusSession) async throws

    /// 【业务意图】：删除指定的历史会话记录。
    /// 【边界条件】：若记录不存在应安全返回而不崩溃。
    /// 【副作用】：永久移除对应会话记录。
    func delete(id: UUID) async throws

    /// 【业务意图】：清空本地存储的全部专注与睡眠会话历史记录。
    /// 【边界条件】：记录为空时应幂等安全返回。
    /// 【副作用】：永久清除所有持久化会话记录。
    func deleteAll() async throws
}

public extension FocusSessionRepository {
    /// 【业务意图】：为未显式实现 `fetchAll()` 的既有测试替身提供兼容默认实现。
    /// 【边界条件】：回退调用 `fetchRecent(limit: 10_000)`。
    /// 【副作用】：触发只读查询。
    func fetchAll() async throws -> [FocusSession] {
        try await fetchRecent(limit: 10_000)
    }

    /// 【业务意图】：为未显式实现 `deleteAll()` 的既有测试替身提供兼容默认实现。
    /// 【边界条件】：逐条删除全部拉取记录。
    /// 【副作用】：移除记录。
    func deleteAll() async throws {
        let all = try await fetchAll()
        for item in all {
            try await delete(id: item.id)
        }
    }
}

/// 【职责说明】：定义应用轻量偏好设置的读写契约。
/// 【设计模式】：仓储模式（Repository Pattern）。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)，屏蔽 UserDefaults 等底层键值细节。
public protocol PreferencesRepository: Sendable {
    /// 【业务意图】：加载当前生效的应用偏好配置。
    /// 【边界条件】：若尚未持久化任何配置或解码失败，应安全回退至 `AppPreferences.default`。
    /// 【副作用】：读取本地轻量键值存储。
    func load() -> AppPreferences

    /// 【业务意图】：持久化更新后的应用偏好配置。
    /// 【边界条件】：编码失败时应避免污染已有配置。
    /// 【副作用】：写入本地轻量键值存储。
    func save(_ preferences: AppPreferences)
}

/// 【职责说明】：定义「声音设计工作室」自定义声音配方的持久化读写契约，隔离领域与 SwiftData 细节。
/// 【设计模式】：仓储模式（Repository Pattern）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与接口隔离原则(ISP)。
public protocol CustomSoundRepository: Sendable {
    /// 【业务意图】：按最近更新倒序拉取全部自定义声音配方。
    /// 【边界条件】：为空时返回空数组；异常抛出 `HushError.persistenceFailure`。
    /// 【副作用】：读取持久化存储。
    func fetchAll() async throws -> [CustomSound]

    /// 【业务意图】：按唯一 ID 查询单个自定义声音配方。
    /// 【边界条件】：不存在返回 `nil`。
    /// 【副作用】：只读查询。
    func fetch(id: UUID) async throws -> CustomSound?

    /// 【业务意图】：新增或覆写保存自定义声音配方。
    /// 【边界条件】：相同 ID 原地更新；失败抛出 `HushError.persistenceFailure`。
    /// 【副作用】：提交本地数据库写入。
    func save(_ sound: CustomSound) async throws

    /// 【业务意图】：删除指定 ID 的自定义声音配方。
    /// 【边界条件】：目标不存在时幂等返回。
    /// 【副作用】：永久移除记录。
    func delete(id: UUID) async throws
}

/// 【职责说明】：定义声景疗愈计划加入与打卡进度的持久化读写契约。
/// 【设计模式】：仓储模式（Repository Pattern）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与接口隔离原则(ISP)。
public protocol HealingProgramProgressRepository: Sendable {
    /// 【业务意图】：拉取用户全部已加入的多日疗愈计划进度记录。
    /// 【边界条件】：为空时返回空数组。
    /// 【副作用】：读取持久化存储。
    func fetchAll() async throws -> [ProgramEnrollmentRecord]

    /// 【业务意图】：按计划 ID 查询指定疗愈计划进度档案。
    /// 【边界条件】：未加入时返回 `nil`。
    /// 【副作用】：只读查询。
    func fetch(programID: String) async throws -> ProgramEnrollmentRecord?

    /// 【业务意图】：新增或原地更新指定疗愈计划进度记录。
    /// 【边界条件】：相同 `programID` 原地覆写；失败抛出 `HushError.persistenceFailure`。
    /// 【副作用】：提交本地数据库写入。
    func save(_ record: ProgramEnrollmentRecord) async throws

    /// 【业务意图】：重置或移除指定疗愈计划进度记录。
    /// 【边界条件】：目标不存在时幂等返回。
    /// 【副作用】：永久移除记录。
    func delete(programID: String) async throws
}

/// 【职责说明】：定义用户成就解锁档案的持久化读写契约。
/// 【设计模式】：仓储模式（Repository Pattern）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与接口隔离原则(ISP)。
public protocol AchievementRepository: Sendable {
    /// 【业务意图】：拉取全部已解锁成就记录列表。
    /// 【边界条件】：按解锁时间倒序返回。
    /// 【副作用】：读取持久化存储。
    func fetchAllUnlocks() async throws -> [AchievementUnlockRecord]

    /// 【业务意图】：幂等持久化一条新的成就解锁印记（若已存在则保留首次解锁时间不覆盖）。
    /// 【边界条件】：并发安全写入，失败抛出 `HushError.persistenceFailure`。
    /// 【副作用】：提交本地数据库写入。
    func saveUnlock(_ record: AchievementUnlockRecord) async throws

    /// 【业务意图】：标记指定成就已完成庆祝动画展示，防止下次重复弹出通知横幅。
    /// 【边界条件】：未解锁记录安全忽略。
    /// 【副作用】：更新 `hasBeenCelebrated`。
    func markCelebrated(id: AchievementID) async throws

    /// 【业务意图】：清空全部成就解锁档案（用于数据重置）。
    /// 【边界条件】：为空时幂等返回。
    /// 【副作用】：移除全部解锁记录。
    func deleteAll() async throws
}
