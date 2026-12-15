import XCTest
import SwiftUI
import UIKit
@testable import Hush

/// 【职责说明】：全面验证第 11 步多主题设计与开闭主题引擎：四套主题令牌完备性与零件几何形态差异、亮暗全色板 WCAG AA 对比度、主题切换持久化与冷启动还原、开闭原则运行期扩展及小组件/分享卡片主题同步。
/// 【设计模式】：隔离测试夹具 + 测试替身（Spy IconService / Custom OCP Factory）。
/// 【设计原则】：遵循单一职责原则(SRP)与高速可重复性确定性单测原则。
@MainActor
final class MultiThemeDesignSystemTests: XCTestCase {
    /// 【业务意图】：验证官方四套视觉主题各自拥有唯一标识、极性标记、截然不同的控件形态流派、表层质感与动效参数，并覆盖 20 路程序化声源视觉调色。
    /// 【边界条件】：校验 `allBuiltIn` 数量恰好为 4，四套推子/开关/底栏/纹理枚举互不重叠。
    /// 【副作用】：纯内存结构断言，无 I/O。
    func testAllFourThemesTokenCompletenessAndDistinctMorphology() {
        let themes = HushTheme.allBuiltIn
        XCTAssertEqual(themes.count, 4)

        let ids = Set(themes.map(\.id))
        let faderStyles = Set(themes.map(\.morphology.faderStyle))
        let switchStyles = Set(themes.map(\.morphology.switchStyle))
        let dockStyles = Set(themes.map(\.morphology.dockStyle))
        let textureStyles = Set(themes.map(\.surfaceStyle.textureStyle))

        XCTAssertEqual(ids.count, 4, "四套主题 ID 必须互异")
        XCTAssertEqual(faderStyles.count, 4, "四套主题必须拥有四种截然不同的推子几何流派")
        XCTAssertEqual(switchStyles.count, 4, "四套主题必须拥有四种截然不同的开关几何流派")
        XCTAssertEqual(dockStyles.count, 4, "四套主题必须拥有四种截然不同的导航坞造型")
        XCTAssertEqual(textureStyles.count, 4, "四套主题必须对应四种独立程序化表面纹理")

        XCTAssertEqual(HushTheme.nocturnalAtelier.isLight, false)
        XCTAssertEqual(HushTheme.dawnMist.isLight, true)
        XCTAssertEqual(HushTheme.tundralMoss.isLight, false)
        XCTAssertEqual(HushTheme.inkWash.isLight, true)

        XCTAssertEqual(HushTheme.dawnMist.preferredColorScheme, .light)
        XCTAssertEqual(HushTheme.inkWash.preferredColorScheme, .light)
        XCTAssertEqual(HushTheme.nocturnalAtelier.preferredColorScheme, .dark)
        XCTAssertEqual(HushTheme.tundralMoss.preferredColorScheme, .dark)

        for theme in themes {
            XCTAssertGreaterThanOrEqual(theme.colors.chartPalette.count, 4, "\(theme.name) 图表调色盘至少应含 4 色")
            for kind in SoundKind.allCases {
                let visualPalette = HushSoundPaletteMapper.palette(for: kind, in: theme)
                XCTAssertGreaterThanOrEqual(visualPalette.strokeOpacity, 0.25)
                XCTAssertLessThanOrEqual(visualPalette.strokeOpacity, 1.0)
            }
        }
    }

    /// 【业务意图】：逐一校验 4 套主题（尤其含「晨雾微光」与「水墨留白」两套完整浅色主题）的核心前景文本与强调色均达到 W3C WCAG 2.1 AA 对比度（>= 4.5:1）。
    /// 【边界条件】：在各自的 `surfacePrimary` 上检验 `textPrimary`/`textSecondary`/`accentAmber`/`accentMist`，并在 `accentAmber` 底色上检验 `onAccentText`。
    /// 【副作用】：纯 sRGB 亮度数学计算。
    func testAllFourThemesMeetWCAGAAContrastIncludingLightThemes() {
        for theme in HushTheme.allBuiltIn {
            let c = theme.colors
            let pairs: [(String, Color, Color)] = [
                ("\(theme.name)-textPrimary", c.textPrimary, c.surfacePrimary),
                ("\(theme.name)-textSecondary", c.textSecondary, c.surfacePrimary),
                ("\(theme.name)-accentAmber", c.accentAmber, c.surfacePrimary),
                ("\(theme.name)-accentMist", c.accentMist, c.surfacePrimary),
                ("\(theme.name)-accentEmber", c.accentEmber, c.surfacePrimary),
                ("\(theme.name)-onAccentText", c.onAccentText, c.accentAmber)
            ]

            for (label, fg, bg) in pairs {
                let ratio = Self.contrastRatio(foreground: fg, background: bg)
                XCTAssertGreaterThanOrEqual(
                    ratio,
                    4.5,
                    "\(label) 对比度为 \(String(format: "%.2f", ratio)):1，应不低于 4.5:1"
                )
            }

            // 小组件/灵动岛跨进程共享色板同步满足 AA 标准
            let widgetPalette = HushWidgetThemePalette.palette(forThemeID: theme.id)
            XCTAssertEqual(widgetPalette.isLight, theme.isLight)
            XCTAssertGreaterThanOrEqual(
                Self.contrastRatio(foreground: widgetPalette.textPrimary, background: widgetPalette.surfacePrimary),
                4.5,
                "Widget 色板 \(theme.name)-textPrimary 对比度不足"
            )
            XCTAssertGreaterThanOrEqual(
                Self.contrastRatio(foreground: widgetPalette.onAccentText, background: widgetPalette.accentAmber),
                4.5,
                "Widget 色板 \(theme.name)-onAccentText 对比度不足"
            )
        }
    }

