import Foundation
import Observation

/// 【职责说明】：全应用响应式视觉主题调度总控，负责冷启动主题还原、运行时零重启瞬切切换、AppIcon 同步、触觉反馈与偏好持久化。
/// 【设计模式】：状态观察总控（Observable Theme Facade）+ 依赖注入（DI）。
/// 【设计原则】：遵循单一职责原则(SRP)、开闭原则(OCP)与依赖倒置原则(DIP)。
@MainActor
@Observable
public final class HushThemeManager {
    private let registry: HushThemeRegistry
    private let preferencesRepository: PreferencesRepository
    private let eventPublisher: DomainEventPublishing?
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let appIconService: AppIconSwitching
    private let entitlementProvider: EntitlementProviding?

    /// 当前激活的主题组件工厂
    public private(set) var currentFactory: HushDesignFactoryProtocol
    /// 当前激活的完整设计令牌主题（已叠加所选强调色阶变体）
    public private(set) var currentTheme: HushTheme
    /// 当前主题内部强调色变体（标准官方版 vs 创作者包签名变体）
    public private(set) var accentVariant: HushAccentVariant

    /// 【业务意图】：初始化主题调度器并立即从轻量偏好存储读取用户上次选中的 `themeID` 与强调色变体完成冷启动无缝恢复。
    /// 【边界条件】：若偏好中的 `themeID` 未知或失效，自动安全回退到注册表中的回退主题（「夜幕声屿」）；未购状态下签名变体安全回退 `.standard`。
    /// 【副作用】：初始化即装载主题上下文，无额外写入副作用。
    public init(
        registry: HushThemeRegistry,
        preferencesRepository: PreferencesRepository,
        eventPublisher: DomainEventPublishing? = nil,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        appIconService: AppIconSwitching,
        entitlementProvider: EntitlementProviding? = nil
    ) {
        self.registry = registry
        self.preferencesRepository = preferencesRepository
        self.eventPublisher = eventPublisher
        self.sensoryFeedback = sensoryFeedback
        self.appIconService = appIconService
        self.entitlementProvider = entitlementProvider

        let prefs = preferencesRepository.load()
        let initialFactory = registry.factory(for: prefs.themeID)
        let savedVariant = HushAccentVariant.from(rawValue: prefs.accentVariantRaw)
        let resolvedVariant: HushAccentVariant = (entitlementProvider?.isCreatorUnlocked == false && savedVariant == .creatorSignature)
            ? .standard
            : savedVariant

        self.currentFactory = initialFactory
        self.accentVariant = resolvedVariant
        self.currentTheme = resolvedVariant.applied(to: initialFactory.theme)
    }

    /// 当前生效主题 ID
    public var currentThemeID: String {
        currentTheme.id
    }

    /// 注册表内所有可用主题令牌集合
    public var availableThemes: [HushTheme] {
        registry.allThemes()
    }

    /// 【业务意图】：运行时实时切换全局主题并立即落盘持久化，全 App 无需重启即可无缝过渡。
    /// 【边界条件】：传入无效 ID 时回退到注册表默认主题；重复选中当前主题依然允许刷新图标同步但不发冗余持久化。
    /// 【副作用】：更新 `currentFactory` 与 `currentTheme`，写入 `PreferencesRepository`，广播 `.preferencesUpdated` 并触发触觉反馈。
    @discardableResult
    public func selectTheme(id: String, syncAppIcon: Bool = false) async -> Bool {
        let nextFactory = registry.factory(for: id)
        let nextResolvedTheme = accentVariant.applied(to: nextFactory.theme)
        let changed = nextResolvedTheme.id != currentTheme.id || nextResolvedTheme.colors != currentTheme.colors

        currentFactory = nextFactory
        currentTheme = nextResolvedTheme

        var prefs = preferencesRepository.load()
        if prefs.themeID != nextFactory.theme.id {
            prefs.themeID = nextFactory.theme.id
            preferencesRepository.save(prefs)
        }

        if changed {
            sensoryFeedback?.trigger(.sessionBoundary)
            await eventPublisher?.publish(.preferencesUpdated)
        }

        if syncAppIcon {
            _ = await appIconService.setAlternateIconName(nextFactory.theme.themeID.alternateIconName)
        }

        return changed
    }

    /// 【业务意图】：在标准官方色阶与创作者签名强调色之间切换，立即生效并落盘保存。
    /// 【边界条件】：当存在权益门禁且未解锁创作者版时，拒绝开启 `.creatorSignature` 并返回 `false` 供 UI 唤醒升级引导。
    /// 【副作用】：更新 `accentVariant` 与 `currentTheme`，持久化并触发触觉反馈。
    @discardableResult
    public func selectAccentVariant(_ variant: HushAccentVariant) async -> Bool {
        if variant == .creatorSignature, let entitlementProvider, !entitlementProvider.isCreatorUnlocked {
            return false
        }
        guard variant != accentVariant else { return true }

        accentVariant = variant
        currentTheme = variant.applied(to: currentFactory.theme)

        var prefs = preferencesRepository.load()
        prefs.accentVariantRaw = variant.rawValue
        preferencesRepository.save(prefs)

        sensoryFeedback?.trigger(.sessionBoundary)
        await eventPublisher?.publish(.preferencesUpdated)
        return true
    }

    /// 【业务意图】：在外部通过全局设置直接变更偏好配置后强制对齐本地内存态主题。
    /// 【边界条件】：未知 ID 安全回退默认。
    /// 【副作用】：刷新 `currentFactory` 与 `currentTheme`。
    public func reloadFromPreferences() {
        let prefs = preferencesRepository.load()
        let factory = registry.factory(for: prefs.themeID)
        let savedVariant = HushAccentVariant.from(rawValue: prefs.accentVariantRaw)
        let allowedVariant: HushAccentVariant = (entitlementProvider?.isCreatorUnlocked == false && savedVariant == .creatorSignature)
            ? .standard
            : savedVariant
        currentFactory = factory
        accentVariant = allowedVariant
        currentTheme = allowedVariant.applied(to: factory.theme)
    }
}
