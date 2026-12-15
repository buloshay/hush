import Foundation
import Observation
import SwiftUI

/// 【职责说明】：手表端可选界面语言枚举（跟随系统 / 简体中文 / English）。
/// 【设计模式】：策略描述符枚举（Language Strategy Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 `Sendable` 原则。
public enum WatchAppLanguage: String, CaseIterable, Codable, Identifiable, Sendable {
    /// 跟随系统或与 iPhone 同步的语言偏好
    case system
    /// 简体中文
    case zhHans = "zh-Hans"
    /// 英文
    case en

    public var id: String { rawValue }

    /// 【业务意图】：将 `.system` 映射解析为实际生效的具体语言码（`zh-Hans` 或 `en`）。
    /// 【边界条件】：默认非英文环境回落 `.zhHans`，确保品牌主文案始终完整。
    /// 【副作用】：纯只读映射。
    public func effectiveLanguage(preferredLanguages: [String] = Locale.preferredLanguages) -> WatchAppLanguage {
        switch self {
        case .zhHans, .en:
            return self
        case .system:
            if let first = preferredLanguages.first?.lowercased(), first.hasPrefix("en") {
                return .en
            }
            return .zhHans
        }
    }

    /// 对应 `Locale` 实例
    public var locale: Locale {
        switch effectiveLanguage() {
        case .zhHans, .system:
            return Locale(identifier: "zh_Hans")
        case .en:
            return Locale(identifier: "en_US")
        }
    }

    /// 由偏好字符串安全解析语言枚举
    public static func fromCode(_ rawCode: String?) -> WatchAppLanguage {
        guard let rawCode else { return .system }
        return WatchAppLanguage(rawValue: rawCode) ?? .system
    }
}

private struct WatchLanguageEnvironmentKey: EnvironmentKey {
    static let defaultValue: WatchAppLanguage = .system
}

public extension EnvironmentValues {
    /// 当前生效的 watchOS 应用语言设置
    var hushWatchLanguage: WatchAppLanguage {
        get { self[WatchLanguageEnvironmentKey.self] }
        set { self[WatchLanguageEnvironmentKey.self] = newValue }
    }
}

/// 【职责说明】：watchOS 全量类型安全字符串表键枚举，与 `HushWatch/Resources/Localizable.xcstrings` 1:1 严格对齐。
/// 【设计模式】：强类型资源键枚举（Strongly-Typed String Key Catalog）。
/// 【设计原则】：遵循单一职责原则(SRP)与编译期零拼写错误原则。
public enum WatchStringKey: String, CaseIterable, Sendable {
    case appTitle = "watch.app.title"
    case navSoundscapes = "watch.nav.soundscapes"
    case navFocus = "watch.nav.focus"
    case navSleep = "watch.nav.sleep"
    case navBreathing = "watch.nav.breathing"
    case navToday = "watch.nav.today"

    case connConnected = "watch.conn.connected"
    case connOffline = "watch.conn.offline"
    case connUnsupported = "watch.conn.unsupported"
    case connSyncing = "watch.conn.syncing"
    case connQueuedCount = "watch.conn.queuedCount"

    case soundTargetWatch = "watch.sound.target.watch"
    case soundTargetPhone = "watch.sound.target.phone"
    case soundPlay = "watch.sound.play"
    case soundPause = "watch.sound.pause"
    case soundStop = "watch.sound.stop"
    case soundVolume = "watch.sound.volume"
    case soundLayers = "watch.sound.layers"
    case soundFavorites = "watch.sound.favorites"
    case soundBuiltIn = "watch.sound.builtin"
    case soundPhoneBadge = "watch.sound.phoneBadge"
    case soundControlOnPhone = "watch.sound.controlOnPhone"

    case focusTitle = "watch.focus.title"
    case focusStart = "watch.focus.start"
    case focusPause = "watch.focus.pause"
    case focusResume = "watch.focus.resume"
    case focusStop = "watch.focus.stop"
    case focusMinutesUnit = "watch.focus.minutesUnit"
    case focusIdlePrompt = "watch.focus.idlePrompt"
    case focusFocusingLabel = "watch.focus.focusingLabel"
    case focusPausedLabel = "watch.focus.pausedLabel"
    case focusCompletedTitle = "watch.focus.completedTitle"
    case focusMirroringPhone = "watch.focus.mirroringPhone"
    case focusStandaloneMode = "watch.focus.standaloneMode"
    case focusCrownHint = "watch.focus.crownHint"

