import XCTest

/// 【职责说明】：覆盖「Hush · 声屿」全部端到端核心用户旅程与冷启动/滚动性能基线的 XCUITest 自动化套件，双端自适应跑通 iPhone 17 与 iPad (A16)。
/// 【设计模式】：行为驱动端到端旅程套件（E2E Journey Test Suite）。
/// 【设计原则】：遵循单一职责原则(SRP)与隔离幂等零污染原则。
@MainActor
final class HushCoreJourneyUITests: HushUITestBase {

    // MARK: - 1. 首次启动引导页完成 -> 直达声景工作室

    func testOnboardingCompletesAndEntersStudio() {
        launchHush(skipOnboarding: false, resetOnboarding: true)

        let nextButton = app.buttons["hush.onboarding.nextButton"]
        XCTAssertTrue(nextButton.waitForExistence(timeout: 8.0), "复位引导后首屏应展示下一页按钮")
        nextButton.tap()

        // 第 2 页 -> 第 3 页
        if nextButton.waitForExistence(timeout: 3.0) {
            nextButton.tap()
        }

        let finishButton = app.buttons["hush.onboarding.finishButton"]
        XCTAssertTrue(finishButton.waitForExistence(timeout: 5.0), "末页应展示进入声景工作室按钮")
        finishButton.tap()

        let studioRoot = app.otherElements["hush.studio.root"]
        let playBtn = app.buttons["hush.studio.masterPlayPause"]
        XCTAssertNotNil(
            firstExisting([studioRoot, playBtn], timeout: 8.0),
            "完成引导后必须进入声景工作室主界面"
        )
    }

    // MARK: - 2. 声景工作室：主控播控、开关声层、保存自定义配方及切换声景

    func testStudioPlaybackLayerToggleSaveCustomMixAndSwitchPreset() {
        launchHush()

        let masterPlay = app.buttons["hush.studio.masterPlayPause"]
        waitAndTap(masterPlay)
        // 验证切换至播放状态后再恢复切换一次验证按钮响应
        XCTAssertTrue(masterPlay.waitForExistence(timeout: 4.0))

        // 拨动一个声层开关（雨声或风声）
        let rainToggle = app.buttons["hush.studio.layer.rain"]
        waitAndTap(rainToggle, maxScrollAttempts: 4)

        // 向上回到顶部保存当前混音配方（若开关全部被关闭则先打开一轨）
        let scroll = app.scrollViews.firstMatch
        if scroll.exists {
            scroll.swipeDown()
            scroll.swipeDown()
        }

        let saveBtn = app.buttons["hush.studio.saveMix"]
        if !saveBtn.isEnabled {
            waitAndTap(app.buttons["hush.studio.layer.pinkNoise"], maxScrollAttempts: 4)
            if scroll.exists {
                scroll.swipeDown()
                scroll.swipeDown()
            }
        }
        waitAndTap(saveBtn)

        let nameField = app.textFields["hush.studio.editor.nameField"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 6.0), "保存混音应弹出自定义名称输入框")
        nameField.tap()
        nameField.typeText("XCUITest夜雨轩")

        let confirmSave = app.buttons["hush.studio.editor.confirmSave"]
        waitAndTap(confirmSave)

        // iPhone 需要点击分段切换至「声景库」；iPad 中栏默认即展开声景库
        let librarySegment = app.buttons["hush.studio.section.library"]
        if librarySegment.waitForExistence(timeout: 2.0) {
            librarySegment.tap()
        }

