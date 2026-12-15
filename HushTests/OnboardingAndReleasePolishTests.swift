import XCTest
import SwiftUI
import UIKit
@testable import Hush

/// 【职责说明】：验证第 7 步收尾交付物：首次启动引导标记演进兼容性、引导页 ViewModel 导航/跳过/完成持久闭环、「夜幕声屿」色板 WCAG AA 对比度及提审包元数据配置。
/// 【设计模式】：隔离单元测试夹具 + 纯数学色彩相对亮度校验。
/// 【设计原则】：遵循单一职责原则(SRP)与高速确定性可重复测试原则。
final class OnboardingAndReleasePolishTests: XCTestCase {
    /// 【业务意图】：验证 `AppPreferences.hasCompletedOnboarding` 默认值、编码往返以及对旧版缺失该字段 JSON 的向后兼容解码。
    /// 【边界条件】：模拟无 `hasCompletedOnboarding` 字段的旧版 JSON 解码必须安全回落 `false`。
    /// 【副作用】：纯内存 Codable 编解码测试。
    func testAppPreferencesOnboardingFlagDefaultAndBackwardCompatibleDecoding() throws {
        XCTAssertFalse(AppPreferences.default.hasCompletedOnboarding)

        var updated = AppPreferences.default
        updated.hasCompletedOnboarding = true
        let encoded = try JSONEncoder().encode(updated)
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: encoded)
        XCTAssertTrue(decoded.hasCompletedOnboarding)

        let legacyJSON = """
        {
          "themeID": "nocturnal_atelier",
          "hapticsEnabled": true,
          "completionChimeEnabled": true,
          "defaultFadeOutSeconds": 15,
          "defaultFocusMinutes": 25,
          "defaultSleepMinutes": 30
        }
        """.data(using: .utf8)!