    case sleepTitle = "watch.sleep.title"
    case sleepStart = "watch.sleep.start"
    case sleepCancel = "watch.sleep.cancel"
    case sleepFadeLabel = "watch.sleep.fadeLabel"
    case sleepFadingLabel = "watch.sleep.fadingLabel"
    case sleepRunningLabel = "watch.sleep.runningLabel"

    case breathTitle = "watch.breath.title"
    case breathStart = "watch.breath.start"
    case breathStop = "watch.breath.stop"
    case breathPhaseInhale = "watch.breath.phase.inhale"
    case breathPhaseHold = "watch.breath.phase.hold"
    case breathPhaseExhale = "watch.breath.phase.exhale"
    case breathCycleLabel = "watch.breath.cycleLabel"
    case breathCompletedLabel = "watch.breath.completedLabel"
    case breathOfflineBadge = "watch.breath.offlineBadge"

    case todayTitle = "watch.today.title"
    case todayFocusMinutes = "watch.today.focusMinutes"
    case todayStreakDays = "watch.today.streakDays"
    case todayGoalLabel = "watch.today.goalLabel"
    case todayWeeklyChart = "watch.today.weeklyChart"
    case todayRecentSessions = "watch.today.recentSessions"
    case todayNoSessions = "watch.today.noSessions"
    case todayHealthTitle = "watch.today.healthTitle"
    case todayHealthEnabled = "watch.today.healthEnabled"
    case todayHealthAuthorize = "watch.today.healthAuthorize"
    case todayLanguageTitle = "watch.today.languageTitle"
    case todayLanguageSystem = "watch.today.languageSystem"
    case todayLanguageChinese = "watch.today.languageChinese"
    case todayLanguageEnglish = "watch.today.languageEnglish"
}

/// 【职责说明】：watchOS 双语本地化查表服务，优先从编译后的 `zh-Hans.lproj`/`en.lproj` 加载，缺失时回落内置中英兜底词典确保零乱码键泄漏。
/// 【设计模式】：门面查找器（Localization Lookup Facade）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum WatchL10n {
    /// 【业务意图】：按指定语言与 Bundle 解析本地化字符串。
    /// 【边界条件】：未命中 `.lproj` 包时回落静态内置字典，保证单测及无打包上下文环境下同样返回自然文本。
    /// 【副作用】：纯只读查表。
    public static func text(
        _ key: WatchStringKey,
        language: WatchAppLanguage = .system,
        bundle: Bundle = .main
    ) -> String {
        let resolved = language.effectiveLanguage()
        let code = resolved == .en ? "en" : "zh-Hans"
        if let lprojPath = bundle.path(forResource: code, ofType: "lproj"),
           let lprojBundle = Bundle(path: lprojPath) {
            let localized = lprojBundle.localizedString(forKey: key.rawValue, value: "__MISSING__", table: nil)
            if localized != "__MISSING__" && localized != key.rawValue {
                return localized
            }
        }
        return resolved == .en ? key.englishFallback : key.chineseFallback
    }

    /// 【业务意图】：使用格式模板替换占位数/参数后返回本地化文本。
    /// 【边界条件】：参数匹配各自语言占位顺序。
    /// 【副作用】：纯计算。
    public static func formatted(
        _ key: WatchStringKey,
        language: WatchAppLanguage = .system,
        bundle: Bundle = .main,
        _ args: CVarArg...
    ) -> String {
        let format = text(key, language: language, bundle: bundle)
        return String(format: format, locale: language.locale, arguments: args)
    }
}

