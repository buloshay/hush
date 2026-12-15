import Foundation
import Observation

/// 【职责说明】：管理首次启动产品介绍轮播流程的状态机，控制页码切换、跳过与完成状态持久化。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 依赖注入（DI）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与迪米特法则(LoD)。
@MainActor
@Observable
public final class OnboardingViewModel {
    private let preferencesRepository: PreferencesRepository
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let onFinish: () -> Void

    /// 待展示的引导页目录
    public let pages: [OnboardingPage]
    /// 当前活跃页码索引
    public var currentIndex: Int = 0
    /// 是否已完成本次引导流程（供视图层无状态监听收尾）
    public private(set) var isCompleted: Bool = false

    /// 【业务意图】：注入偏好仓储、触觉引擎与完成回调，装配引导页状态控制器。
    /// 【边界条件】：支持单元测试传入自定义 `pages` 列表，默认使用 `OnboardingPage.catalog`。
    /// 【副作用】：无初始化持久化副作用。
    public init(
        pages: [OnboardingPage] = OnboardingPage.catalog,
        preferencesRepository: PreferencesRepository,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        onFinish: @escaping () -> Void = {}
    ) {
        self.pages = pages.isEmpty ? OnboardingPage.catalog : pages
        self.preferencesRepository = preferencesRepository
        self.sensoryFeedback = sensoryFeedback
        self.onFinish = onFinish
    }

    /// 【业务意图】：指示当前是否停留在最后一页引导页。
    /// 【边界条件】：基于 `pages.count` 边界判断。
    /// 【副作用】：纯计算。
    public var isLastPage: Bool {
        currentIndex >= pages.count - 1
    }

    /// 【业务意图】：安全切换当前引导页码并触发轻量级机械拨动触觉反馈。
    /// 【边界条件】：越界索引将被安全钳位至合法页面范围；重复选中当前页不重复震动。
    /// 【副作用】：更新 `currentIndex` 并触发 `.dockSwitch` 触觉反馈。
    public func selectPage(_ index: Int) {
        guard !pages.isEmpty else { return }
        let clamped = min(max(index, 0), pages.count - 1)
        guard clamped != currentIndex else { return }
        currentIndex = clamped
        sensoryFeedback?.trigger(.dockSwitch)
    }

    /// 【业务意图】：点击主行动按钮时推进到下一页，或在最后一页完成整个引导流程。
    /// 【边界条件】：末页自动收口调用 `completeOnboarding()`。
    /// 【副作用】：翻页或持久化完成状态并退出引导。
    public func advanceOrFinish() {
        if isLastPage {
            completeOnboarding()
        } else {
            selectPage(currentIndex + 1)
        }
    }

    /// 【业务意图】：用户点击右上角跳过按钮时立即结束引导并记录不再重复展示。
    /// 【边界条件】：与末页完成共用同一持久化通路。
    /// 【副作用】：写入偏好并触发退出回调。
    public func skip() {
        completeOnboarding()
    }

    /// 【业务意图】：将 `hasCompletedOnboarding = true` 写入偏好仓储，触发完成境界触觉并通知外部衔接主界面。
    /// 【边界条件】：保留用户已存在的其他偏好配置字段不被覆盖。
    /// 【副作用】：更新 `UserDefaultsPreferencesRepository`、触发 `.sessionBoundary` 触觉并调用 `onFinish()`。
    public func completeOnboarding() {
        var prefs = preferencesRepository.load()
        prefs.hasCompletedOnboarding = true
        preferencesRepository.save(prefs)
        isCompleted = true
        sensoryFeedback?.trigger(.sessionBoundary)
        onFinish()
    }
}
