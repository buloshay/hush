import Foundation

/// 【职责说明】：标识当前应用所运行的具体 Apple 硬件与窗口形态（涵盖 iPhone、iPad、Mac Catalyst 原生桌面形态与 Apple Silicon Designed for iPad 兼容形态）。
/// 【设计模式】：运行环境识别枚举（Runtime Platform Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与 `Sendable` 并发安全规范。
public enum HushPlatformRuntime: String, CaseIterable, Codable, Identifiable, Sendable {
    /// iPhone 紧凑竖屏体验
    case iPhone
    /// iPadOS 多栏工作台
    case iPad
    /// macOS Mac Catalyst 原生桌面版（含 App Sandbox / NSMenu / NSSavePanel / 媒体键）
    case macCatalyst
    /// Apple Silicon Mac 上直接运行 iOS/iPadOS 包（Designed for iPad）
    case macDesignedForIPad

    public var id: String { rawValue }

    /// 【业务意图】：判定当前进程是否运行在 macOS 桌面环境（含 Mac Catalyst 与 Designed for iPad）。
    /// 【边界条件】：覆盖 Apple Silicon 的 `ProcessInfo.isiOSAppOnMac` 与 `#if targetEnvironment(macCatalyst)`。
    /// 【副作用】：纯只读。
    public var isMacDesktopEnvironment: Bool {
        self == .macCatalyst || self == .macDesignedForIPad
    }

    /// 【业务意图】：解析当前运行时的确切平台形态。
    /// 【边界条件】：在无 UIKit 环境默认降级 `.macCatalyst`。
    /// 【副作用】：纯只读检测 `ProcessInfo`。
    public static func current(isPadIdiom: Bool = true) -> HushPlatformRuntime {
        #if targetEnvironment(macCatalyst)
        return .macCatalyst
        #else
        if ProcessInfo.processInfo.isiOSAppOnMac {
            return .macDesignedForIPad
        }
        return isPadIdiom ? .iPad : .iPhone
        #endif
    }

    /// 【业务意图】：返回对应平台形态的中英双语标签。
    /// 【边界条件】：覆盖全部分支。
    /// 【副作用】：纯只读。
    public func displayTitle(language: HushAppLanguage) -> String {
        let isEn = language.effectiveLanguage() == .en
        switch self {
        case .iPhone: return isEn ? "iPhone" : "iPhone 便携版"
        case .iPad: return isEn ? "iPadOS Workspace" : "iPad 大屏工作区"
        case .macCatalyst: return isEn ? "Mac (Catalyst)" : "Mac 桌面版 (Catalyst)"
        case .macDesignedForIPad: return isEn ? "Mac (Designed for iPad)" : "Mac 兼容形态 (Designed for iPad)"
        }
    }
}

/// 【职责说明】：声明 macOS 沙盒下各项核心能力域（文件导出、iCloud、HealthKit、手表同步、灵动岛、原生菜单栏、媒体键、全局键盘焦点及 Touch Bar 明确技术决策）。
/// 【设计模式】：能力矩阵领域模型（Platform Capability Matrix DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与明确失败边界原则。
public enum MacCapabilityDomain: String, CaseIterable, Identifiable, Sendable {
    case sandboxFileExport
    case iCloudDriveBackup
    case nativeMenuBar
    case multiWindowScenes
    case mediaKeysAndNowPlaying
    case fullKeyboardAccess
    case backupDragAndDrop
    case healthKit
    case watchConnectivity
    case liveActivities
    case touchBar

    public var id: String { rawValue }
}

/// 【职责说明】：描述单条 Mac 平台能力的可用等级。
/// 【设计模式】：状态值枚举（Capability Support Status）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum MacCapabilityStatus: String, Codable, Equatable, Sendable {
    /// 全量原生支持
    case supported
    /// 视 Apple ID 登录或沙盒文件授权可用
    case conditional
    /// 系统平台底层框架不支持，已隔离降级
    case unavailableByPlatform
    /// 经明确工程评估后不单独接入（改由更通用的跨机型方案替代）
    case intentionallyOmitted

    public func badgeTitle(language: HushAppLanguage) -> String {
        let isEn = language.effectiveLanguage() == .en
        switch self {
        case .supported: return isEn ? "Supported" : "全量支持"
        case .conditional: return isEn ? "Sandbox / Cloud" : "按授权可用"
        case .unavailableByPlatform: return isEn ? "iOS Only" : "仅限 iOS/Watch"
        case .intentionallyOmitted: return isEn ? "Design Choice" : "架构取舍"
        }
    }
}

