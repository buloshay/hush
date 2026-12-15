import Foundation
import Observation

/// 【职责说明】：全局创作者内购权益状态机，统筹商店目录加载、购买/恢复流程、撤销/到期状态迁回、本地离线凭证缓存持久化及对免费基线的严格守卫。
/// 【设计模式】：状态机调度器（Observable Entitlement State Machine）+ 依赖注入（DI）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与高可用离线缓存原则。
@MainActor
@Observable
public final class StoreEntitlementManager: EntitlementProviding {
    private static let cacheKey = "com.hush.entitlement.cachedSnapshot.v1"

    private let client: StoreKitClientProtocol
    private let userDefaults: UserDefaults
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let eventPublisher: DomainEventPublishing?

    /// 供 Paywall 展示的可购产品列表（支持离线兜底目录）
    public private(set) var products: [HushProductDescriptor]
    /// 当前权益档案快照
    public private(set) var entitlementSnapshot: HushEntitlementSnapshot
    /// 是否正在请求商品目录
    public private(set) var isLoadingProducts: Bool = false
    /// 是否正在执行购买或恢复验证
    public private(set) var isTransacting: Bool = false
    /// 最近一次操作状态键（用于 Paywall 反馈展示）
    public private(set) var statusMessageKey: HushStringKey?
    /// 若系统返回具体异常文本则附加存储
    public private(set) var lastErrorDetail: String?

    private var updatesTask: Task<Void, Never>?
    private var hasBootstrapped: Bool = false

    /// 【业务意图】：初始化 StoreKit 权益状态机，并立即从隔离或标准 `UserDefaults` 读取离线缓存快照避免启动瞬时锁定。
    /// 【边界条件】：无本地缓存时默认返回 `.freeDefault`（基础 12 声景完全免费）；支持单测传入隔离 `UserDefaults(suiteName:)`。
    /// 【副作用】：初始化即同步恢复上次本地缓存凭证状态。
    public init(
        client: StoreKitClientProtocol,
        userDefaults: UserDefaults = .standard,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        eventPublisher: DomainEventPublishing? = nil
    ) {
        self.client = client
        self.userDefaults = userDefaults
        self.sensoryFeedback = sensoryFeedback
        self.eventPublisher = eventPublisher
        self.products = HushProductID.allCases.map(\.fallbackDescriptor)
        self.entitlementSnapshot = Self.loadCachedSnapshot(from: userDefaults) ?? .freeDefault
    }

    /// 是否已经拥有创作者权限
    public var isCreatorUnlocked: Bool {
        entitlementSnapshot.tier.isCreatorUnlocked
    }

    /// 最大允许保存的免费自定义声音数量限制（未解锁上限 3 枚，创作者无上限）
    public var customSoundFreeLimit: Int {
        isCreatorUnlocked ? .max : 3
    }

    /// 【业务意图】：启动后台冷启动对齐：刷新产品价格列表、按 `Transaction.currentEntitlements` 重校本地缓存并监听后续交易变化流。
    /// 【边界条件】：幂等保证仅注册一条交易监听协程；商店拉取异常时不覆盖已有离线买断缓存。
    /// 【副作用】：异步网络查询、刷新缓存与启动监听流。
    public func bootstrap() async {
        guard !hasBootstrapped else { return }
        hasBootstrapped = true

        await refreshProducts()
        await refreshEntitlementsFromStore()

        updatesTask = Task { [weak self] in
            guard let self else { return }
            let stream = self.client.entitlementUpdatesStream()
            for await updatedIDs in stream {
                guard !Task.isCancelled else { break }
                await self.applyVerifiedEntitlements(updatedIDs, isOfflineCache: false)
            }
        }
    }

    /// 【业务意图】：拉取 App Store 商品本地化价格与试用信息。
    /// 【边界条件】：在线查询失败或空结果时自动保留离线兜底价目卡片确保页面始终可浏览。
    /// 【副作用】：更新 `products`。
    public func refreshProducts() async {
        isLoadingProducts = true
        defer { isLoadingProducts = false }

        do {
            let loaded = try await client.fetchProducts(ids: HushProductID.allCases)
            if !loaded.isEmpty {
                products = loaded
            }
            lastErrorDetail = nil
        } catch {
            // 离线状态下依然展示兜底商品详情卡片，不阻断页面预览
            lastErrorDetail = error.localizedDescription
        }
    }

    /// 【业务意图】：从 StoreKit 2 校对最新有效已验证交易，自动处理到期或退款撤销降级。
    /// 【边界条件】：支持离线环境通过已有缓存维持体验，并在校验成功后刷新 `lastVerifiedAt`。
    /// 【副作用】：更新 `entitlementSnapshot` 并落盘缓存。
    public func refreshEntitlementsFromStore() async {
        let verified = await client.currentVerifiedEntitlements()
        await applyVerifiedEntitlements(verified, isOfflineCache: false)
    }