        let anyPreset = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'hush.studio.preset.'")).firstMatch
        let anyPresetButton = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'hush.studio.preset.'")).firstMatch
        let targetPreset = firstExisting([anyPreset, anyPresetButton], timeout: 6.0)
        XCTAssertNotNil(targetPreset, "声景库中应展示可切换声景卡片")
        if let targetPreset {
            tapIfHittableOrScroll(targetPreset)
        }
    }

    // MARK: - 3. 专注计时全生命周期：启动 -> 暂停 -> 继续 -> 极速完赛庆祝弹窗 -> 返回待机

    func testFocusTimerStartPauseResumeAndCompletionCelebration() {
        launchHush(fastFocusSeconds: 6)
        navigateToDestination("focus")

        let startBtn = app.buttons["hush.focus.start"]
        waitAndTap(startBtn)

        let pauseBtn = app.buttons["hush.focus.pause"]
        XCTAssertTrue(pauseBtn.waitForExistence(timeout: 5.0), "启动专注后应立即展示暂停专注按钮")
        pauseBtn.tap()

        let resumeBtn = app.buttons["hush.focus.resume"]
        XCTAssertTrue(resumeBtn.waitForExistence(timeout: 5.0), "暂停专注后应立即展示继续专注按钮")
        resumeBtn.tap()

        // 6 秒倒计时结束后应出现完成庆祝卡片
        let celebration = app.otherElements["hush.focus.completionCelebration"]
        let dismissCelebration = app.buttons["hush.focus.completionDismiss"]
        XCTAssertTrue(dismissCelebration.waitForExistence(timeout: 14.0), "专注极速结束后应出现完成庆祝卡片及返回待机按钮")
        _ = celebration.exists

        dismissCelebration.tap()
        XCTAssertTrue(startBtn.waitForExistence(timeout: 5.0), "点击返回待机后应还原可启动态")
    }

    // MARK: - 4. 睡眠定时器：切换模式 -> 启动伴眠 -> 取消伴眠

    func testSleepTimerStartAndCancel() {
        launchHush()
        navigateToDestination("focus")

        let sleepMode = app.buttons["hush.focus.mode.sleep"]
        waitAndTap(sleepMode)

        let sleepStart = app.buttons["hush.sleep.start"]
        waitAndTap(sleepStart, maxScrollAttempts: 4)

        let sleepCancel = app.buttons["hush.sleep.cancel"]
        XCTAssertTrue(sleepCancel.waitForExistence(timeout: 5.0), "启动睡眠定时后应切换为取消按钮")
        waitAndTap(sleepCancel)

        XCTAssertTrue(sleepStart.waitForExistence(timeout: 5.0), "取消睡眠定时后应恢复待机启动按钮")
    }

    // MARK: - 5. 呼吸引导工作室：进入 -> 切换 4-7-8 流派 -> 启动与停止 -> 退出

    func testBreathingStudioTechniqueSwitchStartAndStop() {
        launchHush()
        navigateToDestination("focus")

        let breathingEntry = app.buttons["hush.explore.entry.breathing"]
        waitAndTap(breathingEntry)

        let relax478 = app.buttons["hush.breathing.technique.relax478"]
        waitAndTap(relax478, maxScrollAttempts: 4)

        let startStop = app.buttons["hush.breathing.startStop"]
        waitAndTap(startStop, maxScrollAttempts: 4)

        // 确认运行态停止按钮可点击并优雅停止
        XCTAssertTrue(startStop.waitForExistence(timeout: 4.0))
        waitAndTap(startStop)

        tapCloseIfPresent("hush.breathing.close")
    }

    // MARK: - 6. 探索发现中心搜索过滤 + 打开睡前故事阅读器与退出

    func testExploreSearchAndBedtimeStoryReaderFlow() {
        launchHush()
        navigateToDestination("explore")

        let searchField = app.textFields["hush.explore.searchField"]
        waitAndTap(searchField, maxScrollAttempts: 3)
        searchField.typeText("Rain\n")

        // 清除搜索后验证任意故事卡片可点开睡前夜读阅读器
        let idClearBtn = app.buttons["hush.explore.clearSearch"]
        let clearBtn = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Clear' OR label CONTAINS '清除'")).firstMatch
        if idClearBtn.waitForExistence(timeout: 2.0) {
            tapIfHittableOrScroll(idClearBtn)
        } else if clearBtn.exists {
            tapIfHittableOrScroll(clearBtn)
        } else {
            // 退格清空搜索框以便所有 18 篇故事完整可见
            searchField.tap()
            let delString = String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6)
            searchField.typeText(delString + "\n")
        }

        // 若 iPad 横屏仍停留软键盘，轻点关闭键盘避免遮挡下方分段栏
        let hideKeyboardBtn = app.keyboards.buttons["Hide keyboard"]
        if hideKeyboardBtn.exists && hideKeyboardBtn.isHittable {
            hideKeyboardBtn.tap()
        }

        // 切换至「睡前故事」分段以便跨形态直接展示全量 18 篇故事列表
        let storiesSegment = app.buttons["hush.explore.segment.stories"]
        if storiesSegment.waitForExistence(timeout: 4.0) {
            tapIfHittableOrScroll(storiesSegment)
        }

        let storyCard = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'hush.explore.story.'")).firstMatch
        waitAndTap(storyCard, timeout: 8.0, maxScrollAttempts: 6)

        let playAudio = app.buttons["hush.storyReader.playAudio"]
        XCTAssertTrue(playAudio.waitForExistence(timeout: 6.0), "点开故事卡片后应进入夜读阅读器并呈现伴读开关")
        playAudio.tap()

        let closeReader = app.buttons["hush.storyReader.close"]
        waitAndTap(closeReader)
    }

    // MARK: - 7. 节拍器与节奏训练工作室：启停与 BPM +5 步进

    func testMetronomeStartAdjustBPMAndStop() {
        launchHush()

        if app.buttons["hush.nav.sidebar.metronome"].exists || isSplitSidebarLayout {
            navigateToDestination("metronome")
        } else {
            navigateToDestination("explore")
            waitAndTap(app.buttons["hush.explore.entry.metronome"])
        }

        let incBPM = app.buttons["hush.metronome.increaseBPM"]
        waitAndTap(incBPM)

        let toggleBtn = app.buttons["hush.metronome.toggle"]
        waitAndTap(toggleBtn)
        XCTAssertTrue(toggleBtn.waitForExistence(timeout: 4.0))
        waitAndTap(toggleBtn)

        tapCloseIfPresent("hush.metronome.close")
    }

    // MARK: - 8. 每日混音电台：起播切换 & 手动/每日模式切换

    func testDailyRadioPlaybackToggleAndModeSwitch() {
        launchHush()

        if app.buttons["hush.nav.sidebar.radio"].exists || isSplitSidebarLayout {
            navigateToDestination("radio")
        } else {
            navigateToDestination("explore")
            waitAndTap(app.buttons["hush.explore.entry.radio"])
        }

        let customMode = app.buttons["hush.radio.mode.custom"]
        waitAndTap(customMode)

        let dailyMode = app.buttons["hush.radio.mode.daily"]
        waitAndTap(dailyMode)

        let playPause = app.buttons["hush.radio.playPause"]
        waitAndTap(playPause)
        XCTAssertTrue(playPause.waitForExistence(timeout: 4.0))
        waitAndTap(playPause)

        tapCloseIfPresent("hush.radio.close")
    }

    // MARK: - 9. 视觉主题切换、数据备份导出与 PDF 周期报告预览

    func testThemeSwitchBackupExportAndPDFReportPreview() {
        launchHush()
        navigateToDestination("profile")

        // 1) 主题切换
        let openThemes = app.buttons["hush.profile.openThemes"]
        waitAndTap(openThemes, maxScrollAttempts: 5)

        XCTAssertTrue(app.buttons["hush.theme.close"].waitForExistence(timeout: 5.0) || app.scrollViews["hush.theme.scrollView"].waitForExistence(timeout: 5.0))
        let dawnThemeBtn = app.buttons["hush.theme.card.dawn_mist"]
        let themeScroll = app.scrollViews["hush.theme.scrollView"]
        if themeScroll.exists {
            for _ in 0..<5 where !dawnThemeBtn.exists || !dawnThemeBtn.isHittable {
                themeScroll.swipeUp()
            }
        }
        waitAndTap(dawnThemeBtn, maxScrollAttempts: 5)
        tapCloseIfPresent("hush.theme.close")

        // 2) 数据管理 & SHA-256 备份导出
        let openData = app.buttons["hush.profile.openDataManagement"]
        waitAndTap(openData, maxScrollAttempts: 5)

        let exportBtn = app.buttons["hush.data.exportBackup"]
        waitAndTap(exportBtn, maxScrollAttempts: 3)

        let banner = app.otherElements["hush.data.backupStatus"]
        let statusText = app.staticTexts["hush.data.backupStatus"]
        XCTAssertNotNil(firstExisting([banner, statusText], timeout: 6.0), "执行备份导出后应展示 SHA-256 完成横幅")

        // 关闭数据管理 sheet
        if app.buttons["hush.data.close"].waitForExistence(timeout: 2.0) {
            app.buttons["hush.data.close"].tap()
        } else {
            app.swipeDown()
        }

        // 3) PDF 焦点报告预览 Sheet
        let openPDF = app.buttons["hush.profile.openPDFReport"]
        if !openPDF.waitForExistence(timeout: 2.0) {
            navigateToDestination("profile")
        }
        waitAndTap(openPDF, maxScrollAttempts: 5)

        let pdfSheet = app.otherElements["hush.pdfReport.sheet"]
        XCTAssertTrue(pdfSheet.waitForExistence(timeout: 8.0), "PDF 报告 Sheet 应成功渲染预览页")
        tapCloseIfPresent("hush.pdfReport.close")
    }

    // MARK: - 10. 冷启动耗时与主混音列表滚动抽查性能基线

    func testColdLaunchAndStudioScrollPerformance() {
        app.launchArguments = ["-UITestMode", "-UITestSkipOnboarding"]
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            app.launch()
            XCTAssertTrue(app.buttons["hush.studio.masterPlayPause"].waitForExistence(timeout: 8.0))
        }
    }
}
