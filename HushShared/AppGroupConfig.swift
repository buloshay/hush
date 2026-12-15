import Foundation

/// 【职责说明】：集中维护主应用与系统扩展之间约定的 App Group 容器标识、URL Scheme 与 Universal Links 域名常量。
/// 【设计模式】：配置常量表（Shared Configuration Constants）。
/// 【设计原则】：遵循单一职责原则(SRP)，防止多 Target 间硬编码标识符出现拼写漂移。
public enum HushAppGroupConfig {
    /// Apple App Group 共享容器唯一标识符
    public static let groupIdentifier = "group.com.hush.soundscape"
    /// 应用内统一自定义 URL Scheme
    public static let urlScheme = "hush"
    /// 应用统一 Universal Links 主机域名（Associated Domains: applinks:hush.soundscape.app）
    public static let universalLinkHost = "hush.soundscape.app"
    /// 备用通用链接别名主机
    public static let universalLinkWwwHost = "www.hush.soundscape.app"
}

/// 【职责说明】：定义「Hush · 声屿」与桌面小组件、锁屏组件、灵动岛、Universal Links 及 iPad 多窗口互通的强类型统一路由模型。
/// 【设计模式】：统一路由值枚举（Unified Deep Link & Universal Link Route ADT）。
/// 【设计原则】：遵循单一职责原则(SRP)与纯函数双向编解码可测性原则，完整覆盖声景详情、专注、伴眠、呼吸、成就、主题、统计与数据安全页。
public enum HushDeepLink: Sendable, Equatable, Hashable {
    /// 直达指定声景详情或立即播放，支持标记是否自动起播
    case soundscape(id: UUID, autoPlay: Bool)
    /// 跳转专注计时模式
    case focus
    /// 跳转睡眠定时模式
    case sleep
    /// 跳转我的声屿主面板
    case profile
    /// 直达呼吸引导训练（可选预选呼吸法：`box4444` / `relax478` / `coherent55`）
    case breathing(technique: String? = nil)
    /// 直达成就收藏馆页面
    case achievements
    /// 直达四主题美学中心页面
    case themes
    /// 直达统计洞察与历史数据页面
    case stats
    /// 随机推荐并一键播放一套适合当前时刻的声景
    case randomSoundscape(autoPlay: Bool = true)
    /// 直达数据备份恢复与 iCloud Drive 数据管理中心
    case dataManagement
    /// 直达内容发现中心「探索」
    case explore
    /// 直达睡前故事与放松引导图书馆（或指定篇目 ID）
    case story(id: String?)

    /// 【业务意图】：将路由枚举编码为标准 `hush://` URL，供 Widget `widgetURL` 与 `Link` 使用。
    /// 【边界条件】：所有枚举分支保证合法非空 URL 生成，完全兼容既有第 6 步全部路径约定。
    /// 【副作用】：纯计算，无副作用。
    public var url: URL {
        var components = URLComponents()
        components.scheme = HushAppGroupConfig.urlScheme
        switch self {
        case .soundscape(let id, let autoPlay):
            components.host = "soundscape"
            components.path = "/\(id.uuidString)"
            components.queryItems = [URLQueryItem(name: "autoplay", value: autoPlay ? "1" : "0")]
        case .focus:
            components.host = "focus"
        case .sleep:
            components.host = "sleep"
        case .profile:
            components.host = "profile"
        case .breathing(let technique):
            components.host = "breathing"
            if let technique, !technique.isEmpty {
                components.queryItems = [URLQueryItem(name: "technique", value: technique)]
            }
        case .achievements:
            components.host = "achievements"
        case .themes:
            components.host = "themes"
        case .stats:
            components.host = "stats"
        case .randomSoundscape(let autoPlay):
            components.host = "random"
            components.queryItems = [URLQueryItem(name: "autoplay", value: autoPlay ? "1" : "0")]
        case .dataManagement:
            components.host = "data-management"
        case .explore:
            components.host = "explore"
        case .story(let storyID):
            components.host = "stories"
            if let storyID, !storyID.isEmpty {
                components.path = "/\(storyID)"
            }
        }
        return components.url ?? URL(string: "\(HushAppGroupConfig.urlScheme)://focus")!
    }

