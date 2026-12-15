import Foundation
import Observation

/// 【职责说明】：集中声明 iPad / iOS 多窗口 Scene 标识与状态恢复 `NSUserActivity` 类型常量。
/// 【设计模式】：场景常量命名空间（Scene Constants）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum HushWindowSceneID {
    /// 主默认工作区窗口标识
    public static let main = "com.hush.scene.main"
    /// iPad 通过「在新窗口打开」按载荷拉起的独立副工作区窗口标识
    public static let workspace = "com.hush.scene.workspace"
    /// Handoff 与多窗口状态恢复专用 `NSUserActivity` 类型（与 `Info.plist` 对齐）
    public static let restorationActivityType = "com.hush.activity.viewState"
    /// 每窗口 `@SceneStorage` 持久化键
    public static let sceneStorageKey = "com.hush.window.restorationState.v1"
}

/// 【职责说明】：描述从「在新窗口打开」或快捷键拉起一个新 iPad 独立窗口时携带的初始聚焦目标。
/// 【设计模式】：轻量不可变窗口启动载荷（Scene Launch Payload DTO，满足 `Hashable & Codable & Sendable`）。
/// 【设计原则】：遵循单一职责原则(SRP)与并发安全传递原则。
public struct HushWindowLaunchPayload: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: UUID
    /// 目标 iPad Split 工作区页（对应 `IPadWorkspaceDestination.rawValue`）
    public let destinationRawValue: String
    /// 目标聚焦声景 UUID（可选）
    public let focusedSoundscapeID: UUID?
    /// 目标聚焦声景名（用于窗口标头或预显）
    public let focusedSoundscapeName: String?
    /// 若定位声景，打开新窗口时是否即刻在共享音频引擎带起播放
    public let autoPlaySoundscape: Bool

    public init(
        id: UUID = UUID(),
        destinationRawValue: String = IPadWorkspaceDestination.studio.rawValue,
        focusedSoundscapeID: UUID? = nil,
        focusedSoundscapeName: String? = nil,
        autoPlaySoundscape: Bool = false
    ) {
        self.id = id
        self.destinationRawValue = destinationRawValue
        self.focusedSoundscapeID = focusedSoundscapeID
        self.focusedSoundscapeName = focusedSoundscapeName
        self.autoPlaySoundscape = autoPlaySoundscape
    }
}

/// 【职责说明】：单窗口独立生命周期的可恢复 UI 状态快照（独立于其他窗口的页签、iPad 分栏目的地与聚焦声景），支持 `@SceneStorage` 与 `NSUserActivity` 双向无缝重建。
/// 【设计模式】：备忘录快照（Window Restoration Memento）。
/// 【设计原则】：遵循单一职责原则(SRP)与窗口状态隔离原则（多窗口共享同一音频引擎但 UI 视图状态完全隔离）。
public struct HushWindowRestorationState: Codable, Equatable, Sendable {
    public let windowID: UUID
    public let selectedTabRawValue: String
    public let splitDestinationRawValue: String
    public let profileSectionRawValue: String
    public let focusedSoundscapeID: UUID?
    public let focusedSoundscapeName: String?
    public let savedAt: Date

    public init(
        windowID: UUID = UUID(),
        selectedTabRawValue: String = AppTab.studio.rawValue,
        splitDestinationRawValue: String = IPadWorkspaceDestination.studio.rawValue,
        profileSectionRawValue: String = IPadProfileSection.allDashboard.rawValue,
        focusedSoundscapeID: UUID? = nil,
        focusedSoundscapeName: String? = nil,
        savedAt: Date = Date()
    ) {
        self.windowID = windowID
        self.selectedTabRawValue = selectedTabRawValue
        self.splitDestinationRawValue = splitDestinationRawValue
        self.profileSectionRawValue = profileSectionRawValue
        self.focusedSoundscapeID = focusedSoundscapeID
        self.focusedSoundscapeName = focusedSoundscapeName
        self.savedAt = savedAt
    }

