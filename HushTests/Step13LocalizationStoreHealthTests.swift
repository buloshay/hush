import XCTest
import SwiftUI
import UIKit
@testable import Hush

/// 【职责说明】：全面验证第 13 步交付内容：中英双语 String Catalog 零缺失零孤儿键与文化变体完整性、`Locale` 感知格式化器行为、StoreKit 2 购买/恢复/撤销/离线缓存状态机与签名强调色 WCAG AA 合规、以及 HealthKit 样本映射与拒权优雅降级。
/// 【设计模式】：隔离确定性单元测试夹具 + 测试替身（MockStoreKitClient / MockHealthKitClient）。
/// 【设计原则】：遵循单一职责原则(SRP)与独立可重复校验原则。
@MainActor
final class Step13LocalizationStoreHealthTests: XCTestCase {
    // MARK: - 1. 完整中英双语 String Catalog 与双语目录校验

    /// 【业务意图】：校验宿主包中已编译的 `zh-Hans.lproj` 与 `en.lproj` 字符串表与 `HushStringKey.allCases` 严格一一匹配，做到零缺失键、零未翻译键、零孤儿键，并全量检验双语声源/声景/成就/课程变体。
    /// 【边界条件】：在无 `.lproj` 编译路径下亦降级通过 `HushL10n` 并明确核验主 Bundle 词典存在性。
    /// 【副作用】：只读访问 `Bundle.main` 本地化资源与静态双语目录。
    func testLocalizationCatalogCompletenessZeroMissingOrOrphanKeys() throws {
        let zhBundle = HushL10n.localizedBundle(for: .zhHans, baseBundle: .main)
        let enBundle = HushL10n.localizedBundle(for: .en, baseBundle: .main)

        let zhURL = try XCTUnwrap(zhBundle.url(forResource: "Localizable", withExtension: "strings"), "主应用包必须生成 zh-Hans.lproj/Localizable.strings")
        let enURL = try XCTUnwrap(enBundle.url(forResource: "Localizable", withExtension: "strings"), "主应用包必须生成 en.lproj/Localizable.strings")

        let zhDict = try XCTUnwrap(NSDictionary(contentsOf: zhURL) as? [String: String])
        let enDict = try XCTUnwrap(NSDictionary(contentsOf: enURL) as? [String: String])

        let expectedKeys = Set(HushStringKey.allCases.map(\.rawValue))
        let zhKeys = Set(zhDict.keys)
        let enKeys = Set(enDict.keys)

        XCTAssertEqual(zhKeys.subtracting(expectedKeys), [], "zh-Hans 存在未登记的孤儿键")
        XCTAssertEqual(expectedKeys.subtracting(zhKeys), [], "zh-Hans 存在缺失键")
        XCTAssertEqual(enKeys.subtracting(expectedKeys), [], "en 存在未登记的孤儿键")
        XCTAssertEqual(expectedKeys.subtracting(enKeys), [], "en 存在缺失键")

        for key in HushStringKey.allCases {
            let zhValue = HushL10n.text(key, language: .zhHans, baseBundle: .main)
            let enValue = HushL10n.text(key, language: .en, baseBundle: .main)
            XCTAssertFalse(zhValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(enValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertNotEqual(zhValue, key.rawValue, "键 \(key.rawValue) 不应回退暴露原始 Key")
            XCTAssertNotEqual(enValue, key.rawValue, "键 \(key.rawValue) 不应回退暴露原始 Key")
        }

        // 核验 20 路声源、12+4 套声景、24 枚成就与 4 套疗愈课程均含地道英文变体
        for kind in SoundKind.allCases {
            let enName = HushBilingualContentCatalog.soundDisplayName(for: kind, language: .en)
            XCTAssertFalse(enName.isEmpty)
            XCTAssertNotEqual(enName, kind.displayName)
        }

        XCTAssertEqual(BuiltInSoundscapeCatalog.presets.count, 12, "既有 12 套免费声景数量不可改变")
        XCTAssertEqual(BuiltInSoundscapeCatalog.creatorExclusivePresets.count, 4, "创作者包独占 4 套高阶声景")
        for preset in BuiltInSoundscapeCatalog.presets + BuiltInSoundscapeCatalog.creatorExclusivePresets {
            let enTitle = HushBilingualContentCatalog.soundscapeTitle(for: preset, language: .en)
            XCTAssertNotEqual(enTitle, preset.name, "声景 \(preset.name) 必须拥有独立英文命名")
        }

        for ach in AchievementCatalog.all {
            let enTitle = HushBilingualContentCatalog.achievementTitle(ach, language: .en)
            XCTAssertNotEqual(enTitle, ach.title)
        }

        for program in BuiltInHealingProgramCatalog.programs {
            let enTitle = HushBilingualContentCatalog.programTitle(program, language: .en)
            XCTAssertNotEqual(enTitle, program.title)
        }
    }

    // MARK: - 2. Locale 感知格式化器校验

    /// 【业务意图】：验证 `HushLocaleFormatter` 在简体中文与美式英文环境下对时长、单复数分钟、今天/昨天日期标题、千分位数字和百分比的准确响应。
    /// 【边界条件】：显式传入固定 `Calendar` 与参考日期消除时区波动。
    /// 【副作用】：纯值计算。
    func testLocaleAwareFormattersForChineseAndEnglish() {
        let zhLocale = Locale(identifier: "zh_Hans_CN")
        let enLocale = Locale(identifier: "en_US")

        XCTAssertEqual(HushLocaleFormatter.formatDuration(seconds: 0, locale: zhLocale), "0 分钟")
        XCTAssertEqual(HushLocaleFormatter.formatDuration(seconds: 0, locale: enLocale), "0 min")
        XCTAssertEqual(HushLocaleFormatter.formatDuration(seconds: 42, locale: enLocale), "42s")
        XCTAssertEqual(HushLocaleFormatter.formatDuration(seconds: 42, locale: zhLocale), "42 秒")
        XCTAssertEqual(HushLocaleFormatter.formatDuration(seconds: 5400, locale: zhLocale), "1 小时 30 分")
        XCTAssertEqual(HushLocaleFormatter.formatDuration(seconds: 5400, locale: enLocale), "1h 30m")

        XCTAssertEqual(HushLocaleFormatter.formatMinutes(1, locale: enLocale), "1 min")
        XCTAssertEqual(HushLocaleFormatter.formatMinutes(1250, locale: enLocale), "1,250 mins")
        XCTAssertEqual(HushLocaleFormatter.formatMinutes(1250, locale: zhLocale), "1,250 分钟")

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        let now = Date(timeIntervalSince1970: 1_733_550_000)
        let todayStart = calendar.startOfDay(for: now)
        let yesterdayStart = calendar.date(byAdding: .day, value: -1, to: todayStart)!

        XCTAssertEqual(HushLocaleFormatter.formatDayGroupTitle(dayStart: todayStart, now: now, calendar: calendar, locale: zhLocale), "今天")
        XCTAssertEqual(HushLocaleFormatter.formatDayGroupTitle(dayStart: todayStart, now: now, calendar: calendar, locale: enLocale), "Today")
        XCTAssertEqual(HushLocaleFormatter.formatDayGroupTitle(dayStart: yesterdayStart, now: now, calendar: calendar, locale: zhLocale), "昨天")
        XCTAssertEqual(HushLocaleFormatter.formatDayGroupTitle(dayStart: yesterdayStart, now: now, calendar: calendar, locale: enLocale), "Yesterday")
        XCTAssertEqual(HushLocaleFormatter.formatPercent(0.85, locale: enLocale), "85%")
    }

    // MARK: - 3. StoreKit 2 权益状态机、离线缓存与主题签名变体 WCAG AA

    /// 【业务意图】：通过可注入的 `MockStoreKitClient` 确定性测试商品加载、取消购买、买断/订阅解锁、冷启动离线恢复、恢复购买空/满记录及苹果退款撤销回落，并校验四套创作者主题签名色阶全部满足 WCAG AA (`>= 4.5:1`)。
    /// 【边界条件】：使用隔离 `UserDefaults` 测试域避免污染主机偏好。
    /// 【副作用】：测试结束自动清除隔离测试域。
    func testStoreKit2EntitlementStateMachinePurchaseRestoreRevocationAndOfflineCache() async {
        let suiteName = "com.hush.tests.storekit.\(UUID().uuidString)"
        let testDefaults = UserDefaults(suiteName: suiteName)!
        defer { testDefaults.removePersistentDomain(forName: suiteName) }

        let client = MockStoreKitClient()
        let manager = StoreEntitlementManager(client: client, userDefaults: testDefaults)

        // 1) 初始免费态与商店商品目录拉取
        XCTAssertFalse(manager.isCreatorUnlocked)
        await manager.bootstrap()
        XCTAssertEqual(manager.products.count, 2)
        XCTAssertEqual(manager.products.first?.formattedPrice, "$9.99")

        // 2) 取消购买不解锁且提示友好
        await client.setNextPurchaseOutcome(.cancelled)
        let cancelOutcome = await manager.purchase(.creatorLifetime)
        XCTAssertEqual(cancelOutcome, .cancelled)
        XCTAssertFalse(manager.isCreatorUnlocked)
        XCTAssertEqual(manager.statusMessageKey, .paywallStatusCancelled)

        // 3) 购买创作者永恒包成功解锁并落盘离线缓存
        await client.setNextPurchaseOutcome(.purchased(.creatorLifetime))
        let buyOutcome = await manager.purchase(.creatorLifetime)
        XCTAssertEqual(buyOutcome, .purchased(.creatorLifetime))
        XCTAssertTrue(manager.isCreatorUnlocked)
        XCTAssertEqual(manager.entitlementSnapshot.ownedProductIDs, [.creatorLifetime])

        // 4) 模拟无网冷启动：由磁盘缓存立刻恢复创作者权限
        let offlineManager = StoreEntitlementManager(client: client, userDefaults: testDefaults)
        XCTAssertTrue(offlineManager.isCreatorUnlocked, "无网冷启动时必须从离线凭证缓存恢复创作者权限")

        // 5) 验证 StoreKit 2 交易撤销实时降级通知
        await client.emitUpdate([])
        try? await Task.sleep(for: .milliseconds(30))
        XCTAssertFalse(manager.isCreatorUnlocked, "收到退款/到期撤销事件流后应安全回落免费态")

        // 6) 恢复购买可重新激活年度订阅
        await client.setRestoreResult([.sanctuaryAnnual])
        let restoredOK = await manager.restorePurchases()
        XCTAssertTrue(restoredOK)
        XCTAssertTrue(manager.isCreatorUnlocked)
        XCTAssertEqual(manager.entitlementSnapshot.ownedProductIDs, [.sanctuaryAnnual])

        // 7) 校验四套创作者签名强调色阶在各自画布上全部符合 W3C WCAG AA (>= 4.5:1)
        for baseTheme in HushTheme.allBuiltIn {
            let signedTheme = HushAccentVariant.creatorSignature.applied(to: baseTheme)
            let c = signedTheme.colors
            let amberRatio = Self.contrastRatio(foreground: c.accentAmber, background: c.surfacePrimary)
            let mistRatio = Self.contrastRatio(foreground: c.accentMist, background: c.surfacePrimary)
            let onAccentRatio = Self.contrastRatio(foreground: c.onAccentText, background: c.accentAmber)

            XCTAssertGreaterThanOrEqual(amberRatio, 4.5, "\(signedTheme.name) 创作者主色对比度不足")
            XCTAssertGreaterThanOrEqual(mistRatio, 4.5, "\(signedTheme.name) 创作者辅色对比度不足")
            XCTAssertGreaterThanOrEqual(onAccentRatio, 4.5, "\(signedTheme.name) 创作者按键反白文本对比度不足")
        }
    }

    // MARK: - 4. HealthKit 会话映射、月度正念汇总回显与拒权优雅降级

    /// 【业务意图】：验证专注/呼吸向 `HKCategoryType.mindfulSession` 与睡眠向 `HKCategoryType.sleepAnalysis(.inBed)` 的准确映射（低于 60s 自动过滤），以及 `HealthSyncCoordinator` 在拒权、授权、同步写库与月度回显全链路上的确定性表现。
    /// 【边界条件】：隔离内存 SwiftData 与 UserDefaults 测试域；验证不支持硬件优雅退回 `.unavailable`。
    /// 【副作用】：纯内存模拟测试。
    func testHealthKitSessionMappingMonthlyReadbackAndGracefulDegradation() async throws {
        // 1) 纯函数映射规则验证
        let shortFocus = FocusSession(mode: .focus, soundscapeName: "深林雨夜", plannedDurationSeconds: 1500, actualDurationSeconds: 45, status: .cancelled)
        XCTAssertNil(HealthSessionMapper.map(session: shortFocus), "少于 60 秒的会话不应污染 Apple 健康")

        let validFocus = FocusSession(mode: .focus, soundscapeName: "深林雨夜", plannedDurationSeconds: 1500, actualDurationSeconds: 1500, status: .completed)
        let focusMapped = try XCTUnwrap(HealthSessionMapper.map(session: validFocus))
        XCTAssertEqual(focusMapped.kind, .mindfulSession)
        XCTAssertEqual(focusMapped.sourceTag, "Hush")
        XCTAssertEqual(focusMapped.externalUUID, validFocus.id)

        let validBreath = FocusSession(mode: .breathing, soundscapeName: "箱式呼吸", plannedDurationSeconds: 120, actualDurationSeconds: 120, status: .completed, breathingCycles: 6)
        XCTAssertEqual(HealthSessionMapper.map(session: validBreath)?.kind, .mindfulSession)

        let validSleep = FocusSession(mode: .sleep, soundscapeName: "海岸日出", plannedDurationSeconds: 1800, actualDurationSeconds: 1800, status: .completed)
        XCTAssertEqual(HealthSessionMapper.map(session: validSleep)?.kind, .sleepInBed)

        // 2) HealthSyncCoordinator 拒权与授权回显闭环
        let suiteName = "com.hush.tests.health.\(UUID().uuidString)"
        let prefsRepo = UserDefaultsPreferencesRepository(suiteName: suiteName)
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        let modelContainer = try HushModelContainerFactory.makeContainer(inMemory: true)
        let sessionRepo = SwiftDataFocusSessionRepository(modelContainer: modelContainer)
        let healthClient = MockHealthKitClient(available: true)

        let coordinator = HealthSyncCoordinator(
            client: healthClient,
            sessionRepository: sessionRepo,
            preferencesRepository: prefsRepo
        )
        await coordinator.bootstrap()
        XCTAssertEqual(coordinator.authorizationState, .notDetermined)

        // 拒权路径优雅降级
        await healthClient.setNextAuthOutcome(.denied)
        let deniedState = await coordinator.requestAuthorizationAndEnable()
        XCTAssertEqual(deniedState, .denied)
        XCTAssertFalse(coordinator.isSyncEnabled)
        let syncedWhenDenied = await coordinator.syncSession(validFocus)
        XCTAssertFalse(syncedWhenDenied)

        // 授权成功写入样本并回显当月正念总分钟
        await healthClient.setNextAuthOutcome(.authorized)
        let grantedState = await coordinator.requestAuthorizationAndEnable()
        XCTAssertEqual(grantedState, .authorized)
        XCTAssertTrue(coordinator.isSyncEnabled)

        let syncedOK = await coordinator.syncSession(validFocus)
        XCTAssertTrue(syncedOK)
        XCTAssertEqual(coordinator.syncedSessionCount, 1)
        XCTAssertEqual(coordinator.monthlySummary.mindfulMinutesThisMonth, 25)

        let sleepSyncedOK = await coordinator.syncSession(validSleep)
        XCTAssertTrue(sleepSyncedOK)
        XCTAssertEqual(coordinator.monthlySummary.inBedMinutesThisMonth, 30)

        // 不支持健康硬件的设备安全退回 .unavailable
        let unsupportedClient = MockHealthKitClient(available: false)
        let fallbackCoord = HealthSyncCoordinator(
            client: unsupportedClient,
            sessionRepository: sessionRepo,
            preferencesRepository: prefsRepo
        )
        await fallbackCoord.bootstrap()
        XCTAssertEqual(fallbackCoord.authorizationState, .unavailable)
    }

    // MARK: - W3C sRGB 对比度计算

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

// MARK: - 确定性 Mock 客户端替身

private actor MockStoreKitClient: StoreKitClientProtocol {
    private var activeEntitlements: Set<HushProductID> = []
    private var nextPurchaseOutcome: HushPurchaseResult = .purchased(.creatorLifetime)
    private var nextRestoreSet: Set<HushProductID> = []
    private var streamContinuation: AsyncStream<Set<HushProductID>>.Continuation?

    func setNextPurchaseOutcome(_ outcome: HushPurchaseResult) {
        self.nextPurchaseOutcome = outcome
    }

    func setRestoreResult(_ ids: Set<HushProductID>) {
        self.nextRestoreSet = ids
    }

    func emitUpdate(_ ids: Set<HushProductID>) {
        self.activeEntitlements = ids
        streamContinuation?.yield(ids)
    }

    func fetchProducts(ids: [HushProductID]) async throws -> [HushProductDescriptor] {
        ids.map { id in
            let fallback = id.fallbackDescriptor
            return HushProductDescriptor(
                productID: fallback.productID,
                zhTitle: fallback.zhTitle,
                enTitle: fallback.enTitle,
                zhSubtitle: fallback.zhSubtitle,
                enSubtitle: fallback.enSubtitle,
                formattedPrice: id == .creatorLifetime ? "$9.99" : "$4.99",
                isSubscription: fallback.isSubscription,
                hasFreeTrial: fallback.hasFreeTrial
            )
        }
    }

    func purchase(productID: HushProductID) async throws -> HushPurchaseResult {
        if case .purchased(let bought) = nextPurchaseOutcome {
            activeEntitlements.insert(bought)
        }
        return nextPurchaseOutcome
    }

    func restorePurchases() async throws -> Set<HushProductID> {
        activeEntitlements = nextRestoreSet
        return nextRestoreSet
    }

    func currentVerifiedEntitlements() async -> Set<HushProductID> {
        activeEntitlements
    }

    nonisolated func entitlementUpdatesStream() -> AsyncStream<Set<HushProductID>> {
        AsyncStream { continuation in
            Task { await self.bindContinuation(continuation) }
        }
    }

    private func bindContinuation(_ continuation: AsyncStream<Set<HushProductID>>.Continuation) {
        self.streamContinuation = continuation
    }
}

private actor MockHealthKitClient: HealthKitClientProtocol {
    private let available: Bool
    private var authState: HealthAuthorizationState = .notDetermined
    private var nextAuthOutcome: HealthAuthorizationState = .authorized
    private var savedSamples: [HealthSampleDescriptor] = []

    init(available: Bool) {
        self.available = available
    }

    func setNextAuthOutcome(_ outcome: HealthAuthorizationState) {
        self.nextAuthOutcome = outcome
    }

    nonisolated func isHealthDataAvailable() -> Bool {
        available
    }

    func currentAuthorizationState() async -> HealthAuthorizationState {
        available ? authState : .unavailable
    }

    func requestAuthorization() async -> HealthAuthorizationState {
        guard available else { return .unavailable }
        authState = nextAuthOutcome
        return authState
    }

    func saveSample(_ sample: HealthSampleDescriptor) async throws {
        guard !savedSamples.contains(where: { $0.externalUUID == sample.externalUUID }) else {
            return
        }
        savedSamples.append(sample)
    }

    func fetchMonthlySummary(referenceDate: Date, calendar: Calendar) async throws -> HealthMonthlySummary {
        let mindfulSec = savedSamples
            .filter { $0.kind == .mindfulSession }
            .reduce(0.0) { $0 + $1.durationSeconds }
        let inBedSec = savedSamples
            .filter { $0.kind == .sleepInBed }
            .reduce(0.0) { $0 + $1.durationSeconds }

        return HealthMonthlySummary(
            mindfulMinutesThisMonth: Int((mindfulSec / 60.0).rounded()),
            inBedMinutesThisMonth: Int((inBedSec / 60.0).rounded()),
            refreshedAt: referenceDate
        )
    }
}