private extension WatchStringKey {
    var chineseFallback: String {
        switch self {
        case .appTitle: return "Hush · 声屿"
        case .navSoundscapes: return "声景"
        case .navFocus: return "专注"
        case .navSleep: return "伴眠"
        case .navBreathing: return "呼吸"
        case .navToday: return "今日"
        case .connConnected: return "iPhone 已联动"
        case .connOffline: return "腕上独立模式"
        case .connUnsupported: return "离线运行"
        case .connSyncing: return "同步中"
        case .connQueuedCount: return "待补发 %d 条"
        case .soundTargetWatch: return "手表本机"
        case .soundTargetPhone: return "遥控手机"
        case .soundPlay: return "播放"
        case .soundPause: return "暂停"
        case .soundStop: return "停止"
        case .soundVolume: return "音量"
        case .soundLayers: return "声层开关"
        case .soundFavorites: return "收藏声景"
        case .soundBuiltIn: return "精选声景"
        case .soundPhoneBadge: return "手机曲库"
        case .soundControlOnPhone: return "iPhone 播放控制"
        case .focusTitle: return "专注计时"
        case .focusStart: return "开始专注"
        case .focusPause: return "暂停"
        case .focusResume: return "继续"
        case .focusStop: return "结束"
        case .focusMinutesUnit: return "分钟"
        case .focusIdlePrompt: return "旋动表冠微调时长"
        case .focusFocusingLabel: return "专注中"
        case .focusPausedLabel: return "已暂停"
        case .focusCompletedTitle: return "专注完成"
        case .focusMirroringPhone: return "正在同步 iPhone"
        case .focusStandaloneMode: return "腕上独立计时"
        case .focusCrownHint: return "表冠调分"
        case .sleepTitle: return "伴眠定时"
        case .sleepStart: return "开启伴眠"
        case .sleepCancel: return "取消伴眠"
        case .sleepFadeLabel: return "渐弱收声 %d 分钟"
        case .sleepFadingLabel: return "渐弱熄声中"
        case .sleepRunningLabel: return "伴眠倒计时"
        case .breathTitle: return "呼吸教练"
        case .breathStart: return "开始呼吸引导"
        case .breathStop: return "结束训练"
        case .breathPhaseInhale: return "吸气"
        case .breathPhaseHold: return "屏息"
        case .breathPhaseExhale: return "呼气"
        case .breathCycleLabel: return "第 %d / %d 轮"
        case .breathCompletedLabel: return "呼吸调息完成"
        case .breathOfflineBadge: return "离线可用 · Taptic 节拍"
        case .todayTitle: return "今日声屿"
        case .todayFocusMinutes: return "今日专注"
        case .todayStreakDays: return "连续 %d 天"
        case .todayGoalLabel: return "目标 %d 分钟"
        case .todayWeeklyChart: return "近 7 日节律"
        case .todayRecentSessions: return "近期会话"
        case .todayNoSessions: return "今日尚无记录，先开启一次专注或呼吸吧"
        case .todayHealthTitle: return "Apple 健康直写"
        case .todayHealthEnabled: return "正念与卧床已直写"
        case .todayHealthAuthorize: return "授权写入健康"
        case .todayLanguageTitle: return "腕上语言"
        case .todayLanguageSystem: return "跟随系统"
        case .todayLanguageChinese: return "简体中文"
        case .todayLanguageEnglish: return "English"
        }
    }