    /// 【业务意图】：将统一路由编码为标准 `https://hush.soundscape.app/...` Universal Link，供跨设备分享卡片、`NSUserActivity.webpageURL` 及系统浏览器拉起对应窗口与页面。
    /// 【边界条件】：全分支一一对应 `parse(_:)` 对称解包。
    /// 【副作用】：纯计算。
    public var universalLinkURL: URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = HushAppGroupConfig.universalLinkHost
        switch self {
        case .soundscape(let id, let autoPlay):
            components.path = "/soundscape/\(id.uuidString)"
            components.queryItems = [URLQueryItem(name: "autoplay", value: autoPlay ? "1" : "0")]
        case .focus:
            components.path = "/focus"
        case .sleep:
            components.path = "/sleep"
        case .profile:
            components.path = "/profile"
        case .breathing(let technique):
            components.path = "/breathing"
            if let technique, !technique.isEmpty {
                components.queryItems = [URLQueryItem(name: "technique", value: technique)]
            }
        case .achievements:
            components.path = "/achievements"
        case .themes:
            components.path = "/themes"
        case .stats:
            components.path = "/stats"
        case .randomSoundscape(let autoPlay):
            components.path = "/random"
            components.queryItems = [URLQueryItem(name: "autoplay", value: autoPlay ? "1" : "0")]
        case .dataManagement:
            components.path = "/data-management"
        case .explore:
            components.path = "/explore"
        case .story(let storyID):
            if let storyID, !storyID.isEmpty {
                components.path = "/stories/\(storyID)"
            } else {
                components.path = "/stories"
            }
        }
        return components.url ?? URL(string: "https://\(HushAppGroupConfig.universalLinkHost)/focus")!
    }

    /// 【业务意图】：统一解析来自 `hush://` 自定义协议或 `https://hush.soundscape.app/...` Universal Links 的深链 URL。
    /// 【边界条件】：严格校验 Scheme/Host 与 UUID 有效性，非本应用域名、未知路由或非法 UUID 安全返回 `nil`。
    /// 【副作用】：纯解析函数，无副作用。
    public static func parse(_ url: URL) -> HushDeepLink? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased() else {
            return nil
        }

        let routeHead: String
        let subIdentifier: String

        if scheme == HushAppGroupConfig.urlScheme {
            guard let host = components.host?.lowercased(), !host.isEmpty else {
                return nil
            }
            routeHead = host
            subIdentifier = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        } else if scheme == "https" || scheme == "http" {
            guard let host = components.host?.lowercased(),
                  host == HushAppGroupConfig.universalLinkHost || host == HushAppGroupConfig.universalLinkWwwHost else {
                return nil
            }
            let segments = components.path
                .split(separator: "/", omittingEmptySubsequences: true)
                .map(String.init)
            guard let first = segments.first?.lowercased() else {
                return nil
            }
            routeHead = first
            subIdentifier = segments.count > 1 ? segments[1] : ""
        } else {
            return nil
        }

        switch routeHead {
        case "soundscape":
            guard let id = UUID(uuidString: subIdentifier) else { return nil }
            let autoPlay = components.queryItems?.first(where: { $0.name == "autoplay" })?.value != "0"
            return .soundscape(id: id, autoPlay: autoPlay)
        case "focus":
            return .focus
        case "sleep":
            return .sleep
        case "profile":
            return .profile
        case "breathing":
            let tech = components.queryItems?.first(where: { $0.name == "technique" })?.value
            return .breathing(technique: tech)
        case "achievements":
            return .achievements
        case "themes":
            return .themes
        case "stats":
            return .stats
        case "random":
            let autoPlay = components.queryItems?.first(where: { $0.name == "autoplay" })?.value != "0"
            return .randomSoundscape(autoPlay: autoPlay)
        case "data-management":
            return .dataManagement
        case "explore":
            return .explore
        case "stories":
            return .story(id: subIdentifier.isEmpty ? nil : subIdentifier)
        default:
            return nil
        }
    }
}
