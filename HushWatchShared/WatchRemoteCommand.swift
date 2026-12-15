import Foundation

/// 【职责说明】：定义从 Apple Watch 与 iPhone 之间互相投递的强类型遥控与数据补账命令。
/// 【设计模式】：命令模式载荷（Serializable Remote Command ADT）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public enum WatchRemoteCommand: Codable, Equatable, Sendable {
    /// 切换 iPhone 主音轨的播放/暂停状态
    case togglePhonePlayback
    /// 指示 iPhone 切换并播放指定声景
    case playSoundscape(id: UUID, name: String)
    /// 停止 iPhone 主音频引擎输出
    case stopPhonePlayback
    /// 调节 iPhone 主音量（0.0 ~ 1.0）
    case setPhoneMasterVolume(Double)
    /// 请求在 iPhone 启动指定时长和声景的专注会话
    case startFocus(minutes: Int, soundscapeID: UUID?, soundscapeName: String?)
    /// 暂停正在进行的专注会话
    case pauseFocus
    /// 恢复已暂停的专注会话
    case resumeFocus
    /// 提前结束/放弃专注会话
    case stopFocus
    /// 启动伴眠定时器及淡出
    case startSleep(minutes: Int, soundscapeID: UUID?, soundscapeName: String?)
    /// 取消伴眠定时器
    case stopSleep
    /// 请求对端立即回传一次完整 `WatchSyncStateEnvelope` 快照
    case requestFullStateSync
    /// 手表离线期间完成专注/呼吸/伴眠后向 iPhone 补录持久化会话
    case reportWatchCompletedSession(WatchSessionRecordSummary)
}

/// 【职责说明】：包装命令本体、唯一幂等标识符与产生时间戳的传输信封，确保断连补发与跨协议投递绝不重复执行。
/// 【设计模式】：命令信封（Idempotent Command Envelope）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 `Sendable` 并发安全原则。
public struct WatchRemoteCommandEnvelope: Codable, Equatable, Sendable, Identifiable {
    /// Wire 字典封装键名
    public static let wireDictionaryKey = "hush_watch_command_v1"

    /// 唯一命令 ID（接收端与队列共用防重）
    public let id: UUID
    /// 遥控动作本体
    public let command: WatchRemoteCommand
    /// 发起方设备端
    public let origin: WatchSyncOrigin
    /// 生成时间
    public let createdAt: Date

    /// 【业务意图】：构造命令信封。
    /// 【边界条件】：默认生成唯一 `UUID` 与当前时间。
    /// 【副作用】：纯值构造。
    public init(
        id: UUID = UUID(),
        command: WatchRemoteCommand,
        origin: WatchSyncOrigin,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.command = command
        self.origin = origin
        self.createdAt = createdAt
    }

    /// 【业务意图】：将命令信封打包为 WatchConnectivity 可传输字典。
    /// 【边界条件】：编码失败返回空字典。
    /// 【副作用】：纯计算。
    public func encodeToWireDictionary() -> [String: Any] {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(self) else { return [:] }
        return [
            Self.wireDictionaryKey: data,
            "kind": "command",
            "id": id.uuidString
        ]
    }

    /// 【业务意图】：从任意接收字典中反序列化命令信封。
    /// 【边界条件】：键缺失或数据损坏安全返回 `nil`。
    /// 【副作用】：纯解码计算。
    public static func decodeFromWireDictionary(_ dictionary: [String: Any]) -> WatchRemoteCommandEnvelope? {
        guard let data = dictionary[Self.wireDictionaryKey] as? Data else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(WatchRemoteCommandEnvelope.self, from: data)
    }
}

/// 【职责说明】：当手表与手机处于断连、后台休眠或对端未激活时，持久化暂存待投递遥控命令与离线会话报告的可靠 FIFO 队列。
/// 【设计模式】：持久化发件箱模式（Persistent Outbox Queue）+ 并发互斥锁保护。
/// 【设计原则】：遵循单一职责原则(SRP)与高可用离线兜底原则，支持注入隔离 `UserDefaults` 供单元测试校验。
public final class WatchPendingCommandQueue: @unchecked Sendable {
    private let userDefaults: UserDefaults
    private let storageKey: String
    private let maxQueueCapacity: Int
    private let lock = NSLock()

    /// 【业务意图】：构造持久化待发送命令队列。
    /// 【边界条件】：超出 `maxQueueCapacity`（默认 64 条）时自动裁剪最早记录避免存储膨胀。
    /// 【副作用】：读取或写入传入的 `UserDefaults`。
    public init(
        userDefaults: UserDefaults = .standard,
        storageKey: String = "com.hush.watch.pendingCommands.v1",
        maxQueueCapacity: Int = 64
    ) {
        self.userDefaults = userDefaults
        self.storageKey = storageKey
        self.maxQueueCapacity = max(8, maxQueueCapacity)
    }

    /// 【业务意图】：按顺序入队一条待投递命令；相同 `id` 已存在时幂等去重。
    /// 【边界条件】：线程安全，超过上限时丢弃最旧的非完成会话同步项或队首元素。
    /// 【副作用】：序列化写入 `UserDefaults`。
    public func enqueue(_ envelope: WatchRemoteCommandEnvelope) {
        lock.lock()
        defer { lock.unlock() }

        var items = loadLocked()
        guard !items.contains(where: { $0.id == envelope.id }) else { return }
        items.append(envelope)
        if items.count > maxQueueCapacity {
            items = Array(items.suffix(maxQueueCapacity))
        }
        saveLocked(items)
    }

    /// 【业务意图】：只读查看当前排队中的所有待投递命令（不清空）。
    /// 【边界条件】：无数据时返回空数组。
    /// 【副作用】：无修改副作用。
    public func peekAll() -> [WatchRemoteCommandEnvelope] {
        lock.lock()
        defer { lock.unlock() }
        return loadLocked()
    }

    /// 【业务意图】：按 ID 集合移除已确认成功送达的队列项。
    /// 【边界条件】：空集合快速返回，不影响未送达条目。
    /// 【副作用】：更新 `UserDefaults`。
    public func remove(ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }

        let remaining = loadLocked().filter { !ids.contains($0.id) }
        saveLocked(remaining)
    }

    /// 【业务意图】：原子弹出全部排队命令，供重连瞬间一次性冲刷处理。
    /// 【边界条件】：空队列返回空数组且不写盘。
    /// 【副作用】：清空本地队列存储。
    public func dequeueAll() -> [WatchRemoteCommandEnvelope] {
        lock.lock()
        defer { lock.unlock() }

        let current = loadLocked()
        guard !current.isEmpty else { return [] }
        saveLocked([])
        return current
    }

    private func loadLocked() -> [WatchRemoteCommandEnvelope] {
        guard let data = userDefaults.data(forKey: storageKey) else {
            return []
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([WatchRemoteCommandEnvelope].self, from: data)) ?? []
    }

    private func saveLocked(_ items: [WatchRemoteCommandEnvelope]) {
        if items.isEmpty {
            userDefaults.removeObject(forKey: storageKey)
            return
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(items) {
            userDefaults.set(data, forKey: storageKey)
        }
    }
}
