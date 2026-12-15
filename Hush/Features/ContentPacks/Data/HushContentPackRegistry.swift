import Foundation

/// 【职责说明】：数据驱动内容包注册中心，负责从主 Bundle 或测试内存载荷读取 JSON 内容包、执行校验缓存并向全应用暴露统一目录。
/// 【设计模式】：只读注册表与适配器（Content Pack Registry）。
/// 【设计原则】：遵循单一职责原则(SRP)、开闭原则(OCP)与并发安全(`Sendable`)，避免每次读取重复 IO。
public final class HushContentPackRegistry: Sendable {
    private final class BundleLocator {}

    /// 应用全局共享内容目录实例（自动从包含内容包的 Bundle 读取）
    public static let shared = HushContentPackRegistry(bundle: resolveDefaultBundle())

    /// 已校验完毕并缓存的完整内容包目录快照
    public let catalog: LoadedContentCatalog

    /// 【业务意图】：使用指定 `Bundle` 加载全量 JSON 内容包。
    /// 【边界条件】：优先检查 `ContentPacks` 子目录，若工程采用扁平化资源拷贝则自动回退包根目录检索。
    /// 【副作用】：冷启动读取一次本地只读 JSON 资源文件。
    public init(bundle: Bundle) {
        let payloads = ContentPackRawPayloads(
            manifestData: Self.loadJSONData(named: "content_pack_manifest", in: bundle),
            soundscapesData: Self.loadJSONData(named: "soundscapes_pack", in: bundle),
            programsData: Self.loadJSONData(named: "programs_pack", in: bundle),
            storiesData: Self.loadJSONData(named: "stories_pack", in: bundle),
            breathingScriptsData: Self.loadJSONData(named: "breathing_scripts_pack", in: bundle),
            achievementsData: Self.loadJSONData(named: "achievements_pack", in: bundle),
            seasonalData: Self.loadJSONData(named: "seasonal_pack", in: bundle),
            helpCenterData: Self.loadJSONData(named: "help_center_pack", in: bundle)
        )
        self.catalog = ContentPackValidator.validateAndLoad(from: payloads)
    }

    /// 【业务意图】：使用显式构造的原始荷载创建独立内容注册表（供崩溃隔离/损坏降级单元测试注入）。
    /// 【边界条件】：无磁盘 IO，纯内存校验。
    /// 【副作用】：无副作用。
    public init(rawPayloads: ContentPackRawPayloads) {
        self.catalog = ContentPackValidator.validateAndLoad(from: rawPayloads)
    }

    /// 【业务意图】：静态入口直接基于内存原始荷载执行校验返回只读内容目录，方便单测快速断言诊断结果。
    /// 【边界条件】：支持部分或全部 JSON 缺失/损坏输入。
    /// 【副作用】：纯函数执行，无副作用。
    public static func load(from rawPayloads: ContentPackRawPayloads) -> LoadedContentCatalog {
        ContentPackValidator.validateAndLoad(from: rawPayloads)
    }

    private static func resolveDefaultBundle() -> Bundle {
        if findResourceURL(named: "content_pack_manifest", in: .main) != nil {
            return .main
        }
        return Bundle(for: BundleLocator.self)
    }

    private static func loadJSONData(named resourceName: String, in bundle: Bundle) -> Data? {
        guard let url = findResourceURL(named: resourceName, in: bundle) else {
            return nil
        }
        return try? Data(contentsOf: url)
    }

    private static func findResourceURL(named resourceName: String, in bundle: Bundle) -> URL? {
        if let nested = bundle.url(forResource: resourceName, withExtension: "json", subdirectory: "ContentPacks") {
            return nested
        }
        if let root = bundle.url(forResource: resourceName, withExtension: "json") {
            return root
        }
        if let fallback = Bundle(for: BundleLocator.self).url(forResource: resourceName, withExtension: "json", subdirectory: "ContentPacks") {
            return fallback
        }
        return Bundle(for: BundleLocator.self).url(forResource: resourceName, withExtension: "json")
    }
}
