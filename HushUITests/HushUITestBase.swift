import XCTest

/// 【职责说明】：`HushUITests` 公共测试基类，封装双端形态（iPhone 悬浮坞 / iPad 三栏 `NavigationSplitView`）统一导航调度、安全滚动查找与隔离冷启动参数。
/// 【设计模式】：模板方法基类（Base XCUITest Fixture）。
/// 【设计原则】：遵循单一职责原则(SRP)与双端零脆性自动化原则。
@MainActor
open class HushUITestBase: XCTestCase {
    var app: XCUIApplication!

    override open func setUpWithError() throws {
        try super.setUpWithError()
        continueAfterFailure = false
        app = XCUIApplication()
    }

    override open func tearDownWithError() throws {
        if let app, app.state != .notRunning {
            app.terminate()
        }
        app = nil
        try super.tearDownWithError()
    }

    /// 【业务意图】：以指定启动参数冷启动应用并确保隔离测试存储生效。
    /// 【边界条件】：默认开启 `-UITestMode` 与 `-UITestSkipOnboarding`。
    /// 【副作用】：终止旧实例并重拉起待测 App。
    @discardableResult
    func launchHush(
        skipOnboarding: Bool = true,
        resetOnboarding: Bool = false,
        fastFocusSeconds: Int? = nil
    ) -> XCUIApplication {
        var args = ["-UITestMode"]
        if resetOnboarding {
            args.append("-UITestResetOnboarding")
        } else if skipOnboarding {
            args.append("-UITestSkipOnboarding")
        }
        if let fastFocusSeconds {
            args.append(contentsOf: ["-UITestFastFocusSeconds", "\(fastFocusSeconds)"])
        }
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCUIDevice.shared.orientation = .landscapeLeft
        }
        app.launchArguments = args
        app.launch()
        return app
    }

    /// 判断当前运行环境是否呈现 iPad 侧边栏（否则走 iPhone 底部悬浮导航坞）
    var isSplitSidebarLayout: Bool {
        app.buttons["hush.nav.dock.studio"].exists == false
            && (app.buttons["hush.nav.sidebar.studio"].exists
                || UIDevice.current.userInterfaceIdiom == .pad)
    }

    /// 【业务意图】：跨 iPhone 悬浮导航坞与 iPad 三栏侧边栏统一切换至四大主模块或直接侧栏目的地。
    /// 【边界条件】：若 iPad 处于竖屏折叠态导致侧栏按钮隐藏，自动尝试点开系统导航栏 Sidebar 按钮。
    /// 【副作用】：触发主工作区切换动画。
    func navigateToDestination(_ destinationID: String, timeout: TimeInterval = 6.0) {
        let dockButton = app.buttons["hush.nav.dock.\(destinationID)"]
        if dockButton.waitForExistence(timeout: 1.5) {
            tapIfHittableOrScroll(dockButton, ignoreDockClearance: true)
            return
        }

        let sidebarButton = app.buttons["hush.nav.sidebar.\(destinationID)"]
        var didRevealOverlay = false
        if !sidebarButton.exists || !sidebarButton.isHittable {
            didRevealOverlay = revealIPadSidebarIfCollapsed()
        }
        XCTAssertTrue(
            sidebarButton.waitForExistence(timeout: timeout),
            "未能找到导航入口（dock 或 sidebar）: \(destinationID)"
        )
        tapIfHittableOrScroll(sidebarButton, ignoreDockClearance: true)

        // iPad 竖屏窄窗模式下，NavigationSplitView 侧栏以浮层覆盖呈现；切换目的地后需收起侧栏浮层，避免首次点击被模态遮罩吞掉
        if didRevealOverlay {
            dismissIPadSidebarOverlayIfPresent()
        }
    }

    /// 若 iPad NavigationSplitView 处于紧凑窄屏或折叠态，点击系统导航栏 Sidebar 开关显现侧栏
    @discardableResult
    private func revealIPadSidebarIfCollapsed() -> Bool {
        let toggleCandidates = [
            app.navigationBars.buttons["ToggleSidebar"],
            app.navigationBars.buttons["Show Sidebar"],
            app.navigationBars.buttons["显示边栏"],
            app.buttons["ToggleSidebar"]
        ]
        for candidate in toggleCandidates where candidate.exists && candidate.isHittable {
            candidate.tap()
            return true
        }
        return false
    }

    /// 在 iPad 竖屏侧栏浮层打开后收起浮层，将输入焦点与命中热区交还右侧详情工作区
    private func dismissIPadSidebarOverlayIfPresent() {
        let dismissCandidates = [
            app.otherElements["PopoverDismissRegion"],
            app.navigationBars.buttons["Hide Sidebar"],
            app.navigationBars.buttons["Show Sidebar"],
            app.navigationBars.buttons["ToggleSidebar"]
        ]
        for candidate in dismissCandidates where candidate.exists && candidate.isHittable {
            candidate.tap()
            return
        }
        // 竖屏窄窗保底：若侧栏按钮仍停留在浮层状态，轻点右侧详情区顶部安全边缘关闭浮层
        if app.buttons["hush.nav.sidebar.studio"].exists && app.buttons["hush.nav.sidebar.studio"].isHittable {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.08)).tap()
        }
    }

    /// 返回当前最顶层且最宽的主内容纵向 `ScrollView`（避免选中 iPad 左侧 256pt 侧边栏或小胶囊横滚条）
    private func topmostScrollView() -> XCUIElement? {
        let scrolls = app.scrollViews.allElementsBoundByIndex.filter {
            $0.exists && $0.isHittable && $0.frame.height >= 240 && $0.frame.width >= 200
        }
        if let widestMainScroll = scrolls.max(by: { lhs, rhs in
            if abs(lhs.frame.width - rhs.frame.width) > 40 {
                return lhs.frame.width < rhs.frame.width
            }
            return lhs.frame.minX < rhs.frame.minX
        }) {
            return widestMainScroll
        }
        let fallback = app.scrollViews.allElementsBoundByIndex.last(where: { $0.exists && $0.isHittable })
        if let fallback { return fallback }
        let first = app.scrollViews.firstMatch
        return first.exists ? first : nil
    }

    /// 校验元素是否真正处于安全可点区域（避开 iPhone 顶部刘海及底部悬浮导航坞遮挡区；iPad 无底部悬浮坞）
    private func isSafelyInViewport(_ element: XCUIElement, ignoreDockClearance: Bool = false) -> Bool {
        guard element.exists && element.isHittable else { return false }
        if ignoreDockClearance { return true }
        let midY = element.frame.midY
        let windowHeight = max(app.frame.height, 480)
        let bottomInset: CGFloat = isSplitSidebarLayout ? 40 : 135
        return midY > 65 && midY < (windowHeight - bottomInset)
    }

    /// 等待指定 `XCUIElement` 出现并在视口安全区内轻点；若位于遮挡区或屏外则自动滚动
    @discardableResult
    func waitAndTap(
        _ element: XCUIElement,
        timeout: TimeInterval = 8.0,
        maxScrollAttempts: Int = 5,
        ignoreDockClearance: Bool = false,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> XCUIElement {
        if !element.waitForExistence(timeout: min(timeout, 2.5)) {
            if let scrollable = topmostScrollView() {
                for _ in 0..<maxScrollAttempts where !element.exists || !isSafelyInViewport(element, ignoreDockClearance: ignoreDockClearance) {
                    scrollable.swipeUp()
                }
            }
        }
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "超时未发现界面元素: \(element)", file: file, line: line)
        tapIfHittableOrScroll(element, ignoreDockClearance: ignoreDockClearance)
        return element
    }

    /// 确保目标元素处于安全可见热区后执行 `.tap()`
    func tapIfHittableOrScroll(_ element: XCUIElement, ignoreDockClearance: Bool = false) {
        if isSafelyInViewport(element, ignoreDockClearance: ignoreDockClearance) {
            element.tap()
            return
        }
        if let scrollable = topmostScrollView() {
            for _ in 0..<5 where !isSafelyInViewport(element, ignoreDockClearance: ignoreDockClearance) {
                scrollable.swipeUp()
            }
            for _ in 0..<5 where !isSafelyInViewport(element, ignoreDockClearance: ignoreDockClearance) {
                scrollable.swipeDown()
            }
        }
        if isSafelyInViewport(element, ignoreDockClearance: ignoreDockClearance) || element.isHittable {
            element.tap()
        } else {
            // 对 SwiftUI 自定义非标准热区坐标回退中心坐标点击
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
    }

    /// 在多条候选 `XCUIElement` 中轮询等待第一个匹配并存在的控件（适配按钮/其他元素容器差异）
    func firstExisting(_ candidates: [XCUIElement], timeout: TimeInterval = 8.0) -> XCUIElement? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            for item in candidates where item.exists {
                return item
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return candidates.first(where: \.exists)
    }

    /// 若全屏覆层或 Sheet 关闭按钮存在（常见于 iPhone 形态），点击关闭以返回上层
    func tapCloseIfPresent(_ identifier: String, timeout: TimeInterval = 2.0) {
        let btn = app.buttons[identifier]
        if btn.waitForExistence(timeout: timeout) {
            tapIfHittableOrScroll(btn)
        }
    }
}
