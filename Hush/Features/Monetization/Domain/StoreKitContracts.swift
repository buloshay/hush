import Foundation

/// 【职责说明】：声明 App Store Connect 与本地 `HushStoreKit.storekit` 对齐的产品标识符，采用「创作者永恒买断包 + 年度静谧会员订阅」双轨商业模型。
/// 【设计模式】：强类型产品目录枚举（Product Identifier Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与买断优先不逼迫订阅的产品价值观。
public enum HushProductID: String, CaseIterable, Codable, Identifiable, Sendable {
    /// 一次性非消耗型内购：创作者永恒包（一次买断，永久解锁）
    case creatorLifetime = "com.hush.creator.lifetime"
    /// 可选年度自动续期订阅：声屿年度静谧会员（含 7 天免费试用）
    case sanctuaryAnnual = "com.hush.sanctuary.annual"

    public var id: String { rawValue }

    /// 是否为自动续期订阅型商品
    public var isSubscription: Bool {
        switch self {
        case .creatorLifetime: return false
        case .sanctuaryAnnual: return true
        }
    }

    /// 离线无网或 StoreKit 尚未返回时展示的优雅兜底描述
    public var fallbackDescriptor: HushProductDescriptor {
        switch self {
        case .creatorLifetime:
            return HushProductDescriptor(
                productID: self,
                zhTitle: "创作者永恒包",
                enTitle: "Creator Pack · Lifetime",
                zhSubtitle: "一次买断 · 永久拥有全套高阶声景与无损导出",
                enSubtitle: "One-time purchase · Own every studio tool forever",
                formattedPrice: "¥68 / $9.99",
                isSubscription: false,
                hasFreeTrial: false
            )
        case .sanctuaryAnnual:
            return HushProductDescriptor(
                productID: self,
                zhTitle: "静谧年度会员",
                enTitle: "Sanctuary Annual",
                zhSubtitle: "首周免费试用 · 按年订阅灵活随时取消",
                enSubtitle: "7-day free trial · Cancel anytime in Settings",
                formattedPrice: "¥38/yr / $4.99/yr",
                isSubscription: true,
                hasFreeTrial: true
            )
        }
    }
}

/// 【职责说明】：应用内权益等级模型，统领全部高阶能力的单点门禁判断。
/// 【设计模式】：权益等级枚举（Entitlement Tier）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum HushEntitlementTier: String, Codable, Equatable, Sendable {
    /// 基础免费版：全部 20 路声源、12 套内置声景、专注/睡眠/呼吸/疗愈与四套主题完全可用
    case free
    /// 创作者版：在免费基线之上额外解锁扩展声音设计参数、全长无损导出、4 套独占声景与四主题签名强调色
    case creator

    /// 是否拥有完整创作者权益
    public var isCreatorUnlocked: Bool {
        self == .creator
    }
}

/// 【职责说明】：向 UI 展示的商品价格与试用期信息值对象，隔离具体 `StoreKit.Product` 系统类型。
/// 【设计模式】：展示值对象（Product Descriptor DTO）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与 `Sendable` 并发安全原则。
public struct HushProductDescriptor: Identifiable, Codable, Equatable, Sendable {
    public var id: String { productID.rawValue }
    public let productID: HushProductID
    public let zhTitle: String
    public let enTitle: String
    public let zhSubtitle: String
    public let enSubtitle: String
    public let formattedPrice: String
    public let isSubscription: Bool
    public let hasFreeTrial: Bool

    public func localizedTitle(language: HushAppLanguage) -> String {
        language.effectiveLanguage() == .en ? enTitle : zhTitle
    }

    public func localizedSubtitle(language: HushAppLanguage) -> String {
        language.effectiveLanguage() == .en ? enSubtitle : zhSubtitle
    }
}

/// 【职责说明】：表示单次发起 App Store 购买确认的明确结果状态。
/// 【设计模式】：购买结果状态枚举（Purchase Result Outcome）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum HushPurchaseResult: Equatable, Sendable {
    /// 已通过 JWS 验证并成功签发权益
    case purchased(HushProductID)
    /// 家长控制或未决交易挂起
    case pending
    /// 用户主动轻触取消
    case cancelled
    /// 验证未通过或网络失败
    case failed(String)
}

/// 【职责说明】：记录可持久化至本地离线缓存的已验证权益快照，保证飞行模式与无网冷启动下已购功能即时可用。
/// 【设计模式】：凭证快照值对象（Entitlement Snapshot DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与向后兼容编解码原则。
public struct HushEntitlementSnapshot: Codable, Equatable, Sendable {
    public let tier: HushEntitlementTier
    public let ownedProductIDs: [HushProductID]
    public let lastVerifiedAt: Date
    public let isFromOfflineCache: Bool

    public static let freeDefault = HushEntitlementSnapshot(
        tier: .free,
        ownedProductIDs: [],
        lastVerifiedAt: Date(timeIntervalSince1970: 0),
        isFromOfflineCache: false
    )

    public init(
        tier: HushEntitlementTier,
        ownedProductIDs: [HushProductID],
        lastVerifiedAt: Date,
        isFromOfflineCache: Bool
    ) {
        self.tier = tier
        self.ownedProductIDs = ownedProductIDs
        self.lastVerifiedAt = lastVerifiedAt
        self.isFromOfflineCache = isFromOfflineCache
    }
}

/// 【职责说明】：向领域和视图模型暴露只读权益查询门禁契约，彻底隔离 StoreKit 交易细节。
/// 【设计模式】：接口隔离（ISP）只读端口协议。
/// 【设计原则】：遵循接口隔离原则(ISP)与依赖倒置原则(DIP)。
@MainActor
public protocol EntitlementProviding: AnyObject {
    /// 当前是否已解锁创作者全套权益
    var isCreatorUnlocked: Bool { get }
    /// 当前权益详细快照
    var entitlementSnapshot: HushEntitlementSnapshot { get }
}

/// 【职责说明】：抽象底层 Apple StoreKit 2 商店通信客户端（加载商品、购买、恢复、监听交易撤销/续期更新）。
/// 【设计模式】：适配器端口协议（StoreKit 2 Client Port）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与里氏替换原则(LSP)，方便高确定性 Mock 单元测试覆盖全部分支。
public protocol StoreKitClientProtocol: Sendable {
    /// 拉取已上架产品价格与本地化元数据
    func fetchProducts(ids: [HushProductID]) async throws -> [HushProductDescriptor]
    /// 发起购买并在签发验证后交回结果
    func purchase(productID: HushProductID) async throws -> HushPurchaseResult
    /// 触发系统恢复购买对账并返回最新有效产品 ID 集合
    func restorePurchases() async throws -> Set<HushProductID>
    /// 读取本机当前所有已通过 Apple 密码学验证的有效权益产品 ID 集合
    func currentVerifiedEntitlements() async -> Set<HushProductID>
    /// 订阅后台续期、退订或撤销事件流，每次变化抛出全量最新已验证有效产品集
    func entitlementUpdatesStream() -> AsyncStream<Set<HushProductID>>
}
