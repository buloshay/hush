import Foundation
import os
#if canImport(WidgetKit)
import WidgetKit
#endif

/// 【职责说明】：描述从灵动岛、锁屏实时活动或 Siri 快捷指令发送到主应用的跨进程控制指令。
/// 【设计模式】：命令消息枚举（Serializable Command DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与跨扩展极简序列化原则。
public enum SharedExtensionCommand: Codable, Equatable, Sendable {
    /// 切换当前活跃会话的暂停 / 继续状态
    case togglePauseResume
    /// 停止当前进行中的专注或伴眠会话并安全停机
    case stopActiveSession
    /// 通过快捷指令启动专注（可选分钟数与声景名）
    case startFocus(minutes: Int?, soundscapeName: String?)
    /// 停止当前全部环境声播放
    case stopPlayback
    /// 通过快捷指令开启睡眠定时器（可选分钟数）
    case startSleep(minutes: Int?)
}

/// 【职责说明】：抽象 App Groups 共享数据与挂起命令队列读写契约，方便测试注入隔离存储。
/// 【设计模式】：仓储/存储抽象（Shared Storage Protocol）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与里氏替换原则(LSP)。
public protocol SharedDataStoring: Sendable {
    /// 【业务意图】：将最新小组件快照写入 App Groups 容器并按需刷新系统小组件时间线。
    /// 【边界条件】：编码失败或容器不可用时安全跳过而不抛异常。
    /// 【副作用】：写入共享 `UserDefaults` 并可能通知 `WidgetCenter` 重载。
    func saveSnapshot(_ snapshot: SharedWidgetSnapshot, reloadTimelines: Bool)

    /// 【业务意图】：从 App Groups 容器读取小组件快照。
    /// 【边界条件】：尚未写入或解码失败时返回 `nil`。
    /// 【副作用】：只读访问共享存储。
    func loadSnapshot() -> SharedWidgetSnapshot?

    /// 【业务意图】：向共享队列入队一条待主应用拉起后消费的系统扩展命令。
    /// 【边界条件】：在主应用冷启动尚未就绪时使用。
    /// 【副作用】：写入共享 `UserDefaults`。
    func enqueueCommand(_ command: SharedExtensionCommand)

    /// 【业务意图】：原子取出并清空当前全部挂起命令，避免重复执行。
    /// 【边界条件】：加锁确保取用与清空原子性。
    /// 【副作用】：读取并清空共享队列键。
    func dequeueAllCommands() -> [SharedExtensionCommand]
}

/// 【职责说明】：基于 Apple App Groups (`UserDefaults(suiteName:)`) 实现的跨进程共享数据读写器。
/// 【设计模式】：单例门面（Shared Container Store）+ 互斥锁并发保护。
/// 【设计原则】：遵循单一职责原则(SRP)与降级容错原则（未开启沙盒 Group 时回退标准存储）。
public final class AppGroupSharedStore: SharedDataStoring, @unchecked Sendable {
    /// 生产环境共享单例
    public static let shared = AppGroupSharedStore()

    private static let snapshotStorageKey = "com.hush.shared.widget_snapshot.v1"
    private static let commandsStorageKey = "com.hush.shared.pending_commands.v1"

    private let suiteName: String?
    private let lock = OSAllocatedUnfairLock()

    /// 【业务意图】：初始化共享容器存储；支持单元测试传入独立测试 Suite 名称完全隔离。
    /// 【边界条件】：默认使用 `HushAppGroupConfig.groupIdentifier`。
    /// 【副作用】：不立即触发磁盘读写。
    public init(suiteName: String? = HushAppGroupConfig.groupIdentifier) {
        self.suiteName = suiteName
    }

    /// 【业务意图】：持久化最新小组件快照并在必要时触发 `WidgetCenter` 时间线刷新。
    /// 【边界条件】：`reloadTimelines` 为 `false` 时仅写数据不触碰系统进程（供单元测试使用）。
    /// 【副作用】：写入共享存储并刷新小组件时间线。
    public func saveSnapshot(_ snapshot: SharedWidgetSnapshot, reloadTimelines: Bool = true) {
        lock.withLock {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            makeDefaults().set(data, forKey: Self.snapshotStorageKey)
        }
        #if canImport(WidgetKit)
        if reloadTimelines {
            WidgetCenter.shared.reloadAllTimelines()
        }
        #endif
    }

    /// 【业务意图】：读取主应用最近同步的小组件统计与声景快照。
    /// 【边界条件】：读取失败或未曾同步返回 `nil`。
    /// 【副作用】：只读访问共享存储。
    public func loadSnapshot() -> SharedWidgetSnapshot? {
        lock.withLock {
            guard let data = makeDefaults().data(forKey: Self.snapshotStorageKey),
                  let decoded = try? JSONDecoder().decode(SharedWidgetSnapshot.self, from: data) else {
                return nil
            }
            return decoded
        }
    }

    /// 【业务意图】：将未能立即在内存中处理的扩展或 Siri 命令写入共享队列。
    /// 【边界条件】：队列长度上限保护 16 条，防止异常堆积。
    /// 【副作用】：修改共享队列存储。
    public func enqueueCommand(_ command: SharedExtensionCommand) {
        lock.withLock {
            let defaults = makeDefaults()
            var queue = readQueueLocked(from: defaults)
            queue.append(command)
            if queue.count > 16 {
                queue = Array(queue.suffix(16))
            }
            if let data = try? JSONEncoder().encode(queue) {
                defaults.set(data, forKey: Self.commandsStorageKey)
            }
        }
    }

    /// 【业务意图】：一次性取出并清除全部挂起扩展命令。
    /// 【边界条件】：空队列返回空数组。
    /// 【副作用】：清空共享队列键。
    public func dequeueAllCommands() -> [SharedExtensionCommand] {
        lock.withLock {
            let defaults = makeDefaults()
            let queue = readQueueLocked(from: defaults)
            if !queue.isEmpty {
                defaults.removeObject(forKey: Self.commandsStorageKey)
            }
            return queue
        }
    }

    /// 【业务意图】：内部加锁读取命令队列。
    /// 【边界条件】：解码失败安全返回空数组。
    /// 【副作用】：无副作用。
    private func readQueueLocked(from defaults: UserDefaults) -> [SharedExtensionCommand] {
        guard let data = defaults.data(forKey: Self.commandsStorageKey),
              let decoded = try? JSONDecoder().decode([SharedExtensionCommand].self, from: data) else {
            return []
        }
        return decoded
    }

    /// 【业务意图】：获取 App Group `UserDefaults`，若宿主环境受限则安全降级至 `.standard`。
    /// 【边界条件】：不会崩溃。
    /// 【副作用】：无副作用。
    private func makeDefaults() -> UserDefaults {
        if let suiteName, let grouped = UserDefaults(suiteName: suiteName) {
            return grouped
        }
        return .standard
    }
}