    /// 【业务意图】：将当前窗口正浏览的工作区映射为对应的 `HushDeepLink`，供 `NSUserActivity.webpageURL` 生成标准 Universal Link。
    /// 【边界条件】：覆盖所有可直达窗口目的地，未知值平稳回落 `.studio`。
    /// 【副作用】：纯只读映射。
    public var deepLinkRoute: HushDeepLink {
        switch IPadWorkspaceDestination(rawValue: splitDestinationRawValue) {
        case .focus:
            return .focus
        case .explore, .metronome, .radio, .soundBath, .soundscapeMarket, .seasonal:
            return .explore
        case .stories:
            return .story(id: nil)
        case .profile, .focusGrowth, .yearInReview:
            return .stats
        case .achievements:
            return .achievements
        case .themeCenter:
            return .themes
        case .settings, .helpCenter:
            return .dataManagement
        case .studio, .visualizer, .compareAB, .soundDesign, .shortcuts, .none:
            if let soundID = focusedSoundscapeID {
                return .soundscape(id: soundID, autoPlay: false)
            }
            return .profile
        }
    }
}

/// 【职责说明】：纯函数编解码器，负责 `HushWindowRestorationState` 与 `@SceneStorage` 二进制数据及 `NSUserActivity` 用户活动对象的双向序列化，确保跨重启或 Handoff 精准还原。
/// 【设计模式】：编解码转换器（State Restoration Codec）。
/// 【设计原则】：遵循单一职责原则(SRP)与纯函数零副作用可测性原则。
public enum HushWindowStateCodec: Sendable {
    private static let encodedStateUserInfoKey = "com.hush.windowStateData"