/// 【职责说明】：Mac 能力矩阵的单行描述，向用户与测试工程清晰呈现每项能力的技术边界与替代方案。
/// 【设计模式】：不可变描述结构体（Capability Matrix Entry）。
/// 【设计原则】：遵循单一职责原则(SRP)与 `Sendable`。
public struct MacCapabilityDescriptor: Identifiable, Equatable, Sendable {
    public let domain: MacCapabilityDomain
    public let status: MacCapabilityStatus
    public let symbolName: String
    public let title: String
    public let detail: String

    public var id: String { domain.rawValue }

    public init(
        domain: MacCapabilityDomain,
        status: MacCapabilityStatus,
        symbolName: String,
        title: String,
        detail: String
    ) {
        self.domain = domain
        self.status = status
        self.symbolName = symbolName
        self.title = title
        self.detail = detail
    }
}

/// 【职责说明】：统一输出 Mac (Catalyst / Designed for iPad) 运行时的能力矩阵与 Touch Bar 决策说明，供帮助指南页面展示与单元测试核验。
/// 【设计模式】：只读策略目录（Platform Capability Registry）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public enum MacPlatformCapabilities: Sendable {
    /// 【业务意图】：构建指定语言下的完整 Mac 能力与沙盒边界清单。
    /// 【边界条件】：覆盖全部 `MacCapabilityDomain`（共 11 项），明确标注 Sandbox、HealthKit、Watch 与 Touch Bar 决策。
    /// 【副作用】：纯只读映射。
    public static func matrix(language: HushAppLanguage) -> [MacCapabilityDescriptor] {
        let isEn = language.effectiveLanguage() == .en
        return [
            MacCapabilityDescriptor(
                domain: .sandboxFileExport,
                status: .supported,
                symbolName: "folder.badge.gearshape",
                title: isEn ? "App Sandbox & Native Save Panels" : "App Sandbox 与原生文件保存",
                detail: isEn
                    ? "User-selected read/write entitlement powers native NSSavePanel / NSOpenPanel export for WAV, M4A, CSV, and .hushbackup archives."
                    : "已开启 `app-sandbox` 与用户自选文件读写权限，混音 WAV/M4A、CSV 与 .hushbackup 备份均原生呼出系统保存面板。"
            ),
            MacCapabilityDescriptor(
                domain: .iCloudDriveBackup,
                status: .conditional,
                symbolName: "icloud.and.arrow.up",
                title: isEn ? "iCloud Drive Cloud Backups" : "iCloud Drive 云端自动备份",
                detail: isEn
                    ? "Shares the exact CloudDocuments container (`iCloud.com.hush.soundscape`) across iPhone, iPad, and Mac when signed into iCloud."
                    : "与 iPhone/iPad 共用 `iCloud.com.hush.soundscape` 容器，登录 Apple ID 时自动同步最近 5 份带校验和归档。"
            ),
            MacCapabilityDescriptor(
                domain: .nativeMenuBar,
                status: .supported,
                symbolName: "menubar.rectangle",
                title: isEn ? "8-Menu macOS Menu Bar Tree" : "原生 8 栏 macOS 菜单栏系统",
                detail: isEn
                    ? "App, File, Edit, View, Session, Soundscape, Window, and Help menus with context-aware state and cascading soundscape/layer/theme submenus."
                    : "完整覆盖 App / 文件 / 编辑 / 视图 / 会话 / 声景 / 窗口 / 帮助 8 大菜单，含声景、声层、主题三级联子菜单及动态启停/勾选态。"
            ),
            MacCapabilityDescriptor(
                domain: .multiWindowScenes,
                status: .supported,
                symbolName: "macwindow.on.rectangle",
                title: isEn ? "Multi-Window & Dynamic Titlebar" : "多窗口独立工作台与动态标题栏",
                detail: isEn
                    ? "Open Studio, Explore, Focus, and Visualizer windows side by side with live soundscape titles, representative proxy icons, and Stage Manager / Full Screen support."
                    : "支持独立并行开启工作室、探索、专注与可视化窗口，标题栏实时反映当前声景/倒计时并适配全屏及台前调度。"
            ),
            MacCapabilityDescriptor(
                domain: .mediaKeysAndNowPlaying,
                status: .supported,
                symbolName: "playpause.fill",
                title: isEn ? "Hardware Media Keys & Now Playing" : "外接键盘媒体键与控制中心联动",
                detail: isEn
                    ? "F7 / F8 / F9 hardware media keys control playback and cycle soundscapes through MPRemoteCommandCenter & MPNowPlayingInfoCenter."
                    : "通过 MPRemoteCommandCenter 响应外接键盘播放/暂停（F8）及上/下一声景切换（F7/F9），同步展示在系统控制中心。"
            ),
            MacCapabilityDescriptor(
                domain: .fullKeyboardAccess,
                status: .supported,
                symbolName: "keyboard.badge.ellipsis",
                title: isEn ? "Full Keyboard Access & Pointer Hover" : "全键盘焦点环与高精度指针悬停",
                detail: isEn
                    ? "Theme-adaptive focus rings support Tab traversal across controls cleanly alongside macOS trackpad/mouse hover highlights."
                    : "全面适配 macOS 全键盘焦点环（Tab 焦点穿透）与指针高刷微缩放交互。"
            ),
            MacCapabilityDescriptor(
                domain: .backupDragAndDrop,
                status: .supported,
                symbolName: "doc.badge.arrow.up",
                title: isEn ? "Drag-and-Drop .hushbackup Import" : "拖放 .hushbackup 文件直达恢复",
                detail: isEn
                    ? "Drop any `.hushbackup` or archive file directly onto a Hush window or Data Management view to inspect SHA-256 checksums and merge."
                    : "直接将桌面的 `.hushbackup` 文件拖入任意 Hush 窗口，自动触发 SHA-256 体检与智能合并/覆盖预览。"
            ),
            MacCapabilityDescriptor(
                domain: .healthKit,
                status: .unavailableByPlatform,
                symbolName: "heart.text.square",
                title: isEn ? "Apple HealthKit Sync Boundary" : "Apple HealthKit 平台边界",
                detail: isEn
                    ? "Apple HealthKit frameworks remain unavailable on macOS; Mac silently bypasses Health writes without blocking local focus or backup flows."
                    : "macOS 系统暂未开放 HealthKit 数据写入库，Mac 端自动进入安全降级态且完全不影响本地统计与导出功能。"
            ),
            MacCapabilityDescriptor(
                domain: .watchConnectivity,
                status: .unavailableByPlatform,
                symbolName: "applewatch",
                title: isEn ? "WatchConnectivity Boundary" : "Apple Watch 直连边界",
                detail: isEn
                    ? "Watch pairing belongs to iOS; Mac stays synced indirectly via shared iCloud backups and cross-device soundscape archives."
                    : "WatchConnectivity 仅限于配对的 iPhone 运行；Mac 与手表可通过 iCloud Drive 归档保持记录跨端互通。"
            ),
            MacCapabilityDescriptor(
                domain: .liveActivities,
                status: .unavailableByPlatform,
                symbolName: "platter.filled.top.and.arrow.up.iphone",
                title: isEn ? "Live Activities & WidgetKit" : "灵动岛与实时活动边界",
                detail: isEn
                    ? "Dynamic Island and ActivityKit are iOS-only; Mac displays live remaining focus/sleep timers directly inside the window subtitle and Now Playing."
                    : "灵动岛与 ActivityKit 为 iOS 专属，Mac 端通过窗口副标题栏与菜单栏状态实时呈现倒计时进度。"
            ),
            MacCapabilityDescriptor(
                domain: .touchBar,
                status: .intentionallyOmitted,
                symbolName: "rectangle.compress.vertical",
                title: isEn ? "Touch Bar (Architecture Decision)" : "Touch Bar（明确架构取舍决策）",
                detail: isEn
                    ? "Excluded deliberately: Apple discontinued Touch Bar Macs, while universal hardware Media Keys + Full Keyboard Access + Menu Bar submenus deliver superior reachability across all MacBooks and external displays."
                    : "经评估决策不接入 NSTouchBar：苹果现役 MacBook 全线已取消 Touch Bar，改由全系通用的外接键盘媒体键 + 全键盘 Tab 焦点环 + 原生 8 栏菜单栏提供更一致的桌面操控效率。"
            )
        ]
    }
}
