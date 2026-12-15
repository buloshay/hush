import Foundation
import Observation

/// 【职责说明】：全局响应式双语切换管理器，负责应用内零重启切换简体中文 / English / 跟随系统，并持久化到 `PreferencesRepository`。
/// 【设计模式】：外观调度门面（Observable Language Facade）+ 依赖注入（DI）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)。
@MainActor
@Observable
public final class HushLanguageManager {
    private let preferencesRepository: PreferencesRepository
    private let eventPublisher: DomainEventPublishing?
    private let sensoryFeedback: SensoryFeedbackProviding?

    /// 当前用户设定的语言策略
    public private(set) var selectedLanguage: HushAppLanguage

    /// 【业务意图】：初始化语言总控并读取已落盘的语言偏好。
    /// 【边界条件】：未配置或历史缺失字段自动默认为 `.system`。
    /// 【副作用】：只读装载持久化偏好。
    public init(
        preferencesRepository: PreferencesRepository,
        eventPublisher: DomainEventPublishing? = nil,
        sensoryFeedback: SensoryFeedbackProviding? = nil
    ) {
        self.preferencesRepository = preferencesRepository
        self.eventPublisher = eventPublisher
        self.sensoryFeedback = sensoryFeedback
        self.selectedLanguage = HushAppLanguage.from(rawCode: preferencesRepository.load().preferredLanguageCode)
    }

    /// 解析为具体落地语种（`.zhHans` 或 `.en`）
    public var effectiveLanguage: HushAppLanguage {
        selectedLanguage.effectiveLanguage()
    }

    /// 是否处于英文工作模式
    public var isEnglish: Bool {
        effectiveLanguage == .en
    }

    /// 供 `.environment(\.locale, ...)` 注入的标准地区标识
    public var resolvedLocale: Locale {
        selectedLanguage.resolvedLocale()
    }

    /// 【业务意图】：运行时零重启切换界面语言并即时写入持久化存储。
    /// 【边界条件】：重复选中同一语言幂等跳过；选择 `.system` 时写回 `nil`。
    /// 【副作用】：更新 `selectedLanguage`，持久化 `AppPreferences`，广播 `.preferencesUpdated` 与触发触觉反馈。
    public func selectLanguage(_ language: HushAppLanguage) async {
        guard language != selectedLanguage else { return }
        selectedLanguage = language
        sensoryFeedback?.trigger(.dockSwitch)

        var prefs = preferencesRepository.load()
        prefs.preferredLanguageCode = (language == .system) ? nil : language.rawValue
        preferencesRepository.save(prefs)

        await eventPublisher?.publish(.preferencesUpdated)
    }
}