    /// 【业务意图】：测试 `HushThemeManager` 在四套主题间运行时切换、偏好持久化、冷启动自动恢复及旧版未知主题 ID 安全回落逻辑。
    /// 【边界条件】：使用隔离 `UserDefaults` 测试域，并结合 Spy 服务验证备选图标联动与触觉/事件总线发射。
    /// 【副作用】：测试结束清理隔离测试域 `UserDefaults`。
    func testThemeSwitchingPersistenceColdStartRecoveryAndLegacyFallback() async {
        let suiteName = "com.hush.tests.themeManager.\(UUID().uuidString)"
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suiteName)
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        let iconSpy = ThemeSpyAppIconService(supportsAlternateIcons: true)
        let hapticsSpy = ThemeSpySensoryFeedback()
        let eventSpy = ThemeSpyDomainEventPublisher()
        let registry = HushThemeRegistry()

        let manager = HushThemeManager(
            registry: registry,
            preferencesRepository: prefsRepo,
            eventPublisher: eventSpy,
            sensoryFeedback: hapticsSpy,
            appIconService: iconSpy
        )

        XCTAssertEqual(manager.currentThemeID, HushThemeID.nocturnalAtelier.rawValue)

        // 切换至晨雾浅色主题并同步图标
        let switchedToDawn = await manager.selectTheme(id: HushThemeID.dawnMist.rawValue, syncAppIcon: true)
        XCTAssertTrue(switchedToDawn)
        XCTAssertEqual(manager.currentTheme.themeID, .dawnMist)
        XCTAssertTrue(manager.currentTheme.isLight)
        XCTAssertEqual(iconSpy.recordedIconNames.last ?? nil, "AppIconDawnMist")

        // 切换至水墨留白并验证落盘与模拟冷启动重构
        _ = await manager.selectTheme(id: HushThemeID.inkWash.rawValue, syncAppIcon: true)
        XCTAssertEqual(prefsRepo.load().themeID, HushThemeID.inkWash.rawValue)
        XCTAssertEqual(iconSpy.recordedIconNames.last ?? nil, "AppIconInkWash")
        XCTAssertEqual(hapticsSpy.events.count, 2)
        XCTAssertEqual(eventSpy.publishedEvents.count, 2)

        let relaunchedManager = HushThemeManager(
            registry: HushThemeRegistry(),
            preferencesRepository: prefsRepo,
            appIconService: iconSpy
        )
        XCTAssertEqual(relaunchedManager.currentThemeID, HushThemeID.inkWash.rawValue)
        XCTAssertEqual(relaunchedManager.currentTheme.morphology.switchStyle, .cinnabarSeal)

        // 切回默认主题应传 nil 恢复主图标
        _ = await relaunchedManager.selectTheme(id: HushThemeID.nocturnalAtelier.rawValue, syncAppIcon: true)
        XCTAssertNil(iconSpy.currentAlternateIconName)

        // 模拟写入废弃或损坏主题 ID，冷启动重建应安全兜底回「夜幕声屿」
        var corruptedPrefs = prefsRepo.load()
        corruptedPrefs.themeID = "legacy_removed_theme_v0"
        prefsRepo.save(corruptedPrefs)