    var englishFallback: String {
        switch self {
        case .appTitle: return "Hush"
        case .navSoundscapes: return "Sound"
        case .navFocus: return "Focus"
        case .navSleep: return "Sleep"
        case .navBreathing: return "Breathe"
        case .navToday: return "Today"
        case .connConnected: return "iPhone Linked"
        case .connOffline: return "Standalone Watch"
        case .connUnsupported: return "Offline Ready"
        case .connSyncing: return "Syncing"
        case .connQueuedCount: return "%d Queued"
        case .soundTargetWatch: return "On Watch"
        case .soundTargetPhone: return "iPhone Remote"
        case .soundPlay: return "Play"
        case .soundPause: return "Pause"
        case .soundStop: return "Stop"
        case .soundVolume: return "Volume"
        case .soundLayers: return "Sound Layers"
        case .soundFavorites: return "Favorites"
        case .soundBuiltIn: return "Curated"
        case .soundPhoneBadge: return "iPhone"
        case .soundControlOnPhone: return "iPhone Playback"
        case .focusTitle: return "Focus Timer"
        case .focusStart: return "Start Focus"
        case .focusPause: return "Pause"
        case .focusResume: return "Resume"
        case .focusStop: return "End"
        case .focusMinutesUnit: return "min"
        case .focusIdlePrompt: return "Turn Crown to adjust"
        case .focusFocusingLabel: return "Focusing"
        case .focusPausedLabel: return "Paused"
        case .focusCompletedTitle: return "Session Complete"
        case .focusMirroringPhone: return "Synced with iPhone"
        case .focusStandaloneMode: return "Standalone Timer"
        case .focusCrownHint: return "Crown Adjust"
        case .sleepTitle: return "Sleep Timer"
        case .sleepStart: return "Start Sleep"
        case .sleepCancel: return "Cancel"
        case .sleepFadeLabel: return "%d min fade-out"
        case .sleepFadingLabel: return "Fading Out"
        case .sleepRunningLabel: return "Sleep Countdown"
        case .breathTitle: return "Breathing Coach"
        case .breathStart: return "Begin Session"
        case .breathStop: return "Finish"
        case .breathPhaseInhale: return "Inhale"
        case .breathPhaseHold: return "Hold"
        case .breathPhaseExhale: return "Exhale"
        case .breathCycleLabel: return "Cycle %d of %d"
        case .breathCompletedLabel: return "Breathing Complete"
        case .breathOfflineBadge: return "Offline · Taptic Cadence"
        case .todayTitle: return "Today on Hush"
        case .todayFocusMinutes: return "Focused Today"
        case .todayStreakDays: return "%dd Streak"
        case .todayGoalLabel: return "Goal %d min"
        case .todayWeeklyChart: return "7-Day Rhythm"
        case .todayRecentSessions: return "Recent Sessions"
        case .todayNoSessions: return "No sessions yet today. Start focus or breathing."
        case .todayHealthTitle: return "Watch Health Sync"
        case .todayHealthEnabled: return "Mindful & Sleep Active"
        case .todayHealthAuthorize: return "Enable Health Sync"
        case .todayLanguageTitle: return "Watch Language"
        case .todayLanguageSystem: return "System"
        case .todayLanguageChinese: return "简体中文"
        case .todayLanguageEnglish: return "English"
        }
    }
}

/// 【职责说明】：watchOS 端响应式语言调度器，支持用户独立切换或自动跟随 iPhone 下发的 `preferredLanguageCode`。
/// 【设计模式】：观察者状态容器（Observable Language Manager）。
/// 【设计原则】：遵循单一职责原则(SRP)。
@MainActor
@Observable
public final class WatchLanguageManager {
    private static let preferenceKey = "com.hush.watch.preferredLanguage.v1"

    /// 当前选定语言设置
    public private(set) var selectedLanguage: WatchAppLanguage
    private let userDefaults: UserDefaults

    /// 是否实质生效为英文环境
    public var isEnglish: Bool {
        selectedLanguage.effectiveLanguage() == .en
    }

    /// 当前解析出的系统 `Locale`
    public var resolvedLocale: Locale {
        selectedLanguage.locale
    }

    /// 【业务意图】：构造手表语言管理器并从本地 `UserDefaults` 恢复用户选择。
    /// 【边界条件】：默认采用 `.system` 跟随系统/手机设置。
    /// 【副作用】：读取 `UserDefaults`。
    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        self.selectedLanguage = WatchAppLanguage.fromCode(userDefaults.string(forKey: Self.preferenceKey))
    }

    /// 【业务意图】：主动切换腕上显示语言并持久化。
    /// 【边界条件】：选择与当前一致时不重复写盘。
    /// 【副作用】：更新内存状态与本地偏好存储。
    public func selectLanguage(_ language: WatchAppLanguage) {
        guard selectedLanguage != language else { return }
        selectedLanguage = language
        userDefaults.set(language.rawValue, forKey: Self.preferenceKey)
    }

    /// 【业务意图】：响应 iPhone 侧同步来的语言代码，仅在用户设置为跟随系统或未手动覆盖时应用，或同步更新偏好。
    /// 【边界条件】：传 `nil` 时保持或回归 `.system`。
    /// 【副作用】：按需切换腕上语言。
    public func syncFromPhoneLanguageCode(_ code: String?) {
        let incoming = WatchAppLanguage.fromCode(code)
        if selectedLanguage != incoming {
            selectedLanguage = incoming
            userDefaults.set(incoming.rawValue, forKey: Self.preferenceKey)
        }
    }

    /// 便捷查表方法
    public func text(_ key: WatchStringKey) -> String {
        WatchL10n.text(key, language: selectedLanguage)
    }
}