    /// 【业务意图】：执行指定产品 ID 的购买流程，处理成功、取消、待审与失败四态。
    /// 【边界条件】：防并发重入（交易进行中拒绝重复请求）。
    /// 【副作用】：发起 App Store 购买确认、更新权益状态、写入缓存并反馈触觉。
    @discardableResult
    public func purchase(_ productID: HushProductID) async -> HushPurchaseResult {
        guard !isTransacting else { return .pending }
        isTransacting = true
        statusMessageKey = nil
        lastErrorDetail = nil
        defer { isTransacting = false }

        do {
            let outcome = try await client.purchase(productID: productID)
            switch outcome {
            case .purchased(let acquiredID):
                var nextSet = Set(entitlementSnapshot.ownedProductIDs)
                nextSet.insert(acquiredID)
                let liveSet = await client.currentVerifiedEntitlements()
                let merged = nextSet.union(liveSet)
                await applyVerifiedEntitlements(merged, isOfflineCache: false)
                statusMessageKey = .paywallStatusUnlocked
                sensoryFeedback?.trigger(.achievementUnlocked)
                return .purchased(acquiredID)

            case .pending:
                statusMessageKey = .paywallStatusPending
                return .pending

            case .cancelled:
                statusMessageKey = .paywallStatusCancelled
                return .cancelled

            case .failed(let detail):
                lastErrorDetail = detail
                statusMessageKey = .paywallStatusOfflineError
                return .failed(detail)
            }
        } catch {
            lastErrorDetail = error.localizedDescription
            statusMessageKey = .paywallStatusOfflineError
            return .failed(error.localizedDescription)
        }
    }

    /// 【业务意图】：触发 App Store 恢复购买对账并在恢复成功后刷新全套解锁权益。
    /// 【边界条件】：恢复为空集合时显式给出无记录提示并保持本地真实态。
    /// 【副作用】：可能请求 Apple ID 验证，更新权益状态与缓存。
    @discardableResult
    public func restorePurchases() async -> Bool {
        guard !isTransacting else { return false }
        isTransacting = true
        statusMessageKey = nil
        lastErrorDetail = nil
        defer { isTransacting = false }

        do {
            let restored = try await client.restorePurchases()
            await applyVerifiedEntitlements(restored, isOfflineCache: false)
            if !restored.isEmpty {
                statusMessageKey = .paywallStatusRestored
                sensoryFeedback?.trigger(.achievementUnlocked)
                return true
            } else {
                statusMessageKey = .paywallStatusNoRestore
                return false
            }
        } catch {
            lastErrorDetail = error.localizedDescription
            statusMessageKey = .paywallStatusOfflineError
            return false
        }
    }

    /// 【业务意图】：清空本地提示文案（关闭 Paywall 时调用）。
    /// 【边界条件】：幂等。
    /// 【副作用】：清空 `statusMessageKey` 与 `lastErrorDetail`。
    public func clearTransientFeedback() {
        statusMessageKey = nil
        lastErrorDetail = nil
    }

    // MARK: - 内部状态更新与离线持久化

    private func applyVerifiedEntitlements(_ productIDs: Set<HushProductID>, isOfflineCache: Bool) async {
        let orderedOwned = HushProductID.allCases.filter { productIDs.contains($0) }
        let nextTier: HushEntitlementTier = orderedOwned.isEmpty ? .free : .creator
        let didTierChange = nextTier != entitlementSnapshot.tier

        let snapshot = HushEntitlementSnapshot(
            tier: nextTier,
            ownedProductIDs: orderedOwned,
            lastVerifiedAt: Date(),
            isFromOfflineCache: isOfflineCache
        )
        entitlementSnapshot = snapshot
        saveCachedSnapshot(snapshot)

        if didTierChange {
            await eventPublisher?.publish(.preferencesUpdated)
        }
    }

    private func saveCachedSnapshot(_ snapshot: HushEntitlementSnapshot) {
        let offlineSnapshot = HushEntitlementSnapshot(
            tier: snapshot.tier,
            ownedProductIDs: snapshot.ownedProductIDs,
            lastVerifiedAt: snapshot.lastVerifiedAt,
            isFromOfflineCache: true
        )
        if let data = try? JSONEncoder().encode(offlineSnapshot) {
            userDefaults.set(data, forKey: Self.cacheKey)
        }
    }

    private static func loadCachedSnapshot(from defaults: UserDefaults) -> HushEntitlementSnapshot? {
        guard let data = defaults.data(forKey: cacheKey),
              let decoded = try? JSONDecoder().decode(HushEntitlementSnapshot.self, from: data) else {
            return nil
        }
        return decoded
    }
}
