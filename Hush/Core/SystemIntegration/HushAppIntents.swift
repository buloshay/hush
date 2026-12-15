import AppIntents
import Foundation

/// 【职责说明】：Siri 与快捷指令（App Intents）的纯函数参数校验与清洗器。
/// 【设计模式】：纯函数校验工具（Pure Parameter Validator）。
/// 【设计原则】：遵循单一职责原则(SRP)与边界防御原则，方便单元测试完整覆盖越界校验逻辑。
public enum HushIntentValidator: Sendable {
    /// 【业务意图】：校验通过快捷指令或 Siri 传入的计时分钟数（允许为空，非空时必须在 `1...180` 范围内）。
    /// 【边界条件】：小于 1 或大于 180 分钟时抛出 `HushError.invalidParameter`。
    /// 【副作用】：纯校验，无副作用。
    public static func validateDurationMinutes(_ rawMinutes: Int?) throws -> Int? {
        guard let rawMinutes else { return nil }
        guard (1...180).contains(rawMinutes) else {
            throw HushError.invalidParameter("计时时长须在 1 到 180 分钟之间")
        }
        return rawMinutes
    }

    /// 【业务意图】：清洗传入的声景名称字符串，去除首尾空白并在空串时返回 `nil`。
    /// 【边界条件】：纯空白字符串视作未指定声景。
    /// 【副作用】：纯字符串处理。
    public static func sanitizeSoundscapeName(_ rawName: String?) -> String? {
        guard let rawName else { return nil }
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// 【职责说明】：Siri 与快捷指令「开始专注」意图，支持指定专注时长与声景名称并立即拉起专注计时与音频播放。
/// 【设计模式】：命令模式（Command Pattern via AppIntent）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)。
public struct StartFocusShortcutIntent: AppIntent {
    public static let title: LocalizedStringResource = "开始专注"
    public static let description = IntentDescription("启动 Hush · 声屿专注计时，并自动播放选定或默认的环境声景。")
    public static let openAppWhenRun: Bool = true

    /// 可选专注分钟数（1 ~ 180）
    @Parameter(title: "专注时长（分钟）")
    public var durationMinutes: Int?

    /// 可选伴随声景名称
    @Parameter(title: "声景名称")
    public var soundscapeName: String?

    /// 【业务意图】：初始化无参意图（AppIntents 框架必需）。
    /// 【边界条件】：无限制。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：支持编程或测试构造带参数的专注快捷指令意图。
    /// 【边界条件】：透传参数。
    /// 【副作用】：纯值初始化。
    public init(durationMinutes: Int? = nil, soundscapeName: String? = nil) {
        self.durationMinutes = durationMinutes
        self.soundscapeName = soundscapeName
    }

    /// 【业务意图】：校验输入参数并向主应用调度开始专注指令。
    /// 【边界条件】：非法时长抛出可读中文错误提示给 Siri / 快捷指令。
    /// 【副作用】：触发主应用启动专注并播放声景。
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let validMinutes = try HushIntentValidator.validateDurationMinutes(durationMinutes)
        let cleanName = HushIntentValidator.sanitizeSoundscapeName(soundscapeName)
        await HushExtensionCommandBridge.shared.dispatch(
            .startFocus(minutes: validMinutes, soundscapeName: cleanName)
        )
        let dialogText: String
        if let validMinutes, let cleanName {
            dialogText = "已开启「\(cleanName)」\(validMinutes) 分钟专注。"
        } else if let validMinutes {
            dialogText = "已开启 \(validMinutes) 分钟专注。"
        } else {
            dialogText = "已在 Hush · 声屿为您开启专注。"
        }
        return .result(dialog: IntentDialog(stringLiteral: dialogText))
    }
}

/// 【职责说明】：Siri 与快捷指令「停止播放」意图，无需切到前台即可立即停止环境声与进行中定时。
/// 【设计模式】：命令模式（Command Pattern via AppIntent）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct StopPlaybackShortcutIntent: AppIntent {
    public static let title: LocalizedStringResource = "停止播放声景"
    public static let description = IntentDescription("停止当前正在播放的 Hush · 声屿声景与计时。")
    public static let openAppWhenRun: Bool = false

    /// 【业务意图】：初始化无参意图。
    /// 【边界条件】：无限制。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：调度停止播放指令。
    /// 【边界条件】：任意状态安全幂等。
    /// 【副作用】：停止音频引擎并结束实时活动。
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        await HushExtensionCommandBridge.shared.dispatch(.stopPlayback)
        return .result(dialog: "已停止声景播放。")
    }
}

/// 【职责说明】：Siri 与快捷指令「开启睡眠定时器」意图，支持自定义伴眠倒计时分钟数。
/// 【设计模式】：命令模式（Command Pattern via AppIntent）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct StartSleepTimerShortcutIntent: AppIntent {
    public static let title: LocalizedStringResource = "开启睡眠定时器"
    public static let description = IntentDescription("开启 Hush · 声屿助眠陪伴倒计时，到时自动平滑淡出停机。")
    public static let openAppWhenRun: Bool = true

    /// 可选伴眠分钟数（1 ~ 180）
    @Parameter(title: "伴眠时长（分钟）")
    public var durationMinutes: Int?

    /// 【业务意图】：初始化无参意图。
    /// 【边界条件】：无限制。
    /// 【副作用】：无副作用。
    public init() {}

    /// 【业务意图】：支持编程或测试构造带参数的睡眠定时意图。
    /// 【边界条件】：透传参数。
    /// 【副作用】：纯值初始化。
    public init(durationMinutes: Int? = nil) {
        self.durationMinutes = durationMinutes
    }

    /// 【业务意图】：校验时长参数并调度开启睡眠定时器。
    /// 【边界条件】：时长越界抛错。
    /// 【副作用】：触发主应用启动睡眠定时与音频播放。
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let validMinutes = try HushIntentValidator.validateDurationMinutes(durationMinutes)
        await HushExtensionCommandBridge.shared.dispatch(.startSleep(minutes: validMinutes))
        if let validMinutes {
            return .result(dialog: IntentDialog(stringLiteral: "已为您开启 \(validMinutes) 分钟睡眠定时。"))
        }
        return .result(dialog: "已在 Hush · 声屿开启睡眠定时。")
    }
}

/// 【职责说明】：向 iOS Siri 与「快捷指令」系统注册 Hush 精选原生短语捷径。
/// 【设计模式】：系统捷径注册表（AppShortcutsProvider）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Apple `AppShortcutsProvider` 静态短语规范（每条短语必须包含 `\(.applicationName)`）。
public struct HushAppShortcutsProvider: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartFocusShortcutIntent(),
            phrases: [
                "用\(.applicationName)开始专注",
                "在\(.applicationName)进入专注模式"
            ],
            shortTitle: "开始专注",
            systemImageName: "scope"
        )
        AppShortcut(
            intent: StartSleepTimerShortcutIntent(),
            phrases: [
                "用\(.applicationName)开启睡眠定时",
                "在\(.applicationName)打开助眠定时"
            ],
            shortTitle: "开启睡眠定时",
            systemImageName: "moon.stars.fill"
        )
        AppShortcut(
            intent: StopPlaybackShortcutIntent(),
            phrases: [
                "用\(.applicationName)停止播放",
                "关闭\(.applicationName)声景"
            ],
            shortTitle: "停止播放",
            systemImageName: "stop.circle"
        )
    }
}
