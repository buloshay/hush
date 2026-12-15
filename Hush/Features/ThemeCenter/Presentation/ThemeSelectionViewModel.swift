import Foundation
import Observation

/// 【职责说明】：视觉主题中心视图模型，负责向展示层提供全部可用主题、当前选中态、桌面图标同步开关以及主题实时切换调度。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 外观转发（Theme Manager Facade）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)，视图不直接操作主题注册表或持久化仓储。
@MainActor
@Observable
public final class ThemeSelectionViewModel {
    private let themeManager: HushThemeManager
    private let appIconService: AppIconSwitching
    /// 可选创作者权益管理器，用于解锁创作者签名主题强调色与唤醒升级引导
    public let entitlementManager: StoreEntitlementManager?

    /// 是否在切换主题时同步更新主屏幕 App 图标
    public var syncAppIconEnabled: Bool
    /// 是否弹出创作者版付费墙（点击加锁强调色时触发）
    public var isPaywallPresented: Bool = false
    /// 切换结果或状态轻提示文本
    public private(set) var statusMessage: String?

    private var statusDismissTask: Task<Void, Never>?

    /// 【业务意图】：注入全局主题调度器与系统图标切换适配器以初始化主题中心视图模型。
    /// 【边界条件】：仅在设备支持备选 AppIcon 时默认开启同步切换，模拟器或不支持环境静默关闭以避免无意义系统失败提示。
    /// 【副作用】：初始化只读引用及初始切换策略状态。
    public init(
        themeManager: HushThemeManager,
        appIconService: AppIconSwitching,
        entitlementManager: StoreEntitlementManager? = nil
    ) {
        self.themeManager = themeManager
        self.appIconService = appIconService
        self.entitlementManager = entitlementManager
        self.syncAppIconEnabled = appIconService.supportsAlternateIcons
    }

    /// 当前主题强调色变体
    public var accentVariant: HushAccentVariant {
        themeManager.accentVariant
    }

    /// 是否已解锁创作者专属强调色阶
    public var isCreatorAccentUnlocked: Bool {
        entitlementManager?.isCreatorUnlocked ?? true
    }

    /// 【业务意图】：切换当前主题的官方标准色阶与创作者包专属签名色阶。
    /// 【边界条件】：未购买创作者包时温和弹出 `HushPaywallView` 引导，保持原标准主题稳定不中断。
    /// 【副作用】：可能落盘强调色变体或打开付费墙。
    public func selectAccentVariant(_ variant: HushAccentVariant) async {
        let applied = await themeManager.selectAccentVariant(variant)
        if applied {
            let label = variant == .creatorSignature ? "创作者签名强调色" : "官方标准色阶"
            showStatus("已切换为\(label)")
        } else {
            isPaywallPresented = true
        }
    }

    /// 注册表内全部可用主题（保持推荐展示次序）
    public var availableThemes: [HushTheme] {
        themeManager.availableThemes
    }

    /// 当前正在生效的主题唯一 ID
    public var selectedThemeID: String {
        themeManager.currentThemeID
    }

    /// 当前主题完整令牌快照
    public var activeTheme: HushTheme {
        themeManager.currentTheme
    }

    /// 当前运行设备是否支持备选桌面图标切换
    public var supportsAlternateIcons: Bool {
        appIconService.supportsAlternateIcons
    }

    /// 【业务意图】：选中并实时切换指定 ID 的视觉主题，同时按需同步更新主屏幕图标与落盘配置。
    /// 【边界条件】：传入重复主题时仅刷新桌面图标同步与友好提示；无效 ID 由 `HushThemeManager` 兜底回退默认主题。
    /// 【副作用】：全局变更主题工厂与令牌，更新 `PreferencesRepository`，触发触觉与领域事件。
    public func selectTheme(id: String) async {
        let didChange = await themeManager.selectTheme(id: id, syncAppIcon: syncAppIconEnabled)
        let targetName = themeManager.currentTheme.name
        if didChange {
            showStatus("已切换至「\(targetName)」")
        } else if syncAppIconEnabled {
            showStatus("已同步「\(targetName)」主题图标")
        } else {
            showStatus("当前已处于「\(targetName)」")
        }
    }

    /// 【业务意图】：切换「主题与桌面图标同步」偏好开关。
    /// 【边界条件】：不支持备选图标的运行环境仍允许切换记录提示，但在实际同步时由 `AppIconSwitching` 优雅降级。
    /// 【副作用】：更新 `syncAppIconEnabled` 并展示状态提示；若开启同步则顺带校准当前主题图标。
    public func toggleSyncAppIcon() async {
        syncAppIconEnabled.toggle()
        if syncAppIconEnabled {
            if supportsAlternateIcons {
                _ = await themeManager.selectTheme(id: selectedThemeID, syncAppIcon: true)
                showStatus("已开启主题图标联动")
            } else {
                showStatus("当前系统环境暂不支持动态桌面图标，已保持降级兼容")
            }
        } else {
            showStatus("已暂停自动更改桌面图标")
        }
    }

    /// 【业务意图】：展示短时自动消失的操作轻提示。
    /// 【边界条件】：新提示会取消前序延迟清除任务，避免闪烁错乱。
    /// 【副作用】：启动异步延迟复位 `statusMessage`。
    private func showStatus(_ message: String) {
        statusDismissTask?.cancel()
        statusMessage = message
        statusDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            self?.statusMessage = nil
        }
    }
}