        let fallbackManager = HushThemeManager(
            registry: HushThemeRegistry(),
            preferencesRepository: prefsRepo,
            appIconService: iconSpy
        )
        XCTAssertEqual(fallbackManager.currentThemeID, HushThemeID.nocturnalAtelier.rawValue)
    }

    /// 【业务意图】：验证开闭原则（无需改动引擎代码即可向 `HushThemeRegistry` 运行期注册第 5 套主题工厂），以及 Widget 快照与分享海报跨主题同步链路。
    /// 【边界条件】：验证遗留不含 `activeThemeID` 字段的共享 JSON 能安全向后兼容解码为默认主题。
    /// 【副作用】：纯内存测试。
    func testThemeRegistryOpenClosedExtensionAndWidgetShareCardSync() async throws {
        let suiteName = "com.hush.tests.themeOCP.\(UUID().uuidString)"
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suiteName)
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        let registry = HushThemeRegistry()
        XCTAssertEqual(registry.allFactories().count, 4)

        let customFactory = CustomMockAmberAtelierFactory()
        registry.register(customFactory)
        XCTAssertEqual(registry.allFactories().count, 5, "注册表应零改动扩展第 5 套工厂")

        let manager = HushThemeManager(
            registry: registry,
            preferencesRepository: prefsRepo,
            appIconService: ThemeSpyAppIconService(supportsAlternateIcons: false)
        )
        _ = await manager.selectTheme(id: customFactory.themeID, syncAppIcon: false)
        XCTAssertEqual(manager.currentThemeID, "custom_amber_mock")
        XCTAssertEqual(manager.currentFactory.themeID, "custom_amber_mock")

        // 验证海报样式与全套主题一一对齐
        for id in HushThemeID.allCases {
            let style = SharePosterStyle.from(themeID: id)
            XCTAssertEqual(style.theme.themeID, id)
        }

        // 验证 SharedWidgetSnapshot 携带 activeThemeID 编解码往返及旧版兼容
        let snapshot = SharedWidgetSnapshot(
            activeSoundscapeID: nil,
            activeSoundscapeName: "清晨溪涧",
            isAudioPlaying: true,
            featuredSoundscapes: [],
            focusStats: .empty,
            activeThemeID: HushThemeID.tundralMoss.rawValue
        )
        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(SharedWidgetSnapshot.self, from: data)
        XCTAssertEqual(decoded.activeThemeID, "tundral_moss")

        let legacySnapshotJSON = """
        {
          "updatedAt": 0,
          "activeSoundscapeName": "深林雨夜",
          "isAudioPlaying": false,
          "featuredSoundscapes": [],
          "focusStats": {
            "todayFocusMinutes": 10,
            "currentStreakDays": 1,
            "longestStreakDays": 1,
            "totalCompletedFocusCount": 1,
            "topSoundscapeName": "深林雨夜"
          }
        }
        """.data(using: .utf8)!
        let legacyDecoded = try JSONDecoder().decode(SharedWidgetSnapshot.self, from: legacySnapshotJSON)
        XCTAssertEqual(legacyDecoded.activeThemeID, "nocturnal_atelier")
    }

    // MARK: - W3C sRGB 对比度计算器

    private static func contrastRatio(foreground: Color, background: Color) -> Double {
        let l1 = relativeLuminance(foreground)
        let l2 = relativeLuminance(background)
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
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

// MARK: - 隔离 Spy / Mock 测试替身

@MainActor
private final class ThemeSpyAppIconService: AppIconSwitching {
    let supportsAlternateIcons: Bool
    private(set) var currentAlternateIconName: String?
    private(set) var recordedIconNames: [String?] = []

    init(supportsAlternateIcons: Bool) {
        self.supportsAlternateIcons = supportsAlternateIcons
    }

    func setAlternateIconName(_ iconName: String?) async -> Bool {
        recordedIconNames.append(iconName)
        guard supportsAlternateIcons else { return false }
        currentAlternateIconName = iconName
        return true
    }
}

@MainActor
private final class ThemeSpySensoryFeedback: SensoryFeedbackProviding {
    private(set) var events: [TactileEvent] = []

    func trigger(_ event: TactileEvent) {
        events.append(event)
    }
}

@MainActor
private final class ThemeSpyDomainEventPublisher: DomainEventPublishing {
    private(set) var publishedEvents: [HushDomainEvent] = []

    func publish(_ event: HushDomainEvent) async {
        publishedEvents.append(event)
    }
}

@MainActor
private final class CustomMockAmberAtelierFactory: HushDesignFactoryProtocol {
    let theme = HushTheme(
        id: "custom_amber_mock",
        name: "测试扩展琥珀主题",
        colors: .nocturnalAtelier,
        typography: .nocturnalAtelier,
        spacing: .nocturnalAtelier,
        surfaceStyle: .nocturnalAtelier,
        motion: .nocturnalAtelier,
        morphology: .nocturnalAtelier
    )

    func makeDockBar(
        items: [AcousticDockItem],
        selectedID: String,
        onSelect: @escaping (String) -> Void
    ) -> AnyView {
        AnyView(
            AcousticDockBar(
                items: items,
                selectedID: selectedID,
                onSelect: onSelect
            )
            .environment(\.hushTheme, theme)
        )
    }

    func makePlaceholderShell(
        eyebrow: String,
        title: String,
        subtitle: String,
        badgeText: String,
        badgeTone: AcousticBadgeTone,
        telemetryItems: [AcousticTelemetryItem],
        roadmapItems: [String]
    ) -> AnyView {
        AnyView(
            AcousticPlaceholderShell(
                eyebrow: eyebrow,
                title: title,
                subtitle: subtitle,
                badgeText: badgeText,
                badgeTone: badgeTone,
                telemetryItems: telemetryItems,
                roadmapItems: roadmapItems
            )
            .environment(\.hushTheme, theme)
        )
    }
}
