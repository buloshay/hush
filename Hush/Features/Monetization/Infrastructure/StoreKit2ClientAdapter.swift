import Foundation
import StoreKit

/// 【职责说明】：基于 Apple 原生 StoreKit 2 异步 API 的真实内购适配器，处理商品查询、密码学验证 (`VerificationResult`)、`Transaction.finish()` 核销与后台续期/撤销实时监听。
/// 【设计模式】：系统框架适配器（StoreKit 2 Infrastructure Adapter）。
/// 【设计原则】：遵循单一职责原则(SRP)、里氏替换原则(LSP)与 Swift 6 `Sendable` 并发安全规范。
public final class StoreKit2ClientAdapter: StoreKitClientProtocol, @unchecked Sendable {
    public init() {}

    /// 【业务意图】：按商品标识清单向 App Store 请求实时本地化价格与订阅试用期描述。
    /// 【边界条件】：按原始顺序归集；商店未配置商品时安全返回空集以由上层降级兜底卡片。
    /// 【副作用】：发起异步 StoreKit 网络/本地配置查询。
    public func fetchProducts(ids: [HushProductID]) async throws -> [HushProductDescriptor] {
        let rawIDs = ids.map(\.rawValue)
        let products = try await Product.products(for: rawIDs)
        let byRawID = Dictionary(uniqueKeysWithValues: products.map { ($0.id, $0) })

        return ids.compactMap { id in
            guard let product = byRawID[id.rawValue] else { return nil }
            let base = id.fallbackDescriptor
            let hasTrial = product.subscription?.introductoryOffer?.paymentMode == .freeTrial
            return HushProductDescriptor(
                productID: id,
                zhTitle: id == .creatorLifetime ? base.zhTitle : base.zhTitle,
                enTitle: product.displayName.isEmpty ? base.enTitle : product.displayName,
                zhSubtitle: base.zhSubtitle,
                enSubtitle: product.description.isEmpty ? base.enSubtitle : product.description,
                formattedPrice: product.displayPrice,
                isSubscription: product.type == .autoRenewable,
                hasFreeTrial: hasTrial || base.hasFreeTrial
            )
        }
    }

    /// 【业务意图】：发起 StoreKit 2 购买流并对交易凭据进行本地密码学验证与完结核销。
    /// 【边界条件】：处理 `.success(.verified)`、`.unverified`、`.userCancelled` 与 `.pending`。
    /// 【副作用】：触发 Apple 支付 Sheet 并调用 `transaction.finish()`。
    public func purchase(productID: HushProductID) async throws -> HushPurchaseResult {
        let products = try await Product.products(for: [productID.rawValue])
        guard let product = products.first else {
            return .failed("App Store product not ready: \(productID.rawValue)")
        }

        let result = try await product.purchase()
        switch result {
        case .success(let verification):
            switch verification {
            case .verified(let transaction):
                await transaction.finish()
                return .purchased(productID)
            case .unverified(_, let error):
                return .failed("StoreKit receipt verification failed: \(error.localizedDescription)")
            }
        case .userCancelled:
            return .cancelled
        case .pending:
            return .pending
        @unknown default:
            return .failed("Unknown purchase outcome")
        }
    }

    /// 【业务意图】：调用 `AppStore.sync()` 强制与 Apple 服务器对账恢复已购项目。
    /// 【边界条件】：对账后扫描所有有效 `Transaction.currentEntitlements`。
    /// 【副作用】：可能弹窗要求用户验证 Apple ID 密码。
    public func restorePurchases() async throws -> Set<HushProductID> {
        try await AppStore.sync()
        return await currentVerifiedEntitlements()
    }

    /// 【业务意图】：读取当前设备上全部已签名通过、未撤销且未过期的权益 ID。
    /// 【边界条件】：自动排除已退款撤销（`revocationDate != nil`）交易。
    /// 【副作用】：纯本地凭证校验。
    public func currentVerifiedEntitlements() async -> Set<HushProductID> {
        var active: Set<HushProductID> = []
        for await verification in Transaction.currentEntitlements {
            if case .verified(let transaction) = verification,
               transaction.revocationDate == nil,
               let matchedID = HushProductID(rawValue: transaction.productID) {
                active.insert(matchedID)
            }
        }
        return active
    }

    /// 【业务意图】：持续监听后台续期、家人共享变更或苹果退款撤销引发的交易队列流。
    /// 【边界条件】：收到已验证交易先执行 `finish()`，随后重新汇总完整当前有效权益集合。
    /// 【副作用】：挂起后台异步任务直到外部取消消费。
    public func entitlementUpdatesStream() -> AsyncStream<Set<HushProductID>> {
        AsyncStream { continuation in
            let task = Task {
                for await verification in Transaction.updates {
                    if case .verified(let transaction) = verification {
                        await transaction.finish()
                    }
                    let refreshed = await self.currentVerifiedEntitlements()
                    continuation.yield(refreshed)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}