        let legacyDecoded = try JSONDecoder().decode(AppPreferences.self, from: legacyJSON)
        XCTAssertFalse(legacyDecoded.hasCompletedOnboarding)
        XCTAssertEqual(legacyDecoded.defaultFocusMinutes, 25)
    }

    /// 【业务意图】：验证首次启动引导页状态机的页码推进边界、跳过即完成、末页收尾持久化及触觉反馈触发。
    /// 【边界条件】：索引不会越界，已完成标记写入隔离存储且不覆盖用户原有静音/时长设置。
    /// 【副作用】：读写测试专用隔离 `UserDefaults` 与内存 Spy 触觉服务。
    @MainActor
    func testOnboardingViewModelNavigationSkipAndCompletionPersistence() {
        let suiteName = "com.hush.tests.onboarding.\(UUID().uuidString)"
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suiteName)
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        var initial = AppPreferences.default
        initial.defaultFocusMinutes = 45
        prefsRepo.save(initial)

        let spyHaptics = OnboardingSpySensoryFeedback()
        var finishCount = 0
        let vm = OnboardingViewModel(
            preferencesRepository: prefsRepo,
            sensoryFeedback: spyHaptics,
            onFinish: { finishCount += 1 }
        )

        XCTAssertEqual(vm.pages.count, 3)
        XCTAssertEqual(vm.currentIndex, 0)
        XCTAssertFalse(vm.isLastPage)

        // 负越界钳位并验证重复当前页不触发震动
        vm.selectPage(-10)
        XCTAssertEqual(vm.currentIndex, 0)
        XCTAssertTrue(spyHaptics.events.isEmpty)

        // 推进到第 2、3 页
        vm.advanceOrFinish()
        XCTAssertEqual(vm.currentIndex, 1)
        XCTAssertEqual(spyHaptics.events, [.dockSwitch])

        vm.advanceOrFinish()
        XCTAssertEqual(vm.currentIndex, 2)
        XCTAssertTrue(vm.isLastPage)

        // 最后一页点击主行动按钮完成并写库
        vm.advanceOrFinish()
        XCTAssertEqual(finishCount, 1)
        XCTAssertTrue(vm.isCompleted)
        XCTAssertTrue(prefsRepo.load().hasCompletedOnboarding)
        XCTAssertEqual(prefsRepo.load().defaultFocusMinutes, 45, "写入完成标记不应覆盖其他偏好字段")
        XCTAssertEqual(spyHaptics.events.last, .sessionBoundary)

        // 额外验证：未完成态调用 skip() 也必须写库并回调
        var resetPrefs = prefsRepo.load()
        resetPrefs.hasCompletedOnboarding = false
        prefsRepo.save(resetPrefs)
        var skipFinishCount = 0
        let skipVM = OnboardingViewModel(
            preferencesRepository: prefsRepo,
            sensoryFeedback: spyHaptics,
            onFinish: { skipFinishCount += 1 }
        )
        skipVM.skip()
        XCTAssertEqual(skipFinishCount, 1)
        XCTAssertTrue(prefsRepo.load().hasCompletedOnboarding)
    }

    /// 【业务意图】：验证「夜幕声屿」深色面板上的全部可读前景色均满足 WCAG AA (>= 4.5:1) 对比度要求。
    /// 【边界条件】：基于 W3C sRGB 相对亮度公式校验 `surfacePrimary` 背景上的 `textPrimary`、`textSecondary`、`textMuted`、`accentAmber`、`accentMist`、`accentEmber`。
    /// 【副作用】：纯数学计算，无外部副作用。
    func testNocturnalAtelierPaletteMeetsContrastBaseline() {
        let colors = HushColorTokens.nocturnalAtelier
        let surfaceRatioTargets: [(String, Color, Double)] = [
            ("textPrimary", colors.textPrimary, 4.5),
            ("textSecondary", colors.textSecondary, 4.5),
            ("textMuted", colors.textMuted, 4.5),
            ("accentAmber", colors.accentAmber, 4.5),
            ("accentMist", colors.accentMist, 4.5),
            ("accentEmber", colors.accentEmber, 4.5)
        ]

        for (name, fg, minRatio) in surfaceRatioTargets {
            let ratio = Self.contrastRatio(foreground: fg, background: colors.surfacePrimary)
            XCTAssertGreaterThanOrEqual(
                ratio,
                minRatio,
                "\(name) 在 surfacePrimary 上的对比度 \(String(format: "%.2f", ratio)):1 应不低于 \(minRatio):1"
            )
        }
    }

    /// 【业务意图】：验证宿主机应用 Bundle Info.plist 与版本号、启动背景、Deep Link 与 Live Activity 提审配置完整就绪。
    /// 【边界条件】：在测试宿主加载的主 Bundle（`Hush.app`）上执行核验。
    /// 【副作用】：只读访问 `Bundle.main`。
    func testAppStoreMetadataAndBundleCapabilitiesIntegrity() {
        let info = Bundle.main.infoDictionary ?? [:]

        XCTAssertEqual(info["CFBundleShortVersionString"] as? String, "1.0.0")
        XCTAssertEqual(info["NSSupportsLiveActivities"] as? Bool, true)

        let bgModes = info["UIBackgroundModes"] as? [String] ?? []
        XCTAssertTrue(bgModes.contains("audio"), "必须声明后台音频播放能力")

        let launchScreen = info["UILaunchScreen"] as? [String: Any]
        XCTAssertEqual(launchScreen?["UIColorName"] as? String, "LaunchBackground")

        let urlTypes = info["CFBundleURLTypes"] as? [[String: Any]] ?? []
        let schemes = urlTypes.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        XCTAssertTrue(schemes.contains("hush"), "必须注册 hush:// Deep Link URL Scheme")
    }

    // MARK: - W3C WCAG 2.1 相对亮度与对比度辅助计算

    private static func contrastRatio(foreground: Color, background: Color) -> Double {
        let l1 = relativeLuminance(foreground)
        let l2 = relativeLuminance(background)
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        return (lighter + 0.05) / (darker + 0.05)
    }

    private static func relativeLuminance(_ color: Color) -> Double {
        let uiColor = UIColor(color)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)

        func linearize(_ channel: CGFloat) -> Double {
            let c = Double(channel)
            return c <= 0.03928 ? (c / 12.92) : pow((c + 0.055) / 1.055, 2.4)
        }

        return 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b)
    }
}

/// 【职责说明】：记录引导页操作触发触觉事件序列的 Spy 替身。
/// 【设计模式】：测试替身（Spy）。
/// 【设计原则】：遵循里氏替换原则(LSP)。
@MainActor
private final class OnboardingSpySensoryFeedback: SensoryFeedbackProviding {
    private(set) var events: [TactileEvent] = []

    func trigger(_ event: TactileEvent) {
        events.append(event)
    }
}