    /// 【业务意图】：编码窗口状态快照为紧凑 JSON `Data` 以写入 SwiftUI `@SceneStorage`。
    /// 【边界条件】：采用 ISO-8601 日期策略确保跨时区安全。
    /// 【副作用】：纯计算。
    public static func encode(_ state: HushWindowRestorationState) -> Data? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try? encoder.encode(state)
    }

    /// 【业务意图】：从 `@SceneStorage` 字节流还原单窗口快照。
    /// 【边界条件】：损坏或空字节流返回 `nil` 而非崩溃。
    /// 【副作用】：纯计算。
    public static func decode(_ data: Data) -> HushWindowRestorationState? {
        guard !data.isEmpty else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(HushWindowRestorationState.self, from: data)
    }

    /// 【业务意图】：将窗口快照填充至系统 `NSUserActivity`，并附带同步 Universal Link 与 Handoff 标题。
    /// 【边界条件】：配置 `isEligibleForHandoff = true` 与可恢复 `requiredUserInfoKeys`。
    /// 【副作用】：修改传入 `NSUserActivity` 实例属性。
    public static func populateUserActivity(_ activity: NSUserActivity, from state: HushWindowRestorationState) {
        let dest = IPadWorkspaceDestination(rawValue: state.splitDestinationRawValue) ?? .studio
        activity.title = state.focusedSoundscapeName ?? dest.title
        activity.webpageURL = state.deepLinkRoute.universalLinkURL
        activity.isEligibleForHandoff = true
        activity.requiredUserInfoKeys = [encodedStateUserInfoKey]
        if let encoded = encode(state) {
            activity.addUserInfoEntries(from: [encodedStateUserInfoKey: encoded])
        }
    }

    /// 【业务意图】：从 `NSUserActivity` 提取窗口状态快照（优先精确解码 `userInfo`，缺失时降级解析 `webpageURL` Universal Link）。
    /// 【边界条件】：非预期活动类型或空信息安全返回 `nil`。
    /// 【副作用】：纯只读读取。
    public static func extractState(from activity: NSUserActivity) -> HushWindowRestorationState? {
        if let data = activity.userInfo?[encodedStateUserInfoKey] as? Data,
           let decoded = decode(data) {
            return decoded
        }
        if let url = activity.webpageURL,
           let route = HushDeepLink.parse(url) {
            return stateFromDeepLink(route)
        }
        return nil
    }

    /// 根据深链构造一份全新窗口状态映射
    public static func stateFromDeepLink(_ route: HushDeepLink, windowID: UUID = UUID()) -> HushWindowRestorationState {
        switch route {
        case .soundscape(let id, _):
            return HushWindowRestorationState(
                windowID: windowID,
                selectedTabRawValue: AppTab.studio.rawValue,
                splitDestinationRawValue: IPadWorkspaceDestination.studio.rawValue,
                focusedSoundscapeID: id
            )
        case .focus, .sleep, .breathing:
            return HushWindowRestorationState(
                windowID: windowID,
                selectedTabRawValue: AppTab.focus.rawValue,
                splitDestinationRawValue: IPadWorkspaceDestination.focus.rawValue
            )
        case .profile, .stats:
            return HushWindowRestorationState(
                windowID: windowID,
                selectedTabRawValue: AppTab.profile.rawValue,
                splitDestinationRawValue: IPadWorkspaceDestination.profile.rawValue
            )
        case .achievements:
            return HushWindowRestorationState(
                windowID: windowID,
                selectedTabRawValue: AppTab.profile.rawValue,
                splitDestinationRawValue: IPadWorkspaceDestination.achievements.rawValue
            )
        case .themes:
            return HushWindowRestorationState(
                windowID: windowID,
                selectedTabRawValue: AppTab.profile.rawValue,
                splitDestinationRawValue: IPadWorkspaceDestination.themeCenter.rawValue
            )
        case .dataManagement:
            return HushWindowRestorationState(
                windowID: windowID,
                selectedTabRawValue: AppTab.profile.rawValue,
                splitDestinationRawValue: IPadWorkspaceDestination.settings.rawValue
            )
        case .randomSoundscape:
            return HushWindowRestorationState(
                windowID: windowID,
                selectedTabRawValue: AppTab.studio.rawValue,
                splitDestinationRawValue: IPadWorkspaceDestination.studio.rawValue
            )
        case .explore:
            return HushWindowRestorationState(
                windowID: windowID,
                selectedTabRawValue: AppTab.explore.rawValue,
                splitDestinationRawValue: IPadWorkspaceDestination.explore.rawValue
            )
        case .story:
            return HushWindowRestorationState(
                windowID: windowID,
                selectedTabRawValue: AppTab.explore.rawValue,
                splitDestinationRawValue: IPadWorkspaceDestination.stories.rawValue
            )
        }
    }
}

/// 【职责说明】：主应用中活跃 iPad 窗口会话全局注册中心，跟踪每个独立 Scene 窗口的独立展示状态（单引擎共享、多窗口 UI 隔离架构的权威证明与协调视图）。
/// 【设计模式】：可观察注册表（Observable Window Registry）。
/// 【设计原则】：遵循单一职责原则(SRP)与窗口状态隔离原则。
@MainActor
@Observable
public final class HushWindowSessionRegistry {
    /// 当前存活的窗口状态映射（按 `windowID` 索引）
    public private(set) var activeWindowsByID: [UUID: HushWindowRestorationState] = [:]

    /// 当前打开的活跃窗口有序列表（按最近保存倒序）
    public var activeWindows: [HushWindowRestorationState] {
        activeWindowsByID.values.sorted { $0.savedAt > $1.savedAt }
    }

    public init() {}

    /// 注册或更新某一个窗口的独立导航与聚焦状态（不干扰其它已打开窗口）
    public func registerOrUpdate(_ state: HushWindowRestorationState) {
        activeWindowsByID[state.windowID] = state
    }

    /// 窗口关闭销毁时注销其注册槽位
    public func unregister(windowID: UUID) {
        activeWindowsByID.removeValue(forKey: windowID)
    }
}
