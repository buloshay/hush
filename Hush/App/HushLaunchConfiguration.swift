import Foundation

/// 【职责说明】：解析自动化 UI 测试与诊断启动参数，统一驱动无宿主污染的隔离存储、引导页显隐覆写以及专注极速完赛秒数配置。
/// 【设计模式】：启动配置值对象（Launch Configuration Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)与并发安全原则(`Sendable`)，对普通用户冷启动保持零侵入。
public struct HushLaunchConfiguration: Equatable, Sendable {
    /// 启动参数常量表，保证应用本体与 `HushUITests` 共享同一契约拼写
    public enum ArgumentFlag {
        public static let uiTestMode = "-UITestMode"
        public static let resetOnboarding = "-UITestResetOnboarding"
        public static let skipOnboarding = "-UITestSkipOnboarding"
        public static let fastFocusSeconds = "-UITestFastFocusSeconds"
    }

    /// 全局共享的当前进程启动配置快照
    public static let current = HushLaunchConfiguration(arguments: ProcessInfo.processInfo.arguments)

    /// 是否处于 XCUITest 自动化测试模式（启用纯内存 SwiftData 与隔离 `UserDefaults`）
    public let isUITestMode: Bool
    /// 是否强制展示引导页（即便默认跳过）
    public let shouldResetOnboarding: Bool
    /// 是否强制跳过引导页直达工作室主页
    public let shouldSkipOnboarding: Bool
    /// 当配置了 `-UITestFastFocusSeconds <N>` 时覆盖番茄专注启动秒数（安全钳位 `1...3600`）
    public let fastFocusDurationSeconds: Int?
    /// 测试隔离 `UserDefaults` 域名称；正式用户运行时返回 `nil`
    public let ephemeralPreferencesSuiteName: String?

    /// 【业务意图】：从命令行参数数组解析启动覆写配置。
    /// 【边界条件】：若同时传入 `-UITestResetOnboarding` 与 `-UITestSkipOnboarding`，后者优先避免阻塞非引导测试路径；非法秒数文本安全忽略。
    /// 【副作用】：纯只读解析。
    public init(arguments: [String], processIdentifier: Int32 = ProcessInfo.processInfo.processIdentifier) {
        let hasUITest = arguments.contains(ArgumentFlag.uiTestMode)
        let hasSkip = arguments.contains(ArgumentFlag.skipOnboarding)
        let hasReset = arguments.contains(ArgumentFlag.resetOnboarding) && !hasSkip

        var parsedFastSeconds: Int?
        if let idx = arguments.firstIndex(of: ArgumentFlag.fastFocusSeconds),
           idx + 1 < arguments.count,
           let rawSeconds = Int(arguments[idx + 1]) {
            parsedFastSeconds = min(max(rawSeconds, 1), 3600)
        }

        self.isUITestMode = hasUITest
        self.shouldResetOnboarding = hasReset
        self.shouldSkipOnboarding = hasSkip
        self.fastFocusDurationSeconds = parsedFastSeconds
        self.ephemeralPreferencesSuiteName = hasUITest
            ? "com.hush.uitest.ephemeral.\(processIdentifier)"
            : nil
    }
}
